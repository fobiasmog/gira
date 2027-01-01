require "test_helper"
require "support/goalner_worker_harness"

# Running requests (spec agent-worker, "Run a request", "One request per
# run", "Heartbeat and stopping a run", "After a run", "Requests of several
# changes" and "Full context during a run"; add-runners-and-workspaces
# design.md, decision 5; restart-exploring-on-idea-edit design.md, decision
# 5; agents-can-switch-between-changes design.md, decision 8), and
# "Implement in a new conversation" (implement-with-new-context design.md,
# decisions 4 and 5), and "Effort of a run", "Request with another effort
# during a run" and "Continue a step with another effort" (model-effort
# design.md, decision 5).
class GoalnerWorkerRunTest < ActiveSupport::TestCase
  include GoalnerWorkerHarness

  INSTRUCTIONS = File.read(Rails.root.join("lib/goalner_worker/instructions.md"))
  SESSION = "11111111-2222-4333-8444-555555555555".freeze
  RESTARTED = "99999999-8888-4777-a666-555555555555".freeze
  # The sessions of Fish's stints on two other changes.
  ADD_TAGS = "22222222-3333-4444-9555-666666666666".freeze
  RENAME_LABELS = "33333333-4444-4555-a666-777777777777".freeze
  # The session Goalner gives Fish's stint when it takes an implement request.
  IMPLEMENTING = "44444444-5555-4666-b777-888888888888".freeze
  RESTARTED_NOTE = /A person edited the change's idea, and exploring started over in this new conversation/
  EFFORT_NOTE = /A person restarted this step with another effort level/
  CONTEXT_LOST_NOTE = /Your earlier conversation on this change was lost/

  setup do
    configure
  end

  def workspace_path(change = "export-csv") = File.join(workspaces_root, "TEST", change)

  def add_tags_request(id, kind: "explore") = StandInGoalner.request(id, kind:, change_id: 43, change: "add-tags")

  def run_one(*list, env: {})
    modes(*list)
    give_request(12)
    pid = start_worker(agent_id.to_s, env:)
    yield pid if block_given?
    pid
  end

  def finish_and_stop(pid)
    wait_until("the request to be finished") { @api.finished.any? }
    assert_equal 0, stop_worker(pid)
  end

  # Run a request

  test "first run of a stint: started in the workspace with --session-id, the instructions and the request" do
    pid = run_one("finish")
    finish_and_stop(pid)

    call = fake_calls.sole
    assert_equal workspace_path, File.realpath(call["cwd"])
    assert_equal SESSION, option(call, "--session-id")
    assert_nil option(call, "--resume")
    prompt = prompt_of(call)
    assert prompt.start_with?(INSTRUCTIONS)
    request = JSON.parse(prompt[/```json\n(.*?)\n```/m, 1])
    assert_equal [ 12, "explore", "export-csv", "main", SESSION, { "id" => 1, "short_name" => "TEST" } ],
      [ request["id"], request["kind"], request.dig("change", "name"), request.dig("change", "base_branch"), request.dig("change", "session_id"), request["project"] ]
    assert_equal Rails.root.join(".claude/goalner-worker.settings.json").to_s, option(call, "--settings")
    assert_equal Rails.root.join(".claude/goalner-worker.mcp.json").to_s, option(call, "--mcp-config")
    assert_includes call["args"], "--strict-mcp-config"
    assert_equal %w[stream-json], [ option(call, "--output-format") ]
    assert_includes call["args"], "--verbose"
    assert_not_includes call["args"], "--model"
  end

  test "the run's environment: the run token, Goalner's addresses, the worker's home and the change's database suffix, and no runner secret" do
    pid = run_one("finish")
    finish_and_stop(pid)

    call = fake_calls.sole
    assert_equal({ "GOALNER_TOKEN" => @api.leases.first["token"], "GOALNER_URL" => @api.url, "GOALNER_MCP_URL" => "http://127.0.0.1:1/mcp",
      "GOALNER_WORKER_HOME" => Rails.root.to_s, "GOALNER_TEST_DB_SUFFIX" => "c42" }, call["env"].except(*TIMINGS.keys))
    assert_equal false, call["secret_seen"]
  end

  test "later run of the stint: --resume with the same session, the same MCP configuration and settings, and no instructions" do
    modes("finish", "finish")
    give_request(12)
    pid = start_worker(agent_id.to_s)
    wait_until("the first request to be finished") { @api.finished.size == 1 }
    @api.synchronize { @api.waiting << StandInGoalner.request(13, kind: "reply") }
    wait_until("the reply request to be finished") { @api.finished.size == 2 }
    assert_equal 0, stop_worker(pid)

    first, later = fake_calls
    assert_equal [ SESSION, nil ], [ option(later, "--resume"), option(later, "--session-id") ]
    assert_equal first["args"].values_at(first["args"].index("--settings") + 1, first["args"].index("--mcp-config") + 1),
      later["args"].values_at(later["args"].index("--settings") + 1, later["args"].index("--mcp-config") + 1)
    assert_includes later["args"], "--strict-mcp-config"
    assert_not_includes prompt_of(later), INSTRUCTIONS
    assert_match(/"kind": "reply"/, prompt_of(later))
    assert_no_match(/## Notes/, prompt_of(later))
  end

  test "model and instructions: every run gets --model and --append-system-prompt" do
    @api.agent = @api.agent.merge("model" => "opus", "instructions" => "Keep commits small.")

    pid = run_one("finish")
    finish_and_stop(pid)

    call = fake_calls.sole
    assert_equal [ "opus", "Keep commits small." ], [ option(call, "--model"), option(call, "--append-system-prompt") ]
  end

  test "context lost: no transcript, and the stint took requests before, adds the note" do
    @api.earlier_takes = 1

    pid = run_one("finish")
    finish_and_stop(pid)

    assert_match(/Your earlier conversation on this change was lost/, prompt_of(fake_calls.sole))
    assert prompt_of(fake_calls.sole).start_with?(INSTRUCTIONS)
  end

  test "restarted exploring: after a run in the previous session, a new session with --session-id, the instructions, the request and the restarted note, and no context lost note" do
    modes("finish", "finish")
    give_request(12)
    pid = start_worker(agent_id.to_s)
    wait_until("the first request to be finished") { @api.finished.size == 1 }
    @api.synchronize do
      @api.session_id = RESTARTED
      # The stint had earlier takes: without the restart mark, the missing transcript would read as a lost context.
      @api.earlier_takes = 1
      @api.waiting << StandInGoalner.request(13, restart: true)
    end
    wait_until("the restarted request to be finished") { @api.finished.size == 2 }
    assert_equal 0, stop_worker(pid)

    first, restarted = fake_calls
    assert_equal [ SESSION, nil ], [ option(first, "--session-id"), option(first, "--resume") ]
    assert_equal [ RESTARTED, nil ], [ option(restarted, "--session-id"), option(restarted, "--resume") ]
    prompt = prompt_of(restarted)
    assert prompt.start_with?(INSTRUCTIONS)
    assert_equal [ 13, true ], JSON.parse(prompt[/```json\n(.*?)\n```/m, 1]).values_at("id", "restart")
    assert_match(/## Notes\n\n- #{RESTARTED_NOTE.source}.*files of the abandoned attempt/im, prompt)
    assert_no_match CONTEXT_LOST_NOTE, prompt
    assert_no_match RESTARTED_NOTE, prompt_of(first)
  end

  test "restarted request continued: stopped during its first run, the next worker resumes its session with the interrupted note and without the restarted note" do
    modes("hang", "finish")
    @api.session_id = RESTARTED
    @api.synchronize { @api.waiting << StandInGoalner.request(12, restart: true) }
    first = start_worker(agent_id.to_s)
    wait_until("the run") { fake_calls.any? }
    assert_match RESTARTED_NOTE, prompt_of(fake_calls.first)
    assert_equal 0, stop_worker(first, "INT")

    second = start_worker(agent_id.to_s)
    wait_until("the request to be finished") { @api.finished.any? }
    assert_equal 0, stop_worker(second)

    resumed = fake_calls.last
    assert_equal [ RESTARTED, nil ], [ option(resumed, "--resume"), option(resumed, "--session-id") ]
    assert_match(/Your previous run of this request was interrupted/, prompt_of(resumed))
    assert_no_match RESTARTED_NOTE, prompt_of(resumed)
    assert_no_match CONTEXT_LOST_NOTE, prompt_of(resumed)
  end

  # Implement in a new conversation

  # Has the worker finish an explore request, then hands it an implement
  # request, for which Goalner names a new session.
  def explore_then_implement(*implementing)
    modes("finish", *implementing)
    give_request(12)
    pid = start_worker(agent_id.to_s)
    wait_until("the explore request to be finished") { @api.finished.size == 1 }
    @api.synchronize do
      @api.session_id = IMPLEMENTING
      # The stint had earlier takes: for another kind, the missing transcript would read as a lost context.
      @api.earlier_takes = 1
      @api.waiting << StandInGoalner.request(13, kind: "implement")
    end
    pid
  end

  test "implement after exploring: a new session whose prompt begins with the skill's command, then the instructions and the request, without a note" do
    @api.agent = @api.agent.merge("instructions" => "Keep commits small.")
    pid = explore_then_implement("finish")
    wait_until("the implement request to be finished") { @api.finished.size == 2 }
    assert_equal 0, stop_worker(pid)

    explored, implemented = fake_calls
    assert_equal [ SESSION, nil ], [ option(explored, "--session-id"), option(explored, "--resume") ]
    assert_equal [ IMPLEMENTING, nil ], [ option(implemented, "--session-id"), option(implemented, "--resume") ]
    prompt = prompt_of(implemented)
    assert prompt.start_with?("/openspec-apply-change export-csv\n\n#{INSTRUCTIONS}")
    assert_equal [ 13, "implement" ], JSON.parse(prompt[/```json\n(.*?)\n```/m, 1]).values_at("id", "kind")
    assert_no_match(/## Notes/, prompt)
    assert_equal [ "Keep commits small." ] * 2, [ explored, implemented ].map { |call| option(call, "--append-system-prompt") }
  end

  test "interrupted implementing: the next worker resumes the implement request's session with the interrupted note and without the command" do
    pid = explore_then_implement("hang", "finish")
    wait_until("the implement run") { fake_calls.size == 2 && Dir.glob(File.join(@tmp, "claude", "projects", "*", "#{IMPLEMENTING}.jsonl")).any? }
    assert_equal 0, stop_worker(pid)

    pid = start_worker(agent_id.to_s)
    wait_until("the implement request to be finished") { @api.finished.size == 2 }
    assert_equal 0, stop_worker(pid)

    resumed = fake_calls.last
    assert_equal [ IMPLEMENTING, nil ], [ option(resumed, "--resume"), option(resumed, "--session-id") ]
    assert_match(/Your previous run of this request was interrupted/, prompt_of(resumed))
    assert_not_includes prompt_of(resumed), "/openspec-apply-change"
  end

  test "reply after implementing: resumes the implement request's session, without the command" do
    pid = explore_then_implement("finish", "finish")
    wait_until("the implement request to be finished") { @api.finished.size == 2 }
    give_request(14, kind: "reply")
    wait_until("the reply request to be finished") { @api.finished.size == 3 }
    assert_equal 0, stop_worker(pid)

    reply = fake_calls.last
    assert_equal [ IMPLEMENTING, nil ], [ option(reply, "--resume"), option(reply, "--session-id") ]
    assert_not_includes prompt_of(reply), "/openspec-apply-change"
  end

  test "other steps: a prompt that creates a session for another kind does not begin with the command" do
    %w[explore propose reply archive].each_with_index do |kind, index|
      @api.session_id = "55555555-6666-4777-8888-99999999999#{index}"
      give_request(20 + index, kind:)
      pid = start_worker(agent_id.to_s)
      wait_until("the #{kind} request to be finished") { @api.finished.size == index + 1 }
      assert_equal 0, stop_worker(pid)

      call = fake_calls.last
      assert_equal @api.session_id, option(call, "--session-id"), kind
      assert prompt_of(call).start_with?(INSTRUCTIONS), kind
    end
  end

  test "the log and the terminal: full output under log/agents, and a short form with the run's text, its tool calls, its duration and cost" do
    pid = run_one("finish")
    finish_and_stop(pid)

    log = Rails.root.join("log/agents", agent_id.to_s, "12.jsonl")
    lines = File.readlines(log).map { |line| JSON.parse(line) }
    assert_equal %w[system assistant user assistant assistant user result], lines.map { |line| line["type"] }
    output = output_of(pid)
    assert_match(/^\[\d\d:\d\d:\d\d\] Starting session #{SESSION} for the explore request 12 of export-csv/, output)
    assert_match(/^  Working on request 12\.$/, output)
    assert_match(/^  → Bash: git status$/, output)
    assert_match(/^  → Read: app\/models\/change\.rb$/, output)
    assert_no_match(/nothing to commit|class Change/, output, "the terminal shows no results")
    assert_match(/The run ended after 1m 1s, \$0\.25 for the session so far/, output)
    assert_not_includes output, StandInGoalner::SECRET
    assert_not_includes output, @api.leases.first["token"]
  end

  # One request per run

  test "finished by the run: the request is done with the run's comment, and the worker posts nothing" do
    pid = run_one("finish")
    finish_and_stop(pid)

    assert_equal [ { "id" => 12, "outcome" => "done", "comment" => "Did the explore step." } ], @api.finished
    assert_equal [ @api.leases.first["token"] ], @api.calls("POST", %r{/requests/12/finish}).map { |call| call[:token] }
  end

  # Heartbeat and stopping a run

  test "cancelled: the worker stops the run and waits for the next request" do
    pid = run_one("hang")
    wait_until("the run") { fake_calls.any? }

    @api.taken = nil
    wait_until("the run to be stopped") { !alive?(fake_calls.sole["pid"]) }

    assert alive?(pid)
    assert_match(/no longer Fish's.*Stopping the run/m, output_of(pid))
    assert_equal 0, stop_worker(pid)
    assert_empty @api.finished
  end

  test "released: the worker stops the run, and the workspace stays as it is" do
    pid = run_one("hang")
    wait_until("the run") { fake_calls.any? }
    File.write(File.join(workspace_path, "draft.md"), "work in progress\n")

    @api.taken = nil
    wait_until("the run to be stopped") { !alive?(fake_calls.sole["pid"]) }
    assert_equal 0, stop_worker(pid)

    assert_equal "work in progress\n", File.read(File.join(workspace_path, "draft.md"))
    assert_empty @api.calls("PATCH", /workspaces/).select { |call| call[:params].key?("state") }
  end

  test "another request: the worker stops the run, then runs that request" do
    pid = run_one("hang", "finish")
    wait_until("the run") { fake_calls.any? }

    @api.taken = StandInGoalner.request(20, kind: "reply")
    wait_until("request 20 to be finished") { @api.finished.any? }
    assert_equal 0, stop_worker(pid)

    assert_not alive?(fake_calls.first["pid"])
    assert_equal [ 20 ], @api.finished.map { |finished| finished["id"] }
    assert_match(/"id": 20/, prompt_of(fake_calls.last))
  end

  test "restart during a run: the worker stops the run and starts the restarted explore request in the new session, each run's lines in its request's output" do
    pid = run_one("hang", "finish")
    wait_until("the run") { fake_calls.any? }
    wait_until("the first run's lines") { @api.output(12).include?("  → Bash: git status") }

    @api.synchronize do
      @api.session_id = RESTARTED
      @api.taken = StandInGoalner.request(20, restart: true)
    end
    wait_until("the restarted request to be finished") { @api.finished.any? }
    wait_until("the restarted run's end in the output") { @api.output(20).any? { |line| line.include?("The run ended") } }
    assert_equal 0, stop_worker(pid)

    stopped, restarted = fake_calls
    assert_not alive?(stopped["pid"])
    assert_equal [ RESTARTED, nil ], [ option(restarted, "--session-id"), option(restarted, "--resume") ]
    assert_match RESTARTED_NOTE, prompt_of(restarted)
    assert_equal [ 20 ], @api.finished.map { |finished| finished["id"] }

    cancelled, fresh = @api.output(12), @api.output(20)
    assert cancelled.any? { |line| line.end_with?("Goalner hands Fish request 20 instead. Stopping the run") }
    assert_empty cancelled.grep(/request 20 of export-csv/)
    assert_match(/Starting session #{RESTARTED} for the explore request 20 of export-csv/, fresh.first)
    assert_empty fresh.grep(/Stopping the run|Working on request 12/)
  end

  test "lease lapsed during a run: the worker leases Fish again, stops the run, and resumes the session with the new run token and the interrupted note" do
    pid = run_one("hang", "finish")
    wait_until("the run") { fake_calls.any? }

    @api.synchronize { @api.leases.each { |lease| lease["ended"] = true } }
    wait_until("the request to be finished") { @api.finished.any? }
    assert_equal 0, stop_worker(pid)

    first, second = fake_calls
    assert_equal 2, @api.leases.size
    assert_not alive?(first["pid"])
    assert_equal [ SESSION, @api.leases.last["token"] ], [ option(second, "--resume"), second.dig("env", "GOALNER_TOKEN") ]
    assert_match(/Your previous run of this request was interrupted/, prompt_of(second))
  end

  test "process ignores the interrupt: its process group is terminated" do
    pid = run_one("ignore_int")
    wait_until("the run") { fake_calls.any? }

    @api.taken = nil
    wait_until("the run to be stopped") { !alive?(fake_calls.sole["pid"]) }
    assert_equal 0, stop_worker(pid)
  end

  test "process ignores the interrupt and the termination: its process group is killed" do
    pid = run_one("ignore_int_term")
    wait_until("the run") { fake_calls.any? }

    @api.taken = nil
    wait_until("the run to be killed", timeout: 15) { !alive?(fake_calls.sole["pid"]) }
    assert_equal 0, stop_worker(pid)
  end

  # Effort of a run

  test "high: the run that creates the session and the one that continues it get --effort high, and not the worker's own level" do
    modes("unfinished", "finish")
    give_request(12, effort: "high")
    pid = start_worker(agent_id.to_s, env: { "CLAUDE_CODE_EFFORT_LEVEL" => "low" })
    finish_and_stop(pid)

    first, second = fake_calls
    assert_equal [ SESSION, SESSION ], [ option(first, "--session-id"), option(second, "--resume") ]
    assert_equal [ [ "high", nil ] ] * 2, [ first, second ].map { |call| [ option(call, "--effort"), call["effort_env"] ] }
    assert_no_match EFFORT_NOTE, prompt_of(second)
  end

  test "Auto: no --effort, and the worker's own level stays in the environment" do
    pid = run_one("finish", env: { "CLAUDE_CODE_EFFORT_LEVEL" => "low" })
    finish_and_stop(pid)

    assert_not_includes fake_calls.sole["args"], "--effort"
    assert_equal "low", fake_calls.sole["effort_env"]
  end

  # Request with another effort during a run

  test "restarted by a person: the worker stops the run, and resumes the same session at once with the new effort and the note" do
    pid = run_one("hang", "finish", env: { "GOALNER_WORKER_RETRY_SECONDS" => "60,60,60" })
    wait_until("the run") { transcript? }

    @api.restart_step("max")
    finish_and_stop(pid)

    stopped, resumed = fake_calls
    assert_not alive?(stopped["pid"])
    assert_equal [ nil, "max" ], [ stopped, resumed ].map { |call| option(call, "--effort") }
    assert_equal [ SESSION, nil ], [ option(resumed, "--resume"), option(resumed, "--session-id") ]
    assert_equal workspace_path, File.realpath(resumed["cwd"])
    assert_match EFFORT_NOTE, prompt_of(resumed)
    assert_no_match(/Your previous run of this request was interrupted/, prompt_of(resumed))
    assert_match(/Request 12 was restarted with the effort max\. Stopping the run/, output_of(pid))
  end

  test "restarted with Auto: the run goes on without --effort" do
    modes("hang", "finish")
    give_request(12, effort: "max")
    pid = start_worker(agent_id.to_s)
    wait_until("the run") { transcript? }

    @api.restart_step(nil)
    finish_and_stop(pid)

    assert_equal [ "max", nil ], fake_calls.map { |call| option(call, "--effort") }
  end

  test "a restart does not count as an unfinished run: three waits still follow it" do
    pid = run_one("unfinished", "unfinished", "unfinished", "hang", "unfinished", "finish")
    wait_until("the fourth run") { fake_calls.size == 4 }

    @api.restart_step("low")
    finish_and_stop(pid)

    assert_equal [ 6, "done" ], [ fake_calls.size, @api.finished.sole["outcome"] ]
  end

  test "finished while stopping: the worker does not run the request again" do
    pid = run_one("finish_on_int", "finish", env: { "GOALNER_WORKER_INTERRUPT_SECONDS" => "5" })
    wait_until("the run") { transcript? }
    wait_until("the run's lines") { @api.output(12).any? }

    @api.restart_step("max")
    wait_until("the request to be finished") { @api.finished.any? }
    takes = @api.claims.size
    wait_until("the worker to wait again") { @api.claims.size > takes + 2 }
    assert_equal 0, stop_worker(pid)

    assert_equal 1, fake_calls.size
  end

  test "effort changed without a restart: the request comes back with the effort it has, and the run goes on" do
    modes("hang")
    give_request(12, effort: "high")
    pid = start_worker(agent_id.to_s)
    wait_until("the run") { fake_calls.any? }
    takes = @api.claims.size
    wait_until("takes during the run") { @api.claims.size > takes + 3 }

    assert alive?(fake_calls.sole["pid"])
    assert_equal 0, stop_worker(pid)
  end

  # Whether the run's session has a transcript, so that it can be resumed.
  def transcript? = Dir.glob(File.join(@tmp, "claude", "projects", "*", "#{SESSION}.jsonl")).any?

  test "restarted between two runs: the request goes on with the new effort without waiting out the minute" do
    pid = run_one("unfinished", "finish", env: { "GOALNER_WORKER_RETRY_SECONDS" => "60,300,900" })
    wait_until("the wait") { output_of(pid).include?("continuing it in 60 seconds") }

    @api.restart_step("max")
    finish_and_stop(pid)

    resumed = fake_calls.last
    assert_equal [ SESSION, "max" ], [ option(resumed, "--resume"), option(resumed, "--effort") ]
    assert_match EFFORT_NOTE, prompt_of(resumed)
  end

  test "restarted just before a run ends unfinished: the request goes on with the new effort without a wait" do
    # No take during the run: the one after it finds the new effort.
    pid = run_one("hang", "finish", env: { "GOALNER_WORKER_RETRY_SECONDS" => "60,300,900", "GOALNER_WORKER_HEARTBEAT_SECONDS" => "60" })
    wait_until("the run's lines") { @api.output(12).include?("  → Read: app/models/change.rb") }

    @api.restart_step("max")
    Process.kill("INT", fake_calls.sole["pid"])
    finish_and_stop(pid)

    assert_equal [ nil, "max" ], fake_calls.map { |call| option(call, "--effort") }
    assert_match EFFORT_NOTE, prompt_of(fake_calls.last)
  end

  # After a run

  test "dropped connection: a checkpoint is reported, and the same session resumes after the wait with the interrupted note" do
    pid = run_one("unfinished", "finish")
    finish_and_stop(pid)

    first, second = fake_calls
    assert_equal [ SESSION, SESSION ], [ option(first, "--session-id"), option(second, "--resume") ]
    assert_match(/Your previous run of this request was interrupted/, prompt_of(second))
    checkpoint = @api.checkpoints.first
    assert_equal [ git(workspace_path, "rev-parse", "HEAD").strip, false ], checkpoint.values_at("head_commit", "uncommitted")
    assert_equal "done", @api.finished.sole["outcome"]
  end

  test "three times: after the runs that continue the session after 1, 5 and 15 minutes are unfinished too, the request fails quoting the last run" do
    pid = run_one("unfinished", "unfinished", "unfinished", "unfinished")
    finish_and_stop(pid)

    assert_equal 4, fake_calls.size
    assert_equal [ nil, SESSION, SESSION, SESSION ], fake_calls.map { |call| option(call, "--resume") }
    failure = @api.finished.sole
    assert_equal "failed", failure["outcome"]
    assert_match(/ran this request 4 times.*error_during_execution: API Error: Connection error\./m, failure["comment"])
  end

  test "the count starts again for each request" do
    modes("unfinished", "finish", "unfinished", "unfinished", "finish")
    give_request(12)
    pid = start_worker(agent_id.to_s)
    wait_until("request 12 to be finished") { @api.finished.size == 1 }
    @api.synchronize { @api.waiting << StandInGoalner.request(13, kind: "reply") }
    wait_until("request 13 to be finished") { @api.finished.size == 2 }
    assert_equal 0, stop_worker(pid)

    assert_equal [ "done", "done" ], @api.finished.map { |finished| finished["outcome"] }
  end

  # Requests of several changes: each request runs in its own change's
  # workspace and session (spec agent-worker, "Requests of several changes";
  # agents-can-switch-between-changes design.md, decision 8).

  test "back to the first change: after a request of another change, the reply request resumes the first change's session in its workspace, without notes" do
    @api.sessions[43] = ADD_TAGS
    modes("finish", "finish", "finish")
    give_request(12)
    @api.synchronize { @api.waiting << add_tags_request(13) }
    pid = start_worker(agent_id.to_s)
    wait_until("the request of add-tags to be finished") { @api.finished.size == 2 }
    @api.synchronize do
      # The stint on export-csv took a request before: a missing transcript would read as a lost context.
      @api.earlier_takes = 1
      @api.waiting << StandInGoalner.request(14, kind: "reply")
    end
    wait_until("the reply request to be finished") { @api.finished.size == 3 }
    assert_equal 0, stop_worker(pid)

    first, other, back = fake_calls
    assert_equal [ workspace_path, SESSION ], [ File.realpath(first["cwd"]), option(first, "--session-id") ]
    assert_equal [ workspace_path("add-tags"), ADD_TAGS ], [ File.realpath(other["cwd"]), option(other, "--session-id") ]
    assert_equal workspace_path, File.realpath(back["cwd"])
    assert_equal [ SESSION, nil ], [ option(back, "--resume"), option(back, "--session-id") ]
    prompt = prompt_of(back)
    assert_equal [ 14, "reply", "export-csv", SESSION ], JSON.parse(prompt[/```json\n(.*?)\n```/m, 1]).then { |request|
      [ request["id"], request["kind"], request.dig("change", "name"), request.dig("change", "session_id") ] }
    assert_not_includes prompt, INSTRUCTIONS
    assert_no_match(/Your previous run of this request was interrupted/, prompt)
    assert_no_match CONTEXT_LOST_NOTE, prompt
    assert_no_match(/## Notes/, prompt)
    assert_equal [ 12, 13, 14 ], @api.finished.map { |finished| finished["id"] }
  end

  test "a new change between two others: the next take's explore request of a change with no workspace gets its workspace and a new session with --session-id" do
    @api.sessions[44] = RENAME_LABELS
    modes("finish", "finish")
    give_request(12)
    @api.synchronize { @api.waiting << StandInGoalner.request(13, change_id: 44, change: "rename-labels") }
    pid = start_worker(agent_id.to_s)
    wait_until("the request of rename-labels to be finished") { @api.finished.size == 2 }
    assert_equal 0, stop_worker(pid)

    first, fresh = fake_calls
    assert_equal [ workspace_path, SESSION ], [ File.realpath(first["cwd"]), option(first, "--session-id") ]
    assert_equal [ workspace_path("rename-labels"), "rename-labels" ], @api.workspaces[44].values_at("path", "branch")
    assert_equal "rename-labels", git(workspace_path("rename-labels"), "rev-parse", "--abbrev-ref", "HEAD").strip
    assert_equal workspace_path("rename-labels"), File.realpath(fresh["cwd"])
    assert_equal [ RENAME_LABELS, nil ], [ option(fresh, "--session-id"), option(fresh, "--resume") ]
    prompt = prompt_of(fresh)
    assert prompt.start_with?(INSTRUCTIONS)
    assert_equal [ 13, "rename-labels", RENAME_LABELS ], JSON.parse(prompt[/```json\n(.*?)\n```/m, 1]).then { |request|
      [ request["id"], request.dig("change", "name"), request.dig("change", "session_id") ] }
    assert_no_match(/## Notes/, prompt)
    assert_match(/Created the workspace of rename-labels at #{Regexp.escape(workspace_path("rename-labels"))}/, output_of(pid))
  end

  # Full context during a run

  test "context fills during a step: the change is blocked, the compaction does not run, the worker stops the run at once, and the request stays taken" do
    # A heartbeat far away: only the take after the reported compaction can stop the run in time.
    pid = run_one("context_full", env: { "GOALNER_WORKER_HEARTBEAT_SECONDS" => "60" })
    wait_until("the hook to run") { File.exist?(File.join(@tmp, "fake", "hook.json")) }
    hook = JSON.parse(File.read(File.join(@tmp, "fake", "hook.json")))

    wait_until("the run to be stopped", timeout: 8) { !alive?(fake_calls.sole["pid"]) }
    assert_equal 0, stop_worker(pid)

    assert_equal [ "auto", 2 ], hook.values_at("matcher", "exit"), hook["output"]
    assert_match(/Goalner blocked its change/, hook["output"])
    assert @api.blocked
    assert_equal [ @api.leases.first["token"] ], @api.calls("POST", /context_full/).map { |call| call[:token] }
    assert_equal 12, @api.taken["id"]
    assert_empty @api.finished
  end

  test "another change waits: when the context fills, the worker stops the run and runs the other change's reply request in its own workspace and session, and the first change stays blocked" do
    # The take after the block hands on add-tags's request (spec agent-worker, "Full context during a run";
    # agents-can-switch-between-changes design.md, decision 8).
    @api.sessions[43] = ADD_TAGS
    modes("finish", "context_full", "finish")
    @api.synchronize do
      @api.waiting << add_tags_request(11)
      @api.waiting << StandInGoalner.request(12, kind: "implement")
      @api.waiting << add_tags_request(20, kind: "reply")
    end
    pid = start_worker(agent_id.to_s)
    wait_until("the reply request of add-tags to be finished") { @api.finished.size == 2 }
    assert_equal 0, stop_worker(pid)

    explored, full, reply = fake_calls
    assert_equal [ "context_full", 2 ], [ full["mode"], JSON.parse(File.read(File.join(@tmp, "fake", "hook.json")))["exit"] ]
    assert_not alive?(full["pid"])
    assert_equal [ workspace_path, SESSION ], [ File.realpath(full["cwd"]), option(full, "--session-id") ]
    assert_equal [ workspace_path("add-tags"), ADD_TAGS ], [ File.realpath(explored["cwd"]), option(explored, "--session-id") ]
    assert_equal workspace_path("add-tags"), File.realpath(reply["cwd"])
    assert_equal [ ADD_TAGS, nil ], [ option(reply, "--resume"), option(reply, "--session-id") ]
    assert_equal [ 20, "add-tags" ], JSON.parse(prompt_of(reply)[/```json\n(.*?)\n```/m, 1]).then { |request| [ request["id"], request.dig("change", "name") ] }
    assert_match(/Goalner hands Fish request 20 instead. Stopping the run/, output_of(pid))
    assert_equal [ 11, 20 ], @api.finished.map { |finished| finished["id"] }
    assert_equal 12, @api.blocked["id"]
  end
end
