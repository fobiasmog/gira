require "test_helper"

# Spec security-baseline, "Privacy-preserving logs and error tracking".
class LogFilteringTest < ActionDispatch::IntegrationTest
  test "failed sign-in logged: password and email are filtered" do
    output = StringIO.new
    original = ActionController::Base.logger
    ActionController::Base.logger = ActiveSupport::Logger.new(output)

    post session_path, params: { email_address: "victim@example.com", password: "hunter2-secret" }

    log = output.string
    assert_includes log, %("email_address" => "[FILTERED]")
    assert_includes log, %("password" => "[FILTERED]")
    assert_no_match(/victim@example\.com|hunter2-secret/, log)
  ensure
    ActionController::Base.logger = original
  end

  test "token request logged: the token value is not" do
    output = StringIO.new
    loggers = { Rails => Rails.logger, ActionController::Base => ActionController::Base.logger, ActiveRecord::Base => ActiveRecord::Base.logger }
    loggers.each_key { |owner| owner.logger = ActiveSupport::Logger.new(output) }
    headers = { "Authorization" => "Bearer glnr_two_goal_read_write" }

    get api_project_board_path(projects(:goal)), headers: headers
    post api_project_tasks_path(projects(:goal)), params: { title: "Logged" }, headers: headers, as: :json
    get api_project_tasks_path(projects(:goal), token: "glnr_two_goal_read")

    log = output.string
    assert_includes log, "Api::Projects::TasksController#create"
    assert_no_match(/glnr_two_goal_read/, log)
  ensure
    loggers.each { |owner, logger| owner.logger = logger }
  end

  # add-tool-results-to-run-log design.md, decision 8: the request log. SQL,
  # which inserts lines with their text, is logged at the debug level only,
  # below production's.
  test "output batch logged: the texts of its lines and results are not" do
    output = StringIO.new
    loggers = { ActionController::Base => ActionController::Base.logger }
    loggers.each_key { |owner| owner.logger = ActiveSupport::Logger.new(output) }
    fish = create_agent(projects(:goal), name: "Fish")
    runner = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    AgentLease.lease!(agent: fish, runner:)
    change = projects(:goal).project_changes.create!(name: "export-csv")
    request = ChangeRequest.ask!(change:, kind: "implement", by: users(:one)).taken_by!(fish.user)

    post api_runner_request_output_path(request), headers: bearer(runner.secret), as: :json, params: {
      stream: "aaaaaaaa-1111-4111-8111-111111111111",
      lines: [ { seq: 1, text: "→ Bash: cat config/master.key", call_id: "toolu_01" } ],
      results: [ { call_id: "toolu_01", text: "a-printed-secret-0123456789", error: false, cut: false } ]
    }

    log = output.string
    assert_includes log, "Api::Runners::RequestOutputsController#create"
    assert_includes log, %("text" => "[FILTERED]")
    assert_not_includes log, "config/master.key"
    assert_not_includes log, "a-printed-secret-0123456789"
  ensure
    loggers.each { |owner, logger| owner.logger = logger }
  end

  # add-agents design.md, decision 7.
  test "request through the MCP server logged: the service key is not" do
    output = StringIO.new
    loggers = { Rails => Rails.logger, ActionController::Base => ActionController::Base.logger, ActiveRecord::Base => ActiveRecord::Base.logger }
    loggers.each_key { |owner| owner.logger = ActiveSupport::Logger.new(output) }
    service_key = Rails.configuration.x.oauth.service_key
    agent = create_agent(projects(:goal))
    token = issue_agent_token(agent, issuer: users(:two), channels: %w[mcp])
    output.truncate(0)

    get api_project_board_path(projects(:goal)), headers: bearer(token).merge(ApiTokenAuthentication::SERVICE_KEY_HEADER => service_key)
    get api_project_board_path(projects(:goal)), headers: bearer(token).merge(ApiTokenAuthentication::SERVICE_KEY_HEADER => "a-wrong-service-key")

    log = output.string
    assert_includes log, "Api::Projects::BoardsController#show"
    assert_not_includes log, service_key
    assert_not_includes log, "a-wrong-service-key"
    assert_not_includes log, token
  ensure
    loggers.each { |owner, logger| owner.logger = logger }
  end

  test "OAuth flow logged: codes, verifiers and tokens are not" do
    output = StringIO.new
    loggers = { Rails => Rails.logger, ActionController::Base => ActionController::Base.logger, ActiveRecord::Base => ActiveRecord::Base.logger }
    loggers.each_key { |owner| owner.logger = ActiveSupport::Logger.new(output) }

    tokens = connect(users(:two), oauth_applications(:cursor))
    code = Rack::Utils.parse_query(output.string[/Redirected to (\S+)/, 1].to_s.split("?", 2).last)["code"]
    refreshed = refresh(tokens["refresh_token"], oauth_applications(:cursor))

    log = output.string
    assert_includes log, "Oauth::TokensController#create"
    assert_equal "[FILTERED]", code
    [ @pkce.verifier, tokens["access_token"], tokens["refresh_token"], refreshed["access_token"], refreshed["refresh_token"] ].each do |secret|
      assert_not_includes log, secret
    end
  ensure
    loggers.each { |owner, logger| owner.logger = logger }
  end
end
