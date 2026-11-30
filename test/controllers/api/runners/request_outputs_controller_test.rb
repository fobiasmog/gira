require "test_helper"

# Spec run-logs, "Send output" and "Output cap"; spec agent-runners,
# "Runner authentication" ("Session on the output endpoint");
# add-change-run-log design.md, decision 6. goal: one (owner, "Bob") and
# two.
class Api::Runners::RequestOutputsControllerTest < ActionDispatch::IntegrationTest
  STREAM = "aaaaaaaa-1111-4111-8111-111111111111".freeze

  setup do
    @bob = users(:one)
    @goal = projects(:goal)
    @fish = create_agent(@goal, name: "Fish")
    @heron = create_agent(@goal, name: "Heron")
    @laptop = Runner.issue(user: @bob, name: "laptop").tap(&:save!)
    @change = @goal.project_changes.create!(name: "export-csv")
    @implement = ChangeRequest.ask!(change: @change, kind: "implement", by: @bob).taken_by!(@fish.user)
  end

  def lease(agent = @fish, runner: @laptop) = AgentLease.lease!(agent:, runner:)

  def send_lines(request = @implement, lines: three_lines, stream: STREAM, headers: bearer(@laptop.secret))
    post api_runner_request_output_path(request), params: { stream:, lines: }, headers:, as: :json
  end

  def three_lines = [ { seq: 1, text: "[14:05:01] Starting session" }, { seq: 2, text: "  → Read: app/models/change.rb" }, { seq: 3, text: "  Done." } ]

  def texts(request = @implement) = request.output_lines.pluck(:text)

  def error = response.parsed_body["error"]

  test "lines arrive: the request's output ends with them, and the answer says how many were added" do
    lease

    send_lines

    assert_response :success
    assert_equal({ "received" => 3, "cut" => false }, response.parsed_body)
    assert_equal [ "[14:05:01] Starting session", "  → Read: app/models/change.rb", "  Done." ], texts
  end

  test "batch sent again: its lines are kept once" do
    lease
    send_lines

    send_lines

    assert_response :success
    assert_equal 0, response.parsed_body["received"]
    assert_equal 3, texts.size
  end

  test "after the request was finished, cancelled, or its change archived: the lines are added" do
    lease
    @implement.finish!(by: @fish.user, outcome: "done", comment: "Done.")
    send_lines(lines: [ { seq: 1, text: "[14:06:02] The run ended after 1m 1s, $0.25 for the session so far" } ])
    assert_response :success

    @change.archive!(by: @bob)
    send_lines(lines: [ { seq: 2, text: "[14:06:03] Released Fish" } ])
    assert_response :success

    assert_equal [ "[14:06:02] The run ended after 1m 1s, $0.25 for the session so far", "[14:06:03] Released Fish" ], texts
  end

  test "another agent's request: 404, and its output is unchanged" do
    lease
    theirs = ChangeRequest.ask!(change: @goal.project_changes.create!(name: "add-tags"), kind: "explore", by: @bob).taken_by!(@heron.user)

    send_lines(theirs)

    assert_response :not_found
    assert_empty texts(theirs)
  end

  test "lease ended, lapsed, held by another runner, or never taken: 404" do
    lease.end!
    send_lines
    assert_response :not_found

    travel_to(6.minutes.ago) { lease }
    send_lines
    assert_response :not_found

    desktop = Runner.issue(user: @bob, name: "desktop").tap(&:save!)
    lease(runner: desktop)
    send_lines
    assert_response :not_found

    waiting = ChangeRequest.ask!(change: @goal.project_changes.create!(name: "add-tags"), kind: "explore", by: @bob)
    send_lines(waiting, headers: bearer(desktop.secret))
    assert_response :not_found

    assert_empty texts
  end

  test "a request that does not exist: 404" do
    lease

    post api_runner_request_output_path(0), params: { stream: STREAM, lines: three_lines }, headers: bearer(@laptop.secret), as: :json

    assert_response :not_found
    assert_equal "not_found", error["code"]
  end

  test "a malformed batch or more than 1,000 lines: 422, and nothing is added" do
    lease
    batches = [
      { stream: "not-a-uuid", lines: three_lines },
      { stream: nil, lines: three_lines },
      { stream: STREAM, lines: "  Done." },
      { stream: STREAM, lines: nil },
      { stream: STREAM, lines: [ { seq: "1", text: "x" } ] },
      { stream: STREAM, lines: [ { seq: 0, text: "x" } ] },
      { stream: STREAM, lines: [ { seq: 1, text: 5 } ] },
      { stream: STREAM, lines: [ { seq: 1 } ] },
      { stream: STREAM, lines: [ "  Done." ] },
      { stream: STREAM, lines: (1..1_001).map { |seq| { seq:, text: "line #{seq}" } } }
    ]

    batches.each do |batch|
      send_lines(**batch)

      assert_response :unprocessable_content, batch.inspect[0, 200]
      assert_equal "validation_failed", error["code"]
    end
    assert_empty texts
    assert_equal 0, @implement.reload.output_lines_count
  end

  test "1,000 lines: taken" do
    lease

    send_lines(lines: (1..1_000).map { |seq| { seq:, text: "line #{seq}" } })

    assert_response :success
    assert_equal 1_000, response.parsed_body["received"]
  end

  test "runaway run: the batch succeeds, and the answer says the output was cut" do
    lease
    @implement.update_columns(output_lines_count: ChangeRequest::OUTPUT_CAP, output_at: Time.current)

    send_lines

    assert_response :success
    assert_equal({ "received" => 0, "cut" => true }, response.parsed_body)
  end

  test "session on the output endpoint, and an API token: 401, and the request's output is unchanged" do
    lease
    sign_in_as @bob

    send_lines(headers: {})
    assert_response :unauthorized
    send_lines(headers: bearer("glnr_one_goal_read_write"))
    assert_response :unauthorized
    send_lines(headers: bearer(issue_agent_token(@fish, issuer: @bob)))
    assert_response :unauthorized

    assert_equal "invalid_runner_secret", error["code"]
    assert_empty texts
  end
end
