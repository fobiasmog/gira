require "test_helper"

# What an API token reaches (spec api-tokens, "Token reach", "Token access
# level", "Endpoints available to tokens" and "Token lifetime and
# revocation"; spec security-baseline, "Deny by default"). two is a member of
# goal and side, one of goal only. Every personal token reaches all of its
# owner's non-archived projects (easy-project-adding design.md, decision 1);
# the project in a fixture's name is the one it was made for before.
class ApiTokenAccessTest < ActionDispatch::IntegrationTest
  setup do
    @goal = projects(:goal)
    @side = projects(:side)
  end

  def bearer(value)
    { "Authorization" => "Bearer #{value}" }
  end

  def error_code
    response.parsed_body.dig("error", "code")
  end

  def create_task(project, title = "Task")
    project.tasks.create!(title: title, creator: users(:two), status: project.first_status)
  end

  # Reach (spec api-tokens, "Token reach")

  def project_short_names(value)
    get api_projects_path, headers: bearer(value)
    assert_response :success
    response.parsed_body.map { |project| project["short_name"] }.sort
  end

  test "another project of the owner: its tasks are returned, and the token writes there" do
    task = create_task(@side)

    [ api_project_tasks_path(@side), api_project_task_path(@side, task), api_project_board_path(@side), api_project_path(@side) ].each do |path|
      get path, headers: bearer("glnr_two_goal_read_write")
      assert_response :success, path
    end
    get api_project_tasks_path(@side), headers: bearer("glnr_two_goal_read_write")
    assert_equal [ task.id ], response.parsed_body.map { |listed| listed["id"] }

    assert_difference -> { @side.tasks.count } do
      post api_project_tasks_path(@side), params: { title: "Elsewhere" }, headers: bearer("glnr_two_goal_read_write"), as: :json
    end
    assert_response :created
  end

  test "project list: every non-archived project of the owner, whatever project a token was made for" do
    Project.create!(title: "Old", short_name: "OLD", owner: users(:two)).archive!

    %w[glnr_two_goal_read glnr_two_goal_read_write glnr_two_side_read_write].each do |value|
      assert_equal %w[GOAL SIDE], project_short_names(value), value
    end
    assert_equal %w[GOAL], project_short_names("glnr_one_goal_read_write")
  end

  test "project joined later: the project list contains it" do
    ops = Project.create!(title: "Ops", short_name: "OPS", owner: users(:one))
    Invitation.invite(project: ops, inviter: users(:one), email: users(:two).email_address)
    ops.invitations.sole.accept!(users(:two))

    assert_equal %w[GOAL OPS SIDE], project_short_names("glnr_two_goal_read")
  end

  test "project of others: 404, as for a non-member" do
    task = create_task(@side)

    [ api_project_tasks_path(@side), api_project_task_path(@side, task), api_project_board_path(@side), api_project_path(@side) ].each do |path|
      get path, headers: bearer("glnr_one_goal_read_write")
      assert_response :not_found, path
    end

    assert_no_difference -> { @side.tasks.count } do
      post api_project_tasks_path(@side), params: { title: "Elsewhere" }, headers: bearer("glnr_one_goal_read_write"), as: :json
    end
    assert_response :not_found
  end

  test "comment in a project the owner has left: 404 and the comment is unchanged" do
    comment = create_task(@goal).comments.create!(author: users(:two), body: "Original")
    @goal.remove_member!(users(:two))

    patch api_comment_path(comment), params: { body: "Changed" }, headers: bearer("glnr_two_side_read_write"), as: :json
    assert_response :not_found
    delete api_comment_path(comment), headers: bearer("glnr_two_side_read_write")
    assert_response :not_found

    assert_equal "Original", comment.reload.body
    assert_nil comment.deleted_at
  end

  test "a comment in another project of the owner can be edited" do
    comment = create_task(@goal).comments.create!(author: users(:two), body: "Original")

    patch api_comment_path(comment), params: { body: "Changed" }, headers: bearer("glnr_two_side_read_write"), as: :json

    assert_response :success
    assert_equal "Changed", comment.reload.body
  end

  # Spec security-baseline, "Foreign id with a token": the token reaches side
  # too, and a field that takes a record of goal still refuses one of side.
  test "foreign id with a token: a label and a change of another project of the owner are rejected" do
    task = create_task(@goal)
    label = @side.labels.create!(title: "theirs")
    change = @side.project_changes.create!(name: "theirs")
    headers = bearer("glnr_two_goal_read_write")

    put api_project_task_label_path(@goal, task), params: { label_id: label.id }, headers: headers, as: :json
    assert_response :unprocessable_content
    put api_project_task_change_path(@goal, task), params: { change_id: change.id }, headers: headers, as: :json
    assert_response :unprocessable_content
    assert_no_difference -> { Task.count } do
      post api_project_tasks_path(@goal), params: { title: "T", label_id: label.id }, headers: headers, as: :json
      post api_project_tasks_path(@goal), params: { title: "T", change_id: change.id }, headers: headers, as: :json
    end
    [ [ :post, api_project_change_archival_path(@goal, change.id) ], [ :get, api_project_change_path(@goal, change.id) ],
      [ :get, api_project_change_tasks_path(@goal, change.id) ], [ :get, api_project_board_path(@goal, change_id: change.id) ] ].each do |verb, path|
      send(verb, path, headers:)
      assert_response :not_found
    end

    assert_equal [ nil, nil ], task.reload.values_at(:label_id, :change_id)
    assert_not change.reload.archived?
  end

  # Spec api-tokens, "Changes" and "Changes with a read-only token".

  test "a read-write token creates a change, puts a task into it, lists the changes and archives the change" do
    headers = bearer("glnr_two_goal_read_write")
    task = create_task(@goal)

    post api_project_changes_path(@goal), params: { name: "fix-login" }, headers:, as: :json
    assert_response :created
    change = Change.find(response.parsed_body["id"])
    put api_project_task_change_path(@goal, task.key), params: { change_id: change.id }, headers:, as: :json
    assert_response :success
    get api_project_changes_path(@goal), headers: headers
    assert_equal [ "fix-login" ], response.parsed_body.map { |listed| listed["name"] }
    post api_project_change_archival_path(@goal, "fix-login"), headers: headers
    assert_response :success

    assert change.reload.archived?
    assert_equal change, task.reload.change
  end

  test "a read-only token lists changes and opens one, but cannot create, archive or fill one" do
    headers = bearer("glnr_two_goal_read")
    change = @goal.project_changes.create!(name: "fix-login")
    task = create_task(@goal)

    get api_project_changes_path(@goal), headers: headers
    assert_equal [ 200, [ "fix-login" ] ], [ response.status, response.parsed_body.map { |listed| listed["name"] } ]
    get api_project_change_path(@goal, "fix-login"), headers: headers
    assert_response :success
    get api_project_change_tasks_path(@goal, change), headers: headers
    assert_response :success

    assert_no_difference -> { Change.count } do
      post api_project_changes_path(@goal), params: { name: "export-csv" }, headers:, as: :json
    end
    assert_equal [ 403, "insufficient_scope" ], [ response.status, response.parsed_body.dig("error", "code") ]
    post api_project_change_archival_path(@goal, change), headers: headers
    assert_response :forbidden
    put api_project_task_change_path(@goal, task), params: { change_id: change.id }, headers:, as: :json
    assert_response :forbidden
    assert_not change.reload.archived?
    assert_nil task.reload.change
  end

  test "change thread, phase and files: a read-write token moves and comments, a read-only token lists and reads" do
    change = @goal.project_changes.create!(name: "export-csv")
    Change::Import.new(project: @goal, user: users(:two), name: "export-csv",
      artifacts: { "tasks" => "## 1. A\n- [ ] 1.1 B\n", "proposal" => "# Why" }).run!
    change.update!(phase: "idea")
    write = bearer("glnr_two_goal_read_write")
    read = bearer("glnr_two_goal_read")

    patch api_project_change_path(@goal, "export-csv"), params: { phase: "exploring" }, headers: write, as: :json
    assert_response :success
    post api_project_change_comments_path(@goal, "export-csv"), params: { body: "Question" }, headers: write, as: :json
    assert_response :created
    get api_project_change_comments_path(@goal, "export-csv"), headers: read
    assert_equal [ 200, [ "Question" ] ], [ response.status, response.parsed_body.map { |comment| comment["body"] } ]
    get api_project_change_file_path(@goal, "export-csv", path: "proposal.md"), headers: read
    assert_equal [ 200, "# Why" ], [ response.status, response.parsed_body["text"] ]

    assert_equal [ "exploring", users(:two) ], [ change.reload.phase, change.events.last.actor ]
    assert_equal users(:two), change.comments.sole.author
  end

  test "change thread with a read-only token: commenting and moving are refused, nothing changes" do
    change = @goal.project_changes.create!(name: "export-csv")
    read = bearer("glnr_two_goal_read")

    post api_project_change_comments_path(@goal, "export-csv"), params: { body: "Question" }, headers: read, as: :json
    assert_equal [ 403, "insufficient_scope" ], [ response.status, error_code ]
    patch api_project_change_path(@goal, "export-csv"), params: { phase: "exploring" }, headers: read, as: :json
    assert_equal [ 403, "insufficient_scope" ], [ response.status, error_code ]

    assert_equal [ "idea", 0, 0 ], [ change.reload.phase, change.comments.count, change.events.count ]
  end

  test "requests: a read-write token asks for a step, an agent's read-write token takes and finishes it, and the first token releases the agent" do
    change = @goal.project_changes.create!(name: "export-csv")
    fish = create_agent(@goal, name: "Fish")
    write = bearer("glnr_two_goal_read_write")
    agent = bearer(issue_agent_token(fish, issuer: users(:two)))

    post api_project_change_requests_path(@goal, "export-csv"), params: { kind: "explore" }, headers: write, as: :json
    assert_response :created
    post claim_api_project_requests_path(@goal), headers: agent, as: :json
    assert_equal [ 200, "taken" ], [ response.status, response.parsed_body.dig("request", "state") ]
    request_id = response.parsed_body.dig("request", "id")
    # While the request is in progress, so that a full context blocks its change
    # (agents-can-switch-between-changes design.md, decision 4).
    post context_full_api_project_requests_path(@goal), headers: agent, as: :json
    assert_equal [ 200, true ], [ response.status, response.parsed_body["blocked"] ]
    post finish_api_project_request_path(@goal, request_id), params: { outcome: "done", comment: "Questions" }, headers: agent, as: :json
    assert_response :success
    post api_project_change_agent_release_path(@goal, "export-csv"), headers: write, as: :json
    assert_response :success
    post api_project_change_requests_path(@goal, "export-csv"), params: { kind: "propose" }, headers: write, as: :json
    post cancellation_api_project_request_path(@goal, response.parsed_body["id"]), headers: write, as: :json
    assert_response :success

    assert_equal [ nil, [ "done", "cancelled" ] ], [ change.reload.agent, change.requests.order(:id).pluck(:state) ]
    assert_equal [ users(:two), "release" ], [ change.requests.first.requested_by, change.events.last.kind ]
  end

  test "requests with a read-only token: asking, taking, finishing, cancelling, releasing and reporting a full context are refused" do
    change = @goal.project_changes.create!(name: "export-csv")
    fish = create_agent(@goal, name: "Fish")
    request = ChangeRequest.ask!(change:, kind: "explore", by: users(:two))
    ChangeRequest.take!(project: @goal, agent: fish.user)
    read = bearer("glnr_two_goal_read")
    agent_read = bearer(issue_agent_token(fish, issuer: users(:two), access: :read))
    events = change.events.count

    [ [ api_project_change_requests_path(@goal, "export-csv"), read, { kind: "propose" } ],
      [ claim_api_project_requests_path(@goal), agent_read, {} ],
      [ finish_api_project_request_path(@goal, request), agent_read, { outcome: "done", comment: "Done" } ],
      [ cancellation_api_project_request_path(@goal, request), read, {} ],
      [ api_project_change_agent_release_path(@goal, "export-csv"), read, {} ],
      [ context_full_api_project_requests_path(@goal), agent_read, {} ] ].each do |path, headers, params|
      post path, params:, headers:, as: :json
      assert_equal [ 403, "insufficient_scope" ], [ response.status, error_code ], path
    end

    assert_equal [ "taken", fish.user, false ], [ request.reload.state, change.reload.agent, change.blocked? ]
    assert_equal [ 1, events, 0 ], [ change.requests.count, change.events.count, change.comments.count ]
  end

  test "change thread of another project of the owner is reached, and of a project of others is a 404" do
    change = @side.project_changes.create!(name: "theirs")
    change.files.create!(path: "proposal.md", text: "secret")

    get api_project_change_comments_path(@side, change.id), headers: bearer("glnr_two_goal_read_write")
    assert_response :success
    get api_project_change_file_path(@side, change.id, path: "proposal.md"), headers: bearer("glnr_two_goal_read_write")
    assert_equal [ 200, "secret" ], [ response.status, response.parsed_body["text"] ]

    get api_project_change_comments_path(@side, change.id), headers: bearer("glnr_one_goal_read_write")
    assert_response :not_found
    get api_project_change_file_path(@side, change.id, path: "proposal.md"), headers: bearer("glnr_one_goal_read_write")
    assert_response :not_found
  end

  # Access level

  # Endpoints for personal tokens only (spec api-tokens; easy-project-adding
  # design.md, decision 2), through creating a project.

  def create_project(value, headers: {})
    post api_projects_path, params: { title: "New thing", short_name: "MNT" }, headers: bearer(value).merge(headers), as: :json
  end

  test "personal token creates a project: 201, owned by the token's owner, and reached at once" do
    assert_difference -> { Project.count } do
      create_project("glnr_two_goal_read_write")
    end

    assert_response :created
    assert_equal users(:two), Project.find_by!(short_name: "MNT").owner
    assert_includes project_short_names("glnr_two_goal_read_write"), "MNT"
  end

  test "agent, run and connection tokens: 403 personal_token_only, and no project" do
    fish = create_agent(@goal, name: "Fish")
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    tokens = [
      issue_agent_token(fish, issuer: users(:one)),
      issue_agent_token(fish, issuer: users(:one), access: :read),
      AgentLease.lease!(agent: fish, runner: laptop).run_token_value,
      create_connection_token(users(:two)).first.value
    ]

    tokens.each do |token|
      assert_no_difference -> { Project.count } do
        create_project(token)
      end
      assert_response :forbidden
      assert_equal "personal_token_only", error_code
    end
  end

  test "through the MCP server: a personal token with the service key gets 403 personal_token_only" do
    [ Rails.configuration.x.oauth.service_key.to_s, "anything" ].each do |key|
      assert_no_difference -> { Project.count } do
        create_project("glnr_two_goal_read_write", headers: { ApiTokenAuthentication::SERVICE_KEY_HEADER => key })
      end
      assert_response :forbidden
      assert_equal "personal_token_only", error_code
    end
  end

  test "read-only personal token: 403 insufficient_scope, and no project" do
    assert_no_difference -> { Project.count } do
      create_project("glnr_two_goal_read")
    end

    assert_response :forbidden
    assert_equal "insufficient_scope", error_code
  end

  test "read-only token writes: 403 and nothing is created" do
    assert_no_difference -> { Task.count } do
      post api_project_tasks_path(@goal), params: { title: "Nope" }, headers: bearer("glnr_two_goal_read"), as: :json
    end

    assert_response :forbidden
    assert_equal "insufficient_scope", error_code
  end

  test "read-only token: every write method is refused" do
    task = create_task(@goal)

    patch api_project_task_path(@goal, task), params: { title: "Renamed" }, headers: bearer("glnr_two_goal_read"), as: :json
    assert_response :forbidden
    delete api_project_task_path(@goal, task), headers: bearer("glnr_two_goal_read")
    assert_response :forbidden
    put api_project_task_placement_path(@goal, task), params: { status_id: statuses(:goal_done).id }, headers: bearer("glnr_two_goal_read"), as: :json
    assert_response :forbidden

    assert_equal [ "Task", nil, statuses(:goal_todo).id ], task.reload.values_at(:title, :archived_at, :status_id)
  end

  test "read-only token reads: the board is returned" do
    task = create_task(@goal, "On the board")

    get api_project_board_path(@goal), headers: bearer("glnr_two_goal_read")

    assert_response :success
    assert_equal @goal.id, response.parsed_body.dig("project", "id")
    assert_includes response.parsed_body["tasks"].map { |card| card["id"] }, task.id
  end

  test "read-only token: HEAD is a read" do
    head api_project_board_path(@goal), headers: bearer("glnr_two_goal_read")

    assert_response :success
  end

  test "attribution: a comment made with a token is authored by the token's owner" do
    task = create_task(@goal)

    post api_project_task_comments_path(@goal, task), params: { body: "From the bot" }, headers: bearer("glnr_one_goal_read_write")

    assert_response :created
    assert_equal users(:one), task.comments.last.author
    assert_equal users(:one).id, response.parsed_body.dig("author", "id")
  end

  # Opened endpoints

  test "member list: a read-only token gets the project's members" do
    get api_project_members_path(@goal), headers: bearer("glnr_two_goal_read")

    assert_response :success
    assert_equal [ users(:one).id, users(:two).id ].sort, response.parsed_body.map { |member| member["id"] }.sort
  end

  test "column list: a read-only token gets the project's columns in board order" do
    get api_project_statuses_path(@goal), headers: bearer("glnr_two_goal_read")

    assert_response :success
    assert_equal [ statuses(:goal_todo), statuses(:goal_work), statuses(:goal_done) ].map(&:id), response.parsed_body.map { |column| column["id"] }
  end

  test "columns of another project: 404 for a project of others, returned for one of the owner's" do
    get api_project_statuses_path(@side), headers: bearer("glnr_one_goal_read_write")
    assert_response :not_found

    get api_project_statuses_path(@side), headers: bearer("glnr_two_goal_read")
    assert_response :success
  end

  test "changing columns: a read-write token gets 403 and the columns are unchanged" do
    headers = bearer("glnr_two_goal_read_write")

    assert_no_difference -> { @goal.statuses.count } do
      post api_project_statuses_path(@goal), params: { title: "Review" }, headers: headers, as: :json
      assert_equal [ 403, "token_not_allowed" ], [ response.status, error_code ]
      patch api_project_status_path(@goal, statuses(:goal_done)), params: { title: "Shipped", position: 0 }, headers: headers, as: :json
      assert_equal [ 403, "token_not_allowed" ], [ response.status, error_code ]
      delete api_project_status_path(@goal, statuses(:goal_work)), headers: headers
      assert_equal [ 403, "token_not_allowed" ], [ response.status, error_code ]
    end

    assert_equal [ "To Do", "Work", "Done" ], @goal.statuses.reload.map(&:title)
  end

  test "own profile: the token's owner" do
    get api_me_path, headers: bearer("glnr_two_goal_read")

    assert_response :success
    assert_equal [ users(:two).id, users(:two).email_address ], response.parsed_body.values_at("id", "email_address")
  end

  test "task-tracker endpoints work with a read-write token" do
    headers = bearer("glnr_two_goal_read_write")

    post api_project_tasks_path(@goal), params: { title: "Parent" }, headers: headers, as: :json
    assert_response :created
    task = Task.find(response.parsed_body["id"])

    post api_project_task_subtasks_path(@goal, task), params: { title: "Child" }, headers: headers, as: :json
    assert_response :created
    subtask = Task.find(response.parsed_body["id"])
    put api_project_task_completion_path(@goal, subtask), headers: headers
    assert_response :success

    post api_project_labels_path(@goal), params: { title: "ci" }, headers: headers, as: :json
    assert_response :created
    put api_project_task_label_path(@goal, task), params: { label_id: response.parsed_body["id"] }, headers: headers, as: :json
    assert_response :success

    post api_project_changes_path(@goal), params: { name: "s1" }, headers: headers, as: :json
    assert_response :created
    put api_project_task_change_path(@goal, task), params: { change_id: response.parsed_body["id"] }, headers: headers, as: :json
    assert_response :success

    put api_project_task_placement_path(@goal, task), params: { status_id: statuses(:goal_work).id }, headers: headers, as: :json
    assert_response :success
    assert_equal statuses(:goal_work), task.reload.status
  end

  # Lifetime (spec api-tokens, "Token lifetime and revocation"): leaving a
  # project, removal and archiving end no token; it stops reaching that
  # project.

  test "leaving and rejoining: 404 for the project after leaving, the others keep working, and it is reached again after rejoining" do
    sign_in_as users(:two)
    delete api_project_membership_path(@goal)
    assert_response :no_content
    sign_out

    get api_project_board_path(@goal), headers: bearer("glnr_two_goal_read_write")
    assert_response :not_found
    get api_project_board_path(@side), headers: bearer("glnr_two_goal_read_write")
    assert_response :success

    Invitation.invite(project: @goal, inviter: users(:one), email: users(:two).email_address)
    @goal.invitations.pending.sole.accept!(users(:two))
    get api_project_board_path(@goal), headers: bearer("glnr_two_goal_read_write")
    assert_response :success
  end

  test "removed by the owner: 404 for the project, and the others keep working" do
    sign_in_as users(:one)
    delete api_project_member_path(@goal, users(:two))
    assert_response :no_content
    sign_out

    get api_project_board_path(@goal), headers: bearer("glnr_two_goal_read")
    assert_response :not_found
    get api_project_board_path(@side), headers: bearer("glnr_two_goal_read")
    assert_response :success
  end

  test "project archived: every member's tokens get 404 for it, and keep working for their other projects" do
    sign_in_as users(:one)
    delete api_project_path(@goal)
    assert_response :no_content
    sign_out

    %w[glnr_two_goal_read_write glnr_two_goal_read glnr_two_side_read_write glnr_one_goal_read_write].each do |value|
      get api_project_board_path(@goal), headers: bearer(value)
      assert_response :not_found, value
    end
    %w[glnr_two_goal_read_write glnr_two_goal_read glnr_two_side_read_write].each do |value|
      get api_project_board_path(@side), headers: bearer(value)
      assert_response :success, value
    end
    get api_me_path, headers: bearer("glnr_one_goal_read_write")
    assert_response :success
    assert_equal [], project_short_names("glnr_one_goal_read_write")
  end

  test "password reset: the user's tokens stop working" do
    put password_path(users(:two).password_reset_token), params: { password: "a brand new password", password_confirmation: "a brand new password" }

    get api_project_board_path(@goal), headers: bearer("glnr_two_goal_read_write")
    assert_response :unauthorized
  end
end
