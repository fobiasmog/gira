require "test_helper"
require "support/stand_in_goalner"
require Rails.root.join("lib/goalner_worker/output_sender").to_s

# Sending the output of requests (spec agent-worker, "Send the output to
# Goalner"; spec run-logs, "Send output"; add-change-run-log design.md,
# decisions 3 and 4), against the stand-in Goalner, with short waits.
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
end
