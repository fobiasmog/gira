require "test_helper"

class SentryTest < ActiveSupport::TestCase
  test "before_send removes request bodies, cookies, IP addresses and user details" do
    configuration = Sentry::Configuration.new
    configuration.data_collection.user_info = true
    configuration.data_collection.cookies.mode = :deny_list
    configuration.data_collection.http_bodies = [ :incoming_request ]

    event = Sentry::ErrorEvent.new(configuration: configuration)
    event.user = { id: 7, email: "ada@example.com", ip_address: "203.0.113.9" }
    event.rack_env = Rack::MockRequest.env_for("https://goalner.test/api/projects/1/changes/2/comments",
      method: "POST", input: "body=private+text", "CONTENT_TYPE" => "application/x-www-form-urlencoded",
      "HTTP_COOKIE" => "session_id=abc", "REMOTE_ADDR" => "203.0.113.9", "HTTP_X_FORWARDED_FOR" => "203.0.113.9")
    assert event.request.data.present?, "precondition: the unscrubbed event carries a body"

    payload = SentryScrubber.call(event, {}).to_json_compatible.to_s

    assert_equal({ id: 7 }, event.user)
    assert_nil event.request.data
    assert_nil event.request.cookies
    assert_no_match(/private text|private\+text|session_id|abc|203\.0\.113\.9|ada@example/, payload)
  end

  test "before_send removes the Authorization header of a token request" do
    event = Sentry::ErrorEvent.new(configuration: Sentry::Configuration.new)
    event.rack_env = Rack::MockRequest.env_for("https://goalner.test/api/projects/1/tasks",
      method: "POST", "HTTP_AUTHORIZATION" => "Bearer glnr_secret_token_value")
    assert_includes event.request.headers.keys, "Authorization", "precondition: the unscrubbed event carries the header"

    payload = SentryScrubber.call(event, {}).to_json_compatible.to_s

    assert_not_includes event.request.headers.keys, "Authorization"
    assert_no_match(/glnr_secret_token_value/, payload)
  end

  # add-agents design.md, decision 7: the MCP server sends its service key
  # with every API request it makes.
  test "before_send removes the MCP server's service key header" do
    event = Sentry::ErrorEvent.new(configuration: Sentry::Configuration.new)
    event.rack_env = Rack::MockRequest.env_for("https://goalner.test/api/me",
      "HTTP_X_GOALNER_SERVICE_KEY" => "the-mcp-service-key-value", "HTTP_ACCEPT" => "application/json")
    assert_includes event.request.headers.keys, "X-Goalner-Service-Key", "precondition: the unscrubbed event carries the header"

    payload = SentryScrubber.call(event, {}).to_json_compatible.to_s

    assert_not_includes event.request.headers.keys, "X-Goalner-Service-Key"
    assert_includes event.request.headers.keys, "Accept"
    assert_no_match(/the-mcp-service-key-value/, payload)
  end

  test "Sentry is configured to collect no personal data" do
    data_collection = Sentry.configuration.data_collection

    assert_not data_collection.user_info
    assert_empty data_collection.http_bodies
    assert_equal SentryScrubber, Sentry.configuration.before_send
  end
end
