require "test_helper"

# Spec change-merges; merge-to-main-button design.md, decisions 1 to 4;
# merged-branch-is-showing-merge-button design.md, decisions 1 to 3.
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

  def archive(change = @change) = change.tap { |each| each.archive!(by: @member) }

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
    archive
    attributes = { strategy: "squash", target_branch: "main", requested_by: @member }
    @change.merges.create!(**attributes, state: "done", commit_sha: COMMIT)
    @change.merges.create!(**attributes)

    assert_raises(ActiveRecord::RecordNotUnique) { savepoint { @change.merges.create!(**attributes, state: "running") } }
    assert_raises(ActiveRecord::StatementInvalid) { savepoint { @change.merges.new(**attributes, state: "lost").save!(validate: false) } }
    assert_raises(ActiveRecord::StatementInvalid) { savepoint { @change.merges.new(**attributes, state: "failed").save!(validate: false) } }
  end

  # Ask for a merge

  test "ask: a waiting merge into main, asked for by the member" do
    archive

    merge = ask

    assert_equal [ merge ], @change.merges.to_a
    assert_equal [ "waiting", "main", "squash", @member, nil ], [ merge.state, merge.target_branch, merge.strategy, merge.requested_by, merge.change_request ]
    assert_equal merge, @change.reload.latest_merge
  end

  test "one open merge: another is refused while it waits or runs, and it stays as it is" do
    archive
    merge = ask

    assert_refused(:base, :open_merge) { ask(target_branch: "release") }
    merge.update!(state: "running", taken_at: Time.current)
    assert_refused(:base, :open_merge) { ask(target_branch: "release") }
    assert_equal [ [ "main", "running" ] ], @change.merges.reload.pluck(:target_branch, :state)
  end

  test "again after a failure: a new waiting merge, and the failed one is kept" do
    archive
    failed = ask
    failed.update!(state: "failed", failure_reason: "conflict", finished_at: Time.current)

    again = ask

    assert_equal [ failed, again ], @change.merges.order(:id).to_a
    assert_equal [ "waiting", again ], [ again.state, @change.reload.latest_merge ]
  end

  test "an unknown strategy is refused" do
    archive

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
      @change = archive(create_change("merged-#{commit ? 'now' : 'before'}"))
      ended(outcome: "done", commit:)

      assert_nothing_left(:merged)
      assert_equal [ "This change is already merged into main" ], refusal
      assert_equal [ "Это изменение уже слито в main" ], I18n.with_locale(:ru) { refusal }
    end
  end

  test "branch gone: another is refused, into any branch, whatever the target was" do
    archive
    ended(target_branch: "release", outcome: "failed", reason: "branch_missing")

    assert_nothing_left(:branch_gone)
    assert_equal [ "The runner's clone no longer has this change's branch" ], refusal
    assert_equal [ "В клоне раннера больше нет ветки этого изменения" ], I18n.with_locale(:ru) { refusal }
  end

  test "merged into another branch, or nothing to merge there: the base branch can follow" do
    archive
    ended(target_branch: "release", outcome: "done", commit: COMMIT)
    ended(target_branch: "release", outcome: "done")

    merge = ask

    assert_equal [ "waiting", "main" ], [ merge.state, merge.target_branch ]
  end

  test "any other failure, and a cancelled merge: another can be asked for" do
    archive
    reasons = ChangeMerge::FAILURE_REASONS - [ "branch_missing" ]

    reasons.each { |reason| ended(outcome: "failed", reason:) }
    ask.cancel!(by: @member)

    assert_equal "waiting", ask.state
    assert_equal [ *reasons, nil, nil ], @change.merges.order(:id).pluck(:failure_reason)
  end

  # Merges that cannot be done

  test "no workspace: refused" do
    login = archive(create_change("fix-login", runner: nil))

    assert_refused(:base, :no_workspace) { ask(login) }
    assert_empty login.merges
  end

  test "revoked runner: refused" do
    archive
    @laptop.revoke!

    assert_refused(:base, :runner_revoked) { ask }
    assert_empty @change.merges
  end

  test "own branch: refused on the target branch" do
    archive

    assert_refused(:target_branch, :own_branch) { ask(target_branch: "export-csv") }
  end

  test "target branch: empty, too long or no branch name of git's is refused" do
    archive

    [ "", "  ", "a" * 256, "--force", "-x", "my branch", "a..b", "main@{1}", "@", "HEAD", "x.lock", "x.lock/y", ".hidden", "a/.b", "/main", "main/",
      "a//b", "main.", "main^", "main~1", "a:b", "what?", "a*", "a[b", "a\\b", "a\nb", "a\tb" ].each do |name|
      assert_refused(:target_branch) { ask(target_branch: name) }
    end
    assert_empty @change.merges
  end

  test "target branch: names git takes are accepted, without the spaces around them" do
    archive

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

  # Archive and merge

  def create_fish = create_agent(@project, name: "Fish").user

  # Asks to archive and merge export-csv, with Fish taking the archive request.
  def archive_and_merge(fish)
    merge = ask
    request = ChangeRequest.take!(project: @project, agent: fish, runner: @laptop)
    assert_equal merge.change_request, request
    [ merge, request ]
  end

  test "both asked for: the comment is posted, and the archive request and the merge wait" do
    merge = ask(comment: "Ship it.")

    request = @change.requests.sole
    assert_equal [ "archive", "waiting", @member ], [ request.kind, request.state, request.requested_by ]
    assert_equal [ "waiting", request ], [ merge.state, merge.change_request ]
    assert_equal [ [ "Ship it.", @member ] ], @change.comments.map { |comment| [ comment.body, comment.author ] }
  end

  test "archived: the change is archived, and the merge still waits" do
    fish = create_fish
    merge, request = archive_and_merge(fish)

    request.finish!(by: fish, outcome: "done", comment: "Archived.")

    assert @change.reload.archived?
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
    merge = ask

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
    merge = ask

    @change.restart_exploring!(idea: "Another idea.", by: @member)

    assert_equal [ "cancelled", @member ], [ merge.reload.state, merge.cancelled_by ]
  end

  test "another request is open: neither an archive request nor a merge is created" do
    ChangeRequest.ask!(change: @change, kind: "implement", by: @member)
    ChangeRequest.take!(project: @project, agent: create_fish, runner: @laptop)

    assert_refused(:base, :open_request) { ask(comment: "Ship it.") }

    assert_equal [ "implement" ], @change.requests.pluck(:kind)
    assert_empty @change.merges
    assert_empty @change.comments
  end

  test "a merge that is refused asks for no archive request and posts no comment" do
    assert_refused(:target_branch) { ask(target_branch: "my branch", comment: "Ship it.") }

    assert_empty @change.requests
    assert_empty @change.comments
  end

  test "a comment that is refused leaves neither a request nor a merge" do
    assert_refused(:comment) { ask(comment: " ") }

    assert_empty @change.requests
    assert_empty @change.merges
  end

  test "an archived change takes no comment with its merge" do
    archive

    assert_refused(:base, :comment_archived) { ask(comment: "Ship it.") }
    assert_empty @change.merges
  end

  # Cancel a merge

  test "cancel while waiting: cancelled by the member, and no runner is given it" do
    archive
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
    assert @change.reload.archived?
  end

  test "a merge that is running or has ended stays as it is" do
    archive
    merge = ask
    ChangeMerge.take!(runner: @laptop)

    assert_equal "running", merge.cancel!(by: @member).state
    merge.finish!(outcome: "done", commit: COMMIT)
    assert_equal [ "done", nil ], [ merge.cancel!(by: @member).state, merge.cancelled_by ]
  end

  # Take a merge

  test "take: the merge of the runner's change is running" do
    archive
    merge = ask

    assert_equal merge, ChangeMerge.take!(runner: @laptop)
    assert_equal "running", merge.reload.state
    assert merge.taken_at
  end

  test "other runner: none, and the merge still waits" do
    archive
    merge = ask

    assert_nil ChangeMerge.take!(runner: @desktop)
    assert_equal "waiting", merge.reload.state
  end

  test "taken before a crash: the running one again, before older waiting ones" do
    older = archive(create_change("add-tags"))
    waiting = ask(older)
    archive
    taken = ask
    taken.update!(state: "running", taken_at: Time.current)

    assert_equal [ taken, taken ], [ ChangeMerge.take!(runner: @laptop), ChangeMerge.take!(runner: @laptop) ]
    taken.finish!(outcome: "done", commit: COMMIT)
    assert_equal waiting, ChangeMerge.take!(runner: @laptop)
  end

  test "change not archived yet: none, and once it is archived, the merge" do
    fish = create_fish
    merge, request = archive_and_merge(fish)

    assert_nil ChangeMerge.take!(runner: @laptop)
    request.finish!(by: fish, outcome: "done", comment: "Archived.")
    assert_equal merge, ChangeMerge.take!(runner: @laptop)
  end

  test "oldest first" do
    first = ask(archive(create_change("add-tags")))
    second = ask(archive)

    assert_equal first, ChangeMerge.take!(runner: @laptop)
    first.reload.finish!(outcome: "done")
    assert_equal second, ChangeMerge.take!(runner: @laptop)
  end

  # Outcome of a merge

  def running_merge(**options)
    archive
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
    archive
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
end
