require "test_helper"
require Rails.root.join("lib/goalner_worker/context_readers").to_s

# Spec agent-worker, "Context readings from the run" and "Window of a model";
# context-window-tracking design.md, decisions 1 to 3.
class GoalnerWorkerContextReadersTest < ActiveSupport::TestCase
  RUN = Rails.root.join("test/fixtures/files/worker/claude_code_run.jsonl")
  NOW = Time.utc(2026, 12, 28, 21, 0)

  setup do
    @reader = GoalnerWorker::ContextReaders::ClaudeCode.new(clock: -> { NOW })
  end

  def turn(id, input: 2, written: 281, read: 276_528, model: "claude-opus-5-5", parent: nil, at: "2026-12-28T20:42:17.583Z")
    { "type" => "assistant", "parent_tool_use_id" => parent, "timestamp" => at,
      "message" => { "id" => id, "model" => model, "content" => [], "usage" => { "input_tokens" => input, "cache_creation_input_tokens" => written,
        "cache_read_input_tokens" => read, "output_tokens" => 32 } } }
  end

  def result(windows = { "claude-opus-5-5" => 1_000_000 }, at: "2026-12-28T20:43:00.000Z")
    { "type" => "result", "subtype" => "success", "written_at" => at, "modelUsage" => windows.transform_values { |window| { "contextWindow" => window } } }
  end

  test "turn of the run: the input, cache-creation and cache-read tokens, the model, anthropic, and the turn's time" do
    reading = @reader.read(turn("msg_1"))

    assert_equal GoalnerWorker::ContextReading.new(at: Time.utc(2026, 12, 28, 20, 42, 17.583r), provider: "anthropic", model: "claude-opus-5-5",
      effort: nil, tokens: 276_811, window: nil), reading
    assert_equal({ seq: 4, read_at: "2026-12-28T20:42:17.583Z", provider: "anthropic", model: "claude-opus-5-5", effort: nil, tokens: 276_811, window: nil },
      reading.to_batch(4))
  end

  test "subagent turn: no reading" do
    assert_nil @reader.read(turn("msg_sub", read: 30_000, parent: "toolu_01"))
  end

  test "turn in several messages: one reading for the turn" do
    readings = [ turn("msg_1"), turn("msg_1"), turn("msg_1"), turn("msg_2", read: 277_000) ].map { |message| @reader.read(message) }

    assert_equal [ 276_811, nil, nil, 277_283 ], readings.map { |reading| reading&.tokens }
  end

  test "the effort of the init message goes on the run's readings, and the next run starts without it" do
    @reader.read({ "type" => "system", "subtype" => "init", "model" => "claude-opus-5-5", "effort" => "high" })
    assert_equal "high", @reader.read(turn("msg_1")).effort

    @reader.start_run
    @reader.read({ "type" => "system", "subtype" => "init", "effort" => nil })
    assert_nil @reader.read(turn("msg_2")).effort
  end

  test "a message without usage, model or id, with odd tokens, or of another type gives no reading" do
    broken = [ turn("msg_1").tap { |m| m["message"].delete("usage") }, turn("msg_2").tap { |m| m["message"]["model"] = nil },
      turn(nil), turn("msg_3", input: -1), turn("msg_4", read: "many"), { "type" => "user" }, { "type" => "assistant" }, "text", nil ]

    assert_equal [ nil ] * broken.size, broken.map { |message| @reader.read(message) }
  end

  test "a missing or bad timestamp: the time the reader read it" do
    assert_equal NOW, @reader.read(turn("msg_1", at: nil)).at
    assert_equal NOW, @reader.read(turn("msg_2", at: "yesterday")).at
  end

  test "first run of a model: the result names the window, and the last reading comes again with it at the result's time" do
    @reader.read(turn("msg_1", read: 100_000))
    @reader.read(turn("msg_2"))

    again = @reader.read(result)

    assert_equal [ 276_811, 1_000_000, Time.utc(2026, 12, 28, 20, 43) ], [ again.tokens, again.window, again.at ]
    assert_equal({ "claude-opus-5-5" => 1_000_000 }, @reader.windows)
  end

  test "later run: every reading of that model has the window, and the result sends nothing again" do
    @reader.read(turn("msg_1"))
    @reader.read(result)
    @reader.start_run

    assert_equal [ 1_000_000, 1_000_000 ], [ @reader.read(turn("msg_2")).window, @reader.read(turn("msg_3")).window ]
    assert_nil @reader.read(turn("msg_4", model: "claude-haiku-5-5")).window
    assert_nil @reader.read(result({ "claude-opus-5-5" => 1_000_000 })), "the haiku reading has no window and none came"
  end

  test "a result without a window, or with a bad one, teaches nothing and sends nothing again" do
    @reader.read(turn("msg_1"))

    assert_nil @reader.read(result({ "claude-opus-5-5" => 0 }))
    assert_nil @reader.read({ "type" => "result", "modelUsage" => { "claude-opus-5-5" => {} } })
    assert_empty @reader.windows
  end

  test "replaying a recorded run: one reading per turn, 276,811 tokens last, and the last one again with the window" do
    readings = RUN.each_line.filter_map { |line| @reader.read(JSON.parse(line)) }

    assert_equal 8, readings.size
    assert_equal [ 7, 1 ], readings.partition { |reading| reading.window.nil? }.map(&:size)
    assert_equal [ 276_811, 1_000_000 ], [ readings.last.tokens, readings.last.window ]
    assert_equal readings[-2].tokens, readings.last.tokens
  end
end
