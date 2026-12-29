require "test_helper"

# Spec run-logs, "Send output", "Output cap", "Send tool results" and "Tool
# results cap"; spec context-usage, "Send context readings" and "Malformed
# readings"; spec agent-runners, "Runner authentication" ("Session on the
# output endpoint"); add-change-run-log design.md, decision 6;
# add-tool-results-to-run-log design.md, decision 7. goal: one (owner, "Bob") and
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

  def send_lines(request = @implement, lines: three_lines, stream: STREAM, headers: bearer(@laptop.secret), **batch)
    post api_runner_request_output_path(request), params: { stream:, lines:, **batch }, headers:, as: :json
  end

  def result(call_id = "toolu_01", text = "40 runs, 0 failures", error: false, cut: false) = { call_id:, text:, error:, cut: }

  def kept_results(request = @implement) = request.tool_results.order(:id).map { |row| [ row.call_id, row.text, row.error, row.cut ] }

  def reading(seq = 1, tokens: 277_113, window: 1_000_000, effort: nil)
    { seq:, read_at: "2026-12-28T20:42:17.583Z", provider: "anthropic", model: "claude-opus-5-5", effort:, tokens:, window: }
  end

  def kept_readings(request = @implement) = request.context_readings.order(:seq).map { |row| row.as_api.merge(seq: row.seq) }

  def three_lines = [ { seq: 1, text: "[14:05:01] Starting session" }, { seq: 2, text: "  → Read: app/models/change.rb" }, { seq: 3, text: "  Done." } ]

  def texts(request = @implement) = request.output_lines.pluck(:text)

  def error = response.parsed_body["error"]

  test "lines arrive: the request's output ends with them, and the answer says how many were added" do
    lease

    send_lines

    assert_response :success
    assert_equal({ "received" => 3, "cut" => false, "results_received" => 0, "results_cut" => false, "readings_received" => 0 }, response.parsed_body)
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
    assert_equal({ "received" => 0, "cut" => true, "results_received" => 0, "results_cut" => false, "readings_received" => 0 }, response.parsed_body)
  end

  # Tool calls and their results

  test "lines of a tool call: they arrive with the call's id, and the other lines with none" do
    lease
    call = [ "→ Bash: cat > notes.txt <<'EOF'", "        one", "        two", "        EOF" ]

    send_lines(lines: [ { seq: 1, text: "[14:05:01] Starting session" } ] + call.each_with_index.map { |text, index| { seq: index + 2, text:, call_id: "toolu_01" } })

    assert_response :success
    assert_equal [ [ "[14:05:01] Starting session", nil ] ] + call.map { |text| [ text, "toolu_01" ] }, @implement.output_lines.pluck(:text, :call_id)
  end

  test "result arrives: it is kept with the request, the lines are added, and the answer says so" do
    lease

    send_lines(lines: [ { seq: 1, text: "→ Bash: bin/rails test", call_id: "toolu_01" } ], results: [ result, result("toolu_02", "No such file", error: true) ])

    assert_response :success
    assert_equal({ "received" => 1, "cut" => false, "results_received" => 2, "results_cut" => false, "readings_received" => 0 }, response.parsed_body)
    assert_equal [ [ "toolu_01", "40 runs, 0 failures", false, false ], [ "toolu_02", "No such file", true, false ] ], kept_results
    assert_equal [ "→ Bash: bin/rails test" ], texts
  end

  test "a batch with results and no lines, or results without their marks: taken, as not failed and not cut" do
    lease

    send_lines(lines: [], results: [ { call_id: "toolu_01", text: "done" } ])

    assert_response :success
    assert_equal [ [ "toolu_01", "done", false, false ] ], kept_results
  end

  test "result sent again: the request holds the call's result once" do
    lease
    send_lines(results: [ result ])

    send_lines(results: [ result ])

    assert_response :success
    assert_equal 0, response.parsed_body["results_received"]
    assert_equal 1, kept_results.size
  end

  test "a result over 100,000 characters is cut, and one past the cap is dropped with the answer saying so" do
    lease
    send_lines(results: [ result("toolu_01", "x" * 100_001) ])
    assert_equal [ "toolu_01", "x" * 100_000, false, true ], kept_results.first

    @implement.update_columns(results_size: ChangeRequest::RESULTS_CAP - 10)
    send_lines(lines: [ { seq: 4, text: "more" } ], results: [ result("toolu_02", "y" * 20) ])

    assert_response :success
    assert_equal({ "received" => 1, "cut" => false, "results_received" => 0, "results_cut" => true, "readings_received" => 0 }, response.parsed_body)
  end

  test "malformed result, or more than 100: 422, and neither the lines nor the results are added" do
    lease
    batches = [
      { results: [ { text: "no call id" } ] },
      { results: [ result.merge(call_id: "") ] },
      { results: [ result.merge(call_id: "toolu 01") ] },
      { results: [ result.merge(call_id: "x" * 101) ] },
      { results: [ result.merge(call_id: 7) ] },
      { results: [ result.merge(text: nil) ] },
      { results: [ result.merge(text: [ "a" ]) ] },
      { results: [ result.merge(error: "yes") ] },
      { results: [ result.merge(cut: 1) ] },
      { results: [ "40 runs" ] },
      { results: "40 runs" },
      { results: (1..101).map { |index| result("toolu_#{index}") } },
      { lines: [ { seq: 1, text: "x", call_id: "bad id" } ] },
      { lines: [ { seq: 1, text: "x", call_id: [ "toolu_01" ] } ] }
    ]

    batches.each do |batch|
      send_lines(**batch)

      assert_response :unprocessable_content, batch.inspect[0, 200]
      assert_equal "validation_failed", error["code"]
    end
    assert_empty texts
    assert_empty kept_results
  end

  test "100 results: taken" do
    lease

    send_lines(results: (1..100).map { |index| result("toolu_#{index}") })

    assert_response :success
    assert_equal 100, response.parsed_body["results_received"]
  end

  # Context readings

  test "readings arrive: the request has the lines and the readings, and the answer says how many readings were added" do
    lease

    send_lines(lines: three_lines.first(2), readings: [ reading(1, tokens: 90_000), reading(2, tokens: 91_500, window: nil), reading(3, effort: "high") ])

    assert_response :success
    assert_equal [ 2, 3 ], response.parsed_body.values_at("received", "readings_received")
    assert_equal 2, texts.size
    assert_equal [
      { seq: 1, provider: "anthropic", model: "claude-opus-5-5", effort: nil, tokens: 90_000, window: 1_000_000, read_at: Time.utc(2026, 12, 28, 20, 42, 17.583r) },
      { seq: 2, provider: "anthropic", model: "claude-opus-5-5", effort: nil, tokens: 91_500, window: nil, read_at: Time.utc(2026, 12, 28, 20, 42, 17.583r) },
      { seq: 3, provider: "anthropic", model: "claude-opus-5-5", effort: "high", tokens: 277_113, window: 1_000_000, read_at: Time.utc(2026, 12, 28, 20, 42, 17.583r) }
    ], kept_readings
  end

  test "a batch with readings and no lines: taken, and the request has no output" do
    lease

    send_lines(lines: [], readings: [ reading ])

    assert_response :success
    assert_equal [ 0, 1 ], response.parsed_body.values_at("received", "readings_received")
    assert_nil @implement.reload.output_at
  end

  test "readings sent again: the request has each once" do
    lease
    send_lines(lines: [], readings: [ reading(1), reading(2) ])

    send_lines(lines: [], readings: [ reading(1), reading(2) ])

    assert_response :success
    assert_equal 0, response.parsed_body["readings_received"]
    assert_equal 2, kept_readings.size
  end

  test "readings for another agent's request: 404, and its request has no readings" do
    lease
    theirs = ChangeRequest.ask!(change: @goal.project_changes.create!(name: "add-tags"), kind: "explore", by: @bob).taken_by!(@heron.user)

    send_lines(theirs, lines: [], readings: [ reading ])

    assert_response :not_found
    assert_empty kept_readings(theirs)
  end

  test "malformed reading, or more than 100: 422, and neither the lines nor the readings are added" do
    lease
    batches = [
      { readings: [ reading(1, tokens: -5) ] },
      { readings: (1..101).map { |seq| reading(seq) } },
      { readings: [ reading.except(:seq) ] },
      { readings: [ reading.merge(seq: 0) ] },
      { readings: [ reading.merge(seq: "1") ] },
      { readings: [ reading.except(:read_at) ] },
      { readings: [ reading.merge(read_at: "yesterday") ] },
      { readings: [ reading.except(:provider) ] },
      { readings: [ reading.merge(provider: "") ] },
      { readings: [ reading.merge(provider: "x" * 51) ] },
      { readings: [ reading.merge(model: "x" * 201) ] },
      { readings: [ reading.merge(model: "claude\nopus") ] },
      { readings: [ reading.merge(effort: "") ] },
      { readings: [ reading.merge(effort: "x" * 51) ] },
      { readings: [ reading.except(:tokens) ] },
      { readings: [ reading.merge(tokens: 1.5) ] },
      { readings: [ reading.merge(tokens: 2**31) ] },
      { readings: [ reading(1, window: 0) ] },
      { readings: [ reading.merge(window: "1M") ] },
      { readings: [ "277k" ] },
      { readings: "277k" }
    ]

    batches.each do |batch|
      send_lines(**batch)

      assert_response :unprocessable_content, batch.inspect[0, 200]
      assert_equal "validation_failed", error["code"]
    end
    assert_empty texts
    assert_empty kept_readings
  end

  test "100 readings: taken" do
    lease

    send_lines(lines: [], readings: (1..100).map { |seq| reading(seq) })

    assert_response :success
    assert_equal 100, response.parsed_body["readings_received"]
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
