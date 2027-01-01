require "test_helper"

# Spec change-requests: "Requests for the steps of a change", "Ask for a
# step", "Agent of a change", "Release an agent", "Full context", "Reply
# requests", "Take a request", "Request in progress", "Own changes first",
# "Agent without a clone", "Finish a request", "Cancel a request" and
# "Check-ins"; spec changes, "Archive a change", "Change history" and
# "Waiting for people"; add-change-requests design.md, decisions 1 to 5, 7
# to 10 and 13; agents-can-switch-between-changes design.md, decisions 1 to 3
# and 10. Spec change-effort, "Effort of a step" and "Restart a step with the
# change's effort".
class ChangeRequestTest < ActiveSupport::TestCase
  setup do
    @project = projects(:goal)
    @member = users(:one)
    @fish = create_agent(@project, name: "Fish").user
    @heron = create_agent(@project, name: "Heron").user
  end

  def create_change(name, **attributes) = @project.project_changes.create!(name:, **attributes)

  def ask(change, kind, by: @member, **options) = ChangeRequest.ask!(change:, kind:, by:, **options)

  def take(agent) = ChangeRequest.take!(project: @project, agent:)

  # agent is on change, as after taking its first request.
  def put_on(change, agent)
    change.update!(agent:, agent_taken_at: Time.current)
    change
  end

  # The implement request of change, asked for and taken by Fish.
  def implement_taken_by_fish(change)
    ask(change, "implement")
    take(@fish).tap { |request| assert_equal change, request.change }
  end

  # sync-docs of the side project, OPS in the scenarios: another project of
  # Fish's.
  def sync_docs(**attributes)
    projects(:side).memberships.create!(user: @fish)
    projects(:side).project_changes.create!(name: "sync-docs", **attributes)
  end

  # Leases agent to Bob's runner "laptop", naming the clones of projects, or
  # none when projects is nil.
  def lease(agent = @fish, projects: [ @project ])
    @laptop ||= Runner.issue(user: @member, name: "laptop").tap(&:save!)
    AgentLease.lease!(agent: agent.agent, runner: @laptop, cloned_project_ids: projects&.map(&:id))
  end

  # A failing statement inside it leaves the test's transaction usable.
  def savepoint(&) = ActiveRecord::Base.transaction(requires_new: true, &)

  def assert_refused(attribute, &block)
    error = assert_raises(ActiveRecord::RecordInvalid, &block)
    assert error.record.errors.include?(attribute), "expected an error on #{attribute}, got #{error.record.errors.to_hash}"
  end

  # Database

  test "the database refuses a second open request on one change, and keeps finished ones" do
    change = create_change("export-csv")
    change.requests.create!(kind: "explore", requested_by: @member, state: "done")
    change.requests.create!(kind: "propose", requested_by: @member)

    assert_raises(ActiveRecord::RecordNotUnique) { savepoint { change.requests.create!(kind: "implement", requested_by: @member, state: "taken") } }
    assert_raises(ActiveRecord::StatementInvalid) { savepoint { change.requests.new(kind: "deploy", requested_by: @member).save!(validate: false) } }
  end

  test "the database accepts one agent on two open changes, in one project or two, and refuses a change taken without an agent" do
    put_on(create_change("export-csv"), @fish)

    create_change("add-tags").update_columns(agent_id: @fish.id, agent_taken_at: Time.current)
    projects(:side).project_changes.create!(name: "theirs").update_columns(agent_id: @fish.id, agent_taken_at: Time.current)

    assert_equal [ "add-tags", "export-csv", "theirs" ], Change.kept.on_by(@fish).order(:name).pluck(:name)
    login = create_change("fix-login")
    assert_raises(ActiveRecord::StatementInvalid) { savepoint { login.update_columns(agent_id: nil, agent_taken_at: Time.current) } }
  end

  # Requests for the steps of a change

  test "one open request: asking for another step is refused, and the first one stays alone" do
    change = create_change("export-csv")
    explore = ask(change, "explore")

    assert_refused(:base) { ask(change, "propose") }
    assert_equal [ explore ], change.requests.reload.to_a
  end

  test "request after a finished one: the new one waits, and the finished one stays done" do
    change = create_change("export-csv")
    explore = ask(change, "explore")
    take(@fish).finish!(by: @fish, outcome: "done", comment: "Explored.")

    propose = ask(change, "propose")

    assert_equal [ "done", "waiting" ], [ explore.reload.state, propose.state ]
    assert_equal propose, change.reload.open_request
  end

  # Ask for a step

  test "start exploring: a waiting explore request asked for by the member, and the change still in Idea" do
    change = create_change("export-csv")

    request = ask(change, "explore")

    assert_equal [ "explore", "waiting", @member ], [ request.kind, request.state, request.requested_by ]
    assert_equal "idea", change.reload.phase
    assert_nil request.taken_at
  end

  test "with a comment: posted by the member, with the request as the only open one, and no reply request" do
    change = create_change("export-csv", phase: "proposed")

    ask(change, "implement", comment: "Start with the API.")

    assert_equal [ [ "Start with the API.", @member ] ], change.comments.map { |comment| [ comment.body, comment.author ] }
    assert_equal [ "implement" ], change.requests.unfinished.pluck(:kind)
  end

  test "an empty or too long comment is refused on the comment, and nothing is created" do
    change = create_change("export-csv")

    [ "", "a" * 10_001 ].each do |comment|
      assert_refused(:comment) { ask(change, "explore", comment:) }
    end
    assert_empty change.requests
    assert_empty change.comments
  end

  test "replacing a reply request that is still waiting" do
    change = create_change("export-csv", phase: "exploring")
    reply = change.ask_reply_after(change.comments.create!(author: @member, body: "No archived tasks."))

    implement = ask(change, "implement")

    assert_equal [ "cancelled", @member ], [ reply.reload.state, reply.finished_by ]
    assert_equal implement, change.reload.open_request
  end

  test "taken request: asking for another step is refused, and the agent's request stays taken" do
    change = put_on(create_change("export-csv", phase: "exploring"), @fish)
    change.ask_reply_after(change.comments.create!(author: @member, body: "No."))
    reply = take(@fish)

    assert_refused(:base) { ask(change, "implement") }
    assert_equal [ "taken", @fish ], [ reply.reload.state, reply.taken_by ]
    assert_equal 1, change.requests.count
  end

  test "archived change: refused, and no request is created" do
    change = create_change("fix-login").tap(&:archive!)

    assert_refused(:base) { ask(change, "explore") }
    assert_empty change.requests
  end

  test "reply asked for directly, or an unknown kind: refused on the kind" do
    change = create_change("export-csv", phase: "exploring")

    [ "reply", "deploy", "" ].each { |kind| assert_refused(:kind) { ask(change, kind) } }
    assert_empty change.requests
  end

  # Agent of a change

  test "pick when creating: in Idea with Fish picked, the idea still editable, and Fish's take returns nothing" do
    change = create_change("add-tags", idea: "Tags on tasks.", agent: @fish)

    assert_equal [ "idea", @fish, false ], [ change.reload.phase, change.agent, change.agent_on? ]
    assert change.update(idea: "Tags on tasks and changes.")
    assert_nil take(@fish)
  end

  test "move to another agent: Heron is picked, and Fish's next take does not return the request" do
    change = create_change("add-tags", agent: @fish)
    request = ask(change, "explore")

    change.pick_agent!(@heron)

    assert_equal @heron, change.reload.agent
    assert_nil take(@fish)
    assert_equal request, take(@heron)
  end

  test "back to any free agent: the waiting request is in the shared pool" do
    change = create_change("add-tags", agent: @fish)
    request = ask(change, "explore")

    change.pick_agent!(nil)

    assert_nil change.reload.agent
    assert_equal request, take(@heron)
  end

  test "agent on the change: picking another is refused, and Fish stays on" do
    change = put_on(create_change("export-csv"), @fish)

    assert_refused(:agent) { change.pick_agent!(@heron) }
    assert_refused(:agent) { change.reload.pick_agent!(nil) }
    assert_equal [ @fish, true ], [ change.reload.agent, change.agent_on? ]
  end

  test "on two changes: Fish takes a request of a change with no agent while its change waits for people, and the next request on either goes to Fish" do
    export = create_change("export-csv")
    ask(export, "explore")
    take(@fish).finish!(by: @fish, outcome: "done", comment: "Questions.")
    tags = create_change("add-tags")
    explore = ask(tags, "explore")

    assert_equal explore, take(@fish)
    assert_equal [ "add-tags", "export-csv" ], Change.kept.on_by(@fish).order(:name).pluck(:name)
    explore.finish!(by: @fish, outcome: "done", comment: "Questions too.")
    [ export, tags ].each do |change|
      request = ask(change, "propose")
      assert_nil take(@heron)
      assert_equal request, take(@fish)
      request.finish!(by: @fish, outcome: "done", comment: "Proposed.")
    end
  end

  test "not an agent, a deleted agent, or an agent of another project: refused on the agent" do
    change = create_change("add-tags")
    owl = create_agent(@project, name: "Owl").tap(&:delete!).user
    stranger = create_agent(projects(:side), name: "Crow", created_by: users(:two)).user

    [ users(:two), owl, stranger ].each do |agent|
      assert_refused(:agent) { change.reload.pick_agent!(agent) }
    end
    assert_nil change.reload.agent
  end

  # Release an agent

  test "release while waiting for people: no agent, Fish is free, and the next request goes to the shared pool" do
    change = put_on(create_change("export-csv", phase: "exploring"), @fish)

    change.release_agent!(by: @member)

    assert_nil change.reload.agent
    assert_nil change.agent_taken_at
    request = ask(change, "propose")
    assert_equal request, take(@heron)
    assert_equal @heron, change.reload.agent
    other = ask(create_change("fix-login"), "explore")
    assert_equal other, take(@fish), "Fish is free again"
  end

  test "release during a step: the request is cancelled by the member, and Fish's next take does not return it" do
    change = create_change("export-csv", phase: "proposed")
    ask(change, "implement")
    request = take(@fish)

    change.release_agent!(by: @member)

    assert_equal [ "cancelled", @member ], [ request.reload.state, request.finished_by ]
    assert_nil change.reload.agent
    assert_nil take(@fish)
  end

  test "a release is recorded with the member and the released agent; a change with no agent is left as it is" do
    change = put_on(create_change("export-csv"), @fish)

    change.release_agent!(by: @member)
    assert_no_difference(-> { ChangeEvent.count }) { change.release_agent!(by: @member) }

    assert_equal [ [ "release", @member, @fish ] ], change.events.map { |event| [ event.kind, event.actor, event.agent ] }
  end

  test "release keeps a waiting request, which goes to the shared pool" do
    change = put_on(create_change("export-csv", phase: "exploring"), @fish)
    request = ask(change, "propose")

    change.release_agent!(by: @member)

    assert_equal "waiting", request.reload.state
    assert_equal request, take(@heron)
  end

  # Take a request

  test "oldest in the shared pool: Fish takes it, is on its change, which is in Exploring, and the other stays waiting" do
    login = create_change("fix-login")
    export = create_change("export-csv")
    older = travel_to(1.day.ago) { ask(login, "explore") }
    newer = ask(export, "explore")

    taken = take(@fish)

    assert_equal older, taken
    assert_equal [ "taken", @fish ], [ taken.state, taken.taken_by ]
    assert_not_nil taken.taken_at
    assert_equal [ @fish, true, "exploring" ], [ login.reload.agent, login.agent_on?, login.phase ]
    assert_equal "waiting", newer.reload.state
  end

  test "nothing waiting: no request" do
    assert_nil take(@fish)
  end

  test "resume: Fish gets its unfinished request again" do
    change = create_change("export-csv", phase: "proposed")
    ask(change, "implement")
    request = take(@fish)

    assert_equal request, take(@fish)
    assert_equal "taken", request.reload.state
  end

  test "a reply goes to the change's agent" do
    change = put_on(create_change("export-csv", phase: "exploring"), @fish)
    reply = change.ask_reply_after(change.comments.create!(author: @member, body: "No archived tasks."))

    assert_nil take(@heron)
    assert_equal reply, take(@fish)
  end

  test "busy agent: Fish gets its unfinished implement request, and the other request stays waiting" do
    implement = implement_taken_by_fish(create_change("export-csv", phase: "proposed"))
    other = ask(create_change("rename-labels"), "explore")

    assert_equal implement, take(@fish)
    assert_equal "waiting", other.reload.state
  end

  test "one request at a time: Fish gets its unfinished implement request, and the reply request of its other change stays waiting" do
    implement = implement_taken_by_fish(create_change("export-csv", phase: "proposed"))
    tags = put_on(create_change("add-tags", phase: "exploring"), @fish)
    reply = tags.requests.create!(kind: "reply", requested_by: @member)

    assert_equal implement, take(@fish)
    assert_equal "waiting", reply.reload.state
  end

  test "step in progress in another project: Fish gets nothing here, and the request here stays waiting" do
    sync = sync_docs(phase: "proposed")
    ChangeRequest.ask!(change: sync, kind: "implement", by: users(:two))
    implement = ChangeRequest.take!(project: sync.project, agent: @fish)
    other = ask(create_change("rename-labels"), "explore")

    assert_nil take(@fish)
    assert_equal "waiting", other.reload.state
    assert_equal [ implement ], ChangeRequest.in_progress_for(@fish).to_a
  end

  test "free while waiting for people: Fish gets the explore request of a change with no agent, and is on both changes" do
    put_on(create_change("export-csv", phase: "exploring"), @fish)
    explore = ask(create_change("rename-labels"), "explore")

    assert_equal explore, take(@fish)
    assert_equal [ "export-csv", "rename-labels" ], Change.kept.on_by(@fish).order(:name).pluck(:name)
  end

  test "back to the first change: Fish gets the reply request of its change before an older request of the shared pool" do
    export = put_on(create_change("export-csv", phase: "exploring"), @fish)
    put_on(create_change("add-tags", phase: "implementing"), @fish)
    rename = travel_to(1.day.ago) { ask(create_change("rename-labels"), "explore") }
    reply = export.ask_reply_after(export.comments.create!(author: @member, body: "No archived tasks."))

    assert_equal reply, take(@fish)
    assert_equal "waiting", rename.reload.state
  end

  test "oldest of its own first: Fish gets the implement request asked for at 14:05 before the reply request asked for at 14:10" do
    export = put_on(create_change("export-csv", phase: "exploring"), @fish)
    tags = put_on(create_change("add-tags", phase: "proposed"), @fish)
    reply = travel_to(Time.zone.parse("2026-12-18 14:10")) { export.requests.create!(kind: "reply", requested_by: @member) }
    implement = travel_to(Time.zone.parse("2026-12-18 14:05")) { ask(tags, "implement") }

    assert_equal implement, take(@fish)
    assert_equal "waiting", reply.reload.state
  end

  test "own queue first: Fish takes the change it is picked for before the older one in the shared pool" do
    rename = create_change("rename-labels")
    travel_to(1.day.ago) { ask(rename, "explore") }
    tags = create_change("add-tags", agent: @fish)
    request = ask(tags, "explore")

    assert_equal request, take(@fish)
    assert tags.reload.agent_on?
  end

  test "picked while on another change: Fish gets the request of the change that has it picked, and is on both changes" do
    put_on(create_change("export-csv", phase: "exploring"), @fish)
    explore = ask(create_change("add-tags", agent: @fish), "explore")

    assert_equal explore, take(@fish)
    assert_equal [ "add-tags", "export-csv" ], Change.kept.on_by(@fish).order(:name).pluck(:name)
  end

  test "picked for another agent: Heron gets nothing" do
    ask(create_change("add-tags", agent: @fish), "explore")

    assert_nil take(@heron)
  end

  # Own changes first

  test "waiting request in another project: Fish's take here returns nothing, and its take there returns the reply request" do
    sync = put_on(sync_docs(phase: "exploring"), @fish)
    reply = sync.requests.create!(kind: "reply", requested_by: users(:two))
    pool = ask(create_change("rename-labels"), "explore")

    assert_nil take(@fish)
    assert_equal "waiting", pool.reload.state
    assert_equal reply, ChangeRequest.take!(project: sync.project, agent: @fish)
  end

  test "project out of reach: a take whose reach leaves the other project out returns the request here" do
    sync = put_on(sync_docs(phase: "exploring"), @fish)
    reply = sync.requests.create!(kind: "reply", requested_by: users(:two))
    pool = ask(create_change("rename-labels"), "explore")

    assert_equal pool, ChangeRequest.take!(project: @project, agent: @fish, reach: Project.where(id: @project.id))
    assert_equal "waiting", reply.reload.state
  end

  test "project without a clone: with a run token of laptop, which named a clone of GOAL and none of OPS, Fish's take here returns the request here, and sync-docs is missing a clone" do
    sync = put_on(sync_docs(phase: "exploring"), @fish)
    reply = sync.requests.create!(kind: "reply", requested_by: users(:two))
    pool = ask(create_change("rename-labels"), "explore")
    leased = lease

    assert_equal pool, ChangeRequest.take!(project: @project, agent: @fish, runner: leased.runner, clones: leased.cloned_project_ids)
    assert_equal "waiting", reply.reload.state
    assert_equal [ sync ], Change.missing_clone.to_a
  end

  test "project without a clone: a lease that named no clones keeps Fish's own request first" do
    sync = put_on(sync_docs(phase: "exploring"), @fish)
    sync.requests.create!(kind: "reply", requested_by: users(:two))
    pool = ask(create_change("rename-labels"), "explore")
    leased = lease(projects: nil)

    assert_nil ChangeRequest.take!(project: @project, agent: @fish, runner: leased.runner, clones: leased.cloned_project_ids)
    assert_equal "waiting", pool.reload.state
  end

  test "project without a clone: Fish's own request in a project with a clone still comes first" do
    sync = put_on(sync_docs(phase: "exploring"), @fish)
    reply = sync.requests.create!(kind: "reply", requested_by: users(:two))
    export = put_on(create_change("export-csv", phase: "exploring"), @fish)
    own = export.requests.create!(kind: "reply", requested_by: @member)
    ask(create_change("rename-labels"), "explore")
    leased = lease

    assert_equal own, ChangeRequest.take!(project: @project, agent: @fish, runner: leased.runner, clones: leased.cloned_project_ids)
    assert_equal "waiting", reply.reload.state
  end

  # Agent without a clone

  test "on a change without a clone: Fish on sync-docs of OPS, leased to laptop naming GOAL only, misses a clone of it on laptop" do
    sync = put_on(sync_docs, @fish)
    export = put_on(create_change("export-csv"), @fish)
    lease

    assert_equal [ sync ], Change.missing_clone.to_a
    assert_equal({ sync.id => "laptop" }, Change.missing_clone_runners([ sync, export ]))
  end

  test "picked agent: add-docs of OPS with Fish picked misses a clone on laptop" do
    projects(:side).memberships.create!(user: @fish)
    docs = projects(:side).project_changes.create!(name: "add-docs", agent: @fish)
    lease

    assert_equal({ docs.id => "laptop" }, Change.missing_clone_runners([ docs ]))
  end

  test "clone registered: once laptop leases Fish again naming GOAL and OPS, sync-docs is no longer missing a clone" do
    sync = put_on(sync_docs, @fish)
    lease
    assert_equal [ sync ], Change.missing_clone.to_a

    lease(projects: [ @project, projects(:side) ])

    assert_empty Change.missing_clone
    assert_empty Change.missing_clone_runners([ sync ])
  end

  test "clones not named: a lease made without naming clones misses none" do
    sync = put_on(sync_docs, @fish)
    lease(projects: nil)

    assert_empty Change.missing_clone
    assert_empty Change.missing_clone_runners([ sync ])
  end

  test "agent not running: without a live lease, nothing is missing a clone, nor once a lease lapsed or ended" do
    sync = put_on(sync_docs, @fish)
    assert_empty Change.missing_clone

    leased = lease
    travel(6.minutes) { assert_empty Change.missing_clone_runners([ sync ]) }

    leased.end!
    assert_empty Change.missing_clone
  end

  test "an archived change misses no clone, nor a change of another agent" do
    sync = put_on(sync_docs, @fish)
    heron_docs = projects(:side).tap { it.memberships.create!(user: @heron) }.project_changes.create!(name: "heron-docs", agent: @heron)
    lease
    sync.update_columns(archived_at: Time.current, position: nil)

    assert_empty Change.missing_clone
    assert_empty Change.missing_clone_runners([ sync, heron_docs ])
  end

  # Request in progress

  test "blocked step: Fish gets the explore request of a change with no agent, is on both changes, and the blocked implement request stays taken" do
    export = create_change("export-csv", phase: "proposed")
    implement = implement_taken_by_fish(export)
    Change.block_for_full_context!(project: @project, agent: @fish)
    explore = ask(create_change("rename-labels"), "explore")

    assert_equal explore, take(@fish)
    assert_equal [ "export-csv", "rename-labels" ], Change.kept.on_by(@fish).order(:name).pluck(:name)
    assert_equal [ "taken", @fish, true ], [ implement.reload.state, implement.taken_by, export.reload.blocked? ]
    assert_equal [ explore ], ChangeRequest.in_progress_for(@fish).to_a
  end

  test "implement moves the phase to Implementing, recorded as Fish's move" do
    change = put_on(create_change("export-csv", phase: "proposed"), @fish)
    ask(change, "implement")

    take(@fish)

    assert_equal "implementing", change.reload.phase
    assert_equal [ [ "phase", "implementing", @fish ] ], change.events.map { |event| [ event.kind, event.phase, event.actor ] }
  end

  # Spec changes, "Order of ideas".
  test "taking the explore request of an idea takes it out of the order of ideas, and the rest close up" do
    create_change("fix-login")
    export = create_change("export-csv")
    create_change("add-labels")
    ask(export, "explore")

    take(@fish)

    assert_equal({ "fix-login" => 1, "export-csv" => nil, "add-labels" => 0 }, @project.project_changes.pluck(:name, :position).to_h)
    assert_equal "exploring", export.reload.phase
  end

  test "explore moves only a change in Idea; other kinds leave the phase" do
    exploring = put_on(create_change("export-csv", phase: "proposed"), @fish)
    ask(exploring, "explore")
    take(@fish)
    assert_equal "proposed", exploring.reload.phase

    proposing = put_on(create_change("fix-login", phase: "exploring"), @heron)
    ask(proposing, "propose")
    take(@heron)
    assert_equal "exploring", proposing.reload.phase
    assert_empty proposing.events
  end

  test "requests of archived changes and of other projects are never taken" do
    ask(create_change("export-csv"), "explore")
    @project.project_changes.find_by!(name: "export-csv").update_columns(archived_at: Time.current, position: nil)
    projects(:side).memberships.create!(user: @fish)
    ask(projects(:side).project_changes.create!(name: "theirs"), "explore", by: users(:two))

    assert_nil take(@fish)
  end

  # Finish a request

  test "questions: done, the comment posted by Fish, and the change waiting for people" do
    change = create_change("export-csv")
    ask(change, "explore")
    request = take(@fish)

    request.finish!(by: @fish, outcome: "done", comment: "Two questions before I write the proposal: …")

    assert_equal [ "done", @fish ], [ request.reload.state, request.finished_by ]
    assert_not_nil request.finished_at
    assert_equal [ [ "Two questions before I write the proposal: …", @fish ] ], change.comments.map { |comment| [ comment.body, comment.author ] }
    assert change.reload.waiting_for_people?
    assert_nil change.open_request
  end

  test "failed: the request is failed, and the comment posted by Fish" do
    change = create_change("export-csv", phase: "proposed")
    ask(change, "implement")
    request = take(@fish)

    request.finish!(by: @fish, outcome: "failed", comment: "The system tests fail on the CSV download.")

    assert_equal "failed", request.reload.state
    assert_equal @fish, change.comments.sole.author
  end

  test "comment while working: a reply request asked for by the member who commented" do
    change = create_change("export-csv", phase: "proposed")
    travel_to(Time.zone.parse("2026-11-18 14:00")) { ask(change, "implement", comment: "Before taking") }
    request = travel_to(Time.zone.parse("2026-11-18 14:05")) { take(@fish) }
    travel_to(Time.zone.parse("2026-11-18 14:20")) do
      comment = change.comments.create!(author: users(:two), body: "Also handle empty files.")
      assert_nil change.ask_reply_after(comment)
    end

    travel_to(Time.zone.parse("2026-11-18 15:00")) { request.finish!(by: @fish, outcome: "done", comment: "Implemented.") }

    reply = change.reload.open_request
    assert_equal [ "reply", "waiting", users(:two) ], [ reply.kind, reply.state, reply.requested_by ]
    assert_not change.waiting_for_people?
  end

  test "archive: the comment is posted, and the change stays open with its specs archived, Fish on it and waiting for people" do
    change = put_on(create_change("export-csv", phase: "implementing"), @fish)
    ask(change, "archive")
    request = take(@fish)

    session = change.reload.agent_session_id
    request.finish!(by: @fish, outcome: "done", comment: "Archived the OpenSpec change and synced its specs.")

    assert_not change.reload.archived?
    assert change.specs_archived?
    assert change.waiting_for_people?
    assert_equal [ @fish, true, session ], [ change.agent, change.agent_on?, change.agent_session_id ]
    assert_nil change.open_request
    assert_equal "done", request.reload.state
    assert_equal "Archived the OpenSpec change and synced its specs.", change.comments.sole.body
    other = ask(create_change("fix-login"), "explore")
    assert_equal other, take(@fish)
  end

  test "a comment during an archive request gets its reply request once that is done" do
    change = put_on(create_change("export-csv", phase: "implementing"), @fish)
    ask(change, "archive")
    request = take(@fish)
    travel 1.minute
    change.comments.create!(author: users(:two), body: "Also fix the typo in the spec.")

    request.finish!(by: @fish, outcome: "done", comment: "Archived.")

    reply = change.reload.open_request
    assert_equal [ "reply", "waiting", users(:two) ], [ reply.kind, reply.state, reply.requested_by ]
    assert_equal reply, take(@fish)
  end

  test "an archive request failed leaves the change open, and its specs not archived" do
    change = put_on(create_change("export-csv", phase: "implementing"), @fish)
    ask(change, "archive")

    take(@fish).finish!(by: @fish, outcome: "failed", comment: "openspec archive fails.")

    assert_not change.reload.archived?
    assert_not change.specs_archived?
  end

  test "cancelled meanwhile: refused, and no comment is posted" do
    change = create_change("export-csv")
    ask(change, "explore")
    request = take(@fish)
    request.cancel!(by: @member)

    assert_refused(:base) { request.finish!(by: @fish, outcome: "done", comment: "Done.") }
    assert_empty change.comments
    assert_equal "cancelled", request.reload.state
  end

  test "someone else's request: refused, and it stays taken by Fish" do
    change = create_change("export-csv")
    ask(change, "explore")
    request = take(@fish)

    assert_refused(:base) { ChangeRequest.find(request.id).finish!(by: @heron, outcome: "done", comment: "Mine now.") }
    assert_equal [ "taken", @fish ], [ request.reload.state, request.taken_by ]
    assert_empty change.comments
  end

  test "no comment or an unknown outcome: refused, and the request stays taken" do
    change = create_change("export-csv")
    ask(change, "explore")
    request = take(@fish)

    assert_refused(:comment) { request.finish!(by: @fish, outcome: "done", comment: nil) }
    assert_refused(:comment) { request.finish!(by: @fish, outcome: "done", comment: "") }
    assert_refused(:outcome) { request.finish!(by: @fish, outcome: "cancelled", comment: "Hm.") }
    assert_equal "taken", request.reload.state
    assert_empty change.comments
  end

  # Cancel a request

  test "cancel a waiting request: cancelled by the member, and no open request" do
    change = create_change("export-csv")
    request = ask(change, "explore")

    request.cancel!(by: @member)

    assert_equal [ "cancelled", @member ], [ request.reload.state, request.finished_by ]
    assert_nil change.reload.open_request
  end

  test "cancel a taken request: Fish's next take does not return it, and Fish is still on the change" do
    change = create_change("export-csv", phase: "proposed")
    ask(change, "implement")
    request = take(@fish)

    request.cancel!(by: @member)

    assert_equal "cancelled", request.reload.state
    assert_nil take(@fish)
    assert_equal [ @fish, true ], [ change.reload.agent, change.agent_on? ]
  end

  test "cancel a finished request: it stays done" do
    change = create_change("export-csv")
    ask(change, "explore")
    request = take(@fish).finish!(by: @fish, outcome: "done", comment: "Done.")

    request.cancel!(by: @member)

    assert_equal [ "done", @fish ], [ request.reload.state, request.finished_by ]
  end

  # Effort of a step

  test "effort: the step gets its change's when taken, keeps it when taken again, and the next step gets the new one" do
    change = create_change("export-csv", effort: "high")
    assert_nil ask(change, "explore").effort

    request = take(@fish)
    assert_equal "high", request.reload.effort

    change.reload.update!(effort: "low")
    assert_equal [ request, "high" ], take(@fish).then { |again| [ again, again.effort ] }

    request.finish!(by: @fish, outcome: "done", comment: "Done.")
    ask(change, "propose")
    assert_equal [ "propose", "low" ], take(@fish).then { |taken| [ taken.kind, taken.reload.effort ] }
  end

  test "restart with the effort: the same request, taken by Fish in the same session, with the change's effort" do
    change = create_change("export-csv", phase: "proposed")
    request = implement_taken_by_fish(change)
    session, taken_at = change.reload.agent_session_id, request.reload.taken_at
    change.update!(effort: "max")

    assert_no_difference [ -> { ChangeRequest.count }, -> { ChangeEvent.count } ] do
      request.restart_with_effort!
    end

    assert_equal [ "max", "taken", @fish, taken_at ], request.reload.then { |r| [ r.effort, r.state, r.taken_by, r.taken_at ] }
    assert_equal session, change.reload.agent_session_id
    assert_equal [ request, "max" ], take(@fish).then { |again| [ again, again.effort ] }

    change.update!(effort: nil)
    assert_nil request.restart_with_effort!.reload.effort
  end

  test "restart with the same effort: nothing changes" do
    request = implement_taken_by_fish(create_change("export-csv", phase: "proposed", effort: "high"))
    before = request.reload.attributes

    request.restart_with_effort!

    assert_equal before, request.reload.attributes
  end

  test "restart a waiting, finished or cancelled request, or one of a blocked or archived change: refused, and unchanged" do
    change = create_change("export-csv", phase: "proposed")
    refuse = ->(request, error) do
      change.reload.update_columns(effort: "max")
      raised = assert_raises(ActiveRecord::RecordInvalid) { request.restart_with_effort! }
      assert raised.record.errors.of_kind?(:base, error), raised.message
      assert_nil request.reload.effort
      change.update_columns(effort: nil)
    end

    request = ask(change, "implement")
    refuse.(request, :not_in_progress)
    take(@fish)
    assert Change.block_for_full_context!(project: @project, agent: @fish)
    refuse.(request, :change_blocked)
    change.reload.update!(agent_blocked_at: nil)
    ChangeRequest.find(request.id).finish!(by: @fish, outcome: "done", comment: "Done.")
    refuse.(request, :not_in_progress)
    cancelled = ask(change, "archive").cancel!(by: @member)
    refuse.(cancelled, :not_in_progress)
    change.reload.archive!(by: @member)
    refuse.(cancelled, :change_archived)
  end

  # Check-ins

  test "every take is the agent's check-in in the project, whether it returns a request or not" do
    membership = @project.memberships.find_by!(user: @fish)
    assert_nil membership.checked_in_at
    assert_not Agent.online?(membership.checked_in_at)

    travel_to(Time.zone.parse("2026-11-18 14:00")) { assert_nil take(@fish) }
    assert_equal Time.zone.parse("2026-11-18 14:00"), membership.reload.checked_in_at
    travel_to(Time.zone.parse("2026-11-18 14:00:10")) { assert Agent.online?(membership.checked_in_at) }
    travel_to(Time.zone.parse("2026-11-18 14:00:15")) { assert_not Agent.online?(membership.checked_in_at) }

    ask(create_change("export-csv"), "explore")
    travel_to(Time.zone.parse("2026-11-18 16:00")) { assert take(@fish) }
    assert_equal Time.zone.parse("2026-11-18 16:00"), membership.reload.checked_in_at
  end

  # Reply requests

  test "answer to an agent's questions: a reply request asked for by the member" do
    change = create_change("export-csv")
    ask(change, "explore")
    take(@fish).finish!(by: @fish, outcome: "done", comment: "Archived tasks too?")

    reply = change.reload.ask_reply_after(change.comments.create!(author: @member, body: "No archived tasks."))

    assert_equal [ "reply", "waiting", @member ], [ reply.kind, reply.state, reply.requested_by ]
    assert_equal reply, change.reload.open_request
  end

  test "an agent's comment, a comment in Idea, and a comment on an archived change create no request" do
    exploring = create_change("export-csv", phase: "exploring")
    idea = create_change("fix-login")
    archived = create_change("add-tags", phase: "exploring")
    late = archived.comments.create!(author: @member, body: "Late")
    archived.archive!

    assert_nil exploring.ask_reply_after(exploring.comments.create!(author: @fish, body: "Question"))
    assert_nil idea.ask_reply_after(idea.comments.create!(author: @member, body: "Thoughts"))
    assert_nil archived.ask_reply_after(late)
    assert_empty ChangeRequest.all
  end

  test "comment while a request is taken: no request yet, and the implement request stays taken by Fish" do
    change = create_change("export-csv", phase: "proposed")
    ask(change, "implement")
    request = take(@fish)

    assert_nil change.ask_reply_after(change.comments.create!(author: @member, body: "Also handle empty files."))

    assert_equal [ request ], change.requests.to_a
    assert_equal [ "taken", @fish ], [ request.reload.state, request.taken_by ]
  end

  test "a comment posted while asking for a step creates no reply request" do
    change = create_change("export-csv", phase: "exploring")

    ask(change, "propose", comment: "Write it up.")

    assert_equal [ "propose" ], change.requests.pluck(:kind)
  end

  # Spec change-merges, "Continued merges wait for their request";
  # bug-with-conflicts-resolving design.md, decision 4.

  # export-csv, whose latest merge failed with a conflict that Fish has taken
  # the reply request to resolve: the merge that follows, and the request.
  def resolving
    laptop = Runner.issue(user: @member, name: "laptop").tap(&:save!)
    change = archive_specs(create_change("export-csv", phase: "implementing"))
    Workspace.create!(change:, runner: laptop, path: "/w/export-csv", branch: "export-csv", base_branch: "main")
    failed = change.merges.create!(strategy: "squash", target_branch: "main", requested_by: @member, state: "failed", failure_reason: "conflict", finished_at: Time.current)
    merge = failed.resolve!(by: @member, comment: "Please resolve the conflicts.")
    [ laptop, merge, ChangeRequest.take!(project: @project, agent: @fish, runner: laptop) ]
  end

  test "comment while the agent resolves: the merge waits for the second reply request too" do
    laptop, merge, request = resolving
    request.change.comments.create!(author: @member, body: "Wait, keep our version of the task model.")

    request.finish!(by: @fish, outcome: "done", comment: "Resolved.")

    second = request.change.reload.open_request
    assert_equal [ "reply", "waiting", second ], [ second.kind, second.state, merge.reload.change_request ]
    assert_nil ChangeMerge.take!(runner: laptop)
    ChangeRequest.take!(project: @project, agent: @fish, runner: laptop)
    assert_nil ChangeMerge.take!(runner: laptop)
    second.reload.finish!(by: @fish, outcome: "done", comment: "Kept ours.")
    assert_equal merge, ChangeMerge.take!(runner: laptop)
  end

  test "comment while the agent resolves, and the request fails: the merge stays cancelled" do
    laptop, merge, request = resolving
    request.change.comments.create!(author: @member, body: "Wait.")

    request.finish!(by: @fish, outcome: "failed", comment: "The tests fail.")

    assert_equal [ "cancelled", request ], [ merge.reload.state, merge.change_request ]
    assert_equal "waiting", request.change.reload.open_request.state
    assert_nil ChangeMerge.take!(runner: laptop)
  end

  # Waiting for people

  test "request open: not waiting while the request is open, whatever the newest comment" do
    change = create_change("export-csv", phase: "proposed")
    change.comments.create!(author: @fish, body: "Should archived tasks go into the file?")
    assert change.waiting_for_people?

    request = ask(change, "implement")
    assert_not change.reload.waiting_for_people?
    take(@fish)
    assert_not change.reload.waiting_for_people?

    request.reload.cancel!(by: @member)
    assert change.reload.waiting_for_people?
  end

  # Archive a change

  test "archive with an open request: archived, the request cancelled by the member, and Fish free" do
    change = create_change("export-csv", phase: "proposed")
    ask(change, "implement")
    request = take(@fish)

    change.archive!(by: @member)

    assert change.reload.archived?
    assert_equal [ "cancelled", @member ], [ request.reload.state, request.finished_by ]
    other = ask(create_change("fix-login"), "explore")
    assert_equal other, take(@fish)
  end

  # Full context

  test "full during a step: Fish is blocked, the change waits for people with its block in the history, and the request stays taken" do
    change = create_change("export-csv", phase: "proposed")
    ask(change, "implement")
    request = take(@fish)

    assert Change.block_for_full_context!(project: @project, agent: @fish)

    assert change.reload.blocked?
    assert change.waiting_for_people?
    assert_equal [ "block", @fish ], change.events.last.then { |event| [ event.kind, event.actor ] }
    assert_equal [ "taken", @fish ], [ request.reload.state, request.taken_by ]
  end

  test "full twice: blocked, with the block recorded once" do
    implement_taken_by_fish(create_change("export-csv", phase: "proposed"))

    assert Change.block_for_full_context!(project: @project, agent: @fish)
    assert Change.block_for_full_context!(project: @project, agent: @fish)

    assert_equal 1, ChangeEvent.where(kind: "block").count
  end

  test "full with no step in progress: Fish is on a change with no open request, and is not blocked" do
    change = put_on(create_change("export-csv"), @fish)

    assert_no_difference(-> { ChangeEvent.count }) do
      assert_not Change.block_for_full_context!(project: @project, agent: @fish)
    end
    assert_not change.reload.blocked?
  end

  test "only the change of the step: the change of the implement request is blocked, and Fish's other change is not" do
    tags = put_on(create_change("add-tags"), @fish)
    export = create_change("export-csv", phase: "proposed")
    implement_taken_by_fish(export)

    assert Change.block_for_full_context!(project: @project, agent: @fish)

    assert_equal [ true, false ], [ export.reload.blocked?, tags.reload.blocked? ]
  end

  test "other changes go on: after a block, Fish gets the reply request of its other change, and the blocked one keeps its request" do
    export = create_change("export-csv", phase: "proposed")
    implement = implement_taken_by_fish(export)
    Change.block_for_full_context!(project: @project, agent: @fish)
    tags = put_on(create_change("add-tags", phase: "exploring"), @fish)
    reply = tags.ask_reply_after(tags.comments.create!(author: @member, body: "Go on."))

    assert_equal reply, take(@fish)
    assert_equal [ true, "taken", @fish ], [ export.reload.blocked?, implement.reload.state, implement.taken_by ]
  end

  test "full while free, or while on a change of another project: not blocked, and nothing changes" do
    picked = create_change("add-tags", agent: @heron)

    assert_no_difference(-> { ChangeEvent.count }) do
      assert_not Change.block_for_full_context!(project: @project, agent: @heron)
    end
    assert_not picked.reload.blocked?

    projects(:side).memberships.create!(user: @fish)
    put_on(projects(:side).project_changes.create!(name: "theirs"), @fish)
    assert_not Change.block_for_full_context!(project: @project, agent: @fish)
  end

  test "blocked change: Fish gets no request, and the implement request stays taken" do
    request = implement_taken_by_fish(create_change("export-csv", phase: "proposed"))
    Change.block_for_full_context!(project: @project, agent: @fish)

    assert_nil take(@fish)
    assert_equal "taken", request.reload.state
    assert_empty ChangeRequest.in_progress_for(@fish)
  end

  test "blocked with no open request: a waiting request of the change is not given to Fish" do
    change = put_on(create_change("export-csv", phase: "exploring"), @fish)
    change.update!(agent_blocked_at: Time.current) # as after a block whose request a member cancelled
    change.ask_reply_after(change.comments.create!(author: @member, body: "Go on."))

    assert_nil take(@fish)
    assert_nil take(@heron)
    assert change.reload.waiting_for_people?
  end

  test "release after a block: Heron takes the next implement request, and the change is no longer blocked" do
    change = create_change("export-csv", phase: "proposed")
    ask(change, "implement")
    take(@fish)
    Change.block_for_full_context!(project: @project, agent: @fish)

    change.release_agent!(by: @member)
    request = ask(change, "implement")

    assert_equal request, take(@heron)
    assert_equal [ @heron, false ], [ change.reload.agent, change.blocked? ]
    assert_not change.waiting_for_people?
  end

  # Session of a stint (spec agent-workspaces; add-runners-and-workspaces
  # design.md, decision 3)

  UUID_V4 = /\A\h{8}-\h{4}-4\h{3}-[89ab]\h{3}-\h{12}\z/

  test "first take: the agent's stint gets a session" do
    change = create_change("export-csv")
    ask(change, "explore")

    take(@fish)

    assert_match UUID_V4, change.reload.agent_session_id
  end

  test "later request of the stint: the same session" do
    change = create_change("export-csv")
    ask(change, "explore")
    take(@fish).finish!(by: @fish, outcome: "done", comment: "Questions.")
    session = change.reload.agent_session_id

    ask(change, "propose")
    take(@fish)
    assert_equal session, change.reload.agent_session_id
    assert_equal session, take(@fish).change.agent_session_id
  end

  test "new stint: released, then Heron takes the next request with another session" do
    change = create_change("export-csv")
    ask(change, "explore")
    take(@fish).finish!(by: @fish, outcome: "done", comment: "Questions.")
    fish_session = change.reload.agent_session_id

    change.release_agent!(by: @member)
    assert_nil change.reload.agent_session_id
    ask(change, "propose")
    take(@heron)

    assert_match UUID_V4, change.reload.agent_session_id
    assert_not_equal fish_session, change.agent_session_id
  end

  test "implement: a new session, in the same stint" do
    change = create_change("export-csv")
    ask(change, "explore")
    take(@fish).finish!(by: @fish, outcome: "done", comment: "Proposed.")
    session, since = change.reload.values_at(:agent_session_id, :agent_taken_at)

    travel 5.minutes do
      ask(change, "implement")
      request = take(@fish)
      assert_match UUID_V4, request.change.agent_session_id
      assert_not_equal session, request.change.agent_session_id
    end
    assert_equal [ @fish, since ], change.reload.values_at(:agent, :agent_taken_at)
  end

  test "reply after implementing: the session of the implement request" do
    change = create_change("export-csv")
    ask(change, "implement")
    request = take(@fish)
    session = request.change.agent_session_id
    request.finish!(by: @fish, outcome: "done", comment: "Built.")

    change.requests.create!(kind: "reply", requested_by: @member)
    reply = take(@fish)
    assert_equal [ "reply", session ], [ reply.kind, reply.change.agent_session_id ]
  end

  test "implement asked for again after a failure: a new session again" do
    change = create_change("export-csv")
    ask(change, "implement")
    request = take(@fish)
    session = request.change.agent_session_id
    request.finish!(by: @fish, outcome: "failed", comment: "Blocked.")

    ask(change, "implement")
    assert_not_equal session, take(@fish).change.agent_session_id
  end

  test "a taken implement request returned again: the same session" do
    change = create_change("export-csv")
    ask(change, "explore")
    take(@fish).finish!(by: @fish, outcome: "done", comment: "Proposed.")
    ask(change, "implement")
    request = take(@fish)
    session = request.change.agent_session_id

    again = take(@fish)
    assert_equal [ request, session ], [ again, again.change.agent_session_id ]
    change.reload.give_session!
    assert_equal session, change.reload.agent_session_id
  end

  test "archived: the stint's session ends" do
    change = create_change("export-csv")
    ask(change, "explore")
    take(@fish)

    change.archive!(by: @member)

    assert_nil change.reload.agent_session_id
    assert_equal @fish, change.agent
  end

  test "an agent on a change without a session gets one on its next take, for a taken or a waiting request" do
    taken = put_on(create_change("export-csv"), @fish)
    taken.requests.create!(kind: "implement", requested_by: @member, state: "taken", taken_by: @fish, taken_at: Time.current)
    take(@fish)
    assert_match UUID_V4, taken.reload.agent_session_id

    waiting = put_on(create_change("add-tags"), @heron)
    ask(waiting, "propose")
    take(@heron)
    assert_match UUID_V4, waiting.reload.agent_session_id
  end

  # Take after a restart of exploring (spec change-requests, "Agent kept
  # across a restart" and "Full context"; spec agent-workspaces, "Session of
  # a stint"; restart-exploring-on-idea-edit design.md, decision 3)

  # export-csv in Exploring with the idea "First" and its explore request
  # taken by Fish at 14:05.
  def explored_by_fish
    change = create_change("export-csv", idea: "First")
    ask(change, "explore")
    travel_to(Time.zone.parse("2026-12-11 14:05")) { take(@fish) }
    change.reload
  end

  test "same agent, new session: Fish's next take returns the new explore request, on the change since the restart" do
    change = explored_by_fish
    old = change.open_request
    session = change.agent_session_id
    assert_equal Time.zone.parse("2026-12-11 14:05"), change.agent_taken_at

    restarted_at = Time.current
    change.restart_exploring!(idea: "Second", by: @member)
    request = take(@fish)

    assert_equal [ "explore", "taken", @fish, true ], [ request.kind, request.state, request.taken_by, request.restart ]
    assert_not_equal old, request
    assert_equal "cancelled", old.reload.state
    assert_match UUID_V4, request.change.agent_session_id
    assert_not_equal session, request.change.agent_session_id
    assert_equal [ @fish, true, "exploring" ], [ change.reload.agent, change.agent_on?, change.phase ]
    assert_operator change.agent_taken_at, :>=, restarted_at
    assert_equal request.change.agent_session_id, change.agent_session_id
  end

  test "kept for the agent: Heron, free, gets nothing, and the explore request stays waiting for Fish" do
    change = explored_by_fish
    change.restart_exploring!(idea: "Second", by: @member)

    assert_nil take(@heron)
    assert_equal "waiting", change.reload.open_request.state
    assert_equal change.open_request, take(@fish)
  end

  test "restart of a blocked change: no longer blocked, the earlier request cancelled, and Fish gets the new explore request" do
    change = explored_by_fish
    old = change.open_request
    Change.block_for_full_context!(project: @project, agent: @fish)
    assert_nil take(@fish)

    change.restart_exploring!(idea: "Second", by: @member)
    request = take(@fish)

    assert_not change.reload.blocked?
    assert_equal "cancelled", old.reload.state
    assert_equal [ "explore", true ], [ request.kind, request.restart ]
  end

  test "restart with no agent on the change: Heron, free, gets the explore request and is on the change" do
    change = create_change("export-csv", idea: "First", phase: "exploring")
    change.restart_exploring!(idea: "Second", by: @member)

    request = take(@heron)

    assert_equal [ change, "explore", true ], [ request.change, request.kind, request.restart ]
    assert_equal [ @heron, true ], [ change.reload.agent, change.agent_on? ]
  end

  test "asked for as usual: the request is not marked as a restart" do
    change = create_change("add-tags")
    ask(change, "explore")

    assert_not take(@fish).restart
  end

  # Take a request: workspaces (add-runners-and-workspaces design.md,
  # decision 3)

  def runner(name) = Runner.issue(user: @member, name:).tap(&:save!)

  def workspace(change, runner)
    Workspace.create!(change:, runner:, path: "/home/bob/goalner/workspaces/GOAL/#{change.name}", branch: change.name, base_branch: "main")
  end

  test "workspace on another runner: a run token of another runner gets no request, and it stays waiting" do
    laptop = runner("laptop")
    change = create_change("export-csv")
    workspace(change, laptop)
    implement = ask(change, "implement")

    assert_nil ChangeRequest.take!(project: @project, agent: @heron, runner: runner("desktop"))
    assert_equal "waiting", implement.reload.state
    assert_equal implement, ChangeRequest.take!(project: @project, agent: @heron, runner: laptop)
  end

  test "token that is not a run token: no request of a change with an active workspace, in any step" do
    laptop = runner("laptop")
    change = create_change("export-csv")
    ask(change, "explore")
    take(@fish).finish!(by: @fish, outcome: "done", comment: "Questions.")
    workspace(change, laptop)
    reply = change.requests.create!(kind: "reply", requested_by: @member)

    assert_nil take(@fish)
    assert_equal "waiting", reply.reload.state

    assert_equal reply, ChangeRequest.take!(project: @project, agent: @fish, runner: laptop)
    assert_nil take(@fish)
    assert_equal reply, ChangeRequest.take!(project: @project, agent: @fish, runner: laptop)
  end

  test "a workspace that is no longer active keeps no change away" do
    laptop = runner("laptop")
    change = create_change("export-csv")
    workspace(change, laptop).update_column(:state, "kept")
    explore = ask(change, "explore")

    assert_equal explore, take(@fish)
  end

  # Held until the workspace of a reset change is gone (spec change-reset;
  # full-restart-button design.md, decision 3)

  # export-csv, reset while Fish was on it, with a workspace on laptop, and
  # an explore request asked for since.
  def reset_and_asked
    change = create_change("export-csv")
    implement_taken_by_fish(change)
    @laptop ||= Runner.issue(user: @member, name: "laptop").tap(&:save!)
    Workspace.create!(change:, runner: @laptop, path: "/home/bob/goalner/workspaces/GOAL/export-csv", branch: "export-csv", base_branch: "main")
    @session = change.reload.agent_session_id
    change.reset!
    [ change, ask(change, "explore") ]
  end

  test "discarding workspace: no take returns the change's request, with its own runner, another one or none" do
    _, request = reset_and_asked
    desktop = Runner.issue(user: @member, name: "desktop").tap(&:save!)

    [ @laptop, desktop, nil ].each { |runner| assert_nil ChangeRequest.take!(project: @project, agent: @fish, runner:) }
    assert_equal "waiting", request.reload.state
  end

  test "discarding workspace: the agent still gets requests of other changes" do
    reset_and_asked
    other = ask(create_change("add-tags"), "explore")

    assert_equal other, ChangeRequest.take!(project: @project, agent: @fish, runner: @laptop)
  end

  test "workspace discarded: Fish gets the explore request, with a new session and no restart mark" do
    change, request = reset_and_asked
    change.workspace.discarded!

    taken = ChangeRequest.take!(project: @project, agent: @fish, runner: @laptop)

    assert_equal request, taken
    assert_not taken.restart
    assert_nil taken.change.workspace
    assert taken.change.agent_session_id
    assert_not_equal @session, taken.change.agent_session_id
  end

  test "runner revoked while discarding: the waiting request can be taken through another runner" do
    _, request = reset_and_asked
    @laptop.revoke!
    desktop = Runner.issue(user: @member, name: "desktop").tap(&:save!)

    assert_equal request, ChangeRequest.take!(project: @project, agent: @fish, runner: desktop)
  end

  test "reset without a workspace: the picked agent's next take returns the request" do
    change = create_change("add-tags")
    implement_taken_by_fish(change)
    change.reset!
    request = ask(change, "explore")

    assert_nil take(@heron)
    assert_equal request, take(@fish)
  end

  test "finishing a request deleted by a reset: not found, and no comment is posted" do
    change = create_change("export-csv")
    request = implement_taken_by_fish(change)
    change.reset!

    assert_raises(ActiveRecord::RecordNotFound) { request.finish!(by: @fish, outcome: "done", comment: "Built.") }
    assert_empty change.comments.reload
    assert_equal "idea", change.reload.phase
  end
end
