require "test_helper"

# Takes at the same moment, through the API (spec change-requests, "Take a
# request", "Two agents at once", and "Request in progress", "Two projects
# at once" and "Two agents in two projects at once"; add-change-requests
# design.md, decision 5; agents-can-switch-between-changes design.md,
# decisions 2 and 11). Each take runs in its own thread with its own
# database connection, so the test runs outside a transaction and deletes
# what it created.
#
# Fish and Heron are agents of GOAL and SIDE, TEST and OPS in the
# scenarios, with tokens issued by a member of both, which reach both.
class RequestClaimRaceTest < ActionDispatch::IntegrationTest
  self.use_transactional_tests = false

  # Seconds within which every take of a race must be answered.
  ANSWER_WITHIN = 10

  setup do
    @project = projects(:goal)
    @ops = projects(:side)
    @agents = %w[Fish Heron].map { |name| create_agent(@project, name:) }
    @agents.each { |agent| @ops.memberships.create!(user: agent.user) }
    @tokens = @agents.map { |agent| issue_agent_token(agent, issuer: users(:two)) }
    @changes = []
  end

  teardown do
    user_ids = @agents.map(&:user_id)
    changes = Change.where(id: @changes.map(&:id))
    ChangeEvent.where(change: changes).delete_all
    ChangeRequest.where(change: changes).delete_all
    changes.delete_all
    @agents.each { |agent| agent.user.avatar.purge } # every new user gets one, and delete_all would leave its blob
    ApiToken.where(user_id: user_ids).delete_all
    Membership.where(user_id: user_ids).delete_all
    Agent.where(user_id: user_ids).delete_all
    User.where(id: user_ids).delete_all
  end

  def fish = @agents.first
  def heron = @agents.last
  def token_of(agent) = @tokens[@agents.index(agent)]

  def create_change(project, name, **attributes)
    project.project_changes.create!(name:, **attributes).tap { |change| @changes << change }
  end

  # The explore request of a new change of project with no agent.
  def pool_request(project, name) = ChangeRequest.ask!(change: create_change(project, name), kind: "explore", by: users(:two))

  # Takes of [agent, project] pairs, all at the same moment, each in its own
  # thread with its own session. Returns [status, request] for each, in the
  # order given, once every take is answered, which must be within
  # ANSWER_WITHIN seconds.
  def take_at_once(*takes)
    go = Queue.new
    threads = takes.map do |agent, project|
      Thread.new do
        session = open_session
        go.pop
        session.post claim_api_project_requests_path(project), headers: bearer(token_of(agent)), as: :json
        [ session.response.status, session.response.parsed_body["request"] ]
      end
    end
    takes.size.times { go << true }
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + ANSWER_WITHIN
    threads.each do |thread|
      assert thread.join([ deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC), 0 ].max), "a take was not answered within #{ANSWER_WITHIN} seconds"
    end
    threads.map(&:value)
  end

  def in_progress_of(agent) = ChangeRequest.in_progress_for(agent.user).to_a

  test "two agents at once: one of them gets the only waiting request, and the other none" do
    change = create_change(@project, "export-csv")
    ChangeRequest.ask!(change:, kind: "explore", by: users(:one))

    results = take_at_once([ fish, @project ], [ heron, @project ])

    assert_equal [ 200, 200 ], results.map(&:first)
    taken = results.map(&:last).compact
    assert_equal 1, taken.size, results.inspect
    winner = @agents.find { |agent| agent.name == taken.sole.dig("taken_by", "name") }
    assert_equal [ winner.user_id, true ], [ change.reload.agent_id, change.agent_on? ]
  end

  test "two projects at once: one of Fish's takes returns a request, which is its request in progress, and the other none" do
    requests = [ pool_request(@project, "export-csv"), pool_request(@ops, "sync-docs") ]

    results = take_at_once([ fish, @project ], [ fish, @ops ])

    assert_equal [ 200, 200 ], results.map(&:first)
    taken = results.map(&:last).compact
    assert_equal 1, taken.size, results.inspect
    assert_equal [ taken.sole["id"] ], in_progress_of(fish).map(&:id)
    assert_equal [ "taken", "waiting" ].sort, requests.map { |request| request.reload.state }.sort
  end

  test "two agents in two projects at once: each request is taken once, each agent has at most one request in progress, and every take is answered" do
    requests = [ pool_request(@project, "export-csv"), pool_request(@ops, "sync-docs") ]

    results = take_at_once([ fish, @project ], [ fish, @ops ], [ heron, @project ], [ heron, @ops ])

    assert_equal [ 200 ] * 4, results.map(&:first)
    taken = results.map(&:last).compact.map { |request| request["id"] }
    assert_equal requests.map(&:id).sort, taken.sort, results.inspect
    @agents.each { |agent| assert_operator in_progress_of(agent).size, :<=, 1, "#{agent.name} has more than one request in progress" }
    assert_equal requests.map(&:id).sort, (in_progress_of(fish) + in_progress_of(heron)).map(&:id).sort
  end

  test "two agents on changes waiting for people: one of them gets the only waiting request, and the other none" do
    create_change(@project, "add-tags", agent: fish.user, agent_taken_at: Time.current)
    create_change(@project, "fix-login", agent: heron.user, agent_taken_at: Time.current)
    request = pool_request(@project, "rename-labels")

    results = take_at_once([ fish, @project ], [ heron, @project ])

    assert_equal [ 200, 200 ], results.map(&:first)
    taken = results.map(&:last).compact
    assert_equal [ request.id ], taken.map { |taken_request| taken_request["id"] }, results.inspect
    winner = @agents.find { |agent| agent.name == taken.sole.dig("taken_by", "name") }
    assert_equal [ winner.user_id, true ], [ request.change.reload.agent_id, request.change.agent_on? ]
    assert_equal 2, Change.kept.on_by(winner.user).count
  end
end
