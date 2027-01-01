require "test_helper"
require "support/route_table"

# Spec agent-runners, "Runner authentication", "Lease an agent", "One lease
# per agent", "Renewing and ending a lease" and "Clones of a lease"; spec
# security-baseline,
# "Cross-site request forgery protection" and "Deny by default";
# add-runners-and-workspaces design.md, decisions 1, 2 and 4. goal: one
# (owner, "Bob") and two. side: two (owner) and stranger.
class Api::Runners::LeasesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @bob = users(:one)
    @goal = projects(:goal)
    @fish = create_agent(@goal, name: "Fish")
    @laptop = Runner.issue(user: @bob, name: "laptop").tap(&:save!)
  end

  def runner_headers(runner = @laptop) = bearer(runner.secret)

  # body: the optional JSON body, such as { clones: ["GOAL"] }.
  def lease_request(agent = @fish, runner: @laptop, body: nil)
    post api_runner_agent_lease_path(agent.user_id), params: body, headers: runner_headers(runner), as: :json
  end

  def leased = AgentLease.find(response.parsed_body.dig("lease", "id"))

  def error = response.parsed_body["error"]

  # Runner authentication

  test "read itself: the runner's name and its owner's, and its last contact recorded" do
    get api_runner_profile_path, headers: runner_headers

    assert_response :success
    assert_equal [ "laptop", "User One" ], [ response.parsed_body["name"], response.parsed_body.dig("owner", "name") ]
    assert @laptop.reload.last_contact_at > 1.minute.ago
  end

  test "agent token on a runner endpoint: 401, and no lease is created" do
    token = issue_agent_token(@fish, issuer: @bob)

    assert_no_difference -> { AgentLease.count } do
      post api_runner_agent_lease_path(@fish.user_id), headers: bearer(token), as: :json
    end

    assert_response :unauthorized
    assert_equal "invalid_runner_secret", error["code"]
  end

  test "every runner endpoint answers a session, an API token, a revoked or a missing secret with 401 and the error envelope" do
    revoked = Runner.issue(user: @bob, name: "old").tap(&:save!).tap(&:revoke!)
    sign_in_as @bob
    credentials = [ {}, bearer("glnr_two_goal_read_write"), bearer(revoked.secret), bearer("glnr_runner_unknown"), { "Authorization" => "Basic Ym9iOnNlY3JldA==" } ]

    RouteTable.routes.select { |route| RouteTable.sample_path(route).start_with?("/api/runner") }.each do |route|
      RouteTable.verbs(route).each do |verb|
        credentials.each do |headers|
          process verb.downcase.to_sym, RouteTable.sample_path(route), headers:, as: :json

          assert_equal [ 401, "invalid_runner_secret" ], [ response.status, error&.dig("code") ], "#{verb} #{RouteTable.sample_path(route)} #{headers.keys}"
        end
      end
    end
    assert_equal 0, AgentLease.count
  end

  test "runner request without a CSRF token: the lease is created" do
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    sign_in_as @bob

    lease_request

    assert_response :created
  ensure
    ActionController::Base.allow_forgery_protection = original
  end

  test "rate limit: 300 requests a minute per runner" do
    300.times { get api_runner_profile_path, headers: runner_headers }
    assert_response :success

    get api_runner_profile_path, headers: runner_headers
    assert_response :too_many_requests
    assert_equal "rate_limited", error["code"]

    other = Runner.issue(user: @bob, name: "desktop").tap(&:save!)
    get api_runner_profile_path, headers: runner_headers(other)
    assert_response :success
  end

  test "lease limit: 60 leases an hour per runner" do
    60.times { lease_request }
    assert_response :created

    assert_no_difference -> { AgentLease.count } do
      lease_request
    end
    assert_response :too_many_requests
  end

  # Lease an agent

  test "free agent: 201 with a lease, a run token, Fish's name and settings, GOAL with its short name, and no change" do
    @fish.update!(model: "opus", instructions: "Keep commits small.")

    lease_request

    assert_response :created
    body = response.parsed_body
    lease = AgentLease.find(body.dig("lease", "id"))
    assert_equal [ @laptop, @fish.user ], [ lease.runner, lease.agent ]
    assert_match(/\Aglnr_[1-9A-HJ-NP-Za-km-z]{40}\z/, body.dig("lease", "run_token"))
    assert_equal({ "id" => @fish.user_id, "name" => "Fish", "model" => "opus", "instructions" => "Keep commits small." }, body["agent"])
    assert_equal [ { "id" => @goal.id, "short_name" => "GOAL" } ], body["projects"]
    assert_nil body["change"]
    assert_nil @goal.memberships.find_by!(user: @fish.user).checked_in_at

    get api_projects_path, headers: bearer(body.dig("lease", "run_token"))
    assert_response :success
  end

  test "agent in the middle of a step: the change with its phase, base branch, session, workspace and the taken request" do
    change = @goal.project_changes.create!(name: "export-csv")
    ChangeRequest.ask!(change:, kind: "explore", by: @bob)
    first = AgentLease.lease!(agent: @fish, runner: @laptop)
    ChangeRequest.take!(project: @goal, agent: @fish.user, runner: @laptop).finish!(by: @fish.user, outcome: "done", comment: "Questions.")
    Workspace.record!(change:, runner: @laptop, path: "/home/bob/goalner/workspaces/GOAL/export-csv", branch: "export-csv")
    change.update!(phase: "proposed")
    implement = ChangeRequest.ask!(change:, kind: "implement", by: @bob)
    change.update!(effort: "high")
    ChangeRequest.take!(project: @goal, agent: @fish.user, runner: @laptop)
    change.reload.update!(effort: "low")

    lease_request

    assert_response :created
    assert first.reload.ended?
    body = response.parsed_body["change"]
    assert_equal [ change.id, "export-csv", "implementing", "main", change.reload.agent_session_id ], body.values_at("id", "name", "phase", "base_branch", "session_id")
    assert_equal({ "id" => @goal.id, "short_name" => "GOAL" }, body["project"])
    assert_equal [ "laptop", "/home/bob/goalner/workspaces/GOAL/export-csv", "export-csv", "active" ], [ body.dig("workspace", "runner", "name"), *body["workspace"].values_at("path", "branch", "state") ]
    assert_equal [ implement.id, "implement", "taken", "high" ], body["request"].values_at("id", "kind", "state", "effort")
  end

  test "restart mark in a lease: the restarted explore request Fish took is named marked, and one asked for as usual is not" do
    change = @goal.project_changes.create!(name: "export-csv")
    ChangeRequest.ask!(change:, kind: "explore", by: @bob)
    ChangeRequest.take!(project: @goal, agent: @fish.user)
    lease_request
    assert_equal [ "explore", false ], response.parsed_body.dig("change", "request").values_at("kind", "restart")

    change.restart_exploring!(idea: "Edited", by: @bob)
    restarted = ChangeRequest.take!(project: @goal, agent: @fish.user, runner: @laptop)
    lease_request

    assert_response :created
    body = response.parsed_body["change"]
    assert_equal [ restarted.id, "explore", "taken", true ], body["request"].values_at("id", "kind", "state", "restart")
    assert_equal change.reload.agent_session_id, body["session_id"]
  end

  test "agent its owner cannot see, unknown or deleted: 404, and no lease is created" do
    owl = create_agent(projects(:side), name: "Owl", created_by: users(:two))
    gone = create_agent(@goal, name: "Gone").tap(&:delete!)

    [ owl.user_id, gone.user_id, users(:two).id, 0 ].each do |id|
      post api_runner_agent_lease_path(id), headers: runner_headers, as: :json

      assert_response :not_found
      assert_equal "not_found", error["code"]
    end
    assert_equal 0, AgentLease.count
  end

  test "several changes and a step in progress: the change of the taken request, and not the one waiting for people" do
    export = @goal.project_changes.create!(name: "export-csv")
    export.update!(agent: @fish.user, agent_taken_at: Time.current)
    tags = @goal.project_changes.create!(name: "add-tags", phase: "proposed")
    implement = ChangeRequest.ask!(change: tags, kind: "implement", by: @bob)
    ChangeRequest.take!(project: @goal, agent: @fish.user)

    lease_request

    assert_response :created
    body = response.parsed_body["change"]
    assert_equal [ tags.id, "add-tags", tags.reload.agent_session_id ], body.values_at("id", "name", "session_id")
    assert_equal [ implement.id, "implement", "taken" ], body["request"].values_at("id", "kind", "state")
  end

  test "changes waiting for people: no change named" do
    %w[export-csv add-tags].each do |name|
      @goal.project_changes.create!(name:).update!(agent: @fish.user, agent_taken_at: Time.current)
    end

    lease_request

    assert_response :created
    assert_nil response.parsed_body["change"]
  end

  test "blocked step: no change named" do
    export = @goal.project_changes.create!(name: "export-csv", phase: "proposed")
    ChangeRequest.ask!(change: export, kind: "implement", by: @bob)
    ChangeRequest.take!(project: @goal, agent: @fish.user)
    assert Change.block_for_full_context!(project: @goal, agent: @fish.user)

    lease_request

    assert_response :created
    assert_nil response.parsed_body["change"]
  end

  test "an agent on a change of a project the owner does not share: leased, with no change named" do
    projects(:side).memberships.create!(user: @fish.user)
    theirs = projects(:side).project_changes.create!(name: "theirs")
    theirs.update!(agent: @fish.user, agent_taken_at: Time.current)

    lease_request

    assert_response :created
    assert_nil response.parsed_body["change"]
    assert_equal [ "GOAL" ], response.parsed_body["projects"].map { |project| project["short_name"] }
  end

  # Clones of a lease (agents-can-switch-between-changes design.md, decision
  # 10)

  test "clones named: Fish, whose run token reaches GOAL and OPS, leased naming GOAL, has a clone of GOAL and none of OPS, and the rest is as without" do
    ops = Project.create!(title: "Ops", short_name: "OPS", owner: @bob).tap { it.memberships.create!(user: @fish.user) }

    lease_request(body: { clones: [ "GOAL" ] })

    assert_response :created
    assert_equal [ @goal.id ], leased.cloned_project_ids
    assert_equal [ "GOAL", "OPS" ], response.parsed_body["projects"].map { |project| project["short_name"] }
    assert_nil response.parsed_body["change"]
    assert_not_includes leased.cloned_project_ids, ops.id
  end

  test "clones named: two projects of one short name both count" do
    other = Project.create!(title: "Other goal", short_name: "GOAL", owner: @bob).tap { it.memberships.create!(user: @fish.user) }

    lease_request(body: { clones: [ "GOAL" ] })

    assert_response :created
    assert_equal [ @goal.id, other.id ].sort, leased.cloned_project_ids.sort
  end

  test "clones not named: the lease's clones are unknown, and an empty list names none" do
    lease_request

    assert_response :created
    assert_nil leased.cloned_project_ids

    lease_request(body: { clones: [] })

    assert_response :created
    assert_equal [], leased.cloned_project_ids
  end

  test "project out of reach: Fish, whose run token reaches GOAL only, leased naming GOAL, SIDE and SCH, has a clone of GOAL only" do
    projects(:side).memberships.create!(user: @fish.user)

    lease_request(body: { clones: [ "GOAL", "SIDE", "SCH" ] })

    assert_response :created
    assert_equal [ @goal.id ], leased.cloned_project_ids
  end

  test "clones registered: a new lease of the same runner keeps the clones it names" do
    ops = Project.create!(title: "Ops", short_name: "OPS", owner: @bob).tap { it.memberships.create!(user: @fish.user) }
    lease_request(body: { clones: [ "GOAL" ] })
    first = leased

    lease_request(body: { clones: [ "GOAL", "OPS" ] })

    assert_response :created
    assert first.reload.ended?
    assert_equal [ @goal.id, ops.id ], leased.cloned_project_ids
  end

  # One lease per agent

  test "leased to another runner: 409 agent_leased, naming that runner and since when, and Fish keeps its lease" do
    first = AgentLease.lease!(agent: @fish, runner: @laptop)
    desktop = Runner.issue(user: @bob, name: "desktop").tap(&:save!)

    lease_request(runner: desktop)

    assert_response :conflict
    assert_equal [ "agent_leased", "laptop", first.created_at.as_json ], error.values_at("code", "runner", "leased_at")
    assert error["message"].present?
    assert first.reload.live?
  end

  test "same runner again: the first run token gets 401, and the new one works" do
    lease_request
    first = response.parsed_body.dig("lease", "run_token")
    lease_request
    second = response.parsed_body.dig("lease", "run_token")

    get api_projects_path, headers: bearer(first)
    assert_response :unauthorized
    get api_projects_path, headers: bearer(second)
    assert_response :success
  end

  test "workspace on another runner: 409 workspace_elsewhere, naming it, and no lease is created" do
    change = @goal.project_changes.create!(name: "export-csv")
    change.update!(agent: @fish.user, agent_taken_at: Time.current)
    Workspace.create!(change:, runner: @laptop, path: "/w/export-csv", branch: "export-csv", base_branch: "main")
    desktop = Runner.issue(user: @bob, name: "desktop").tap(&:save!)

    lease_request(runner: desktop)

    assert_response :conflict
    assert_equal [ "workspace_elsewhere", "laptop" ], error.values_at("code", "runner")
    assert_equal 0, AgentLease.count
  end

  # Renewing and ending a lease

  test "release: the run token gets 401, releasing again succeeds, and any of Bob's runners can lease Fish" do
    lease_request
    lease_id = response.parsed_body.dig("lease", "id")
    run_token = response.parsed_body.dig("lease", "run_token")

    delete api_runner_lease_path(lease_id), headers: runner_headers
    assert_response :no_content
    delete api_runner_lease_path(lease_id), headers: runner_headers
    assert_response :no_content

    get api_projects_path, headers: bearer(run_token)
    assert_response :unauthorized
    lease_request(runner: Runner.issue(user: @bob, name: "desktop").tap(&:save!))
    assert_response :created
  end

  test "release: Fish is offline at once, and a stale release of its ended lease does not take the next one offline" do
    lease_request
    lease_id = response.parsed_body.dig("lease", "id")
    run_token = response.parsed_body.dig("lease", "run_token")
    post claim_api_project_requests_path(@goal), headers: bearer(run_token)
    assert_response :success
    membership = @goal.memberships.find_by!(user: @fish.user)
    assert Agent.online?(membership.checked_in_at, @fish.reload.stopped_at)

    delete api_runner_lease_path(lease_id), headers: runner_headers
    assert_response :no_content
    assert_equal membership.checked_in_at, membership.reload.checked_in_at
    assert_not Agent.online?(membership.checked_in_at, @fish.reload.stopped_at)

    lease_request
    post claim_api_project_requests_path(@goal), headers: bearer(response.parsed_body.dig("lease", "run_token"))
    delete api_runner_lease_path(lease_id), headers: runner_headers
    assert Agent.online?(membership.reload.checked_in_at, @fish.reload.stopped_at)
  end

  test "another runner's lease: 404, and it lives on" do
    lease = AgentLease.lease!(agent: @fish, runner: @laptop)
    desktop = Runner.issue(user: @bob, name: "desktop").tap(&:save!)

    delete api_runner_lease_path(lease), headers: runner_headers(desktop)

    assert_response :not_found
    assert lease.reload.live?
  end

  # Privacy-preserving logs (task 3.8)

  test "lease request logged: neither the runner secret nor the run token is" do
    output = StringIO.new
    loggers = { Rails => Rails.logger, ActionController::Base => ActionController::Base.logger, ActiveRecord::Base => ActiveRecord::Base.logger }
    loggers.each_key { |owner| owner.logger = ActiveSupport::Logger.new(output) }

    lease_request

    log = output.string
    assert_includes log, "Api::Runners::LeasesController#create"
    assert_not_includes log, @laptop.secret
    assert_not_includes log, response.parsed_body.dig("lease", "run_token")
  ensure
    loggers.each { |owner, logger| owner.logger = logger }
  end

  # Agents a runner can run

  test "list: the agents the owner can see, by name, with the projects they share and their live leases, and nothing changes" do
    projects(:side).memberships.create!(user: @fish.user)
    create_agent(projects(:side), name: "Owl", created_by: users(:two))
    create_agent(@goal, name: "Newt").delete!
    heron = create_agent(@goal, name: "Heron")
    started = Time.utc(2026, 11, 27, 14, 5)
    travel_to(started) { AgentLease.lease!(agent: @fish, runner: @laptop) }
    desktop = Runner.issue(user: @bob, name: "desktop").tap(&:save!)

    travel_to(started + 1.minute) { get api_runner_agents_path, headers: runner_headers(desktop) }

    assert_response :success
    assert_equal [
      { "id" => @fish.user_id, "name" => "Fish", "projects" => [ "GOAL" ],
        "lease" => { "runner" => { "name" => "laptop" }, "this_runner" => false, "since" => started.as_json } },
      { "id" => heron.user_id, "name" => "Heron", "projects" => [ "GOAL" ], "lease" => nil }
    ], response.parsed_body
    assert_equal 1, AgentLease.count
    assert_nil @goal.memberships.find_by!(user: @fish.user).checked_in_at
  end
end
