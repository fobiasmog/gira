require "test_helper"

# Spec change-merges; merge-to-main-button design.md, decisions 1 to 4;
# merged-branch-is-showing-merge-button design.md, decisions 1 to 3;
# merge-conflict-agent-communications design.md, decisions 2 and 3;
# bug-with-conflicts-resolving design.md, decisions 1 and 2.
# goal: one ("Bob", owner) and two.
class ChangeMergeTest < ActiveSupport::TestCase
  COMMIT = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678".freeze

  setup do
    @project = projects(:goal)
    @member = users(:one)
    @laptop = Runner.issue(user: @member, name: "laptop").tap(&:save!)
    @desktop = Runner.issue(user: @member, name: "desktop").tap(&:save!)
    @change = create_change("export-csv")
  end

  # A change with a workspace on runner, whose branch is the change's name.
  def create_change(name, runner: @laptop, **attributes)
    @project.project_changes.create!(name:, **attributes).tap do |change|
      Workspace.create!(change:, runner:, path: "/home/bob/goalner/workspaces/GOAL/#{name}", branch: name, base_branch: "main") if runner
    end
  end

  # A change whose specs are archived, so that it can be merged.
  def ready(change = @change) = change.tap { |each| archive_specs(each, by: @member) }

  def ask(change = @change, strategy: "squash", target_branch: "main", by: @member, **options)
    ChangeMerge.ask!(change:, strategy:, target_branch:, by:, **options)
  end

  # A failing statement inside it leaves the test's transaction usable.
  def savepoint(&) = ActiveRecord::Base.transaction(requires_new: true, &)

  def assert_refused(attribute, kind = nil, &block)
    error = assert_raises(ActiveRecord::RecordInvalid, &block)
    errors = error.record.errors
    assert kind ? errors.of_kind?(attribute, kind) : errors.include?(attribute), "expected #{kind || 'an error'} on #{attribute}, got #{errors.details}"
  end

  # Database

  test "the database refuses a second open merge of one change, and keeps ended ones" do
    ready
    attributes = { strategy: "squash", target_branch: "main", requested_by: @member }
    @change.merges.create!(**attributes, state: "done", commit_sha: COMMIT)
    @change.merges.create!(**attributes)

    assert_raises(ActiveRecord::RecordNotUnique) { savepoint { @change.merges.create!(**attributes, state: "running") } }
    assert_raises(ActiveRecord::StatementInvalid) { savepoint { @change.merges.new(**attributes, state: "lost").save!(validate: false) } }
    assert_raises(ActiveRecord::StatementInvalid) { savepoint { @change.merges.new(**attributes, state: "failed").save!(validate: false) } }
  end

  # Ask for a merge

  test "ask: a waiting merge into main, asked for by the member" do
    ready

    merge = ask

    assert_equal [ merge ], @change.merges.to_a
    assert_equal [ "waiting", "main", "squash", @member, nil ], [ merge.state, merge.target_branch, merge.strategy, merge.requested_by, merge.change_request ]
    assert_equal merge, @change.reload.latest_merge
  end

  test "one open merge: another is refused while it waits or runs, and it stays as it is" do
    ready
    merge = ask

    assert_refused(:base, :open_merge) { ask(target_branch: "release") }
    merge.update!(state: "running", taken_at: Time.current)
    assert_refused(:base, :open_merge) { ask(target_branch: "release") }
    assert_equal [ [ "main", "running" ] ], @change.merges.reload.pluck(:target_branch, :state)
  end

  test "again after a failure: a new waiting merge, and the failed one is kept" do
    ready
    failed = ask
    failed.update!(state: "failed", failure_reason: "conflict", finished_at: Time.current)

    again = ask

    assert_equal [ failed, again ], @change.merges.order(:id).to_a
    assert_equal [ "waiting", again ], [ again.state, @change.reload.latest_merge ]
  end

  test "an unknown strategy is refused" do
    ready

    assert_refused(:strategy) { ask(strategy: "octopus") }
  end

  # Nothing left to merge

  # A merge of the change that the laptop has finished with outcome.
  def ended(target_branch: "main", **outcome)
    ask(target_branch:)
    ChangeMerge.take!(runner: @laptop).tap { |merge| merge.finish!(**outcome) }
  end

  def assert_nothing_left(kind)
    %w[main release].each { |target_branch| assert_no_difference(-> { ChangeMerge.count }) { assert_refused(:base, kind) { ask(target_branch:) } } }
  end

  # What a member is told who asks for another.
  def refusal = assert_raises(ActiveRecord::RecordInvalid) { ask(target_branch: "release") }.record.errors[:base]

  test "merged into the base branch, with a commit or with nothing to merge: another is refused, into any branch" do
    [ COMMIT, nil ].each do |commit|
      @change = ready(create_change("merged-#{commit ? 'now' : 'before'}"))
      ended(outcome: "done", commit:)

      assert_nothing_left(:merged)
      assert_equal [ "This change is already merged into main" ], refusal
      assert_equal [ "Это изменение уже слито в main" ], I18n.with_locale(:ru) { refusal }
    end
  end

  test "branch gone: another is refused, into any branch, whatever the target was" do
    ready
    ended(target_branch: "release", outcome: "failed", reason: "branch_missing")

    assert_nothing_left(:branch_gone)
    assert_equal [ "The runner's clone no longer has this change's branch" ], refusal
    assert_equal [ "В клоне раннера больше нет ветки этого изменения" ], I18n.with_locale(:ru) { refusal }
  end

  test "merged into another branch, or nothing to merge there: the base branch can follow" do
    ready
    ended(target_branch: "release", outcome: "done", commit: COMMIT)
    ended(target_branch: "release", outcome: "done")

    merge = ask

    assert_equal [ "waiting", "main" ], [ merge.state, merge.target_branch ]
  end

  test "any other failure, and a cancelled merge: another can be asked for" do
    ready
    reasons = ChangeMerge::FAILURE_REASONS - [ "branch_missing" ]

    reasons.each { |reason| ended(outcome: "failed", reason:) }
    ask.cancel!(by: @member)

    assert_equal "waiting", ask.state
    assert_equal [ *reasons, nil, nil ], @change.merges.order(:id).pluck(:failure_reason)
  end

  # Merges that cannot be done

  test "no workspace: refused" do
    login = ready(create_change("fix-login", runner: nil))

    assert_refused(:base, :no_workspace) { ask(login) }
    assert_empty login.merges
  end

  test "revoked runner: refused" do
    ready
    @laptop.revoke!

    assert_refused(:base, :runner_revoked) { ask }
    assert_empty @change.merges
  end

  test "own branch: refused on the target branch" do
    ready

    assert_refused(:target_branch, :own_branch) { ask(target_branch: "export-csv") }
  end

  test "target branch: empty, too long or no branch name of git's is refused" do
    ready

    [ "", "  ", "a" * 256, "--force", "-x", "my branch", "a..b", "main@{1}", "@", "HEAD", "x.lock", "x.lock/y", ".hidden", "a/.b", "/main", "main/",
      "a//b", "main.", "main^", "main~1", "a:b", "what?", "a*", "a[b", "a\\b", "a\nb", "a\tb" ].each do |name|
      assert_refused(:target_branch) { ask(target_branch: name) }
    end
    assert_empty @change.merges
  end

  test "target branch: names git takes are accepted, without the spaces around them" do
    ready

    [ "main", "release/2.0", "feature/é-1", "user@host", "a.b", "HEAD-1", "fix#12", " main " ].each do |name|
      merge = ask(target_branch: name)
      assert_equal name.strip, merge.target_branch
      merge.update!(state: "cancelled", finished_at: Time.current)
    end
  end

  # But for "@", which git reads as HEAD, and the model refuses.
  test "the same names as git's: what the model takes, git check-ref-format takes, and the other way round" do
    names = [ "main", "release/2.0", "a.b", "fix#12", "user@host", "-x", "my branch", "a..b", "main@{1}", "HEAD", "x.lock", "x.lock/y", "a/.b", "/main", "main/", "a//b",
      "main.", "main^", "a:b", "what?", "a*", "a[b", "a\\b" ]

    names.each do |name|
      _output, status = Open3.capture2e("git", "check-ref-format", "--branch", name)
      assert_equal status.success?, ChangeMerge::TARGET_FORMAT.match?(name), name
    end
  end

  # Order of the last steps

  def refusals_of(change = @change, **options) = assert_raises(ActiveRecord::RecordInvalid) { ask(change, **options) }.record.errors

  test "specs not archived: refused, saying to archive them first, and neither a merge nor an archive request is created" do
    ChangeRequest.ask!(change: @change, kind: "archive", by: @member).then { ChangeRequest.take!(project: @project, agent: create_fish, runner: @laptop) }
      .then { |request| request.finish!(by: request.taken_by, outcome: "failed", comment: "The specs do not validate.") }

    assert_refused(:base, :specs_not_archived) { ask }
    assert_equal [ "Archive and sync the specs first: the merge takes them along" ], refusals_of[:base]
    assert_equal [ "Сначала отправьте в архив и синхронизируйте спецификации: они войдут в слияние" ], I18n.with_locale(:ru) { refusals_of[:base] }
    assert_empty @change.merges
    assert_equal 1, @change.requests.count
  end

  test "archived change: refused, saying to reopen it first" do
    ready.archive!(by: @member)

    assert_refused(:base, :archived) { ask }
    assert_equal [ "This change is archived: reopen it first" ], refusals_of[:base]
    assert_equal [ "Это изменение в архиве: сначала откройте его снова" ], I18n.with_locale(:ru) { refusals_of[:base] }
    assert_empty @change.merges
  end

  test "another refusal as well: both are reported" do
    errors = refusals_of(target_branch: "my branch")

    assert errors.of_kind?(:base, :specs_not_archived)
    assert errors.include?(:target_branch)
  end

  # Merges wait for the agent

  # A reply request of the change, taken by fish.
  def reply_taken_by(fish, change = @change)
    change.requests.create!(kind: "reply", requested_by: @member)
    ChangeRequest.take!(project: @project, agent: fish, runner: @laptop).tap { |request| assert_equal change, request.change }
  end

  test "agent at work: refused until the request is finished; a waiting request refuses nothing" do
    fish = create_fish
    request = reply_taken_by(fish, ready)

    assert_refused(:base, :agent_at_work) { ask }
    assert_equal [ "An agent is working on this change; wait until it has finished" ], refusals_of[:base]
    assert_empty @change.merges
    request.finish!(by: fish, outcome: "done", comment: "Fixed.")
    @change.requests.create!(kind: "reply", requested_by: @member)
    assert_equal "waiting", ask.state
  end

  test "agent took a request meanwhile: the merge waits, others go first, and it starts once the request is finished" do
    fish = create_fish
    merge = ask(ready)
    other = ask(ready(create_change("add-tags")))
    request = reply_taken_by(fish)

    assert_equal other, ChangeMerge.take!(runner: @laptop)
    other.reload.finish!(outcome: "done", commit: COMMIT)
    assert_nil ChangeMerge.take!(runner: @laptop)
    request.finish!(by: fish, outcome: "done", comment: "Fixed.")
    assert_equal merge, ChangeMerge.take!(runner: @laptop)
  end

  test "archived meanwhile: the merge still starts" do
    merge = ask(ready)
    @change.archive!(by: @member)

    assert_equal merge, ChangeMerge.take!(runner: @laptop)
  end

  # Work after a merge, and whether something is left to merge

  test "worked on since: once an agent took a request after the merge, another can be asked for" do
    fish = create_fish
    ready
    ended(outcome: "done", commit: COMMIT)
    assert_not @change.reload.left_to_merge?
    @change.requests.create!(kind: "reply", requested_by: @member)
    assert_not @change.left_to_merge?, "a waiting request is no work"

    ChangeRequest.take!(project: @project, agent: fish, runner: @laptop).finish!(by: fish, outcome: "done", comment: "Fixed.")

    assert @change.reload.left_to_merge?
    assert_equal [ "waiting", "main" ], [ ask.state, @change.reload.latest_merge.target_branch ]
  end

  test "taken while the merge ran: that is work after it too" do
    fish = create_fish
    merge = ask(ready)
    ChangeMerge.take!(runner: @laptop)
    request = reply_taken_by(fish)
    request.finish!(by: fish, outcome: "done", comment: "Fixed.")
    merge.reload.finish!(outcome: "done", commit: COMMIT)

    assert @change.reload.left_to_merge?
  end

  test "left to merge: never merged, or its merge failed, was cancelled or went elsewhere" do
    ready
    assert @change.left_to_merge?

    ended(outcome: "failed", reason: "conflict")
    assert @change.reload.left_to_merge?
    ask.cancel!(by: @member)
    assert @change.reload.left_to_merge?
    ended(target_branch: "release", outcome: "done", commit: COMMIT)
    assert @change.reload.left_to_merge?
  end

  test "nothing left to merge: no workspace, or the branch is gone, whatever happened since" do
    assert_not create_change("add-tags", runner: nil).left_to_merge?

    fish = create_fish
    ready
    ended(outcome: "failed", reason: "branch_missing")
    reply_taken_by(fish).finish!(by: fish, outcome: "done", comment: "Fixed.")
    assert_not @change.reload.left_to_merge?
  end

  # Merges asked for together with an archive request, before archiving and
  # merging were separate steps (change-final-step-buttons design.md, decision
  # 2). No new ones are asked for; those there are wait for their request.

  def create_fish = create_agent(@project, name: "Fish").user

  # A merge of export-csv that waits for its archive request, as one asked for
  # together with it did.
  def linked_merge
    request = ChangeRequest.ask!(change: @change, kind: "archive", by: @member)
    @change.merges.create!(strategy: "squash", target_branch: "main", requested_by: @member, change_request: request)
  end

  # Such a merge, with Fish taking its archive request.
  def archive_and_merge(fish)
    merge = linked_merge
    request = ChangeRequest.take!(project: @project, agent: fish, runner: @laptop)
    assert_equal merge.change_request, request
    [ merge, request ]
  end

  test "archive request done: the change stays open, and the merge still waits" do
    fish = create_fish
    merge, request = archive_and_merge(fish)

    request.finish!(by: fish, outcome: "done", comment: "Archived.")

    assert_not @change.reload.archived?
    assert_equal "waiting", merge.reload.state
  end

  test "archiving failed: the change is open, and the merge is cancelled by Fish" do
    fish = create_fish
    merge, request = archive_and_merge(fish)

    request.finish!(by: fish, outcome: "failed", comment: "The specs do not validate.")

    assert_not @change.reload.archived?
    assert_equal [ "cancelled", fish ], [ merge.reload.state, merge.cancelled_by ]
    assert merge.finished_at
  end

  test "request cancelled: the merge is cancelled by whoever cancelled it" do
    merge = linked_merge

    merge.change_request.cancel!(by: users(:two))

    assert_equal [ "cancelled", users(:two) ], [ merge.reload.state, merge.cancelled_by ]
  end

  test "archive only meanwhile: the request and the merge are cancelled by the member who archived" do
    merge, request = archive_and_merge(create_fish)

    @change.reload.archive!(by: users(:two))

    assert @change.reload.archived?
    assert_equal [ "cancelled", users(:two) ], [ request.reload.state, request.finished_by ]
    assert_equal [ "cancelled", users(:two) ], [ merge.reload.state, merge.cancelled_by ]
  end

  test "agent released during archiving: the merge is cancelled with the request" do
    merge, request = archive_and_merge(create_fish)

    @change.reload.release_agent!(by: @member)

    assert_equal [ "cancelled", "cancelled", @member ], [ request.reload.state, merge.reload.state, merge.cancelled_by ]
  end

  test "exploring restarted while the archive request is open: the merge is cancelled with it" do
    @change.update!(phase: "exploring")
    merge = linked_merge

    @change.restart_exploring!(idea: "Another idea.", by: @member)

    assert_equal [ "cancelled", @member ], [ merge.reload.state, merge.cancelled_by ]
  end

  # Resolve the conflicts of a merge

  RESOLVE = "Please resolve the conflicts with main.".freeze

  # The latest merge of the change, asked for by the member, that failed with
  # reason.
  def failed_merge(reason: "conflict", **options)
    merge = ask(ready, **options)
    ChangeMerge.take!(runner: @laptop)
    merge.reload.finish!(outcome: "failed", reason:, files: [ "app/models/task.rb" ])
  end

  def resolve(merge, by: users(:two), comment: RESOLVE) = merge.resolve!(by:, comment:)

  # Refused with exactly the texts, and nothing is created.
  def assert_not_resolved(merge, *texts, **options)
    error = nil
    assert_no_difference [ -> { ChangeMerge.count }, -> { ChangeRequest.count }, -> { Comment.count } ] do
      error = assert_raises(ActiveRecord::RecordInvalid) { resolve(merge, **options) }
    end
    assert_equal texts, error.record.errors[:base]
    error.record.errors
  end

  def take_request(agent) = ChangeRequest.take!(project: @project, agent:, runner: @laptop)

  test "resolve: a reply request, the member's comment, and the same merge again, waiting for the request" do
    failed = failed_merge(strategy: "rebase", target_branch: "release")

    merge = resolve(failed)

    request = @change.reload.open_request
    assert_equal [ "reply", "waiting", users(:two) ], [ request.kind, request.state, request.requested_by ]
    assert_equal [ [ users(:two), RESOLVE ] ], @change.comments.map { |comment| [ comment.author, comment.body ] }
    assert_equal [ "waiting", "release", "rebase", users(:two), request ],
      [ merge.state, merge.target_branch, merge.strategy, merge.requested_by, merge.change_request ]
    assert_equal merge, @change.latest_merge
    assert_equal "failed", failed.reload.state
  end

  test "conflicts resolved: the merge waits until Fish has finished, and is then done" do
    fish = create_fish
    merge = resolve(failed_merge)
    assert_nil ChangeMerge.take!(runner: @laptop)
    request = take_request(fish)
    assert_equal merge.change_request, request
    assert_nil ChangeMerge.take!(runner: @laptop)

    request.finish!(by: fish, outcome: "done", comment: "Resolved.")

    assert_equal merge, ChangeMerge.take!(runner: @laptop)
    assert_equal "done", merge.reload.finish!(outcome: "done", commit: COMMIT).state
    assert_not @change.reload.left_to_merge?
  end

  test "conflicts left: the merge fails with the conflict again, which can be resolved again" do
    fish = create_fish
    merge = resolve(failed_merge)
    take_request(fish).finish!(by: fish, outcome: "done", comment: "Which side is right?")
    ChangeMerge.take!(runner: @laptop).finish!(outcome: "failed", reason: "conflict", files: [ "README.md" ])

    assert_equal [ "failed", [ "README.md" ] ], [ merge.reload.state, merge.failure_files ]
    assert_equal "waiting", resolve(merge).state
  end

  test "ordinary comment after a conflict: a reply request, and no merge" do
    @change.update!(phase: "implementing")
    failed = failed_merge

    @change.ask_reply_after(@change.comments.create!(author: @member, body: "Keep our version of the task model."))

    assert_equal "reply", @change.reload.open_request.kind
    assert_equal [ failed ], @change.merges.to_a
  end

  # Conflicts that cannot be resolved

  test "other failure: refused, and nothing is created" do
    english = "Only the latest merge of a change can have its conflicts resolved, and only when it failed with a conflict"
    russian = "Разрешить конфликты можно только у последнего слияния изменения и только если оно не удалось из-за конфликта"
    merge = failed_merge(reason: "uncommitted")

    assert_not_resolved(merge, english)
    I18n.with_locale(:ru) { assert_not_resolved(merge, russian) }
  end

  test "not the latest merge: refused" do
    older = failed_merge
    failed_merge

    assert_not_resolved(older, *refused_texts(:no_conflict))
  end

  test "asked twice: the second is refused, and there is one reply request and one waiting merge" do
    failed = failed_merge
    resolve(failed)

    assert_not_resolved(failed, *refused_texts(:open_merge, :no_conflict, :open_request), by: @member)
    assert_equal [ 1, 1 ], [ @change.requests.unfinished.count, @change.merges.waiting.count ]
  end

  test "open request: refused while it waits, and while an agent works on it" do
    fish = create_fish
    failed = failed_merge
    @change.requests.create!(kind: "reply", requested_by: @member)

    assert_not_resolved(failed, "This change already has a request that is not finished")
    I18n.with_locale(:ru) { assert_not_resolved(failed, "У этого изменения уже есть незавершённый запрос") }
    take_request(fish)
    assert_not_resolved(failed, *refused_texts(:agent_at_work))
  end

  test "runner revoked, or change archived: refused as asking for the merge is" do
    failed = failed_merge
    @laptop.revoke!
    assert_not_resolved(failed, *refused_texts(:runner_revoked))

    @change.reload.archive!(by: @member)
    assert_not_resolved(failed, *refused_texts(:archived, :runner_revoked))
  end

  test "no comment, or one too long: refused on the comment" do
    failed = failed_merge

    [ nil, " ", "a" * 10_001 ].each { |comment| assert assert_not_resolved(failed, comment:).include?(:comment) }
  end

  def refused_texts(*kinds) = kinds.map { |kind| I18n.t(kind, scope: "activerecord.errors.models.change_merge.attributes.base") }

  # Continued merges wait for their request

  test "agent failed: the merge is cancelled" do
    fish = create_fish
    merge = resolve(failed_merge)

    take_request(fish).finish!(by: fish, outcome: "failed", comment: "The tests fail.")

    assert_equal [ "cancelled", fish ], [ merge.reload.state, merge.cancelled_by ]
    assert_nil ChangeMerge.take!(runner: @laptop)
  end

  test "request cancelled while resolving: the merge is cancelled too" do
    merge = resolve(failed_merge)

    merge.change_request.cancel!(by: @member)

    assert_equal [ "cancelled", @member ], [ merge.reload.state, merge.cancelled_by ]
  end

  test "merge cancelled meanwhile: Fish keeps the request, and nothing is merged once it is done" do
    fish = create_fish
    merge = resolve(failed_merge)
    request = take_request(fish)

    merge.cancel!(by: @member)

    assert_equal "taken", request.reload.state
    request.finish!(by: fish, outcome: "done", comment: "Resolved.")
    assert_equal "cancelled", merge.reload.state
    assert_nil ChangeMerge.take!(runner: @laptop)
  end

  # Cancel a merge

  test "cancel while waiting: cancelled by the member, and no runner is given it" do
    ready
    merge = ask

    merge.cancel!(by: users(:two))

    assert_equal [ "cancelled", users(:two) ], [ merge.reload.state, merge.cancelled_by ]
    assert_nil ChangeMerge.take!(runner: @laptop)
  end

  test "archiving goes on: the merge is cancelled, and Fish keeps the archive request" do
    fish = create_fish
    merge, request = archive_and_merge(fish)

    merge.cancel!(by: @member)
    request.finish!(by: fish, outcome: "done", comment: "Archived.")

    assert_equal [ "done", "cancelled", @member ], [ request.reload.state, merge.reload.state, merge.cancelled_by ]
    assert @change.reload.specs_archived?
  end

  test "a merge that is running or has ended stays as it is" do
    ready
    merge = ask
    ChangeMerge.take!(runner: @laptop)

    assert_equal "running", merge.cancel!(by: @member).state
    merge.finish!(outcome: "done", commit: COMMIT)
    assert_equal [ "done", nil ], [ merge.cancel!(by: @member).state, merge.cancelled_by ]
  end

  # Take a merge

  test "take: the merge of the runner's change is running" do
    ready
    merge = ask

    assert_equal merge, ChangeMerge.take!(runner: @laptop)
    assert_equal "running", merge.reload.state
    assert merge.taken_at
  end

  test "other runner: none, and the merge still waits" do
    ready
    merge = ask

    assert_nil ChangeMerge.take!(runner: @desktop)
    assert_equal "waiting", merge.reload.state
  end

  test "taken before a crash: the running one again, before older waiting ones" do
    older = ready(create_change("add-tags"))
    waiting = ask(older)
    ready
    taken = ask
    taken.update!(state: "running", taken_at: Time.current)

    assert_equal [ taken, taken ], [ ChangeMerge.take!(runner: @laptop), ChangeMerge.take!(runner: @laptop) ]
    taken.finish!(outcome: "done", commit: COMMIT)
    assert_equal waiting, ChangeMerge.take!(runner: @laptop)
  end

  test "its archive request still open: none, and once that is done, the merge" do
    fish = create_fish
    merge, request = archive_and_merge(fish)

    assert_nil ChangeMerge.take!(runner: @laptop)
    request.finish!(by: fish, outcome: "done", comment: "Archived.")
    assert_equal merge, ChangeMerge.take!(runner: @laptop)
  end

  test "oldest first" do
    first = ask(ready(create_change("add-tags")))
    second = ask(ready)

    assert_equal first, ChangeMerge.take!(runner: @laptop)
    first.reload.finish!(outcome: "done")
    assert_equal second, ChangeMerge.take!(runner: @laptop)
  end

  # Outcome of a merge

  def running_merge(**options)
    ready
    ask(**options).tap { ChangeMerge.take!(runner: @laptop) }.reload
  end

  test "done: with the commit, or with none when there was nothing to merge" do
    merge = running_merge(target_branch: "release")
    merge.finish!(outcome: "done", commit: COMMIT.upcase)

    assert_equal [ "done", COMMIT, nil ], [ merge.reload.state, merge.commit_sha, merge.failure_reason ]
    assert merge.finished_at

    ask
    again = ChangeMerge.take!(runner: @laptop)
    again.finish!(outcome: "done")
    assert_equal [ "done", nil ], [ again.reload.state, again.commit_sha ]
  end

  test "conflict: failed with the reason and the file, and another merge can be asked for" do
    merge = running_merge

    merge.finish!(outcome: "failed", reason: "conflict", files: [ "app/models/task.rb" ], commit: COMMIT)

    assert_equal [ "failed", "conflict", [ "app/models/task.rb" ], nil, nil ],
      [ merge.reload.state, merge.failure_reason, merge.failure_files, merge.failure_detail, merge.commit_sha ]
    assert_equal "waiting", ask.state
  end

  test "files and text beyond their caps are cut, and null characters left out" do
    merge = running_merge

    merge.finish!(outcome: "failed", reason: "error", files: Array.new(150) { |index| "#{index}-#{'a' * 1_000}" }, detail: "a\u0000b#{'c' * 3_000}")

    assert_equal [ 100, 1_000, 2_000 ], [ merge.reload.failure_files.size, merge.failure_files.first.length, merge.failure_detail.length ]
    assert merge.failure_detail.start_with?("abc")
  end

  test "not running: refused, and the merge is unchanged" do
    ready
    merge = ask
    assert_refused(:base, :not_running) { merge.finish!(outcome: "done", commit: COMMIT) }
    assert_equal "waiting", merge.reload.state

    ChangeMerge.take!(runner: @laptop)
    merge.reload.finish!(outcome: "failed", reason: "conflict")
    assert_refused(:base, :not_running) { merge.finish!(outcome: "done", commit: COMMIT) }
    assert_equal "failed", merge.reload.state
  end

  test "an unknown outcome, an unknown reason or no commit at all: refused, and the merge still runs" do
    merge = running_merge

    assert_refused(:state) { merge.finish!(outcome: "cancelled") }
    assert_refused(:failure_reason) { merge.reload.finish!(outcome: "failed", reason: "bad luck") }
    assert_refused(:failure_reason) { merge.reload.finish!(outcome: "failed") }
    assert_refused(:commit_sha) { merge.reload.finish!(outcome: "done", commit: "main") }
    assert_equal "running", merge.reload.state
  end

  # Spec agent-workspaces, "Discarding a workspace"
  test "reset, then archived while its workspace is discarding: it cannot be merged" do
    @change.workspace.discard!
    @change.archive!(by: @member)

    assert_refused(:base, :workspace_discarding) { ask }
    assert_empty @change.merges
  end
end
