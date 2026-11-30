require "test_helper"
require "stringio"
require Rails.root.join("lib/goalner_worker/console").to_s

# The console's sink (spec agent-worker, "Send the output to Goalner";
# add-change-run-log design.md, decision 1): while a request is current,
# each line the terminal shows reaches the sink as printed, with the
# request's id; with none, lines are only printed.
class GoalnerWorkerConsoleTest < ActiveSupport::TestCase
  setup do
    @out = StringIO.new
    @sent = []
    @console = GoalnerWorker::Console.new(@out, sink: ->(request_id, line) { @sent << [ request_id, line ] })
  end

  def printed = @out.string.lines(chomp: true)

  def run_lines
    @console.event("Starting session 1111 for the implement request 12 of export-csv")
    @console.run_line(JSON.generate(type: "system", subtype: "init", mcp_servers: [ { name: "goalner", status: "failed" } ]))
    @console.run_line(JSON.generate(type: "assistant", message: { content: [
      { type: "text", text: "Reading the model.\n\n| a | b |\n|---|---|\n<b>bold</b>" },
      { type: "tool_use", name: "Read", input: { file_path: "app/models/change.rb" } }
    ] }))
    @console.run_line("not json from the run\n")
    @console.run_line(JSON.generate(type: "result", subtype: "success", is_error: false, duration_ms: 61_000, total_cost_usd: 0.25))
  end

  test "events, the run's text, tool lines and the run's end reach the sink exactly as printed, line by line" do
    @console.request_id = 12

    run_lines

    assert_equal printed.map { |line| [ 12, line ] }, @sent
    assert_equal 10, @sent.size
    assert_match(/\A\[\d\d:\d\d:\d\d\] Starting session 1111/, @sent.first.last)
    assert_equal [ "  Reading the model.", "  ", "  | a | b |", "  |---|---|", "  <b>bold</b>", "  → Read: app/models/change.rb", "  not json from the run" ],
      @sent[2..8].map(&:last)
    assert_match(/MCP server goalner is failed\z/, @sent[1].last)
    assert_match(/The run ended after 1m 1s, \$0\.25 for the session so far\z/, @sent.last.last)
  end

  test "with no current request, lines are only printed" do
    run_lines
    @console.event("Waiting for requests")

    assert_equal 11, printed.size
    assert_empty @sent
  end

  test "lines go to the request that is current when they are printed" do
    @console.request_id = 12
    @console.event("Goalner hands Fish request 20 instead. Stopping the run")
    @console.request_id = 20
    @console.event("Starting session 1111 for the reply request 20 of export-csv")
    @console.request_id = nil
    @console.event("Released Fish")

    assert_equal [ 12, 20 ], @sent.map(&:first)
    assert_equal 3, printed.size
  end

  test "an attach hook's lines are events of their own" do
    @console.request_id = 12

    @console.event("  bundle install")

    assert_match(/\A\[\d\d:\d\d:\d\d\]   bundle install\z/, @sent.sole.last)
  end
end
