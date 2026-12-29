require_relative "support"
require "support/image_files"

# One example per documented operation (design.md, decision 3): the documented
# success request, made with an API token. Each test expects the operation's
# documented success status, and the hook checks the response against the
# document. two is a member of goal and owns its read-write token.
class OpenapiExamplesContract < OpenapiContractTest
  include ImageFiles

  TOKEN = "glnr_two_goal_read_write"
  OPENSPEC_TASKS = "## 1. Model\n\n- [x] 1.1 Add the table\n- [ ] 1.2 Add the model\n  - with validations\n\n## 2. API\n\n- [ ] 2.1 Add the routes\n"
  OPENSPEC_FILES = {
    proposal: "# Proposal\n\n## Why\n\nPeople want CSV.\n",
    design: "# Design\n\n| Option | Chosen |\n|---|---|\n",
    specs: { "export" => "## ADDED Requirements\n", "identity/user-auth" => "## MODIFIED Requirements\n" }
  }.freeze

  EXAMPLES = {
    "showProfile" => -> { get api_me_path, headers: token },
    "listProjects" => -> { get api_projects_path, headers: token },
    "createProject" => -> { post api_projects_path, params: { title: "New thing", short_name: "MNT" }, headers: token, as: :json },
    "listAgents" => -> do
      create_agent(@project, name: "Fish")
      get api_agents_path, headers: token
    end,
    "addAgentToProject" => -> do
      fish = create_agent(@project, name: "Fish")
      post api_project_agent_memberships_path(projects(:side)), params: { agent_id: fish.user_id }, headers: token, as: :json
    end,
    "showProject" => -> { get api_project_path(@project), headers: token },
    "showBoard" => -> { get api_project_board_path(@project), headers: token },
    "listColumns" => -> { get api_project_statuses_path(@project), headers: token },
    "listMembers" => -> { get api_project_members_path(@project), headers: token },

    "listTasks" => -> { get api_project_tasks_path(@project, view: "board", change_id: "add-labels"), headers: token },
    "createTask" => -> do
      post api_project_tasks_path(@project), params: { title: "From the API", important: true, assignee_id: users(:two).id, change_id: @change.id }, headers: token, as: :json
    end,
    "showTask" => -> { get api_project_task_path(@project, @task.key), headers: token },
    "updateTask" => -> { patch api_project_task_path(@project, @task), params: { title: "Renamed", deadline: 3.days.from_now.iso8601 }, headers: token, as: :json },
    "archiveTask" => -> { delete api_project_task_path(@project, @task), headers: token },
    "placeTask" => -> { put api_project_task_placement_path(@project, @task), params: { status_id: statuses(:goal_work).id, position: 0 }, headers: token, as: :json },
    "setTaskLabel" => -> { put api_project_task_label_path(@project, @task), params: { label_id: @label.id }, headers: token, as: :json },
    "removeTaskLabel" => -> { delete api_project_task_label_path(@project, @task), headers: token },
    "setTaskChange" => -> { put api_project_task_change_path(@project, @task), params: { change_id: @other_change.id }, headers: token, as: :json },
    "listSubtasks" => -> { get api_project_task_subtasks_path(@project, @task), headers: token },
    "createSubtask" => -> { post api_project_task_subtasks_path(@project, @task), params: { title: "A step" }, headers: token, as: :json },
    "completeSubtask" => -> { put api_project_task_completion_path(@project, @subtask), headers: token },
    "reopenSubtask" => -> { delete api_project_task_completion_path(@project, @subtask), headers: token },

    "listComments" => -> { get api_project_task_comments_path(@project, @task), headers: token },
    "createComment" => -> do
      post api_project_task_comments_path(@project, @task), params: { body: "See the screenshot", attachments: [ image_upload(format: "png") ] }, headers: token
      assert_equal 1, response.parsed_body["attachments"].size, "the multipart example uploads an attachment"
    end,
    "updateComment" => -> { patch api_comment_path(@comment), params: { body: "Edited **from the API**" }, headers: token, as: :json },
    "deleteComment" => -> { delete api_comment_path(@comment), headers: token },

    "listLabels" => -> { get api_project_labels_path(@project), headers: token },
    "createLabel" => -> { post api_project_labels_path(@project), params: { title: "frontend" }, headers: token, as: :json },

    "listChanges" => -> { get api_project_changes_path(@project, view: "archived"), headers: token },
    "createChange" => -> do
      post api_project_changes_path(@project), params: { name: "fix-login", idea: "Signing in fails **after** a password reset." }, headers: token, as: :json
    end,
    "showChange" => -> do
      Change::Import.new(project: @project, user: users(:two), name: "add-labels", artifacts: { "tasks" => OPENSPEC_TASKS, **OPENSPEC_FILES.stringify_keys }).run!
      @change.comments.create!(author: users(:one), body: "Go ahead")
      get api_project_change_path(@project, "add-labels"), headers: token
    end,
    "updateChange" => -> do
      @change.update!(idea: "Labels for tasks")
      patch api_project_change_path(@project, "add-labels"), params: { phase: "exploring" }, headers: token, as: :json
      assert_equal [ "exploring", "Labels for tasks" ], response.parsed_body.values_at("phase", "idea")
    end,
    "showChangeFile" => -> do
      Change::Import.new(project: @project, user: users(:two), name: "add-labels", artifacts: { "tasks" => OPENSPEC_TASKS, **OPENSPEC_FILES.stringify_keys }).run!
      get api_project_change_file_path(@project, "add-labels", path: "specs/identity/user-auth/spec.md"), headers: token
    end,
    "listChangeComments" => -> do
      agent = create_agent(@project, name: "Fish")
      @change.comments.create!(author: agent.user, body: "Should labels have **colours**?")
      @change.comments.create!(author: users(:one), body: "Not yet.")
      get api_project_change_comments_path(@project, "add-labels"), headers: token
    end,
    "createChangeComment" => -> do
      post api_project_change_comments_path(@project, "add-labels"), params: { body: "Which colours?" }, headers: token, as: :json
    end,
    "archiveChange" => -> { post api_project_change_archival_path(@project, @change.id), headers: token },
    "createRequest" => -> do
      post api_project_change_requests_path(@project, "add-labels"), params: { kind: "explore", comment: "Start with the **API**." }, headers: token, as: :json
    end,
    "claimRequest" => -> do
      ChangeRequest.ask!(change: @change, kind: "explore", by: users(:one))
      post claim_api_project_requests_path(@project), headers: fish_token, as: :json
      assert_equal "taken", response.parsed_body.dig("request", "state")
    end,
    "finishRequest" => -> do
      ChangeRequest.ask!(change: @change, kind: "explore", by: users(:one))
      request = ChangeRequest.take!(project: @project, agent: fish.user)
      post finish_api_project_request_path(@project, request), params: { outcome: "done", comment: "Should labels have **colours**?" }, headers: fish_token, as: :json
    end,
    "cancelRequest" => -> do
      request = ChangeRequest.ask!(change: @change, kind: "explore", by: users(:one))
      post cancellation_api_project_request_path(@project, request), headers: token
    end,
    "releaseChangeAgent" => -> do
      ChangeRequest.ask!(change: @change, kind: "explore", by: users(:one))
      ChangeRequest.take!(project: @project, agent: fish.user)
      post api_project_change_agent_release_path(@project, "add-labels"), headers: token
      assert_equal "release", response.parsed_body["history"].last["kind"]
    end,
    "reportContextFull" => -> do
      ChangeRequest.ask!(change: @change, kind: "explore", by: users(:one))
      ChangeRequest.take!(project: @project, agent: fish.user)
      post context_full_api_project_requests_path(@project), headers: fish_token
      assert_equal true, response.parsed_body["blocked"]
    end,
    "listChangeTasks" => -> { get api_project_change_tasks_path(@project, "add-labels"), headers: token },

    "importOpenspecChange" => -> do
      post api_project_openspec_changes_path(@project), params: { name: "export-csv", artifacts: { tasks: OPENSPEC_TASKS, **OPENSPEC_FILES } }, headers: token, as: :json
      assert_equal %w[proposal.md design.md specs/export/spec.md specs/identity/user-auth/spec.md], response.parsed_body["files"].map { |file| file["path"] }
    end,

    "downloadFile" => -> { get file_path(@attachment.signed_id), headers: token },
    "downloadFilePreview" => -> { get file_path(@attachment.signed_id, variant: "preview"), headers: token }
  }.freeze

  setup do
    @project = projects(:goal)
    users(:two).send(:attach_default_avatar)
    @label = @project.labels.create!(title: "backend")
    @change = @project.project_changes.create!(name: "add-labels")
    @other_change = @project.project_changes.create!(name: "fix-login-flow")
    @project.project_changes.create!(name: "dropped").archive!
    @task = @project.tasks.create!(title: "Documented", description: "**Markdown**", creator: users(:two), assignee: users(:one),
      status: statuses(:goal_todo), label: @label, change: @change, deadline: 2.days.from_now, important: true)
    @subtask = @project.tasks.create!(title: "Step one", creator: users(:two), parent: @task)
    @task.comments.create!(author: users(:one), body: "A comment")
    @comment = @task.comments.create!(author: users(:two), body: "Mine")
    with_file = @task.comments.new(author: users(:one), body: "A screenshot")
    with_file.attach_uploads([ image_upload(format: "png") ])
    with_file.save!
    @attachment = with_file.attachments.first.blob
  end

  # The view agents find their work with (spec tasks, "Tasks assigned to the
  # requester"), made with an agent's token.
  test "listTasks, assigned to the token's owner" do
    agent = create_agent(@project, name: "Fish")
    @project.tasks.create!(title: "Fish's task", creator: users(:two), assignee: agent.user, status: statuses(:goal_work))
    @project.tasks.create!(title: "Fish's subtask", creator: agent.user, assignee: agent.user, parent: @task)

    get api_project_tasks_path(@project, view: "assigned"), headers: bearer(issue_agent_token(agent, issuer: users(:two), channels: %w[api]))

    assert_response :success
    assert_equal [ "Fish's subtask", "Fish's task" ], response.parsed_body.map { |card| card["title"] }
  end

  test "showProfile and listMembers with an agent's token" do
    agent = create_agent(@project, name: "Fish")
    headers = bearer(issue_agent_token(agent, issuer: users(:two), access: :read))

    get api_me_path, headers: headers
    assert_response :success
    assert response.parsed_body["agent"]

    get api_project_members_path(@project), headers: headers
    assert_response :success
    assert_includes response.parsed_body.map { |member| member.values_at("name", "agent") }, [ "Fish", true ]
  end

  # Task requests take keys as well as ids (spec tasks, "Name a task by id
  # or key in every task request").
  test "completeSubtask and placeTask by key" do
    put api_project_task_completion_path(@project, @subtask.key), headers: token
    assert_response :success

    put api_project_task_placement_path(@project, @task.key), params: { status_id: statuses(:goal_work).id }, headers: token, as: :json
    assert_response :success
  end

  test "createChangeComment with an attachment, and listChanges with a change waiting for people" do
    post api_project_change_comments_path(@project, "add-labels"), params: { body: "See the screenshot", attachments: [ image_upload(format: "png") ] }, headers: token
    assert_response :created
    assert_equal 1, response.parsed_body["attachments"].size

    agent = create_agent(@project, name: "Fish")
    @change.comments.create!(author: agent.user, body: "Done?")
    get api_project_changes_path(@project), headers: token
    assert_response :success
    assert_includes response.parsed_body.map { |change| change.values_at("name", "waiting_for_people") }, [ "add-labels", true ]
  end

  # add-runners-and-workspaces: a run token, leased by a runner of two's.
  test "claimRequest with a run token, and showChange and listChanges, with a workspace and its checkpoint" do
    laptop = Runner.issue(user: users(:two), name: "laptop").tap(&:save!)
    run_token = bearer(AgentLease.lease!(agent: fish, runner: laptop).run_token_value)
    ChangeRequest.ask!(change: @change, kind: "explore", by: users(:one))
    post claim_api_project_requests_path(@project), headers: run_token, as: :json
    assert_response :success
    workspace = Workspace.record!(change: @change, runner: laptop, path: "/home/two/goalner/workspaces/GOAL/add-labels", branch: "add-labels")
    workspace.checkpoint!(head_commit: "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678", uncommitted: true)

    post claim_api_project_requests_path(@project), headers: run_token, as: :json
    assert_response :success
    assert_equal "laptop", response.parsed_body.dig("request", "change", "workspace", "runner", "name")
    get api_project_change_path(@project, "add-labels"), headers: token
    assert_response :success
    assert_equal "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678", response.parsed_body.dig("workspace", "checkpoint", "head_commit")
    get api_project_changes_path(@project), headers: token
    assert_response :success
  end

  test "claimRequest with nothing waiting, and showChange and listChanges with a request, an agent and every kind of history" do
    post claim_api_project_requests_path(@project), headers: fish_token
    assert_response :success
    assert_equal({ "request" => nil }, response.parsed_body)

    ChangeRequest.ask!(change: @change, kind: "explore", by: users(:two), comment: "Go")
    explore = ChangeRequest.take!(project: @project, agent: fish.user)
    add_reading(explore, tokens: 96_400, window: 1_000_000)
    explore.finish!(by: fish.user, outcome: "done", comment: "Questions")
    @change.reload.release_agent!(by: users(:two))
    ChangeRequest.ask!(change: @change, kind: "propose", by: users(:two))
    heron = create_agent(@project, name: "Heron").user
    add_reading(ChangeRequest.take!(project: @project, agent: heron), tokens: 41_200, window: nil, effort: "high")
    Change.block_for_full_context!(project: @project, agent: heron)
    @project.project_changes.create!(name: "add-tags", agent: fish.user)

    get api_project_change_path(@project, "add-labels"), headers: token
    assert_response :success
    assert_equal %w[request request phase request release request request block], response.parsed_body["history"].map { |entry| entry["kind"] }
    assert response.parsed_body.dig("agent", "blocked_at").present?
    assert_equal [ 41_200, nil, "high" ], response.parsed_body.dig("agent", "context").values_at("tokens", "window", "effort")
    assert_equal [ 96_400 ], response.parsed_body["history"].filter_map { |entry| entry.dig("context", "tokens") }

    get api_project_changes_path(@project), headers: token
    assert_response :success
    assert_equal [ "Fish", false ], response.parsed_body.find { |change| change["name"] == "add-tags" }["agent"].then { |agent| [ agent.dig("user", "name"), agent["on"] ] }
  end

  test "showChange and listChanges with a merge that is done, one that failed, one that waits for the agent and one that waits" do
    laptop = Runner.issue(user: users(:two), name: "laptop").tap(&:save!)
    Workspace.create!(change: @change, runner: laptop, path: "/w/add-labels", branch: "add-labels", base_branch: "main")
    archive_specs(@change)
    ask = ->(target_branch = "main") { ChangeMerge.ask!(change: @change, strategy: "squash", target_branch:, by: users(:two)) }
    outcomes = [ { outcome: "done", commit: "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678" }, { outcome: "failed", reason: "conflict", files: [ "README.md" ], detail: "Conflict" } ]
    states = outcomes.map do |outcome|
      ask.call(outcome[:outcome] == "done" ? "release" : "main")
      ChangeMerge.take!(runner: laptop).finish!(**outcome)
      get api_project_change_path(@project, @change.id), headers: token
      assert_response :success
      response.parsed_body.dig("merge", "state")
    end
    assert_equal %w[done failed], states

    resolving = @change.reload.latest_merge.resolve!(by: users(:two), comment: "Please resolve the conflicts.")
    get api_project_change_path(@project, @change.id), headers: token
    assert_response :success
    assert_equal [ "waiting", resolving.change_request_id ], response.parsed_body["merge"].values_at("state", "request_id")
    resolving.change_request.cancel!(by: users(:two))

    ask.call
    get api_project_change_path(@project, @change.id), headers: token
    assert_equal %w[asked done asked failed asked cancelled asked], response.parsed_body["history"].filter_map { |entry| entry["state"] if entry["kind"] == "merge" }
    get api_project_changes_path(@project), headers: token
    assert_response :success
    assert_equal "waiting", response.parsed_body.find { |change| change["id"] == @change.id }.dig("merge", "state")
  end

  test "archiveChange with an agent's token: 403, and showChange of a reopened change" do
    laptop = Runner.issue(user: users(:two), name: "laptop").tap(&:save!)
    Workspace.create!(change: @change, runner: laptop, path: "/w/add-labels", branch: "add-labels", base_branch: "main")
    post api_project_change_archival_path(@project, "add-labels"), headers: fish_token
    assert_response :forbidden
    assert_equal "people_only", response.parsed_body.dig("error", "code")

    @change.archive!(by: users(:two))
    @change.reopen!(by: users(:two))
    get api_project_change_path(@project, "add-labels"), headers: token
    assert_response :success
    assert_equal "reopen", response.parsed_body["history"].last["kind"]
    assert_equal [ false, true ], response.parsed_body.values_at("specs_archived", "left_to_merge")
  end

  test "createChange and updateChange with an agent" do
    post api_project_changes_path(@project), params: { name: "add-tags", agent: fish.user.id }, headers: token, as: :json
    assert_response :created
    patch api_project_change_path(@project, "add-tags"), params: { agent: nil }, headers: token, as: :json
    assert_response :success
    assert_nil response.parsed_body["agent"]
  end

  test "showChange of a change reported in Done" do
    @change.update!(phase: "implementing")
    @task.update!(status: statuses(:goal_done))

    get api_project_change_path(@project, "add-labels"), headers: token

    assert_response :success
    assert_equal "done", response.parsed_body["phase"]
  end

  test "importOpenspecChange again: 200" do
    post api_project_openspec_changes_path(@project), params: { name: "export-csv", artifacts: { tasks: OPENSPEC_TASKS } }, headers: token, as: :json
    post api_project_openspec_changes_path(@project), params: { name: "export-csv", artifacts: { tasks: response.parsed_body["tasks_text"] } }, headers: token, as: :json

    assert_response :ok
  end

  test "importOpenspecChange into a change created first: 200" do
    post api_project_openspec_changes_path(@project), params: { name: "add-labels", artifacts: { tasks: OPENSPEC_TASKS } }, headers: token, as: :json

    assert_response :ok
    assert_equal [ [ "Documented", false ], [ "add-labels: 1. Model", true ], [ "add-labels: 2. API", true ] ],
      response.parsed_body["cards"].map { |card| card.values_at("title", "in_tasks_md") }.sort
  end

  test "showBoard of a change, by name, and showChange of a change never imported" do
    get api_project_board_path(@project, change_id: "add-labels"), headers: token
    assert_response :success
    assert_equal [ @task.id ], response.parsed_body["tasks"].map { |card| card["id"] }

    get api_project_change_path(@project, @other_change.id), headers: token
    assert_response :success
    assert_nil response.parsed_body["tasks_text"]
  end

  test "setTaskChange to null, and listChanges of open changes" do
    put api_project_task_change_path(@project, @task.key), params: { change_id: nil }, headers: token, as: :json
    assert_response :success

    get api_project_changes_path(@project), headers: token
    assert_equal %w[fix-login-flow add-labels], response.parsed_body.map { |change| change["name"] }
  end

  test "every documented operation has an example" do
    assert_empty OpenapiContractTest.operations.map(&:id) - EXAMPLES.keys, "documented operations without an example"
  end

  EXAMPLES.each do |operation_id, example|
    test operation_id do
      operation = OpenapiContractTest.operations.find { |candidate| candidate.id == operation_id }
      assert operation, "#{operation_id} is not in the document"

      instance_exec(&example)

      assert_equal operation.success_status, response.status, "#{operation}: #{response.body.first(500)}"
    end
  end

  private
    def add_reading(request, tokens:, window:, effort: nil)
      request.add_output!(stream: "aaaaaaaa-1111-4111-8111-111111111111", lines: [],
        readings: [ { seq: 1, read_at: Time.current, provider: "anthropic", model: "claude-opus-5-5", effort:, tokens:, window: } ])
    end

    def token
      bearer(TOKEN)
    end

    def fish
      @fish ||= create_agent(@project, name: "Fish")
    end

    def fish_token
      @fish_token ||= bearer(issue_agent_token(fish, issuer: users(:two)))
    end
end
