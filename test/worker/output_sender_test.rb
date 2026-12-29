require "test_helper"
require "support/stand_in_goalner"
require Rails.root.join("lib/goalner_worker/output_sender").to_s
require Rails.root.join("lib/goalner_worker/context_readers").to_s

# Sending the output of requests (spec agent-worker, "Send the output to
# Goalner" and "Send context readings"; spec run-logs, "Send output";
# add-change-run-log design.md, decisions 3 and 4; context-window-tracking
# design.md, decision 4), against the stand-in Goalner, with short waits.
class GoalnerWorkerOutputSenderTest < ActiveSupport::TestCase
  setup do
    @api = StandInGoalner.new
    @senders = []
  end

  teardown do
    @senders.each { |sender| sender.stop(0) }
    @api.stop
  end

  def sender(interval: 0.1, backoff: 0.1, backoff_max: 0.2, **options)
    GoalnerWorker::OutputSender.new(api: GoalnerWorker::Api.new(@api.url), secret: StandInGoalner::SECRET, interval:, backoff:, backoff_max:, **options)
      .tap { |sender| @senders << sender }
  end

  def wait_until(message, timeout: 5)
    deadline = Time.now + timeout
    until yield
      flunk "timed out waiting for #{message}" if Time.now > deadline
      sleep 0.02
    end
  end

  def seconds
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  end

  test "a batch per request, numbered from 1 per request in the stream of the process, in the order printed" do
    output = sender
    output.call(12, "[14:05:01] Goalner hands Fish request 20 instead. Stopping the run")
    output.call(12, "[14:05:01] Stopping the run")
    output.call(20, "[14:05:02] Starting session 1111 for the reply request 20")
    output.start

    wait_until("both batches") { @api.output(20).any? }

    batches = @api.output_batches
    assert_equal [ 12, 20 ], batches.map { |batch| batch["request_id"] }
    assert_equal [ [ 1, 2 ], [ 1 ] ], batches.map { |batch| batch["lines"].map { |line| line["seq"] } }
    assert_equal [ output.stream ], batches.map { |batch| batch["stream"] }.uniq
    assert_match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/, output.stream)
    assert_equal [ "[14:05:01] Goalner hands Fish request 20 instead. Stopping the run", "[14:05:01] Stopping the run" ], @api.output(12)
  end

  test "at most one batch per request every interval" do
    output = sender(interval: 0.5).start

    20.times do |index|
      output.call(12, "line #{index}")
      sleep 0.05
    end
    wait_until("every line") { @api.output(12).size == 20 }

    times = @api.output_batches.map { |batch| batch["at"] }
    assert_operator times.size, :<=, 4
    times.each_cons(2) { |earlier, later| assert_operator later - earlier, :>=, 0.45 }
  end

  test "Goalner unreachable for a while: the batch is sent again, less and less often, and the lines arrive once and in order" do
    @api.output_unreachable = true
    output = sender(backoff: 0.1, backoff_max: 0.4).start
    output.call(12, "line 1")
    output.call(12, "line 2")
    sleep 1.5
    attempts = @api.output_calls.size
    output.call(12, "line 3")

    @api.output_unreachable = false
    wait_until("the lines") { @api.output(12).size == 3 }

    assert_equal [ "line 1", "line 2", "line 3" ], @api.output(12)
    assert_operator attempts, :>=, 3
    assert_operator attempts, :<=, 7, "a 0.1 second wait doubling up to 0.4 makes about 5 attempts in 1.5 seconds"
  end

  test "a server error or a rate limit is sent again; a 404 is dropped" do
    @api.down = true
    output = sender.start
    output.call(12, "kept")
    wait_until("two attempts") { @api.output_calls.size >= 2 }
    @api.down = false
    wait_until("the line") { @api.output(12).any? }

    @api.output_refusal = 404
    output.call(13, "refused")
    wait_until("the refusal") { @api.output_batches.size == 2 }
    @api.output_refusal = nil
    output.call(13, "after")
    wait_until("the next line") { @api.output(13).any? }

    assert_equal [ "after" ], @api.output(13)
    assert_equal [ [ 2 ] ], @api.output_batches.last(1).map { |batch| batch["lines"].map { |line| line["seq"] } }
    assert_equal 3, @api.output_batches.size
  end

  test "at most limit lines wait, and the oldest are dropped" do
    output = sender(limit: 5)
    (1..8).each { |index| output.call(12, "line #{index}") }

    output.start
    wait_until("the lines") { @api.output(12).size == 5 }

    assert_equal (4..8).map { |index| "line #{index}" }, @api.output(12)
  end

  test "stop: what waits is sent once before the thread ends" do
    output = sender(interval: 10).start
    output.call(12, "first")
    wait_until("the first batch") { @api.output(12).any? }
    output.call(12, "The run ended after 1m 1s")

    output.stop(5)

    assert_equal [ "first", "The run ended after 1m 1s" ], @api.output(12)
  end

  test "stop while Goalner cannot be reached: one more try, and no waiting out the backoff" do
    @api.output_unreachable = true
    output = sender(backoff: 10, backoff_max: 10).start
    output.call(12, "line")
    wait_until("the first try") { @api.output_calls.any? }

    elapsed = seconds { output.stop(5) }

    assert_operator elapsed, :<, 2
    assert_equal 2, @api.output_calls.size
  end

  test "stop while Goalner does not answer: the thread ends after the wait it is given" do
    @api.output_hang = true
    output = sender.start
    output.call(12, "line")
    wait_until("a call") { @api.output_calls.any? }

    elapsed = seconds { output.stop(0.5) }

    assert_operator elapsed, :<, 1.5
    @api.output_hang = false
  end

  test "lines that are not valid UTF-8 are sent with replacement characters" do
    output = sender.start

    output.call(12, "caf\xC3".b)

    wait_until("the line") { @api.output(12).any? }
    assert_equal "caf�", @api.output(12).sole
  end

  # Unsent tool results (spec agent-worker, "Unsent tool results";
  # add-tool-results-to-run-log design.md, decision 5)

  def sent_results(id = 12) = @api.output_batches.select { |batch| batch["request_id"] == id }.flat_map { |batch| batch["results"].to_a }

  def result(output, index, size: 10, request_id: 12, **marks)
    output.result(request_id, "toolu_#{index}", "r#{index}".ljust(size, "."), error: false, cut: false, **marks)
  end

  test "results go in their request's batch with its lines and call ids, and alone when no line waits" do
    output = sender
    output.call(12, "  → Bash: ls", "toolu_1")
    output.result(12, "toolu_1", "README.md", error: false, cut: false)
    output.result(20, "toolu_2", "No such file", error: true, cut: false)
    output.start

    wait_until("both batches") { @api.output_batches.size == 2 }

    first, second = @api.output_batches
    assert_equal [ { "seq" => 1, "text" => "  → Bash: ls", "call_id" => "toolu_1" } ], first["lines"]
    assert_equal [ { "call_id" => "toolu_1", "text" => "README.md", "error" => false, "cut" => false } ], first["results"]
    assert_equal [ 20, [], [ { "call_id" => "toolu_2", "text" => "No such file", "error" => true, "cut" => false } ] ], second.values_at("request_id", "lines", "results")
  end

  test "a batch of lines alone carries no results, and a line with no call no call id" do
    output = sender.start
    output.call(12, "plain")

    wait_until("the batch") { @api.output_batches.any? }

    assert_nil @api.output_batches.sole["results"]
    assert_equal [ { "seq" => 1, "text" => "plain" } ], @api.output_batches.sole["lines"]
  end

  test "at most 100 results a batch, stopping once they reach 1,000,000 characters" do
    output = sender
    (1..150).each { |index| result(output, index) }
    (151..175).each { |index| result(output, index, size: 100_000) }
    output.start

    wait_until("every result") { sent_results.size == 175 }

    assert_equal [ 100, 60, 10, 5 ], @api.output_batches.map { |batch| batch["results"].size }
    assert_equal (1..175).map { |index| "toolu_#{index}" }, sent_results.map { |result| result["call_id"] }
  end

  test "Goalner unreachable during long output: all the lines, and the latest results up to 5,000,000 characters" do
    @api.output_unreachable = true
    output = sender.start
    output.call(12, "line 1")
    wait_until("the first try") { @api.output_calls.any? }

    (1..60).each do |index|
      result(output, index, size: 100_000)
      (0..2).each { |line| output.call(12, "line #{(index * 3) + line - 1}") }
    end
    (182..200).each { |index| output.call(12, "line #{index}") }
    @api.output_unreachable = false
    wait_until("the lines and results") { @api.output(12).size == 200 && sent_results.size == 50 }
    sleep 0.3

    assert_equal (1..200).map { |index| "line #{index}" }, @api.output(12)
    assert_equal (11..60).map { |index| "toolu_#{index}" }, sent_results.map { |result| result["call_id"] }
  end

  test "a full results queue drops the oldest results and leaves the lines queue alone" do
    output = sender(results_limit: 30, limit: 20)
    (1..10).each do |index|
      output.call(12, "line #{index}")
      result(output, index)
    end
    output.start

    wait_until("the lines") { @api.output(12).size == 10 }

    assert_equal (1..10).map { |index| "line #{index}" }, @api.output(12)
    assert_equal %w[toolu_8 toolu_9 toolu_10], sent_results.map { |result| result["call_id"] }
  end

  test "results are sent again with their batch, and once more on stop" do
    @api.output_unreachable = true
    output = sender(interval: 10).start
    result(output, 1)
    wait_until("two tries") { @api.output_calls.size >= 2 }
    @api.output_unreachable = false
    wait_until("the result") { sent_results.any? }
    result(output, 2)

    output.stop(5)

    assert_equal %w[toolu_1 toolu_2], sent_results.map { |result| result["call_id"] }.uniq
  end

  # Context readings

  def reading(output, tokens, request_id: 12, window: 1_000_000)
    output.reading(request_id, GoalnerWorker::ContextReading.new(at: Time.utc(2026, 12, 28, 21), provider: "anthropic", model: "claude-opus-5-5",
      effort: nil, tokens:, window:))
  end

  def sent_tokens(request_id = 12) = @api.readings(request_id).map { |each| each["tokens"] }

  test "readings go in their request's batch with its lines, numbered per request, and alone when no line waits" do
    output = sender
    output.call(12, "  → Bash: ls")
    reading(output, 1_000)
    reading(output, 2_000)
    reading(output, 9_000, request_id: 20, window: nil)
    output.start

    wait_until("both batches") { @api.output_batches.size == 2 }

    first, second = @api.output_batches
    assert_equal [ 1 ], first["lines"].map { |line| line["seq"] }
    assert_equal [ { "seq" => 1, "read_at" => "2026-12-28T21:00:00.000Z", "provider" => "anthropic", "model" => "claude-opus-5-5", "effort" => nil,
      "tokens" => 1_000, "window" => 1_000_000 }, { "seq" => 2, "read_at" => "2026-12-28T21:00:00.000Z", "provider" => "anthropic",
      "model" => "claude-opus-5-5", "effort" => nil, "tokens" => 2_000, "window" => 1_000_000 } ], first["readings"]
    assert_equal [ 20, [], [ 1 ], [ nil ] ], [ second["request_id"], second["lines"], second["readings"].map { |each| each["seq"] }, second["readings"].map { |each| each["window"] } ]
    assert_nil first["results"]
  end

  test "a batch of lines alone carries no readings" do
    output = sender.start
    output.call(12, "plain")

    wait_until("the batch") { @api.output_batches.any? }

    assert_nil @api.output_batches.sole["readings"]
  end

  test "at most 100 readings a batch" do
    output = sender
    (1..150).each { |tokens| reading(output, tokens) }
    output.start

    wait_until("every reading") { sent_tokens.size == 150 }

    assert_equal [ 100, 50 ], @api.output_batches.map { |batch| batch["readings"].size }
    assert_equal (1..150).to_a, sent_tokens
  end

  test "Goalner unreachable for a while: the readings of that time arrive once and in order" do
    @api.output_unreachable = true
    output = sender(backoff: 0.1, backoff_max: 0.2).start
    reading(output, 1_000)
    wait_until("two tries") { @api.output_calls.size >= 2 }
    reading(output, 2_000)

    @api.output_unreachable = false
    wait_until("the readings") { sent_tokens.size == 2 }
    sleep 0.3

    assert_equal [ 1_000, 2_000 ], sent_tokens
  end

  test "a full readings queue drops the oldest readings and leaves the lines and results alone" do
    output = sender(readings_limit: 3, limit: 20)
    (1..10).each do |index|
      output.call(12, "line #{index}")
      output.result(12, "toolu_#{index}", "r#{index}", error: false, cut: false)
      reading(output, index)
    end
    output.start

    wait_until("the lines") { @api.output(12).size == 10 && sent_results.size == 10 }

    assert_equal (1..10).map { |index| "line #{index}" }, @api.output(12)
    assert_equal [ 8, 9, 10 ], sent_tokens
  end

  test "readings are sent once more on stop" do
    output = sender(interval: 10).start
    reading(output, 1_000)
    wait_until("the first") { sent_tokens.any? }
    reading(output, 2_000)

    output.stop(5)

    assert_equal [ 1_000, 2_000 ], sent_tokens
  end
end
