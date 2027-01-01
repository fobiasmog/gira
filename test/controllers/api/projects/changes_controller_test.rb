require "test_helper"

# Spec changes: "Changes in a project", "Create a change", "Change lists and
# statistics", "Open a change", "Archive a change", "Change task list", "Idea
# of a change", "Phase of a change", "Change history", "Waiting for people"
# and "Base branch of a change"; spec openspec-changes, "Read a change"; spec
# agent-workspaces, "Workspace in change responses"; spec change-requests,
# "Agent without a clone"; spec context-usage, "Current context of a change"
# and "Context at the end of a request"; spec change-effort, "Effort of a
# change", "Change the effort" and "Agents do not change the effort".
class Api::Projects::ChangesControllerTest < ActionDispatch::IntegrationTest
  TEXT = "## 1. Model\n\n- [ ] 1.1 Add the table\n- [ ] 1.2 Add the model\n\n## 2. API\n\n- [ ] 2.1 Add the routes\n"

  setup do
    @project = projects(:goal)
    sign_in_as users(:one)
  end

  def create_change(name, project: @project) = project.project_changes.create!(name:)

  def create_task(title, change:, status: statuses(:goal_todo), **attributes)
    @project.tasks.create!(title:, change:, status:, creator: users(:one), **attributes)
  end

  def import(name, text = TEXT)
    Change::Import.new(project: @project, user: users(:two), name:, artifacts: { "tasks" => text }).run!.change
  end

  def names = response.parsed_body.map { |change| change["name"] }

  # Create a change

  test "create: 201 with an open change in Idea and no tasks" do
    post api_project_changes_path(@project), params: { name: "export-csv" }, as: :json

    assert_response :created
    assert_equal [ "export-csv", nil, "idea", false, { "by_status" => {}, "total" => 0 } ],
      response.parsed_body.values_at("name", "archived_at", "phase", "waiting_for_people", "task_counts")
    assert_equal [ "export-csv" ], @project.project_changes.kept.pluck(:name)
    assert_nil @project.project_changes.sole.idea
  end

  test "create with an idea: the change is in Idea with the idea as written, which only opening it returns" do
    idea = "People want a project's tasks as CSV for weekly reports."

    post api_project_changes_path(@project), params: { name: "export-csv", idea: }, as: :json

    assert_response :created
    assert_not response.parsed_body.key?("idea")
    get api_project_change_path(@project, "export-csv")
    assert_equal [ "idea", idea ], response.parsed_body.values_at("phase", "idea")
  end

  test "idea too long, or not a text: 422 on the idea, nothing created" do
    assert_no_difference -> { Change.count } do
      [ "a" * 100_001, { text: "x" }, [ "x" ] ].each do |idea|
        post api_project_changes_path(@project), params: { name: "export-csv", idea: }, as: :json
        assert_response :unprocessable_content
        assert response.parsed_body.dig("error", "fields", "idea").present?, idea.inspect[0, 20]
      end
    end
  end

  test "an invalid name, a missing name or the name of an open change: 422 on the name, nothing created" do
    create_change("add-labels")

    assert_no_difference -> { Change.count } do
      [ { name: "Export CSV" }, {}, { name: "add-labels" } ].each do |params|
        post api_project_changes_path(@project), params:, as: :json
        assert_response :unprocessable_content
        assert response.parsed_body.dig("error", "fields", "name").present?, params.inspect
      end
    end
  end

  test "the name of an archived change: a new change with no tasks, and the archived one keeps its tasks" do
    archived = create_change("add-labels")
    create_task("Model", change: archived)
    archived.archive!

    post api_project_changes_path(@project), params: { name: "add-labels" }, as: :json

    assert_response :created
    assert_not_equal archived.id, response.parsed_body["id"]
    assert_equal 0, response.parsed_body.dig("task_counts", "total")
    assert_equal 1, archived.tasks.count
  end

  test "the same name in two projects" do
    create_change("add-agents")
    sign_in_as users(:two)

    post api_project_changes_path(projects(:side)), params: { name: "add-agents" }, as: :json

    assert_response :created
    assert_equal [ "add-agents" ], @project.project_changes.pluck(:name)
  end

  test "an archived project or a project of others: 404 and nothing created" do
    post api_project_changes_path(projects(:side)), params: { name: "export-csv" }, as: :json
    assert_response :not_found

    @project.archive!
    post api_project_changes_path(@project), params: { name: "export-csv" }, as: :json
    assert_response :not_found
    assert_equal 0, Change.count
  end

  # Change lists and statistics

  test "open changes newest first whatever their phase, with root task counts; none of them is active" do
    labels = create_change("add-labels")
    labels.update!(phase: "implementing")
    travel 1.minute
    create_change("export-csv")
    cards = [ create_task("A", change: labels), create_task("B", change: labels), create_task("C", change: labels, status: statuses(:goal_done)) ]
    9.times { |i| @project.tasks.create!(title: "Step #{i}", creator: users(:one), parent: cards[i % 3]) }

    get api_project_changes_path(@project)

    assert_response :success
    assert_equal %w[export-csv add-labels], names
    assert_equal %w[idea implementing], response.parsed_body.map { it["phase"] }
    assert_equal({ "by_status" => { statuses(:goal_todo).id.to_s => 2, statuses(:goal_done).id.to_s => 1 }, "total" => 3 },
      response.parsed_body.last["task_counts"])
    assert response.parsed_body.none? { |change| change.key?("active") }
  end

  # Spec changes, "Order of ideas".
  test "each change carries its place among the ideas, null when it is not an open idea; the list stays newest first" do
    labels = create_change("add-labels")
    travel 1.minute
    create_change("export-csv")
    travel 1.minute
    create_change("fix-login").move_to!("proposed", by: users(:one))
    labels.insert_at(0)

    get api_project_changes_path(@project)

    assert_response :success
    assert_equal [ [ "fix-login", nil ], [ "export-csv", 1 ], [ "add-labels", 0 ] ], response.parsed_body.map { it.values_at("name", "position") }

    get api_project_change_path(@project, "export-csv")
    assert_equal 1, response.parsed_body["position"]
  end

  test "archived changes, most recently archived first, with their archive time, and not among the open ones" do
    labels = create_change("add-labels")
    login = create_change("fix-login")
    travel_to(1.day.ago) { labels.archive! }
    login.archive!

    get api_project_changes_path(@project, view: "archived")
    assert_equal %w[fix-login add-labels], names
    assert response.parsed_body.all? { |change| change["archived_at"].present? }

    get api_project_changes_path(@project)
    assert_empty response.parsed_body
  end

  test "an unknown view is 404" do
    get api_project_changes_path(@project, view: "available")

    assert_response :not_found
  end

  # Open a change; read a change

  test "open by name or id: the change, its counts and cards with their subtask counts, and its import" do
    change = import("add-labels")
    table = change.tasks.find_by!(title: "1.1 Add the table")
    table.update!(status: statuses(:goal_done))

    [ "add-labels", change.id ].each do |ref|
      get api_project_change_path(@project, ref)

      assert_response :success
      body = response.parsed_body
      assert_equal [ change.id, "add-labels", nil, 2 ], [ *body.values_at("id", "name", "archived_at"), body.dig("task_counts", "total") ]
      assert_equal [ [ "add-labels: 1. Model", 2, 1 ], [ "add-labels: 2. API", 1, 0 ] ],
        body["cards"].map { |card| card.values_at("title", "subtask_count", "subtask_done_count") }
      assert_equal users(:two).id, body.dig("imported_by", "id")
      assert body["imported_at"].present?
      assert_includes body["tasks_text"], "- [x] 1.1 Add the table <!-- goalner:#{table.key} -->"
    end
  end

  test "a change never imported has no importer, import time or text" do
    change = create_change("export-csv")

    get api_project_change_path(@project, "export-csv")

    assert_response :success
    assert_equal [ change.id, nil, nil, nil, [] ], response.parsed_body.values_at("id", "imported_by", "imported_at", "tasks_text", "cards")
  end

  test "an unknown change, a change of another project and an archived change by name: 404" do
    archived = create_change("add-labels").tap(&:archive!)
    foreign = create_change("theirs", project: projects(:side))

    [ "no-such-change", foreign.id, "theirs", "add-labels" ].each do |ref|
      get api_project_change_path(@project, ref)
      assert_response :not_found
    end

    get api_project_change_path(@project, archived.id)
    assert_response :success
    assert response.parsed_body["archived_at"].present?
  end

  # Archive a change

  test "archive with unfinished cards: archived, its cards stay with it and leave every board" do
    change = create_change("add-labels")
    cards = [ create_task("Done", change:, status: statuses(:goal_done)) ] + 3.times.map { |i| create_task("Open #{i}", change:) }

    post api_project_change_archival_path(@project, "add-labels")

    assert_response :success
    assert response.parsed_body["archived_at"].present?
    assert cards.all? { |card| card.reload.change == change }
    get api_project_changes_path(@project, view: "archived")
    assert_equal [ "add-labels" ], names
    get api_project_board_path(@project)
    assert_empty response.parsed_body["tasks"]
    get api_project_board_path(@project, change_id: change.id)
    assert_response :not_found
  end

  test "archive twice: succeeds, and the archive time is still yesterday's" do
    change = create_change("add-labels")
    travel_to(1.day.ago) { change.archive! }
    yesterday = change.reload.archived_at

    post api_project_change_archival_path(@project, change.id)

    assert_response :success
    assert_equal yesterday, change.reload.archived_at
    assert_equal yesterday.as_json, response.parsed_body["archived_at"]
  end

  test "archive with an open request: archived, the request cancelled by the member, and Fish free" do
    change = create_change("export-csv")
    change.update!(phase: "proposed")
    fish = create_agent(@project).user
    ChangeRequest.ask!(change:, kind: "implement", by: users(:two))
    request = ChangeRequest.take!(project: @project, agent: fish)

    post api_project_change_archival_path(@project, "export-csv")

    assert_response :success
    assert_nil response.parsed_body["request"]
    assert change.reload.archived?
    assert_equal [ "cancelled", users(:one) ], [ request.reload.state, request.finished_by ]
    ChangeRequest.ask!(change: create_change("fix-login"), kind: "explore", by: users(:one))
    assert_equal "fix-login", ChangeRequest.take!(project: @project, agent: fish).change.name
  end

  test "an agent archives, with its token or a run token: 403 people_only, and the change stays open with its open request" do
    change = create_change("export-csv")
    fish = create_agent(@project, name: "Fish")
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    request = ChangeRequest.ask!(change:, kind: "archive", by: users(:one))
    sign_out

    [ issue_agent_token(fish, issuer: users(:one)), AgentLease.lease!(agent: fish, runner: laptop).run_token_value ].each do |token|
      post api_project_change_archival_path(@project, "export-csv"), headers: bearer(token)
      assert_response :forbidden
      assert_equal "people_only", response.parsed_body.dig("error", "code")
    end
    assert_not change.reload.archived?
    assert_equal "waiting", request.reload.state
  end

  test "a person archives with their read-write token, whether or not the specs are archived or the branch is merged" do
    change = create_change("export-csv")
    token = users(:one).api_tokens.issue(name: "CI", access: "read_write", expires_in_days: 30).tap(&:save!).value
    sign_out

    post api_project_change_archival_path(@project, "export-csv"), headers: bearer(token)

    assert_response :success
    assert change.reload.archived?
  end

  test "archiving a change of another project: 404, and it stays open" do
    foreign = create_change("theirs", project: projects(:side))

    post api_project_change_archival_path(@project, foreign.id)

    assert_response :not_found
    assert_not foreign.reload.archived?
  end

  # Change task list

  test "tasks of a change: root, non-archived, in column order then position, done ones included" do
    change = create_change("export-csv")
    done = create_task("Done", change:, status: statuses(:goal_done))
    todo = 2.times.map { |i| create_task("To Do #{i}", change:) }
    @project.tasks.create!(title: "Step", creator: users(:one), parent: todo.first)
    create_task("Gone", change:).archive!
    create_task("Elsewhere", change: nil)

    get api_project_change_tasks_path(@project, "export-csv")

    assert_response :success
    assert_equal [ *todo.map(&:id), done.id ], response.parsed_body.map { |card| card["id"] }
    assert_equal statuses(:goal_done).id, response.parsed_body.last["status_id"]
  end

  test "tasks of an archived change are listed by its id" do
    change = create_change("add-labels")
    task = create_task("Model", change:)
    change.archive!

    get api_project_change_tasks_path(@project, change.id)

    assert_equal [ task.id ], response.parsed_body.map { |card| card["id"] }
  end

  test "tasks of a change of another project: 404 and no tasks" do
    foreign = create_change("theirs", project: projects(:side))
    projects(:side).tasks.create!(title: "Secret", creator: users(:two), change: foreign)

    get api_project_change_tasks_path(@project, foreign.id)

    assert_response :not_found
    assert_not_includes response.body, "Secret"
  end

  # Update a change: idea and phase

  def update_change(ref, headers: {}, **body)
    patch api_project_change_path(@project, ref), params: body, headers:, as: :json
  end

  def history = response.parsed_body["history"].map { |event| [ event["kind"], event.dig("actor", "name"), event["phase"] ] }

  test "edit before exploring: the idea is changed and cleared, and the change comes back as opened" do
    create_change("export-csv")

    update_change("export-csv", idea: "New idea")
    assert_response :success
    assert_equal [ "export-csv", "New idea", "idea", [], [], [] ], response.parsed_body.values_at("name", "idea", "phase", "history", "files", "cards")

    get api_project_change_path(@project, "export-csv")
    assert_equal "New idea", response.parsed_body["idea"]

    update_change("export-csv", idea: nil)
    assert_response :success
    assert_nil @project.project_changes.find_by!(name: "export-csv").idea
  end

  test "fixed once exploring starts: the agent's edit is 422 on the idea, the idea unchanged, and exploring not restarted" do
    change = @project.project_changes.create!(name: "export-csv", idea: "First")
    fish = create_agent(@project)
    fish_token = bearer(issue_agent_token(fish, issuer: users(:one)))
    ChangeRequest.ask!(change:, kind: "explore", by: users(:one))
    request = ChangeRequest.take!(project: @project, agent: fish.user)
    assert_equal "exploring", change.reload.phase

    assert_no_difference [ -> { ChangeEvent.count }, -> { ChangeRequest.count } ] do
      update_change("export-csv", idea: "Second", headers: fish_token)
    end

    assert_response :unprocessable_content
    assert_equal [ "Idea is fixed once exploring starts; write in the thread instead" ], response.parsed_body.dig("error", "fields", "idea")
    assert_equal [ "First", "taken" ], [ change.reload.idea, request.reload.state ]
  end

  # export-csv in Exploring with the idea "First", its explore request taken
  # by Fish.
  def explored_by_fish
    change = @project.project_changes.create!(name: "export-csv", idea: "First")
    fish = create_agent(@project).user
    ChangeRequest.ask!(change:, kind: "explore", by: users(:one))
    [ change, ChangeRequest.take!(project: @project, agent: fish), fish ]
  end

  def entries = response.parsed_body["history"].map { |entry| entry.values_at("kind", "step", "state", "phase") + [ entry.dig("actor", "name") ] }

  test "edit while exploring: the new idea, the explore request cancelled by the member, and a waiting explore request" do
    change, request, fish = explored_by_fish
    session = change.agent_session_id

    update_change("export-csv", idea: "Second")

    assert_response :success
    assert_equal [ "Second", "exploring" ], response.parsed_body.values_at("idea", "phase")
    open = response.parsed_body["request"]
    assert_equal [ "explore", "waiting", "User One", true ], [ open["kind"], open["state"], open.dig("requested_by", "name"), open["restart"] ]
    assert_equal [ "Fish", true ], response.parsed_body["agent"].then { |agent| [ agent.dig("user", "name"), agent["on"] ] }
    assert_equal [ "cancelled", users(:one) ], [ request.reload.state, request.finished_by ]
    assert_equal [ fish, "Second" ], [ change.reload.agent, change.idea ]
    assert_not_equal session, change.agent_session_id

    get api_project_change_path(@project, "export-csv")
    assert_equal "Second", response.parsed_body["idea"]
  end

  test "restart in the history: the member's restart, the explore request cancelled by the member, and the member asking for exploring" do
    explored_by_fish

    update_change("export-csv", idea: "Second")

    assert_equal [ [ "request", "explore", "asked", nil, "User One" ], [ "request", "explore", "taken", nil, "Fish" ],
      [ "phase", nil, nil, "exploring", "Fish" ], [ "restart", nil, nil, nil, "User One" ],
      [ "request", "explore", "cancelled", nil, "User One" ], [ "request", "explore", "asked", nil, "User One" ] ], entries
  end

  test "edit while exploring, cleared, or with the phase it is in and the agent it has: each restarts" do
    change, _, fish = explored_by_fish

    update_change("export-csv", idea: nil)
    assert_response :success
    assert_nil change.reload.idea

    update_change("export-csv", idea: "Third", phase: "exploring", agent: fish.id)
    assert_response :success
    assert_equal "Third", change.reload.idea
    assert_equal 2, change.events.where(kind: "restart").count
  end

  test "same idea: unchanged, the explore request stays taken by Fish, and nothing is added to the history" do
    change, request, fish = explored_by_fish

    assert_no_difference [ -> { ChangeEvent.count }, -> { ChangeRequest.count } ] do
      update_change("export-csv", idea: "First")
    end

    assert_response :success
    assert_equal [ "taken", fish ], [ request.reload.state, request.taken_by ]
    assert_equal "First", change.reload.idea
  end

  test "idea and phase together, or idea and another agent: 422 on the idea, and the idea, phase, agent and request unchanged" do
    change, request, fish = explored_by_fish
    heron = create_agent(@project, name: "Heron").user

    [ { phase: "proposed" }, { phase: "idea" }, { phase: "done" }, { agent: heron.id }, { agent: nil }, { effort: "high" } ].each do |other|
      assert_no_difference [ -> { ChangeEvent.count }, -> { ChangeRequest.count } ] do
        update_change("export-csv", idea: "Second", **other)
      end
      assert_response :unprocessable_content
      assert response.parsed_body.dig("error", "fields", "idea").present?, other.inspect
    end
    assert_equal [ "First", "exploring", fish, "taken", nil ], [ change.reload.idea, change.phase, change.agent, request.reload.state, change.effort ]
  end

  test "fixed once proposed: 422 on the idea, and the idea unchanged" do
    change = @project.project_changes.create!(name: "export-csv", idea: "First")
    change.update_columns(phase: "proposed", position: nil)

    assert_no_difference -> { ChangeRequest.count } do
      update_change("export-csv", idea: "Second")
    end

    assert_response :unprocessable_content
    assert response.parsed_body.dig("error", "fields", "idea").present?
    assert_equal "First", change.reload.idea
  end

  test "edit while exploring with no agent: restarted, and the explore request in the shared pool" do
    change = @project.project_changes.create!(name: "export-csv", idea: "First")
    change.update_columns(phase: "exploring", position: nil)

    update_change("export-csv", idea: "Second")

    assert_response :success
    assert_equal [ "explore", "waiting", true ], response.parsed_body["request"].values_at("kind", "state", "restart")
    assert_nil response.parsed_body["agent"]
  end

  # Effort

  def agent_headers = bearer(issue_agent_token(create_agent(@project), issuer: users(:one)))

  test "create with an effort, or without one for Auto: in the response, in lists and when opened" do
    post api_project_changes_path(@project), params: { name: "add-tags", effort: "high" }, as: :json
    assert_response :created
    assert_equal "high", response.parsed_body["effort"]

    post api_project_changes_path(@project), params: { name: "export-csv" }, as: :json
    assert_response :created
    assert_nil response.parsed_body.fetch("effort")

    get api_project_changes_path(@project)
    assert_equal({ "add-tags" => "high", "export-csv" => nil }, response.parsed_body.to_h { |change| change.fetch_values("name", "effort") })
    get api_project_change_path(@project, "add-tags")
    assert_equal "high", response.parsed_body["effort"]
  end

  test "set the effort and put it back to Auto: the phase, agent and request unchanged, and nothing in the history" do
    change, request, fish = explored_by_fish

    assert_no_difference -> { ChangeEvent.count } do
      update_change("export-csv", effort: "xhigh")
      assert_response :success
      assert_equal [ "xhigh", nil ], [ response.parsed_body["effort"], response.parsed_body["request"].fetch("effort") ]
      assert_equal [ "xhigh", "exploring", fish, "taken" ], [ change.reload.effort, change.phase, change.agent, request.reload.state ]

      update_change("export-csv", effort: nil)
      assert_response :success
      assert_nil change.reload.effort
    end
  end

  test "an effort that is no level: 422 on the effort, creating and updating, and nothing changes" do
    change = create_change("export-csv")
    change.update!(effort: "low")

    [ "extreme", "", 3, true, false, [ "high" ], { level: "high" } ].each do |effort|
      update_change("export-csv", effort:)
      assert_response :unprocessable_content
      assert_equal [ "Effort must be low, medium, high, xhigh or max, or null for Auto" ], response.parsed_body.dig("error", "fields", "effort"), effort.inspect

      assert_no_difference -> { Change.count } do
        post api_project_changes_path(@project), params: { name: "add-tags", effort: }, as: :json
      end
      assert_response :unprocessable_content
      assert response.parsed_body.dig("error", "fields", "effort").present?, effort.inspect
    end
    assert_equal "low", change.reload.effort
  end

  test "effort of an archived change: 422, and unchanged" do
    change = create_change("fix-login")
    change.archive!

    update_change(change.id, effort: "high")

    assert_response :unprocessable_content
    assert_nil change.reload.effort
  end

  test "an agent sets the effort or creates a change with one: 422 on the effort, and nothing changes" do
    change = create_change("export-csv")
    headers = agent_headers

    update_change("export-csv", effort: "max", phase: "exploring", headers:)
    assert_response :unprocessable_content
    assert response.parsed_body.dig("error", "fields", "effort").present?
    assert_equal [ nil, "idea" ], [ change.reload.effort, change.phase ]

    assert_no_difference -> { Change.count } do
      post api_project_changes_path(@project), params: { name: "fix-login", effort: "high" }, headers:, as: :json
    end
    assert_response :unprocessable_content
    assert response.parsed_body.dig("error", "fields", "effort").present?

    post api_project_changes_path(@project), params: { name: "fix-login", effort: nil }, headers:, as: :json
    assert_response :created
  end

  test "an agent sends the effort the change has: no change, and the phase moves" do
    change = create_change("export-csv")
    change.update!(effort: "high")

    update_change("export-csv", phase: "exploring", effort: "high", headers: agent_headers)

    assert_response :success
    assert_equal [ "exploring", "high" ], [ change.reload.phase, change.effort ]
  end

  test "agent moves the phase: the change is in Exploring, with the agent in its history" do
    create_change("export-csv")
    fish = create_agent(@project)

    update_change("export-csv", phase: "exploring", headers: bearer(issue_agent_token(fish, issuer: users(:one))))

    assert_response :success
    assert_equal "exploring", response.parsed_body["phase"]
    assert_equal [ [ "phase", "Fish", "exploring" ] ], history
    assert response.parsed_body["history"].first.dig("actor", "agent")
    assert response.parsed_body["history"].first["created_at"].present?
  end

  test "the idea and the phase in one request: the idea is taken as exploring starts" do
    create_change("export-csv")

    update_change("export-csv", idea: "Last word", phase: "exploring")

    assert_response :success
    assert_equal [ "Last word", "exploring" ], response.parsed_body.values_at("idea", "phase")
  end

  test "back to an earlier phase, and the same phase records nothing" do
    change = create_change("export-csv")
    change.update!(phase: "proposed")

    update_change(change.id, phase: "proposed")
    assert_equal [ "proposed", [] ], response.parsed_body.values_at("phase", "history")

    update_change(change.id, phase: "exploring")
    assert_response :success
    assert_equal [ [ "phase", "User One", "exploring" ] ], history
  end

  test "Done, an unknown phase or no phase cannot be chosen: 422 on the phase, unchanged" do
    change = create_change("export-csv")

    [ "done", "review", nil, 3 ].each do |phase|
      update_change("export-csv", phase:)
      assert_response :unprocessable_content
      assert response.parsed_body.dig("error", "fields", "phase").present?, phase.inspect
    end
    assert_equal [ "idea", 0 ], [ change.reload.phase, change.events.count ]
  end

  test "an archived change cannot be moved or edited: 422, phase unchanged" do
    change = create_change("fix-login").tap(&:archive!)

    update_change(change.id, phase: "exploring")
    assert_response :unprocessable_content
    assert response.parsed_body.dig("error", "fields", "base").present?
    update_change(change.id, idea: "Late")
    assert_response :unprocessable_content
    assert_equal [ "idea", nil, 0 ], [ change.reload.phase, change.idea, change.events.count ]

    update_change("fix-login", phase: "exploring")
    assert_response :not_found
  end

  test "a change of another project, or an archived project: 404" do
    foreign = create_change("theirs", project: projects(:side))

    update_change(foreign.id, phase: "exploring")
    assert_response :not_found
    assert_equal "idea", foreign.reload.phase
  end

  # Phase, waiting and history when listed and opened

  test "phase and waiting in the list: Exploring and waiting for Fish's answer" do
    export = create_change("export-csv")
    login = create_change("fix-login")
    fish = create_agent(@project).user
    export.move_to!("exploring", by: fish)
    export.comments.create!(author: fish, body: "Should archived tasks go into the file?")

    get api_project_changes_path(@project)

    listed = response.parsed_body.index_by { |change| change["name"] }
    assert_equal [ "exploring", true ], listed["export-csv"].values_at("phase", "waiting_for_people")
    assert_equal [ "idea", false ], listed["fix-login"].values_at("phase", "waiting_for_people")
    assert response.parsed_body.none? { |change| change.key?("idea") || change.key?("history") }

    login.comments.create!(author: fish, body: "?")
    login.archive!
    get api_project_changes_path(@project, view: "archived")
    assert_equal [ "fix-login", false ], response.parsed_body.first.values_at("name", "waiting_for_people")
  end

  test "idea, phase and history: opening a change returns them, and answering ends the wait" do
    @project.project_changes.create!(name: "export-csv", idea: "CSV for reports")
    fish = create_agent(@project).user
    change = @project.project_changes.find_by!(name: "export-csv")
    change.move_to!("exploring", by: fish)
    change.comments.create!(author: fish, body: "Archived tasks too?")

    get api_project_change_path(@project, "export-csv")
    assert_equal [ "CSV for reports", "exploring", true ], response.parsed_body.values_at("idea", "phase", "waiting_for_people")
    assert_equal [ [ "phase", "Fish", "exploring" ] ], history

    change.comments.create!(author: users(:one), body: "No.")
    get api_project_change_path(@project, "export-csv")
    assert_equal false, response.parsed_body["waiting_for_people"]
  end

  # Open request and agent of a change (spec change-requests)

  test "taken request in the list: the explore request, taken by Fish, with its times, and Fish on the change" do
    change = create_change("export-csv")
    fish = create_agent(@project).user
    ChangeRequest.ask!(change:, kind: "explore", by: users(:one))
    ChangeRequest.take!(project: @project, agent: fish)

    get api_project_changes_path(@project)

    listed = response.parsed_body.sole
    request = listed["request"]
    assert_equal [ "explore", "taken", "User One", "Fish", nil ], [ request["kind"], request["state"], request.dig("requested_by", "name"), request.dig("taken_by", "name"), request["finished_by"] ]
    assert request["created_at"].present? && request["taken_at"].present?
    assert_equal({ "id" => change.id, "name" => "export-csv", "phase" => "exploring" }, request["change"])
    assert_equal [ "Fish", true, nil ], listed["agent"].then { |agent| [ agent.dig("user", "name"), agent["on"], agent["blocked_at"] ] }
    assert listed.dig("agent", "since").present?
  end

  test "no open request: null; picked agent: not yet on the change" do
    login = create_change("fix-login")
    ChangeRequest.ask!(change: login, kind: "explore", by: users(:one)).cancel!(by: users(:one))
    fish = create_agent(@project).user
    @project.project_changes.create!(name: "add-tags", agent: fish)

    get api_project_change_path(@project, "fix-login")
    assert_equal [ nil, nil ], response.parsed_body.values_at("request", "agent")

    get api_project_change_path(@project, "add-tags")
    assert_equal [ "Fish", false, nil ], response.parsed_body["agent"].then { |agent| [ agent.dig("user", "name"), agent["on"], agent["since"] ] }
  end

  test "a request from start to end: asked, taken, the move to Exploring and done, in order" do
    change = create_change("export-csv")
    fish = create_agent(@project).user
    travel_to(Time.zone.parse("2026-11-18 14:00")) { ChangeRequest.ask!(change:, kind: "explore", by: users(:one)) }
    request = travel_to(Time.zone.parse("2026-11-18 14:05")) { ChangeRequest.take!(project: @project, agent: fish) }
    travel_to(Time.zone.parse("2026-11-18 15:00")) { request.finish!(by: fish, outcome: "done", comment: "Questions") }

    get api_project_change_path(@project, "export-csv")

    entries = response.parsed_body["history"].map { |entry| entry.values_at("kind", "step", "state", "phase") + [ entry.dig("actor", "name") ] }
    assert_equal [ [ "request", "explore", "asked", nil, "User One" ], [ "request", "explore", "taken", nil, "Fish" ],
      [ "phase", nil, nil, "exploring", "Fish" ], [ "request", "explore", "done", nil, "Fish" ] ], entries
  end

  test "Done while every card of a change in Implementing is in the done column, and out of Done when one leaves it" do
    change = create_change("add-labels")
    cards = 4.times.map { |i| create_task("Card #{i}", change:, status: i.zero? ? statuses(:goal_work) : statuses(:goal_done)) }
    change.move_to!("implementing", by: users(:one))

    get api_project_change_path(@project, "add-labels")
    assert_equal "implementing", response.parsed_body["phase"]

    cards.first.update!(status: statuses(:goal_done))
    get api_project_change_path(@project, "add-labels")
    assert_equal "done", response.parsed_body["phase"]
    get api_project_changes_path(@project)
    assert_equal "done", response.parsed_body.first["phase"]
    get api_project_board_path(@project)
    assert_equal "done", response.parsed_body["changes"].first["phase"]

    cards.last.update!(status: statuses(:goal_todo))
    get api_project_changes_path(@project)
    assert_equal "implementing", response.parsed_body.first["phase"]
    assert_equal [ "implementing" ], change.events.map(&:phase)
  end

  test "files are listed with their paths and lengths, without their text" do
    Change::Import.new(project: @project, user: users(:one), name: "export-csv",
      artifacts: { "tasks" => TEXT, "proposal" => "# Proposal ✓", "specs" => { "export" => "## ADDED" } }).run!

    get api_project_change_path(@project, "export-csv")

    assert_equal [ { "path" => "proposal.md", "length" => 12 }, { "path" => "specs/export/spec.md", "length" => 8 } ], response.parsed_body["files"]
    assert_not_includes response.body, "# Proposal"
    assert_equal [ [ "import", "User One", nil ] ], history
    assert_equal %w[proposal.md specs/export/spec.md tasks.md], response.parsed_body["history"].first["paths"]
  end

  test "the changes list and the board take the same number of queries for one change and for five, workspaces, merges and contexts included" do
    fish = create_agent(@project).user
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    count_queries = lambda do |path|
      queries = 0
      callback = ->(*, payload) { queries += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get path }
      queries
    end
    add_change = lambda do |name|
      change = create_change(name)
      create_task("Card", change:)
      change.comments.create!(author: fish, body: "?")
      agent = create_agent(@project, name: "Agent #{name}").user
      ChangeRequest.ask!(change:, kind: "explore", by: users(:one))
      change.update!(agent:)
      ChangeRequest.take!(project: @project, agent:).add_output!(stream: "aaaaaaaa-1111-4111-8111-111111111111", lines: [],
        readings: [ { seq: 1, read_at: Time.current, provider: "anthropic", model: "claude-opus-5-5", effort: nil, tokens: 1_000, window: 1_000_000 } ])
      Workspace.create!(change:, runner: laptop, path: "/w/#{name}", branch: name, base_branch: "main")
      AgentLease.lease!(agent: agent.agent, runner: laptop, cloned_project_ids: [])
      2.times { change.merges.create!(strategy: "squash", target_branch: "main", requested_by: users(:two), state: "cancelled") }
    end

    add_change.("change-0")
    one = [ count_queries.(api_project_changes_path(@project)), count_queries.(api_project_board_path(@project)) ]
    4.times { |i| add_change.("change-#{i + 1}") }
    five = [ count_queries.(api_project_changes_path(@project)), count_queries.(api_project_board_path(@project)) ]

    assert_equal one, five
    assert_equal 5, response.parsed_body["changes"].count { |change| change["request"] && change["agent"] && change["workspace"] && change["merge"] }
    assert_equal 5, response.parsed_body["changes"].count { |change| change.dig("agent", "missing_clone", "runner") == "laptop" }
    assert_equal 5, response.parsed_body["changes"].count { |change| change.dig("agent", "context", "tokens") == 1_000 }
  end

  # Agent without a clone (spec change-requests;
  # agents-can-switch-between-changes design.md, decision 10)

  test "on a change without a clone: opening sync-docs and the list name laptop, and every other change null" do
    ops = Project.create!(title: "Ops", short_name: "OPS", owner: users(:one))
    fish = create_agent(@project, name: "Fish").tap { |agent| ops.memberships.create!(user: agent.user) }
    heron = create_agent(@project, name: "Heron")
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    sync = create_change("sync-docs").tap { |change| change.update!(agent: fish.user, agent_taken_at: Time.current) }
    create_change("add-docs").update!(agent: heron.user)
    create_change("fix-login")
    AgentLease.lease!(agent: fish, runner: laptop, cloned_project_ids: [ ops.id ])
    AgentLease.lease!(agent: heron, runner: laptop)

    get api_project_change_path(@project, sync)

    assert_response :success
    assert_equal({ "runner" => "laptop" }, response.parsed_body.dig("agent", "missing_clone"))
    get api_project_changes_path(@project)
    assert_equal({ "sync-docs" => { "runner" => "laptop" }, "add-docs" => nil, "fix-login" => nil },
      response.parsed_body.to_h { |change| [ change["name"], change["agent"]&.fetch("missing_clone") ] })
  end

  test "picked agent: add-docs misses a clone on laptop, until laptop names a clone of GOAL, and not once Fish's lease ended" do
    fish = create_agent(@project, name: "Fish")
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    create_change("add-docs").update!(agent: fish.user)
    AgentLease.lease!(agent: fish, runner: laptop, cloned_project_ids: [])

    get api_project_change_path(@project, "add-docs")
    assert_equal [ false, { "runner" => "laptop" } ], response.parsed_body["agent"].values_at("on", "missing_clone")

    lease = AgentLease.lease!(agent: fish, runner: laptop, cloned_project_ids: [ @project.id ])
    get api_project_changes_path(@project)
    assert_nil response.parsed_body.sole.dig("agent", "missing_clone")

    lease.end!
    AgentLease.create!(agent: fish.user, runner: laptop, cloned_project_ids: [], renewed_at: 6.minutes.ago)
    get api_project_change_path(@project, "add-docs")
    assert_nil response.parsed_body.dig("agent", "missing_clone")
  end

  # Base branch of a change, and its workspace

  test "created by a member: the base branch main, in the answer, the list and the change" do
    post api_project_changes_path(@project), params: { name: "export-csv" }, as: :json

    assert_equal [ "main", nil ], response.parsed_body.values_at("base_branch", "workspace")
    get api_project_changes_path(@project)
    assert_equal [ "main" ], response.parsed_body.map { |change| change["base_branch"] }
    get api_project_change_path(@project, "export-csv")
    assert_equal [ "main", nil ], response.parsed_body.values_at("base_branch", "workspace")
  end

  test "another branch given: the change has the base branch main" do
    post api_project_changes_path(@project), params: { name: "fix-login", base_branch: "release/2.0" }, as: :json
    assert_response :created
    assert_equal "main", @project.project_changes.find_by!(name: "fix-login").base_branch

    patch api_project_change_path(@project, "fix-login"), params: { base_branch: "release/2.0" }, as: :json
    assert_response :success
    assert_equal "main", @project.project_changes.find_by!(name: "fix-login").base_branch
  end

  test "created by an import: the base branch main, whatever the import says" do
    post api_project_openspec_changes_path(@project), params: { name: "add-tags", base_branch: "release/2.0", artifacts: { tasks: TEXT } }, as: :json

    assert_response :success
    assert_equal "main", @project.project_changes.find_by!(name: "add-tags").base_branch
  end

  test "open a change with a workspace: its runner, path, branch, base branch, state and latest checkpoint" do
    change = create_change("export-csv")
    laptop = Runner.issue(user: users(:two), name: "laptop").tap(&:save!)
    workspace = Workspace.create!(change:, runner: laptop, path: "/home/bob/goalner/workspaces/GOAL/export-csv", branch: "export-csv", base_branch: "main")
    workspace.checkpoint!(head_commit: "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678", uncommitted: true)

    get api_project_change_path(@project, change)

    shown = response.parsed_body["workspace"]
    assert_equal [ "laptop", "/home/bob/goalner/workspaces/GOAL/export-csv", "export-csv", "main", "active" ],
      [ shown.dig("runner", "name"), *shown.values_at("path", "branch", "base_branch", "state") ]
    assert_equal [ "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678", true ], shown["checkpoint"].values_at("head_commit", "uncommitted")
    assert_equal workspace.reload.checkpoint_at.as_json, shown.dig("checkpoint", "at")
    get api_project_changes_path(@project)
    assert_equal "laptop", response.parsed_body.sole.dig("workspace", "runner", "name")
  end

  test "no workspace: a change in Idea shows null" do
    create_change("add-tags")

    get api_project_change_path(@project, "add-tags")

    assert_nil response.parsed_body["workspace"]
  end

  # Session in change responses (spec agent-workspaces; show-session-id)

  # A change that agent took the explore request of.
  def taken_change(name, agent)
    create_change(name).tap do |change|
      ChangeRequest.ask!(change:, kind: "explore", by: users(:one))
      change.update!(agent:)
      ChangeRequest.take!(project: @project, agent:)
    end
  end

  test "agent on the change: export-csv names Fish's session when opened and in the list, also for an API token" do
    fish = create_agent(@project, name: "Fish").user
    session = taken_change("export-csv", fish).reload.agent_session_id
    assert_match(/\A\h{8}-\h{4}-4\h{3}-\h{4}-\h{12}\z/, session)

    get api_project_change_path(@project, "export-csv")
    assert_equal [ "Fish", true, session ], response.parsed_body["agent"].then { |agent| [ agent.dig("user", "name"), agent["on"], agent["session_id"] ] }
    get api_project_changes_path(@project)
    assert_equal session, response.parsed_body.sole.dig("agent", "session_id")

    sign_out
    get api_project_change_path(@project, "export-csv"), headers: bearer("glnr_two_goal_read")
    assert_response :success
    assert_equal session, response.parsed_body.dig("agent", "session_id")
  end

  test "picked agent: add-tags names Fish, not on the change, with the session null" do
    create_change("add-tags").update!(agent: create_agent(@project, name: "Fish").user)

    get api_project_change_path(@project, "add-tags")

    assert_equal [ false, nil ], response.parsed_body["agent"].values_at("on", "session_id")
    assert response.parsed_body["agent"].key?("session_id")
  end

  test "after a release: export-csv has no agent, and names no session" do
    change = taken_change("export-csv", create_agent(@project, name: "Fish").user)

    post api_project_change_agent_release_path(@project, change), as: :json
    assert_response :success
    get api_project_change_path(@project, "export-csv")

    assert_nil response.parsed_body["agent"]
    assert_nil change.reload.agent_session_id
  end

  # Merge in change responses (spec change-merges), and merges in the change
  # history

  MERGED = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678".freeze

  # A change whose specs are archived and whose workspace is on laptop.
  def ready_to_merge(name = "export-csv")
    @laptop ||= Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    create_change(name).tap do |change|
      Workspace.create!(change:, runner: @laptop, path: "/w/#{name}", branch: name, base_branch: "main")
      archive_specs(change)
    end
  end

  def merge_of(change, by: users(:one), target_branch: "main", **outcome)
    merge = ChangeMerge.ask!(change:, strategy: "squash", target_branch:, by:)
    ChangeMerge.take!(runner: @laptop)
    merge.reload.finish!(**outcome)
  end

  test "failed merge: opening the change and the list show it as failed, with its target, reason, file and text" do
    change = ready_to_merge
    merge_of(change, target_branch: "release", outcome: "done", commit: MERGED)
    failed = merge_of(change, by: users(:two), outcome: "failed", reason: "conflict", files: [ "app/models/task.rb" ], detail: "a1b2c3d Change the task")
    change.archive!(by: users(:one))

    get api_project_change_path(@project, change)
    shown = response.parsed_body["merge"]
    get api_project_changes_path(@project, view: "archived")

    assert_equal shown, response.parsed_body.sole["merge"]
    assert_equal [ failed.id, "main", "squash", "failed", "User Two", nil ], [ *shown.values_at("id", "target_branch", "strategy", "state"), shown.dig("requested_by", "name"), shown["commit"] ]
    assert_equal({ "reason" => "conflict", "files" => [ "app/models/task.rb" ], "detail" => "a1b2c3d Change the task" }, shown["failure"])
    assert_equal failed.finished_at.as_json, shown["finished_at"]
  end

  test "waiting for the agent to resolve conflicts: the merge names the reply request, opened and in the list; one asked for by itself names none" do
    change = ready_to_merge
    failed = merge_of(change, outcome: "failed", reason: "conflict")
    get api_project_change_path(@project, change)
    assert_nil response.parsed_body["merge"].fetch("request_id")

    failed.resolve!(by: users(:one), comment: "Please resolve the conflicts.")

    get api_project_change_path(@project, change)
    assert_equal [ "waiting", change.reload.open_request.id ], response.parsed_body["merge"].values_at("state", "request_id")
    assert_equal response.parsed_body.dig("request", "id"), response.parsed_body.dig("merge", "request_id")
    get api_project_changes_path(@project)
    assert_equal change.open_request.id, response.parsed_body.sole.dig("merge", "request_id")
  end

  test "never merged: null, when opened and in the list" do
    create_change("add-tags")

    get api_project_change_path(@project, "add-tags")
    assert response.parsed_body.key?("merge")
    assert_nil response.parsed_body["merge"]
    get api_project_changes_path(@project)
    assert_nil response.parsed_body.sole.fetch("merge")
  end

  test "opening says whether the specs are archived and something is left to merge, and the lists do not" do
    states = lambda do |change|
      get api_project_change_path(@project, change)
      response.parsed_body.values_at("specs_archived", "left_to_merge", "archived_at", "phase")
    end
    never = create_change("add-tags")
    change = ready_to_merge
    change.update!(phase: "implementing")
    create_task("Card", change:, status: statuses(:goal_done))

    assert_equal [ false, false, nil, "idea" ], states.(never)
    assert_equal [ true, true, nil, "done" ], states.(change)
    merge_of(change, outcome: "failed", reason: "conflict")
    assert_equal [ true, true, nil, "done" ], states.(change)
    merge_of(change, outcome: "done", commit: MERGED)
    assert_equal [ true, false, nil, "done" ], states.(change)
    get api_project_changes_path(@project)
    assert response.parsed_body.none? { |each| each.key?("specs_archived") || each.key?("left_to_merge") }
  end

  test "reopened: the history lists the member reopening it, and the workspace is active" do
    change = ready_to_merge
    change.archive!(by: users(:one))
    change.workspace.mark!("removed")
    change.reopen!(by: users(:two))

    get api_project_change_path(@project, "export-csv")

    assert_equal [ "reopen", "User Two" ], response.parsed_body["history"].last.then { |entry| [ entry["kind"], entry.dig("actor", "name") ] }
    assert_equal [ "active", "laptop" ], [ response.parsed_body.dig("workspace", "state"), response.parsed_body.dig("workspace", "runner", "name") ]
  end

  def merge_lines
    get api_project_change_path(@project, @shown)
    response.parsed_body["history"].select { |entry| entry["kind"] == "merge" }
      .map { |entry| [ entry.dig("actor", "name"), entry["state"], *entry["merge"].values_at("target_branch", "strategy", "commit", "reason") ] }
  end

  test "merged: the history lists the member asking, and the merge as done with its commit, then a failed one with its reason" do
    @shown = ready_to_merge
    merge_of(@shown, target_branch: "release", outcome: "done", commit: MERGED)
    merge_of(@shown, by: users(:two), outcome: "failed", reason: "conflict")

    assert_equal [
      [ "User One", "asked", "release", "squash", nil, nil ], [ "User One", "done", "release", "squash", MERGED, nil ],
      [ "User Two", "asked", "main", "squash", nil, nil ], [ "User Two", "failed", "main", "squash", nil, "conflict" ]
    ], merge_lines
  end

  # A merge asked for together with its archive request, before archiving and
  # merging were separate steps (change-final-step-buttons design.md,
  # decision 2), is built as it was then.
  test "cancelled with its archive request: the history lists Fish failing the request, then the merge as cancelled by Fish" do
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    @shown = create_change("export-csv")
    Workspace.create!(change: @shown, runner: laptop, path: "/w/export-csv", branch: "export-csv", base_branch: "main")
    fish = create_agent(@project, name: "Fish").user
    request = ChangeRequest.ask!(change: @shown, kind: "archive", by: users(:one))
    @shown.merges.create!(strategy: "rebase", target_branch: "main", requested_by: users(:one), change_request: request)
    ChangeRequest.take!(project: @project, agent: fish, runner: laptop).finish!(by: fish, outcome: "failed", comment: "The specs do not validate.")

    assert_equal [ [ "User One", "asked", "main", "rebase", nil, nil ], [ "Fish", "cancelled", "main", "rebase", nil, nil ] ], merge_lines
    assert_equal [ [ "request", "asked" ], [ "merge", "asked" ], [ "request", "taken" ], [ "request", "failed" ], [ "merge", "cancelled" ] ],
      response.parsed_body["history"].map { |entry| entry.values_at("kind", "state") }
  end

  # Context of a change (spec context-usage; context-window-tracking
  # design.md, decision 6)

  def add_reading(request, seq, tokens:, window: 1_000_000, at: Time.current)
    request.add_output!(stream: "aaaaaaaa-1111-4111-8111-111111111111", lines: [],
      readings: [ { seq:, read_at: at, provider: "anthropic", model: "claude-opus-5-5", effort: nil, tokens:, window: } ])
  end

  def context_of(name)
    get api_project_change_path(@project, name)
    response.parsed_body.dig("agent", "context")
  end

  def listed_context(name)
    get api_project_changes_path(@project)
    response.parsed_body.find { |change| change["name"] == name }.dig("agent", "context")
  end

  test "agent at work: the agent carries its latest reading, in the list and when the change is opened" do
    change = create_change("export-csv")
    fish = create_agent(@project).user
    ChangeRequest.ask!(change:, kind: "implement", by: users(:one))
    request = ChangeRequest.take!(project: @project, agent: fish)
    add_reading(request, 1, tokens: 400_000, at: 2.minutes.ago)
    add_reading(request, 2, tokens: 412_000, at: 1.minute.ago)

    expected = { "provider" => "anthropic", "model" => "claude-opus-5-5", "effort" => nil, "tokens" => 412_000, "window" => 1_000_000 }
    assert_equal expected, context_of("export-csv").except("read_at")
    assert_equal expected, listed_context("export-csv").except("read_at")
    assert_equal 1.minute.ago.change(usec: 0), Time.zone.parse(context_of("export-csv")["read_at"]).change(usec: 0)
  end

  test "readings of the stint's earlier requests count, and a picked agent or a change without readings has none" do
    change = create_change("export-csv")
    fish = create_agent(@project).user
    ChangeRequest.ask!(change:, kind: "explore", by: users(:one))
    explore = ChangeRequest.take!(project: @project, agent: fish)
    add_reading(explore, 1, tokens: 96_400)
    explore.finish!(by: fish, outcome: "done", comment: "Questions")
    @project.project_changes.create!(name: "add-tags", agent: fish)
    create_change("fix-login")

    assert_equal 96_400, context_of("export-csv")["tokens"]
    assert_nil context_of("add-tags")
    assert_equal false, response.parsed_body.dig("agent", "on")
    get api_project_change_path(@project, "fix-login")
    assert_nil response.parsed_body["agent"]
  end

  test "released: the change has no current context, and the readings are still kept" do
    change = create_change("export-csv")
    fish = create_agent(@project).user
    ChangeRequest.ask!(change:, kind: "implement", by: users(:one))
    add_reading(ChangeRequest.take!(project: @project, agent: fish), 1, tokens: 412_000)

    change.release_agent!(by: users(:one))

    get api_project_change_path(@project, "export-csv")
    assert_nil response.parsed_body["agent"]
    assert_equal 1, ContextReading.where(change:).count
  end

  test "new stint: after a restart of exploring, no current context until a reading of the new request arrives" do
    change = @project.project_changes.create!(name: "export-csv", idea: "First")
    fish = create_agent(@project).user
    ChangeRequest.ask!(change:, kind: "explore", by: users(:one))
    add_reading(ChangeRequest.take!(project: @project, agent: fish), 1, tokens: 96_400)

    travel 1.second do
      change.restart_exploring!(idea: "Second", by: users(:one))
      assert_equal [ "Fish", true, nil ], context_of("export-csv").then { [ response.parsed_body.dig("agent", "user", "name"), response.parsed_body.dig("agent", "on"), it ] }

      add_reading(ChangeRequest.take!(project: @project, agent: fish), 1, tokens: 30_000)
      assert_equal 30_000, context_of("export-csv")["tokens"]
    end
  end

  test "history: a finished request carries its last reading, other entries and requests without readings carry none" do
    change = create_change("export-csv")
    fish = create_agent(@project).user
    ChangeRequest.ask!(change:, kind: "explore", by: users(:one))
    explore = ChangeRequest.take!(project: @project, agent: fish)
    add_reading(explore, 1, tokens: 90_000, at: 2.minutes.ago)
    add_reading(explore, 2, tokens: 96_400, at: 1.minute.ago)
    explore.finish!(by: fish, outcome: "done", comment: "Questions")
    ChangeRequest.ask!(change:, kind: "propose", by: users(:one))
    ChangeRequest.take!(project: @project, agent: fish).finish!(by: fish, outcome: "failed", comment: "Blocked")

    get api_project_change_path(@project, "export-csv")

    entries = response.parsed_body["history"].map { |entry| [ entry["kind"], entry["step"], entry["state"], entry.dig("context", "tokens"), entry.dig("context", "window") ] }
    assert_equal [ [ "request", "explore", "asked", nil, nil ], [ "request", "explore", "taken", nil, nil ], [ "phase", nil, nil, nil, nil ],
      [ "request", "explore", "done", 96_400, 1_000_000 ], [ "request", "propose", "asked", nil, nil ], [ "request", "propose", "taken", nil, nil ],
      [ "request", "propose", "failed", nil, nil ] ], entries
    assert response.parsed_body["history"].all? { |entry| entry.key?("context") }
  end
end
