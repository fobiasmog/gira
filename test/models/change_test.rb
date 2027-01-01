require "test_helper"

# Spec changes: "Changes in a project", "Archive a change", "Tasks in a
# change", "Change lists and statistics", "Idea of a change", "Phase of a
# change", "Change history" and "Waiting for people"; spec openspec-changes,
# "Read a change".
class ChangeTest < ActiveSupport::TestCase
  setup { @project = projects(:goal) }

  def create_change(name, project: @project) = project.project_changes.create!(name:)

  def create_task(title, change: nil, status: statuses(:goal_todo), **attributes)
    @project.tasks.create!(title:, change:, status:, creator: users(:one), **attributes)
  end

  # Changes in a project

  test "a change is named by groups of lowercase letters and digits joined by single hyphens" do
    %w[add-agents a fix-2fa v2 add-mcp-oauth].each do |name|
      assert @project.project_changes.new(name:).valid?, name
    end
    assert @project.project_changes.new(name: "a" * 100).valid?
  end

  test "other names are invalid" do
    [ "Add Agents", "Export CSV", "add_agents", "add--agents", "-add", "add-", "add agents", "", "a" * 101, "добавить" ].each do |name|
      change = @project.project_changes.new(name:)
      assert_not change.valid?, name
      assert change.errors.include?(:name), name
    end
  end

  test "several open changes, none of them active" do
    labels = create_change("add-labels")
    export = create_change("export-csv")

    assert_equal [ export, labels ], @project.project_changes.kept.newest_first.to_a
    assert_not Change.column_names.include?("active")
  end

  test "no two open changes of a project share a name" do
    create_change("add-labels")

    duplicate = @project.project_changes.new(name: "add-labels")
    assert_not duplicate.valid?
    assert duplicate.errors.of_kind?(:name, :taken)
    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
  end

  test "a new change may take an archived change's name, and the archived one keeps its tasks" do
    archived = create_change("add-labels")
    task = create_task("Model", change: archived)
    archived.archive!

    fresh = create_change("add-labels")

    assert_empty fresh.tasks
    assert_equal [ task ], archived.tasks.to_a
    assert_equal [ fresh ], @project.project_changes.kept.to_a
  end

  test "the same name in two projects" do
    test_change = create_change("add-agents")
    other = create_change("add-agents", project: projects(:side))

    assert_equal projects(:side), other.project
    assert_equal "add-agents", test_change.reload.name
  end

  test "an id, or an open change's name, finds a change" do
    labels = create_change("add-labels")
    archived = create_change("export-csv").tap(&:archive!)

    assert_equal labels, @project.project_changes.find_by_ref!("add-labels")
    assert_equal labels, @project.project_changes.find_by_ref!(labels.id.to_s)
    assert_equal archived, @project.project_changes.find_by_ref!(archived.id)
    assert_raises(ActiveRecord::RecordNotFound) { @project.project_changes.find_by_ref!("export-csv") }
    assert_raises(ActiveRecord::RecordNotFound) { @project.project_changes.find_by_ref!("no-such-change") }
    assert_raises(ActiveRecord::RecordNotFound) { projects(:side).project_changes.find_by_ref!(labels.id) }
  end

  # Archive

  test "archiving keeps the tasks, and archiving twice keeps the first archive time" do
    change = create_change("add-labels")
    task = create_task("Model", change:)

    travel_to 1.day.ago do
      change.archive!
    end
    yesterday = change.reload.archived_at
    change.archive!

    assert_equal yesterday, change.reload.archived_at
    assert_equal [ change ], @project.project_changes.archived.to_a
    assert_equal change, task.reload.change
  end

  # Statistics

  test "task counts are of root, non-archived tasks, per column and in total" do
    change = create_change("add-labels")
    cards = [ create_task("A", change:), create_task("B", change:), create_task("C", change:, status: statuses(:goal_done)) ]
    3.times { |i| create_task("Step #{i}", change:, parent: cards.first) }
    create_task("Gone", change:).archive!
    create_task("Elsewhere")

    assert_equal({ by_status: { statuses(:goal_todo).id => 2, statuses(:goal_done).id => 1 }, total: 3 }, change.task_counts)
    assert_equal({ by_status: {}, total: 0 }, Change.task_counts_for([ create_change("empty") ]).values.first)
  end

  # Read a change

  test "a change never imported has no tasks text" do
    change = create_change("export-csv")

    assert_nil change.current_tasks_text
    assert_nil change.imported_by
    assert_nil change.imported_at
  end

  # Tasks in a change

  test "a change of another project or an unknown change is rejected" do
    task = create_task("T")

    assert_not task.update(change: create_change("add-labels", project: projects(:side)))
    assert task.errors.of_kind?(:change, :invalid)
    assert_not task.update(change_id: 0)
    assert_nil task.reload.change
  end

  test "no task is put into an archived change" do
    change = create_change("add-labels").tap(&:archive!)
    task = create_task("T")

    assert_not task.update(change:)
    assert task.errors.of_kind?(:change, :archived)
    assert_raises(ActiveRecord::RecordInvalid) { create_task("New", change:) }
    assert_nil task.reload.change
  end

  test "tasks already in a change stay editable after it is archived" do
    change = create_change("add-labels")
    task = create_task("T", change:)
    change.archive!

    assert task.reload.update(title: "Renamed")
  end

  test "moving a task to another change keeps its column, and its subtasks follow, archived ones too" do
    login = create_change("fix-login")
    export = create_change("export-csv")
    task = create_task("TEST-9", change: login, status: statuses(:goal_work))
    steps = 2.times.map { |i| create_task("Step #{i}", parent: task) }
    gone = create_task("Old step", parent: task).tap(&:archive!)

    Task.find(task.id).update!(change: export)

    assert_equal [ export, statuses(:goal_work) ], [ task.reload.change, task.status ]
    assert_equal [ export.id ] * 3, [ *steps, gone ].map { |step| step.reload.change_id }
    assert_empty login.tasks.kept
  end

  test "taking a task out of its change leaves it in no change, in its column" do
    login = create_change("fix-login")
    task = create_task("TEST-9", change: login, status: statuses(:goal_work))
    step = create_task("Step", parent: task)

    task.update!(change: nil)

    assert_equal [ nil, statuses(:goal_work) ], [ task.reload.change, task.status ]
    assert_nil step.reload.change
  end

  test "a subtask takes its card's change when created, and cannot be moved on its own" do
    change = create_change("add-labels")
    card = create_task("Card", change:)
    step = create_task("Step", parent: card)

    assert_equal change, step.change
    assert_not step.update(change: nil)
    assert step.errors.of_kind?(:change, :subtask)
  end

  test "a card of tasks.md stays in its change" do
    labels = create_change("add-labels")
    export = create_change("export-csv")
    card = create_task("add-labels: 1. Model", change: labels, in_tasks_md: true)

    assert_not card.update(change: export)
    assert card.errors.of_kind?(:change, :in_tasks_md)
    assert_not Task.find(card.id).update(change: nil)
    assert_equal labels, card.reload.change
  end

  test "moving between changes keeps positions contiguous in both lists" do
    labels = create_change("add-labels")
    export = create_change("export-csv")
    tasks = 3.times.map { |i| create_task("labels-#{i}", change: labels) }
    create_task("export-0", change: export)

    Task.find(tasks[0].id).update!(change: export)

    assert_equal [ [ "labels-1", 0 ], [ "labels-2", 1 ] ], labels.tasks.order(:position).pluck(:title, :position)
    assert_equal [ [ "export-0", 0 ], [ "labels-0", 1 ] ], export.tasks.order(:position).pluck(:title, :position)
  end

  # Idea of a change

  test "create with an idea: in Idea, with the idea exactly as written" do
    idea = "People want a project's tasks as CSV for weekly reports.\n\n- one\n- two\n"
    change = @project.project_changes.create!(name: "export-csv", idea:)

    assert_equal [ "idea", idea ], change.reload.values_at(:phase, :idea)
  end

  test "edit before exploring: the idea can be set, changed and cleared while in Idea" do
    change = create_change("export-csv")

    change.update!(idea: "First")
    assert_equal "First", change.reload.idea
    change.update!(idea: "Second")
    assert_equal "Second", change.reload.idea
    change.update!(idea: "")
    assert_nil change.reload.idea
  end

  test "fixed once exploring starts: changing the idea in any other phase is refused" do
    change = @project.project_changes.create!(name: "export-csv", idea: "First")
    change.move_to!("exploring", by: create_agent(@project).user)

    %w[exploring proposed implementing].each do |phase|
      change.update_column(:phase, phase)
      change.reload.idea = "Second"
      assert_not change.save, phase
      assert change.errors.of_kind?(:idea, :fixed), phase
      assert_equal "First", change.reload.idea
    end
  end

  test "the idea and the move out of Idea in one update: the idea is taken, then fixed" do
    change = create_change("export-csv")

    change.idea = "Written as exploring starts"
    change.move_to!("exploring", by: users(:one))

    assert_equal [ "exploring", "Written as exploring starts" ], change.reload.values_at(:phase, :idea)
  end

  test "the same idea again is no change, whatever the phase" do
    change = @project.project_changes.create!(name: "export-csv", idea: "First")
    change.update_columns(phase: "proposed", position: nil)

    assert change.reload.update(idea: "First")
  end

  test "idea too long: refused, nothing created" do
    change = @project.project_changes.new(name: "export-csv", idea: "a" * 100_001)

    assert_not change.save
    assert change.errors.of_kind?(:idea, :too_long)
    assert @project.project_changes.new(name: "export-csv", idea: "a" * 100_000).valid?
  end

  # Restart exploring (spec change-requests, "Restart exploring" and "Agent
  # kept across a restart"; restart-exploring-on-idea-edit design.md,
  # decisions 2 and 3)

  UUID_V4 = /\A\h{8}-\h{4}-4\h{3}-[89ab]\h{3}-\h{12}\z/

  # export-csv in Exploring with the idea "First", Fish on it since an hour
  # ago, and an open request of kind in state, or none when kind is nil.
  def exploring_with_fish(kind: "explore", state: "taken")
    fish = create_agent(@project).user
    change = @project.project_changes.create!(name: "export-csv", idea: "First")
    travel_to(1.hour.ago) do
      change.move_to!("exploring", by: fish)
      change.update!(agent: fish, agent_taken_at: Time.current, agent_session_id: SecureRandom.uuid)
    end
    taken = { taken_by: fish, taken_at: Time.current } if state == "taken"
    change.requests.create!(kind:, state:, requested_by: users(:one), **taken.to_h) if kind
    [ change, fish ]
  end

  def assert_restarted(change, by: users(:one), cancelled: nil)
    change.reload
    explore = change.open_request
    assert_equal [ "exploring", "Second" ], [ change.phase, change.idea ]
    assert_equal [ "explore", "waiting", by, true ], [ explore.kind, explore.state, explore.requested_by, explore.restart ]
    assert_equal [ "cancelled", by ], [ cancelled.reload.state, cancelled.finished_by ] if cancelled
    assert_equal [ "restart", by ], [ change.events.last.kind, change.events.last.actor ]
  end

  [ %w[explore taken], %w[explore waiting], %w[propose taken], %w[propose waiting], %w[reply taken], %w[reply waiting] ].each do |kind, state|
    test "restart with a #{state} #{kind} request: it is cancelled by the member, and a waiting explore request is asked for" do
      change, = exploring_with_fish(kind:, state:)
      open = change.open_request

      change.restart_exploring!(idea: "Second", by: users(:one))

      assert_restarted(change, cancelled: open)
      assert_equal 2, change.requests.count
    end
  end

  test "restart after the agent's questions: no open request, and a waiting explore request is asked for" do
    change, = exploring_with_fish(kind: nil)

    change.restart_exploring!(idea: "Second", by: users(:one))

    assert_restarted(change)
  end

  test "same agent, new stint: Fish stays on the change, with a new session, on it since the restart" do
    change, fish = exploring_with_fish
    session = change.agent_session_id

    freeze_time do
      change.restart_exploring!(idea: "Second", by: users(:one))

      assert_equal [ fish, true, Time.current ], [ change.reload.agent, change.agent_on?, change.agent_taken_at ]
    end
    assert_match UUID_V4, change.agent_session_id
    assert_not_equal session, change.agent_session_id
  end

  test "restart of a blocked change: the block ends" do
    change, fish = exploring_with_fish
    Change.block_for_full_context!(project: @project, agent: fish)
    assert change.reload.blocked?

    change.restart_exploring!(idea: "Second", by: users(:one))

    assert_not change.reload.blocked?
    assert_equal fish, change.agent
  end

  test "restart with no agent on the change: no agent, no session, and a picked agent stays picked" do
    change = @project.project_changes.create!(name: "export-csv", idea: "First")
    change.move_to!("exploring", by: users(:one))

    change.restart_exploring!(idea: "Second", by: users(:one))
    assert_restarted(change)
    assert_equal [ nil, nil, nil ], change.values_at(:agent_id, :agent_taken_at, :agent_session_id)

    heron = create_agent(@project, name: "Heron").user
    change.open_request.close!("cancelled", by: users(:one))
    change.update!(agent: heron)
    change.restart_exploring!(idea: "Third", by: users(:one))
    assert_equal [ heron.id, nil, nil ], change.reload.values_at(:agent_id, :agent_taken_at, :agent_session_id)
  end

  test "restart: the idea can be cleared, as in Idea" do
    change, = exploring_with_fish

    change.restart_exploring!(idea: "", by: users(:one))

    assert_nil change.reload.idea
    assert change.open_request.restart
  end

  test "restart with the same idea: nothing changes" do
    change, = exploring_with_fish
    open = change.open_request
    session = change.agent_session_id

    assert_no_difference [ -> { ChangeEvent.count }, -> { ChangeRequest.count } ] do
      change.restart_exploring!(idea: "First", by: users(:one))
    end
    assert_equal [ open, "taken", session ], [ change.reload.open_request, open.reload.state, change.agent_session_id ]
  end

  test "restart outside Exploring, of an archived change, or with an idea too long: refused on the idea or the change, and nothing changes" do
    change, = exploring_with_fish
    open = change.open_request

    [ -> { change.update_column(:phase, "proposed") }, -> { change.update_column(:phase, "idea") } ].each do |set_up|
      set_up.call
      error = assert_raises(ActiveRecord::RecordInvalid) { change.restart_exploring!(idea: "Second", by: users(:one)) }
      assert error.record.errors.of_kind?(:idea, :fixed)
    end
    change.update_column(:phase, "exploring")
    error = assert_raises(ActiveRecord::RecordInvalid) { change.restart_exploring!(idea: "a" * 100_001, by: users(:one)) }
    assert error.record.errors.of_kind?(:idea, :too_long)
    change.update_column(:archived_at, Time.current)
    error = assert_raises(ActiveRecord::RecordInvalid) { change.restart_exploring!(idea: "Second", by: users(:one)) }
    assert error.record.errors.of_kind?(:base, :archived)

    assert_equal [ "First", "taken" ], [ change.reload.idea, open.reload.state ]
    assert_equal [ "phase" ], change.events.map(&:kind)
    assert_equal [ open ], change.requests.to_a
  end

  # Phase of a change

  test "a new change is in Idea" do
    assert_equal "idea", create_change("export-csv").phase
  end

  test "agent moves the phase, and back to an earlier phase" do
    change = create_change("export-csv")
    fish = create_agent(@project).user

    change.move_to!("exploring", by: fish)
    assert_equal "exploring", change.reload.phase

    change.move_to!("proposed", by: fish)
    change.move_to!("exploring", by: users(:one))
    assert_equal "exploring", change.reload.phase
  end

  test "Done is reported while every card of a change in Implementing is in the done column, and not otherwise" do
    change = create_change("add-labels")
    cards = 4.times.map { |i| create_task("Card #{i}", change:, status: statuses(:goal_done)) }
    cards.first.update!(status: statuses(:goal_work))
    change.move_to!("implementing", by: users(:one))

    assert_equal "implementing", change.phase_reported
    cards.first.update!(status: statuses(:goal_done))
    assert_equal "done", change.phase_reported
    assert_equal "implementing", change.reload.phase

    cards.last.update!(status: statuses(:goal_todo))
    assert_equal "implementing", change.phase_reported
  end

  test "Done ignores archived cards and subtasks, and needs the change to be in Implementing" do
    change = create_change("add-labels")
    card = create_task("Card", change:, status: statuses(:goal_done))
    create_task("Open step", parent: card, status: statuses(:goal_todo))
    create_task("Gone", change:, status: statuses(:goal_todo)).archive!

    assert_equal "idea", change.phase_reported
    change.update!(phase: "proposed")
    assert_equal "proposed", change.phase_reported
    change.update!(phase: "implementing")
    assert_equal "done", change.phase_reported
  end

  test "implementing without cards is reported as Implementing" do
    change = create_change("fix-login")
    change.move_to!("implementing", by: users(:one))

    assert_equal "implementing", change.phase_reported
  end

  test "Done, or an unknown phase, cannot be chosen" do
    change = create_change("export-csv")

    [ "done", "review", "", nil ].each do |phase|
      error = assert_raises(ActiveRecord::RecordInvalid, phase.inspect) { change.move_to!(phase, by: users(:one)) }
      assert error.record.errors.include?(:phase), phase.inspect
      assert_equal "idea", change.reload.phase
    end
    assert_empty change.events
    assert_raises(ActiveRecord::StatementInvalid) { change.update_columns(phase: "done", position: nil) }
  end

  test "an archived change keeps its phase and cannot be moved or edited" do
    change = @project.project_changes.create!(name: "fix-login", idea: "Fix it")
    change.move_to!("proposed", by: users(:one))
    change.archive!

    assert_raises(ActiveRecord::RecordInvalid) { change.reload.move_to!("exploring", by: users(:one)) }
    assert_equal "proposed", change.reload.phase
    assert_not change.update(idea: "Other")
    assert change.errors.of_kind?(:base, :archived)
    assert_equal [ "proposed" ], change.events.map(&:phase)
  end

  # Specs of a change archived

  test "specs archived: once an archive request is done, whatever comes after it, and in no other state" do
    change = create_change("export-csv")
    assert_not change.specs_archived?
    %w[failed cancelled waiting].each { |state| change.requests.create!(kind: "archive", state:, requested_by: users(:one)) }
    change.requests.create!(kind: "implement", state: "done", requested_by: users(:one))
    assert_not change.specs_archived?

    archive_specs(change)
    change.requests.create!(kind: "archive", state: "failed", requested_by: users(:one))

    assert change.specs_archived?
    assert_equal "idea", change.reload.phase
  end

  # Reopen a change

  # export-csv, archived in Done with its specs archived and Fish on it, and
  # with a workspace on laptop in state.
  def archived_change(state: "active", failed: true)
    fish = create_agent(@project, name: "Fish").user
    @laptop ||= Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    change = create_change("export-csv")
    create_task("Card", change:, status: statuses(:goal_done))
    change.update!(phase: "implementing", agent: fish, agent_taken_at: Time.current, agent_session_id: SecureRandom.uuid)
    archive_specs(change)
    Workspace.create!(change:, runner: @laptop, path: "/w/export-csv", branch: "export-csv", base_branch: "main")
    merge = { strategy: "squash", target_branch: "main", requested_by: users(:one), taken_at: Time.current, finished_at: Time.current }
    change.merges.create!(**merge, **(failed ? { state: "failed", failure_reason: "conflict" } : { state: "done" }))
    change.archive!(by: users(:one))
    change.workspace.mark!(state) unless state == "active"
    change
  end

  test "reopen after a conflict: open in Done with no agent, its specs still archived, and it takes comments and a merge" do
    change = archived_change

    change.reopen!(by: users(:two))

    change = Change.find(change.id)
    assert_not change.archived?
    assert_equal [ "done", nil, nil, nil, nil ],
      [ change.phase_reported, change.agent, change.agent_taken_at, change.agent_blocked_at, change.agent_session_id ]
    assert change.specs_archived?
    assert_equal [ 1, 1 ], [ change.tasks.count, change.merges.count ]
    comment = change.comments.create!(author: users(:one), body: "Resolve the conflict.")
    assert_equal "waiting", ChangeMerge.ask!(change:, strategy: "squash", target_branch: "main", by: users(:one)).state
    assert_equal "reply", change.ask_reply_after(comment).kind
    assert_equal [ [ "reopen", users(:two) ] ], change.events.map { |event| [ event.kind, event.actor ] }
  end

  test "reopened: any free agent of the runner takes the next request, with a new session and the earlier workspace" do
    change = archived_change(state: "removed").tap { |each| each.reopen!(by: users(:one)) }
    session = change.agent_session_id
    heron = create_agent(@project, name: "Heron").user
    change.requests.create!(kind: "reply", requested_by: users(:one))

    assert_nil ChangeRequest.take!(project: @project, agent: heron, runner: Runner.issue(user: users(:one), name: "desktop").tap(&:save!))
    taken = ChangeRequest.take!(project: @project, agent: heron, runner: @laptop).change

    assert_equal [ heron, "/w/export-csv", "export-csv" ], [ taken.agent, taken.workspace.path, taken.workspace.branch ]
    assert taken.agent_session_id.present?
    assert_not_equal session, taken.agent_session_id
  end

  test "reopen: the workspace is active again, whether it was active, kept or removed, and no longer to remove" do
    %w[active kept removed].each do |state|
      change = archived_change(state:)
      workspace = change.workspace

      change.reopen!(by: users(:one))

      assert_equal [ "active", "/w/export-csv", "export-csv", @laptop ], [ workspace.reload.state, workspace.path, workspace.branch, workspace.runner ], state
      assert_empty @laptop.workspaces.to_remove
      change.archive!
      workspace.mark!("removed")
    end
  end

  test "reopening an open change leaves it as it is, its agent included" do
    change = archived_change.tap { |each| each.reopen!(by: users(:one)) }
    fish = create_agent(@project, name: "Heron").user
    change.pick_agent!(fish)

    change.reopen!(by: users(:two))

    assert_equal fish, change.reload.agent
    assert_equal 1, change.events.count
  end

  test "merged, or never worked on: not reopened, and nothing changes" do
    merged = archived_change(failed: false)
    never = create_change("add-tags").tap(&:archive!)

    [ merged, never ].each do |change|
      error = assert_raises(ActiveRecord::RecordInvalid) { change.reopen!(by: users(:one)) }
      assert error.record.errors.of_kind?(:base, :nothing_to_reopen)
      assert_equal [ "У этого изменения нечего сливать, поэтому оно остаётся в архиве" ],
        I18n.with_locale(:ru) { assert_raises(ActiveRecord::RecordInvalid) { change.reload.reopen!(by: users(:one)) }.record.errors[:base] }
      assert change.reload.archived?
      assert_empty change.events
    end
  end

  test "name taken by an open change: not reopened, the error names it, and nothing changes" do
    change = archived_change(state: "removed")
    create_change("export-csv")

    error = assert_raises(ActiveRecord::RecordInvalid) { change.reopen!(by: users(:one)) }

    assert_equal [ "Another open change is named export-csv; archive it first" ], error.record.errors[:base]
    assert change.reload.archived?
    assert_equal "removed", change.workspace.state
    assert_empty change.events
  end

  test "an idea that is reopened goes first in the order of ideas" do
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    old = create_change("old-idea")
    Workspace.create!(change: old, runner: laptop, path: "/w/old-idea", branch: "old-idea", base_branch: "main")
    old.archive!
    newer = create_change("newer-idea")

    old.reopen!(by: users(:one))

    assert_equal [ old, newer ], @project.project_changes.ideas.to_a
    assert_equal [ 0, 1 ], @project.project_changes.ideas.pluck(:position)
  end

  # Change history

  test "phase moves are recorded with who made them and when, oldest first" do
    change = create_change("export-csv")
    fish = create_agent(@project).user

    travel_to(1.hour.ago) { change.move_to!("exploring", by: fish) }
    change.move_to!("implementing", by: users(:one))

    events = change.reload.events
    assert_equal [ [ "phase", "exploring", fish ], [ "phase", "implementing", users(:one) ] ], events.map { |event| [ event.kind, event.phase, event.actor ] }
    assert_operator events.first.created_at, :<, events.last.created_at
  end

  test "moving to the same phase records nothing, and Done is never recorded" do
    change = create_change("export-csv")
    change.move_to!("proposed", by: users(:one))

    assert_no_difference(-> { ChangeEvent.count }) { change.move_to!("proposed", by: users(:two)) }

    change.move_to!("implementing", by: users(:one))
    create_task("Card", change:, status: statuses(:goal_done))
    assert_equal "done", change.phase_reported
    assert_equal %w[proposed implementing], change.events.reload.map(&:phase)
  end

  # Waiting for people

  test "an open change whose newest comment is an agent's is waiting, until a person answers" do
    export = create_change("export-csv")
    login = create_change("fix-login")
    fish = create_agent(@project).user

    assert_not export.waiting_for_people?
    export.comments.create!(author: users(:one), body: "Start please")
    export.comments.create!(author: fish, body: "Should archived tasks go into the file?")
    assert export.waiting_for_people?
    assert_equal Set[export.id], Change.waiting_for_people([ export, login ])

    export.comments.create!(author: users(:one), body: "No.")
    assert_not export.waiting_for_people?
  end

  test "the newest comment is the newest kept one, by time and then id" do
    change = create_change("export-csv")
    fish = create_agent(@project).user
    now = Time.current
    asked = change.comments.create!(author: fish, body: "Question", created_at: now)
    answer = change.comments.create!(author: users(:one), body: "Answer", created_at: now)

    assert_not change.waiting_for_people?
    answer.soft_delete!
    assert change.waiting_for_people?
    asked.soft_delete!
    assert_not change.waiting_for_people?
  end

  test "no thread, a task comment by an agent, or an archived change: not waiting" do
    change = create_change("fix-login")
    fish = create_agent(@project).user
    create_task("T", change:).comments.create!(author: fish, body: "On a task")

    assert_not change.waiting_for_people?

    change.comments.create!(author: fish, body: "Question")
    change.archive!
    assert_not change.reload.waiting_for_people?
    assert_empty Change.waiting_for_people([])
  end

  test "waiting for people for many changes takes one query" do
    changes = 3.times.map { |i| create_change("change-#{i}") }
    fish = create_agent(@project).user
    changes.each { |change| change.comments.create!(author: fish, body: "?") }

    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      assert_equal changes.map(&:id).to_set, Change.waiting_for_people(changes)
    end
    assert_equal 1, queries.size
  end

  # Base branch of a change (spec changes; add-runners-and-workspaces
  # design.md, decision 8)

  test "created by a member: the base branch is main, and it cannot be changed" do
    change = projects(:goal).project_changes.create!(name: "export-csv")

    assert_equal "main", change.base_branch
    assert_raises(ActiveRecord::ActiveRecordError) { change.update!(base_branch: "release/2.0") }
    assert_equal "main", change.reload.base_branch
  end

  test "created by an import: the base branch is main" do
    result = Change::Import.new(project: projects(:goal), user: users(:one), name: "add-tags", artifacts: { "tasks" => "## 1. Tags\n\n- [ ] 1.1 Add tags\n" }).run!

    assert_equal "main", result.change.reload.base_branch
  end

  # Order of ideas (spec changes; sorting-ideas-on-changes-page design.md,
  # decision 1)

  def places(project = @project) = project.project_changes.order(:id).pluck(:name, :position).to_h

  test "new idea first: a created idea goes to place 0, and the others move down" do
    create_change("export-csv")
    create_change("add-labels")

    create_change("fix-login")

    assert_equal({ "export-csv" => 2, "add-labels" => 1, "fix-login" => 0 }, places)
    assert_equal %w[fix-login add-labels export-csv], @project.project_changes.ideas.pluck(:name)
  end

  test "an idea leaves the order when it moves out of Idea, and the ideas below it move up" do
    fix = create_change("fix-login")
    export = create_change("export-csv")
    create_change("add-labels")

    export.move_to!("exploring", by: users(:one))

    assert_equal({ "fix-login" => 1, "export-csv" => nil, "add-labels" => 0 }, places)
    fix.move_to!("proposed", by: users(:one))
    assert_equal({ "fix-login" => nil, "export-csv" => nil, "add-labels" => 0 }, places)
  end

  test "moved back to Idea: first again, the other ideas one place further down" do
    export = create_change("export-csv")
    export.move_to!("exploring", by: users(:one))
    create_change("add-labels")

    export.move_to!("idea", by: users(:one))

    assert_equal({ "export-csv" => 0, "add-labels" => 1 }, places)
  end

  test "an archived idea leaves the order, and archiving twice changes nothing" do
    create_change("fix-login")
    export = create_change("export-csv")
    create_change("add-labels")

    export.archive!
    export.archive!

    assert_equal({ "fix-login" => 1, "export-csv" => nil, "add-labels" => 0 }, places)
  end

  test "a change at work moving between phases has no place, and leaves the ideas as they are" do
    create_change("add-labels")
    export = create_change("export-csv")
    export.move_to!("exploring", by: users(:one))

    export.move_to!("implementing", by: users(:one))
    export.archive!

    assert_equal({ "add-labels" => 0, "export-csv" => nil }, places)
  end

  test "each project has its own order of ideas" do
    create_change("add-labels")
    create_change("theirs", project: projects(:side))

    assert_equal({ "add-labels" => 0 }, places)
    assert_equal({ "theirs" => 0 }, places(projects(:side)))
  end

  test "the database refuses a place for a change that is not an open idea" do
    change = create_change("export-csv")

    assert_raises(ActiveRecord::StatementInvalid) { ActiveRecord::Base.transaction(requires_new: true) { change.update_columns(phase: "proposed") } }
    assert_raises(ActiveRecord::StatementInvalid) { ActiveRecord::Base.transaction(requires_new: true) { change.update_columns(archived_at: Time.current) } }
    assert_equal [ "idea", 0 ], change.reload.values_at(:phase, :position)
  end

  # Effort (spec change-effort)

  test "effort: each level and Auto, in any phase, and Auto by default" do
    change = create_change("export-csv")
    assert_nil change.reload.effort

    change.move_to!("proposed", by: users(:one))
    [ *Change::EFFORTS, nil ].each do |effort|
      change.update!(effort:)
      assert_equal [ effort, "proposed" ], [ change.reload.effort, change.phase ] if effort
      assert_nil change.reload.effort unless effort
    end
  end

  test "effort: an unknown level is refused, by the database too" do
    change = create_change("export-csv")

    [ "extreme", "", "High", "auto" ].each do |effort|
      change.effort = effort
      assert_not change.valid?, effort
      assert change.errors.of_kind?(:effort, :inclusion), effort
    end
    assert_raises(ActiveRecord::StatementInvalid) { Change.transaction(requires_new: true) { change.update_columns(effort: "extreme") } }
    assert_nil change.reload.effort
  end

  test "effort: an archived change keeps its own" do
    change = create_change("fix-login")
    change.update!(effort: "high")
    change.archive!

    assert_not change.update(effort: "low")
    assert change.errors.of_kind?(:base, :archived)
    assert_equal "high", change.reload.effort
  end

  # Reset to idea (spec change-reset; full-restart-button design.md, decision 1)

  # export-csv in Implementing with one of everything: Fish on it and
  # blocked, a workspace on @laptop, requests with output and tool results,
  # an import, a merge, a thread, and cards, by hand and archived too, with
  # comments and attachments.
  def change_with_everything
    fish = create_agent(@project, name: "Fish").user
    @laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    change = @project.project_changes.create!(name: "export-csv", idea: "Tasks as CSV.")
    text = "## 1. Model\n\n- [ ] 1.1 Rows\n"
    Change::Import.new(project: @project, user: fish, name: "export-csv", artifacts: { "tasks" => text, "proposal" => "# Why" }).run!
    finished = change.requests.create!(kind: "propose", state: "done", requested_by: users(:one), taken_by: fish, taken_at: 1.hour.ago, finished_by: fish, finished_at: Time.current)
    ChangeRequest.ask!(change:, kind: "implement", by: users(:one))
    @requests = [ finished, ChangeRequest.take!(project: @project, agent: fish) ]
    @requests.each do |request|
      request.add_output!(stream: "6f1c2d3e-0000-4000-8000-000000000001", lines: [ { seq: 1, text: "Session started" } ], results: [ { call_id: "toolu_1", text: "ok", error: false, cut: false } ])
    end
    change.reload.merges.create!(strategy: "squash", target_branch: "main", requested_by: users(:one), change_request: finished)
    Workspace.record!(change:, runner: @laptop, path: "/home/bob/export-csv", branch: "export-csv")

    by_hand = create_task("By hand", change:)
    @project.tasks.create!(title: "Its subtask", parent: by_hand, creator: users(:one))
    archived_subtask = @project.tasks.create!(title: "Archived subtask", parent: by_hand, creator: users(:one))
    archived_subtask.archive!
    archived = create_task("Archived card", change:)
    @project.tasks.create!(title: "Subtask of the archived card", parent: archived, creator: users(:one))
    archived.archive!
    [ change.comments, by_hand.comments ].each do |comments|
      comment = comments.create!(body: "See the file", author: users(:one))
      comment.attachments.attach(io: StringIO.new("a,b"), filename: "rows.csv", content_type: "text/csv", identify: false)
    end
    change.comments.create!(body: "Deleted", author: fish).soft_delete!
    Change.block_for_full_context!(project: @project, agent: fish)
    [ change.reload, fish ]
  end

  test "reset: everything but the idea is deleted, and the change is an idea at the top" do
    change, fish = change_with_everything
    change.update!(effort: "high")
    other = create_change("add-tags")
    kept = change.attributes.slice("id", "name", "idea", "effort", "base_branch", "created_at", "agent_id")
    task_ids = change.tasks.ids
    assert_equal 7, task_ids.size
    assert change.blocked?

    change.reset!

    change = Change.find(change.id)
    assert_equal kept, change.attributes.slice(*kept.keys)
    assert_equal fish, change.agent
    assert_equal [ "idea", 0, nil, nil, nil, nil, nil, nil ],
      change.values_at(:phase, :position, :tasks_text, :imported_by_id, :imported_at, :agent_taken_at, :agent_session_id, :agent_blocked_at)
    assert_equal 1, other.reload.position
    [ change.comments, change.events, change.files, change.merges, change.requests, change.tasks ].each { |records| assert_empty records.to_a }
    assert_empty Task.where(id: task_ids)
    assert_empty Comment.where(task_id: task_ids)
    assert_empty ActiveStorage::Attachment.where(record_type: "Comment").where.not(record_id: Comment.select(:id))
    assert_empty RequestOutputLine.where(change_request_id: @requests.map(&:id))
    assert_equal "discarding", change.workspace.state
    assert_not change.waiting_for_people?
  end

  test "reset: tasks of other changes and of none stay with their places, and numbers are not used again" do
    change = create_change("export-csv")
    change.move_to!("proposed", by: users(:one))
    others = [ create_task("Labels", change: create_change("add-labels")), create_task("Loose") ]
    newest = create_task("Newest", change:)
    before = others.map { |task| task.reload.attributes }

    change.reset!

    assert_equal before, others.map { |task| task.reload.attributes }
    assert_equal newest.number + 1, create_task("Next").number
  end

  test "reset: a change reported in Done, with no agent and no workspace" do
    change = create_change("add-labels")
    change.move_to!("implementing", by: users(:one))
    create_task("Model", change:, status: statuses(:goal_done))
    assert_equal "done", change.phase_reported

    change.reset!

    assert_equal [ "idea", nil, nil ], [ change.phase_reported, change.agent, change.workspace ]
  end

  test "reset: the idea can be edited afterwards without a request, and another agent picked" do
    change, = change_with_everything
    heron = create_agent(@project, name: "Heron").user
    change.reset!

    change.update!(idea: "Tasks as JSON.")
    change.pick_agent!(heron)

    assert_equal [ "Tasks as JSON.", heron, false ], [ change.reload.idea, change.agent, change.agent_on? ]
    assert_empty change.requests
  end

  test "reset: refused for an idea and for an archived change, which stay as they are" do
    idea = create_change("add-tags")
    archived = create_change("fix-login")
    archived.move_to!("proposed", by: users(:one))
    create_task("Card", change: archived)
    archived.archive!
    archived_idea = create_change("old-idea").tap(&:archive!)

    { idea => :already_an_idea, archived => :archived, archived_idea => :archived }.each do |change, error|
      before = change.reload.attributes
      raised = assert_raises(ActiveRecord::RecordInvalid) { change.reset! }
      assert raised.record.errors.of_kind?(:base, error)
      assert_equal before, change.reload.attributes
    end
    assert_equal [ 1, 1 ], [ archived.tasks.count, archived.events.count ]
  end

  test "reset: a workspace on a revoked runner is gone at once" do
    change, = change_with_everything
    @laptop.revoke!

    change.reset!

    assert_nil change.workspace
  end

  test "reset: the files of its requests' tool results are removed, and a late batch of output writes nothing" do
    change, = change_with_everything
    files = @requests.map { |request| ToolResultFile.new(request).path }
    files.each { |file| assert_path_exists file }
    later = ToolResultFile.directory(change.id).join("999999999.gz").tap { |file| file.write("of a new request") }

    change.reset!

    files.each { |file| assert_not file.exist? }
    assert_path_exists later
    assert_raises(ActiveRecord::RecordNotFound) do
      @requests.last.add_output!(stream: "6f1c2d3e-0000-4000-8000-000000000001", lines: [ { seq: 2, text: "Late" } ], results: [ { call_id: "toolu_2", text: "late", error: false, cut: false } ])
    end
    files.each { |file| assert_not file.exist? }
    assert_empty RequestOutputLine.where(change_request_id: @requests.map(&:id))
  ensure
    ToolResultFile.remove(change.id) if change
  end

  test "reset rolled back: the files of tool results and the records stay" do
    change, = change_with_everything
    ActiveRecord::Base.transaction(requires_new: true) do
      change.reset!
      raise ActiveRecord::Rollback
    end

    @requests.each { |request| assert_path_exists ToolResultFile.new(request).path }
    assert_equal [ "implementing", 7, 2 ], [ change.reload.phase, change.tasks.count, change.requests.count ]
  ensure
    ToolResultFile.remove(change.id) if change
  end

  # Spec change-merges, "Whether something is left to merge" ("Archived while
  # discarding"): reopening would make the workspace active while its runner
  # deletes it.
  test "reset, then archived while its workspace is discarding: nothing is left to merge, and it cannot be reopened" do
    change, = change_with_everything
    change.reset!
    assert_not change.left_to_merge?
    change.archive!(by: users(:one))

    error = assert_raises(ActiveRecord::RecordInvalid) { change.reopen!(by: users(:one)) }

    assert error.record.errors.of_kind?(:base, :nothing_to_reopen)
    assert change.reload.archived?
    assert change.workspace.discarding?
  end

  test "reset of a merged change: its merges and archived specs are gone, so it can go through every step again" do
    change = create_change("add-labels")
    change.move_to!("implementing", by: users(:one))
    change.requests.create!(kind: "archive", state: "done", requested_by: users(:one), taken_at: 1.hour.ago, finished_at: 1.hour.ago)
    change.merges.create!(strategy: "squash", target_branch: "main", requested_by: users(:one), state: "done", taken_at: Time.current, finished_at: Time.current)
    assert change.specs_archived?

    change.reset!

    assert_not change.specs_archived?
    assert_nil change.latest_merge
  end
end
