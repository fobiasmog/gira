require "test_helper"

# Spec change-reset, "Reset a change", "Resetting needs a session" and
# "Agents kept off a held change"; full-restart-button design.md, decisions 4
# and 9. goal: one (owner) and two.
class Api::Projects::Changes::ResetsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @project = projects(:goal)
    @fish = create_agent(@project, name: "Fish")
    @change = @project.project_changes.create!(name: "export-csv", idea: "Tasks as CSV.")
    @change.update!(agent: @fish.user, agent_taken_at: Time.current, agent_session_id: SecureRandom.uuid)
    @change.move_to!("implementing", by: @fish.user)
    @change.comments.create!(body: "Which columns?", author: @fish.user)
    @card = @project.tasks.create!(title: "Model", change: @change, creator: users(:one))
  end

  def reset(change = @change, headers: {})
    post api_project_change_reset_path(@project, change.respond_to?(:id) ? change.id : change), headers:, as: :json
  end

  # The change after a reset, held for its workspace on laptop.
  def hold
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    Workspace.create!(change: @change, runner: laptop, path: "/home/bob/export-csv", branch: "export-csv", base_branch: "main")
    @change.reload.reset!
  end

  def as_fish = @as_fish ||= bearer(issue_agent_token(@fish, issuer: users(:one)))

  test "a member resets the change: 200 with the change as an idea with nothing else" do
    sign_in_as users(:two)

    reset

    assert_response :success
    body = response.parsed_body
    assert_equal [ @change.id, "export-csv", "idea", 0, "Tasks as CSV.", nil, nil, nil, nil ],
      body.values_at("id", "name", "phase", "position", "idea", "request", "tasks_text", "imported_by", "workspace")
    assert_equal [ [], [], [] ], body.values_at("history", "files", "cards")
    assert_equal [ @fish.user_id, false, nil ], [ body.dig("agent", "user", "id"), body.dig("agent", "on"), body.dig("agent", "session_id") ]

    get api_project_task_path(@project, @card.key)
    assert_response :not_found
  end

  test "by its name, with a workspace: the response shows it discarding" do
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    Workspace.create!(change: @change, runner: laptop, path: "/home/bob/export-csv", branch: "export-csv", base_branch: "main")
    sign_in_as users(:one)

    reset "export-csv"

    assert_response :success
    assert_equal [ "laptop", "/home/bob/export-csv", "export-csv", "discarding" ],
      [ response.parsed_body.dig("workspace", "runner", "name"), *response.parsed_body["workspace"].values_at("path", "branch", "state") ]
  end

  test "output of an earlier request: 404" do
    request = ChangeRequest.ask!(change: @change, kind: "implement", by: users(:one))
    sign_in_as users(:one)
    reset

    get api_project_change_request_output_path(@project, @change, request)

    assert_response :not_found
  end

  test "an idea and an archived change: 422 with the reason, and unchanged" do
    idea = @project.project_changes.create!(name: "add-tags")
    @change.archive!
    sign_in_as users(:one)

    [ idea, @change ].each do |change|
      reset change
      assert_response :unprocessable_content
      assert response.parsed_body.dig("error", "fields", "base").present?
    end
    assert_equal [ 1, 1, "implementing" ], [ @change.comments.count, @change.tasks.count, @change.reload.phase ]
  end

  test "signed out: 401, a stranger: 404, and an unknown change: 404" do
    reset
    assert_response :unauthorized

    sign_in_as users(:stranger)
    reset
    assert_response :not_found

    sign_in_as users(:one)
    reset "no-such-change"
    assert_response :not_found
    assert_equal "implementing", @change.reload.phase
  end

  test "with a token: 403 for a personal, an agent's and a connection's token, and the change unchanged" do
    tokens = [
      users(:one).api_tokens.issue(name: "CI", access: "read_write", expires_in_days: 30).tap(&:save!).value,
      issue_agent_token(@fish, issuer: users(:one)),
      create_connection_token(users(:one)).first.value
    ]

    tokens.each do |token|
      reset headers: bearer(token)
      assert_response :forbidden
    end
    assert_equal [ "implementing", 1 ], [ @change.reload.phase, @change.comments.count ]
  end

  # Agents kept off a held change

  test "held: an agent's import, comment, update, release, request and tasks are 422, and change nothing" do
    hold
    by_hand = @project.tasks.create!(title: "By hand", change: @change, creator: users(:one))
    loose = @project.tasks.create!(title: "Loose", creator: users(:one))
    before = @change.reload.attributes
    writes = {
      "import" => -> { post api_project_openspec_changes_path(@project), params: { name: "export-csv", artifacts: { tasks: "## 1. Model\n\n- [ ] 1.1 Rows\n" } }, headers: as_fish, as: :json },
      "comment" => -> { post api_project_change_comments_path(@project, @change), params: { body: "Done." }, headers: as_fish, as: :json },
      "phase" => -> { patch api_project_change_path(@project, @change), params: { phase: "exploring" }, headers: as_fish, as: :json },
      "idea" => -> { patch api_project_change_path(@project, @change), params: { idea: "Mine" }, headers: as_fish, as: :json },
      "release" => -> { post api_project_change_agent_release_path(@project, @change), headers: as_fish, as: :json },
      "request" => -> { post api_project_change_requests_path(@project, @change), params: { kind: "propose" }, headers: as_fish, as: :json },
      "task" => -> { post api_project_tasks_path(@project), params: { title: "Late", change_id: @change.id }, headers: as_fish, as: :json },
      "subtask" => -> { post api_project_task_subtasks_path(@project, by_hand), params: { title: "Late" }, headers: as_fish, as: :json },
      "moved task" => -> { put api_project_task_change_path(@project, loose), params: { change_id: @change.id }, headers: as_fish, as: :json }
    }

    writes.each do |name, write|
      write.call
      assert_response :unprocessable_content, name
      assert_match(/was reset/, response.parsed_body.dig("error", "fields", "base").to_s, name)
    end
    assert_equal before, @change.reload.attributes
    assert_equal [ by_hand ], @change.tasks.to_a
    [ @change.comments, @change.events, @change.requests, @change.files ].each { |records| assert_empty records }
  end

  test "held: a person comments, edits the idea, picks an agent, adds a task and asks for a step" do
    hold
    heron = create_agent(@project, name: "Heron")
    sign_in_as users(:one)

    post api_project_change_comments_path(@project, @change), params: { body: "Try again" }, as: :json
    assert_response :created
    patch api_project_change_path(@project, @change), params: { idea: "Tasks as JSON.", agent: heron.user_id }, as: :json
    assert_response :success
    post api_project_tasks_path(@project), params: { title: "By hand", change_id: @change.id }, as: :json
    assert_response :created
    post api_project_change_requests_path(@project, @change), params: { kind: "explore" }, as: :json
    assert_response :created

    assert_equal [ "Tasks as JSON.", heron.user, "waiting" ], [ @change.reload.idea, @change.agent, @change.open_request.state ]
  end

  test "workspace gone: agents can change the change again" do
    hold
    @change.workspace.discarded!

    post api_project_change_comments_path(@project, @change), params: { body: "Which columns?" }, headers: as_fish, as: :json

    assert_response :created
  end
end
