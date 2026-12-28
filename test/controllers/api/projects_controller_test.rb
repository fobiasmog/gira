require "test_helper"

# Spec projects, including "Changes missing a clone"
# (agents-can-switch-between-changes design.md, decision 10).
class Api::ProjectsControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:one) }

  test "valid project" do
    post api_projects_path, params: { title: "New", short_name: "NEW" }, as: :json

    assert_response :created
    project = Project.find(response.parsed_body["id"])
    assert_equal users(:one), project.owner
    assert_equal [ users(:one) ], project.members.to_a
    assert_equal [ "To Do", "Work", "Done" ], project.statuses.map(&:title)
  end

  test "invalid short name" do
    assert_no_difference -> { Project.count } do
      post api_projects_path, params: { title: "New", short_name: "goal-1" }, as: :json
    end

    assert_response :unprocessable_content
    assert response.parsed_body.dig("error", "fields", "short_name").present?
  end

  test "member lists only their non-archived projects" do
    other = Project.create!(title: "B", short_name: "BBB", owner: users(:one))
    Project.create!(title: "Archived", short_name: "ARC", owner: users(:one)).archive!

    get api_projects_path

    assert_equal [ projects(:goal).id, other.id ].sort, response.parsed_body.map { |p| p["id"] }.sort
  end

  test "non-member access gets the same 404 as a missing project" do
    get api_project_path(projects(:side))
    non_member = [ response.status, response.body ]

    get api_project_path(id: 0)

    assert_equal [ 404, response.body ], non_member
    assert_equal non_member, [ response.status, response.body ]
  end

  test "non-member cannot change or archive the project" do
    patch api_project_path(projects(:side)), params: { title: "Mine" }, as: :json
    assert_response :not_found
    delete api_project_path(projects(:side))
    assert_response :not_found
    assert_nil projects(:side).reload.archived_at
  end

  test "member tries to rename" do
    sign_in_as users(:two)

    patch api_project_path(projects(:goal)), params: { title: "Renamed" }, as: :json

    assert_response :forbidden
    assert_equal "Goalner", projects(:goal).reload.title
  end

  test "owner renames and changes the short name" do
    patch api_project_path(projects(:goal)), params: { title: "Renamed", short_name: "REN" }, as: :json

    assert_response :success
    assert_equal [ "Renamed", "REN" ], projects(:goal).reload.slice(:title, :short_name).values
  end

  test "owner archives: the project disappears for every member" do
    delete api_project_path(projects(:goal))
    assert_response :no_content

    [ users(:one), users(:two) ].each do |member|
      sign_in_as member
      get api_projects_path
      assert_not_includes response.parsed_body.map { |p| p["id"] }, projects(:goal).id

      get api_project_path(projects(:goal))
      assert_response :not_found
    end
    assert Project.exists?(projects(:goal).id), "archived data is kept"
  end

  test "member leaves: the project disappears and their tasks become unassigned" do
    project = projects(:goal)
    task = project.tasks.create!(number: 1, title: "T", creator: users(:one), assignee: users(:two))
    sign_in_as users(:two)

    delete api_project_membership_path(project)

    assert_response :no_content
    assert_nil task.reload.assignee_id
    get api_projects_path
    assert_not_includes response.parsed_body.map { |p| p["id"] }, project.id
    get api_project_path(project)
    assert_response :not_found
  end

  test "owner tries to leave" do
    delete api_project_membership_path(projects(:goal))

    assert_response :forbidden
    assert projects(:goal).member?(users(:one))
  end

  # Changes missing a clone

  test "project with a stuck change: OPS is listed with 1 change missing a clone, every other project with 0, and opening it says 1 too" do
    ops = Project.create!(title: "Ops", short_name: "OPS", owner: users(:one))
    fish = create_agent(ops, name: "Fish")
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    ops.project_changes.create!(name: "sync-docs").update!(agent: fish.user, agent_taken_at: Time.current)
    ops.project_changes.create!(name: "old-docs").tap { |change| change.update!(agent: fish.user, agent_taken_at: Time.current) }.archive!(by: users(:one))
    AgentLease.lease!(agent: fish, runner: laptop, cloned_project_ids: [ projects(:goal).id ])

    get api_projects_path

    assert_response :success
    assert_equal({ "GOAL" => 0, "OPS" => 1 }, response.parsed_body.to_h { |project| project.values_at("short_name", "changes_missing_clone") })
    get api_project_path(ops)
    assert_equal 1, response.parsed_body["changes_missing_clone"]
    get api_project_path(projects(:goal))
    assert_equal 0, response.parsed_body["changes_missing_clone"]
  end

  test "clone registered: once the runner leases the agent again naming a clone of OPS, OPS is listed with 0" do
    ops = Project.create!(title: "Ops", short_name: "OPS", owner: users(:one))
    fish = create_agent(ops, name: "Fish")
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    ops.project_changes.create!(name: "sync-docs").update!(agent: fish.user, agent_taken_at: Time.current)
    AgentLease.lease!(agent: fish, runner: laptop, cloned_project_ids: [])

    AgentLease.lease!(agent: fish, runner: laptop, cloned_project_ids: [ ops.id ])
    get api_projects_path

    assert_equal({ "GOAL" => 0, "OPS" => 0 }, response.parsed_body.to_h { |project| project.values_at("short_name", "changes_missing_clone") })
  end

  test "the projects list counts changes missing a clone in a fixed number of queries" do
    count_queries = lambda do
      queries = 0
      callback = ->(*, payload) { queries += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get api_projects_path }
      queries
    end
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    add_project = lambda do |short_name|
      project = Project.create!(title: short_name, short_name:, owner: users(:one))
      agent = create_agent(project, name: "Agent #{short_name}")
      project.project_changes.create!(name: "sync-docs").update!(agent: agent.user)
      AgentLease.lease!(agent:, runner: laptop, cloned_project_ids: [])
    end

    add_project.("OPS")
    one = count_queries.()
    %w[MNT SCH DOC].each { |short_name| add_project.(short_name) }

    assert_equal one, count_queries.()
    assert_equal [ 0, 1, 1, 1, 1 ], response.parsed_body.map { |project| project["changes_missing_clone"] }.sort
  end

  test "with a personal token: the project is created as in the app, with the token's owner as owner and only member" do
    post api_projects_path, params: { title: "mynewthing", short_name: "MNT" }, headers: { "Authorization" => "Bearer glnr_two_goal_read_write" }, as: :json

    assert_response :created
    project = Project.find_by!(short_name: "MNT")
    assert_equal [ "mynewthing", users(:two) ], [ project.title, project.owner ]
    assert_equal [ users(:two) ], project.members.to_a
    assert_equal Project::DEFAULT_COLUMNS, project.statuses.map(&:title)
  end
end
