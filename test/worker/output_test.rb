require "test_helper"
require "support/goalner_worker_harness"

# Sending the worker's output to Goalner (spec agent-worker, "Send the
# output to Goalner", "Context readings from the run", "Window of a model"
# and "Send context readings"; add-change-run-log design.md, decisions 1 to
# 4; context-window-tracking design.md, decisions 1 to 4), run as people run
# the worker, against the stand-in Goalner and Claude Code.
class GoalnerWorkerOutputTest < ActiveSupport::TestCase
  include GoalnerWorkerHarness

  SESSION = "11111111-2222-4333-8444-555555555555".freeze

  setup do
    configure
  end

  def run_one(*list, kind: "explore")
    modes(*list)
    give_request(12, kind:)
    start_worker(agent_id.to_s)
  end

  def terminal(pid) = output_of(pid).lines(chomp: true)

  def ended_line?(id) = @api.output(id).any? { |line| line.include?("The run ended") }

  test "run in the app: the request's output holds what the terminal shows for it, the run's duration and cost included, and nothing else" do
    pid = run_one("finish")
    wait_until("the request to be finished") { @api.finished.any? }
    wait_until("the run's end in the output") { ended_line?(12) }
    assert_equal 0, stop_worker(pid)

    output = @api.output(12)
    assert_match(/\A\[\d\d:\d\d:\d\d\] Created the workspace of export-csv/, output.first)
    assert output.one? { |line| line.match?(/\A\[\d\d:\d\d:\d\d\] Starting session #{SESSION} for the explore request 12 of export-csv/) }
    assert_includes output, "  Working on request 12."
    assert_includes output, "  → Bash: git status"
    assert_includes @api.output_lines(12), [ "  → Read: app/models/change.rb", "toolu_read" ]
    assert_equal [ nil ], @api.output_lines(12).reject { |text, _| text.start_with?("  → ") }.map(&:last).uniq
    assert_equal({ "text" => "1\tclass Change < ApplicationRecord\n2\tend", "error" => false, "cut" => false }, @api.results(12)["toolu_read"])
    assert_equal %w[toolu_bash toolu_read], @api.results(12).keys
    assert_no_match(/class Change|nothing to commit/, terminal(pid).join("\n"))
    assert_match(/The run ended after 1m 1s, \$0\.25 for the session so far\z/, output.last)
    assert_equal output, terminal(pid).select { |line| output.include?(line) }
    assert_empty output.grep(/Leased|Waiting for requests|Released/)
    assert_equal [ StandInGoalner::SECRET ], @api.output_calls.map { |call| call[:token] }.uniq
  end

  # Spec agent-worker, "Hidden secrets"; add-tool-results-to-run-log
  # design.md, decision 4.
  test "a run that prints its run token and the runner's secret: the terminal and Goalner show them hidden" do
    pid = run_one("secrets")
    wait_until("the run's end in the output") { ended_line?(12) }
    token = @api.run_token
    assert_equal 0, stop_worker(pid)

    output = @api.output(12)
    assert_includes output, "  My token is [run token]."
    assert_includes output, "    secret: [runner secret]"
    [ output.join("\n"), output_of(pid) ].each do |shown|
      assert_not_includes shown, token
      assert_not_includes shown, StandInGoalner::SECRET
    end
  end

  test "waiting is not sent: the lease and the wait are printed, and no output goes to Goalner" do
    pid = start_worker(agent_id.to_s)
    wait_until("several takes") { @api.claims.size >= 4 }
    assert_equal 0, stop_worker(pid)

    assert_match(/Leased Fish .*\n.*Waiting for requests/, output_of(pid))
    assert_empty @api.output_calls
  end

  test "handed another request: the line saying the run stops goes to the first request, and the next run's lines to the other" do
    pid = run_one("hang", "finish")
    wait_until("the run") { fake_calls.any? }
    wait_until("the first lines") { @api.output(12).include?("  → Bash: git status") }

    @api.taken = StandInGoalner.request(20, kind: "reply")
    wait_until("request 20 to be finished") { @api.finished.any? }
    wait_until("the second run's end in the output") { ended_line?(20) }
    assert_equal 0, stop_worker(pid)

    first, other = @api.output(12), @api.output(20)
    assert first.any? { |line| line.end_with?("Goalner hands Fish request 20 instead. Stopping the run") }
    assert first.any? { |line| line.end_with?("] Stopping the run") }
    assert_empty first.grep(/request 20 of export-csv/)
    assert_match(/Continuing session .* for the reply request 20 of export-csv/, other.first)
    assert_empty other.grep(/Stopping the run/)
  end

  # Context readings

  def reading_values(id) = @api.readings(id).map { |reading| reading.values_at("tokens", "window") }

  test "readings with the output: one per turn of the run, as sent by Claude Code, and none in the terminal" do
    pid = run_one("finish")
    wait_until("the readings") { @api.readings(12).size == 3 }
    assert_equal 0, stop_worker(pid)

    first = @api.readings(12).first
    assert_equal [ "anthropic", "claude-opus-5-5", nil, 40_000 ], first.values_at("provider", "model", "effort", "tokens")
    assert_match(/\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z\z/, first["read_at"])
    assert_no_match(/40000|45000|40,000|45,000|tokens/, output_of(pid))
    assert_empty @api.output(12).grep(/tokens/)
  end

  test "first run of a model: its turns have no window, and the last reading comes again with the window of the run's end" do
    pid = run_one("finish")
    wait_until("the readings") { @api.readings(12).size == 3 }
    assert_equal 0, stop_worker(pid)

    assert_equal [ [ 40_000, nil ], [ 45_000, nil ], [ 45_000, 1_000_000 ] ], reading_values(12)
  end

  test "later run: every reading of the model has the window the worker learned, and nothing is sent again" do
    modes("finish", "finish")
    give_request(12)
    pid = start_worker(agent_id.to_s)
    wait_until("the first request to be finished") { @api.finished.size == 1 }
    @api.synchronize { @api.waiting << StandInGoalner.request(13, kind: "reply") }
    wait_until("the second run's readings") { @api.readings(13).size == 2 }
    sleep 0.3
    assert_equal 0, stop_worker(pid)

    assert_equal [ [ 50_000, 1_000_000 ], [ 55_000, 1_000_000 ] ], reading_values(13)
    assert_equal 3, @api.readings(12).size
  end

  test "Goalner unreachable for a while: the run goes on, and its lines reach the request's output once Goalner answers" do
    @api.output_unreachable = true
    pid = run_one("finish")
    wait_until("the request to be finished") { @api.finished.any? }
    wait_until("tries to send") { @api.output_calls.size >= 3 }
    assert_empty @api.output(12)

    @api.output_unreachable = false
    wait_until("the lines") { ended_line?(12) }
    assert_equal 0, stop_worker(pid)

    output = @api.output(12)
    assert_match(/Created the workspace/, output.first)
    assert_equal 1, output.grep(/Starting session/).size
    assert_equal output.uniq, output
  end

  test "Goalner hangs on the output: the run ends and the next request runs without waiting for it, and the worker stops within its wait" do
    @api.output_hang = true
    modes("finish", "finish")
    give_request(12)
    pid = start_worker(agent_id.to_s)
    wait_until("request 12 to be finished") { @api.finished.size == 1 }
    @api.synchronize { @api.waiting << StandInGoalner.request(13, kind: "reply") }
    wait_until("request 13 to be finished", timeout: 5) { @api.finished.size == 2 }

    started = Time.now
    assert_equal 0, stop_worker(pid)
    assert_operator Time.now - started, :<, 4
    assert_equal 1, @api.calls("DELETE", %r{/api/runner/leases/}).size
  ensure
    @api.output_hang = false
  end

  test "after an archived change's request: removing its workspace is printed, and not sent" do
    pid = run_one("finish", kind: "archive")
    wait_until("the request to be finished") { @api.finished.any? }
    @api.archive(42)
    wait_until("the workspace to be removed") { @api.workspaces[42]&.fetch("state") == "removed" }
    wait_until("the run's end in the output") { ended_line?(12) }
    assert_equal 0, stop_worker(pid)

    assert_match(/Removed the workspace of export-csv/, output_of(pid))
    assert_empty @api.output(12).grep(/Removed the workspace/)
  end

  test "a worker stopped during a run sends the lines of its stop before it releases the agent" do
    pid = run_one("hang")
    wait_until("the run") { fake_calls.any? }

    assert_equal 0, stop_worker(pid, "INT")

    assert @api.output(12).any? { |line| line.end_with?("] Stopping the run") }
    release = @api.requests.index { |request| request[:method] == "DELETE" }
    assert_operator @api.requests.rindex { |request| request[:path].end_with?("/output") }, :<, release
  end
end
