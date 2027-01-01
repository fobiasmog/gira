require "json"
require "open3"
require "fileutils"
require_relative "agents"
require_relative "api"
require_relative "child"
require_relative "config"
require_relative "console"
require_relative "context_readers"
require_relative "git"
require_relative "local_state"
require_relative "merge"
require_relative "output_sender"

module GoalnerWorker
  # The checkout bin/goalner-worker runs from: its instructions, settings
  # and MCP configuration come from here, and its logs go here.
  HOME = File.expand_path("../..", __dir__)

  # How long the worker waits for each thing, in seconds. Tests shorten them
  # through the environment. It takes, and so checks in, every 5 seconds
  # while it waits (poll) and while a run or the attach hook goes on
  # (heartbeat), well within Goalner's online window of 15 seconds
  # (agent-online-pinging-timings design.md, decision 1).
  Timings = Struct.new(:poll, :heartbeat, :backoff, :backoff_max, :retries, :interrupt, :terminate, :relapse,
    :output, :output_backoff, :output_backoff_max, :output_stop, keyword_init: true) do
    def self.from(env)
      seconds = ->(name, default) { Float(env.fetch("GOALNER_WORKER_#{name}_SECONDS", default)) }
      new(poll: seconds.("POLL", 5), heartbeat: seconds.("HEARTBEAT", 5), backoff: seconds.("BACKOFF", 10), backoff_max: seconds.("BACKOFF_MAX", 60),
        retries: env.fetch("GOALNER_WORKER_RETRY_SECONDS", "60,300,900").split(",").map { |value| Float(value) },
        interrupt: seconds.("INTERRUPT", 30), terminate: seconds.("TERMINATE", 10), relapse: seconds.("RELEASE", 600),
        output: seconds.("OUTPUT", 2), output_backoff: seconds.("OUTPUT_BACKOFF", 2), output_backoff_max: seconds.("OUTPUT_BACKOFF_MAX", 30),
        output_stop: seconds.("OUTPUT_STOP", 5))
    end
  end

  # Runs one agent through one runner (spec agent-worker;
  # add-runners-and-workspaces design.md, decisions 5 and 6). It leases the
  # agent, waits for requests without running Claude Code, attaches to the
  # workspace of each request's change, runs the request as one headless
  # `claude -p` in the session of the agent's stint, and continues the same
  # request in the same session after any interruption. It holds no identity
  # and no state of its own: Goalner and the workspace hold everything.
  #
  # A single thread: each run's output is read with a one-second timeout,
  # which gives the worker a turn every second for heartbeats, waits and
  # signals. Only sending the lines it prints for a request to Goalner has a
  # thread of its own (OutputSender; add-change-run-log design.md, decision
  # 3).
  class Worker
    NOTES = {
      interrupted: "Your previous run of this request was interrupted before it finished. Check the workspace (`git status`, `git log`) " \
        "and carry on from where it stopped; do not start over.",
      files_lost: "The workspace's files were lost: its worktree was created again from the change's branch, so anything that was " \
        "not committed is gone. Check what is missing before you go on.",
      context_lost: "Your earlier conversation on this change was lost. Read the change (`showChange`), its thread " \
        "(`listChangeComments`) and the branch's commits to catch up before you go on.",
      restarted: "A person edited the change's idea, and exploring started over in this new conversation. The change's thread " \
        "and history before the restart (its `restart` entry) concern the earlier idea: explore the idea as it is now. Files of " \
        "the abandoned attempt may still be in the workspace; keep them only where they fit the new idea.",
      effort_changed: "A person restarted this step with another effort level, and the previous run was interrupted for it. Check the " \
        "workspace (`git status`, `git log`) and carry on from where it stopped; do not start over."
    }.freeze
    QUOTE = 2_000

    # Raised to leave whatever the worker is doing when it is told to stop.
    class Stopping < StandardError; end

    # name: the agent's, when it is known before leasing, for messages.
    # url_option: the address to name in commands the worker shows, when
    # several runners are registered.
    def initialize(agent_id:, runner:, name: nil, url_option: nil, env: ENV, console: Console.new, home: HOME)
      @agent_id = agent_id
      @label = name || "Agent #{agent_id}"
      @url_option = url_option
      @runner = runner
      @env = env
      @console = console
      @home = home
      @api = Api.new(runner.url)
      @timings = Timings.from(env)
      @state = LocalState.new(env:, url: runner.url, agent_id:)
      @lost_leases = []
      @given_up = []
      @undiscarded = []
      @detached = []
      # Reads the context of every run from Claude Code's output, and keeps
      # the windows it learns while the worker runs (spec agent-worker,
      # "Context readings from the run" and "Window of a model").
      @context_reader = ContextReaders::ClaudeCode.new
    end

    def run
      @console.hide_runner_secret(@runner.secret)
      take_lock
      start_output
      stop_orphaned_run
      lease!
      trap_signals
      remove_finished_workspaces(starting: true)
      merge_changes
      discard_reset_workspaces
      resume_taken_request
      wait_for_requests
    rescue Stopping
      nil
    ensure
      # Before the release: Goalner takes a request's lines only while the
      # runner holds the lease of its agent.
      @output&.stop(@timings.output_stop)
      release
      @state.unlock
    end

    private
      # Starting

      def take_lock
        holder = @state.lock
        return if holder == true

        raise Error, "#{holder} already runs here through #{@runner.url}. Stop it first, or start another agent."
      end

      # Sends what the console prints for a request to Goalner (spec
      # agent-worker, "Send the output to Goalner").
      def start_output
        @output = OutputSender.new(api: Api.new(@runner.url), secret: @runner.secret, interval: @timings.output,
          backoff: @timings.output_backoff, backoff_max: @timings.output_backoff_max).start
        @console.sink = @output
      end

      def stop_orphaned_run
        pid = @state.orphaned_run or return @state.clear_run

        @console.event("A run left by a worker that was killed is still going (pid #{pid}); stopping it first")
        orphan = OrphanRun.new(pid)
        [ [ "INT", @timings.interrupt ], [ "TERM", @timings.terminate ], [ "KILL", 5 ] ].each do |signal, grace|
          break unless orphan.alive?

          orphan.signal(signal)
          orphan.wait(grace)
        end
        @state.clear_run
      end

      # Leases the agent (spec agent-runners, "Lease an agent"), and keeps
      # what the lease names. Every refusal ends the worker with its reason.
      # Each lease, at start and again after one ended, names the projects
      # the runner has clones of, read again from the configuration so that a
      # clone registered meanwhile is named (spec agent-worker, "Clones named
      # in the lease"; agents-can-switch-between-changes design.md, decision
      # 10).
      def lease!
        refresh_clones
        response = @api.post("/api/runner/agents/#{@agent_id}/lease", token: @runner.secret, body: { clones: @runner.clones.keys })
        refuse_lease(response) unless response.status == 201

        @lease = response.json
        @agent = @lease.fetch("agent")
        @token = @lease.dig("lease", "run_token")
        @console.hide_run_token(@token)
        @projects = @lease.fetch("projects").select { |project| @runner.clones.key?(project["short_name"]) }
        @state.describe("#{@agent['name']} (agent #{@agent_id})")
        if @projects.empty?
          names = @lease.fetch("projects").map { |project| project["short_name"] }
          release
          raise Error, Agents.no_clone_help(@agent["name"], names, url: @url_option)
        end
        @console.event("Leased #{@agent['name']} (agent #{@agent_id}) to runner #{@runner.name.inspect}; projects #{@projects.map { |project| project['short_name'] }.join(', ')}")
        @lease
      rescue Api::Unreachable => error
        raise Error, "Goalner at #{@runner.url} cannot be reached (#{error.message})."
      end

      # The runner's clones as the configuration holds them now; the ones it
      # had when the configuration cannot be read.
      def refresh_clones
        runner = Config.load(Config.default_path(@env)).find(@runner.url)
        @runner.clones = runner.clones if runner
      rescue StandardError => error
        @console.event("Could not read the runner's clones again (#{error.message}); keeping the ones it had")
      end

      def refuse_lease(response)
        error = response.json.is_a?(Hash) ? response.json["error"].to_h : {}
        raise Error, case [ response.status, error["code"] ]
        in [ 401, _ ] then "Goalner rejected the secret of runner #{@runner.name.inspect}: it was rotated or revoked. " \
          "Register again with its current secret: bin/goalner-worker register --url #{@runner.url} --token <secret>"
        in [ 404, _ ] then "Goalner has no agent #{@agent_id} that this runner's owner can see. " \
          "Run bin/goalner-worker without an argument to list the agents it can run."
        in [ 409, "agent_leased" ] then "#{@label} is running on runner #{error['runner'].inspect} since #{error['leased_at']}. Stop that worker first."
        in [ 409, "workspace_elsewhere" ] then "#{@label}'s change has its workspace on runner #{error['runner'].inspect}: start the agent there."
        in [ 429, _ ] then "Goalner refused the lease: this runner leased too often. Try again later."
        else "Goalner refused the lease with HTTP #{response.status}."
        end
      end

      # Leases the agent again after its run token was refused, at most once
      # in the release window (spec agent-worker, "Waiting for a request").
      def lease_again!(reason)
        now = monotonic
        @lost_leases.reject! { |time| time < now - @timings.relapse }
        if @lost_leases.any?
          raise Error, "#{@agent['name']}'s lease ended twice within #{(@timings.relapse / 60).round} minutes (#{reason}). " \
            "Another worker may be using this runner's secret: register each machine as its own runner."
        end

        @lost_leases << now
        @console.event("#{@agent['name']}'s lease ended (#{reason}); leasing it again")
        lease!
      end

      def release
        return unless @lease

        lease, @lease = @lease, nil
        @api.delete("/api/runner/leases/#{lease.dig('lease', 'id')}", token: @runner.secret)
        @console.event("Released #{@agent['name']}")
      rescue Api::Unreachable
        @console.event("Could not release #{@agent['name']}: Goalner cannot be reached. Its lease lapses on its own.")
      end

      def trap_signals
        %w[INT TERM].each { |signal| Signal.trap(signal) { @stop_signal = signal } }
      end

      def stopping? = !@stop_signal.nil?

      # The request the lease names, taken before this worker started: it
      # continues in the same session (spec agent-worker, "Stop and restart
      # the worker").
      def resume_taken_request
        change = @lease["change"] or return
        request = change["request"] or return
        project = @projects.find { |each| each["id"] == change.dig("project", "id") }
        return @console.event("#{@agent['name']}'s request #{request['id']} is in project #{change.dig('project', 'short_name')}, which has no clone here") unless project

        merged = request.merge("change" => request["change"].merge(change.slice("base_branch", "session_id", "workspace")))
        work(merged, project, [ :interrupted ])
      end

      # Waiting

      # A round of takes every poll interval, in every project with a clone,
      # backing off while Goalner is down (spec agent-worker, "Waiting for a
      # request"), each after the merges that wait for the runner and the
      # workspaces it has to remove or discard.
      def wait_for_requests
        @console.event("Waiting for requests")
        loop do
          raise Stopping if stopping?

          merge_changes
          remove_finished_workspaces
          discard_reset_workspaces
          outcome = take_round
          case outcome.first
          when :request then work(outcome[1], outcome[2])
          when :unauthorized then lease_again!("its run token was refused")
          when :down then pause(backoff(outcome[1]))
          else
            recovered
            pause(@timings.poll)
          end
        end
      end

      def take_round
        @projects.each do |project|
          outcome = take(project)
          return outcome + [ project ] if outcome.first == :request
          return outcome unless outcome.first == :none
        end
        [ :none ]
      end

      # One take with the run token: [:request, request], [:none],
      # [:unauthorized], or [:down, why] when Goalner cannot answer.
      def take(project)
        response = @api.post("/api/projects/#{project['id']}/requests/claim", token: @token)
        return [ :unauthorized ] if response.unauthorized?
        return [ :down, "it answered HTTP #{response.status}" ] if response.server_error? || !response.ok?

        recovered
        request = response.json&.fetch("request", nil)
        request ? [ :request, request ] : [ :none ]
      rescue Api::Unreachable => error
        [ :down, error.message ]
      end

      def backoff(why)
        @console.event("Goalner cannot be reached (#{why}); trying again") if @down_since.nil?
        @down_since ||= monotonic
        @backoff = @backoff ? [ @backoff * 2, @timings.backoff_max ].min : @timings.backoff
      end

      def recovered
        return unless @down_since

        @console.event("Goalner answers again")
        @down_since = @backoff = nil
      end

      # Working on a request

      # Works on request until it is done, failed, cancelled or handed on
      # (spec agent-worker, "Run a request", "Heartbeat and stopping a run"
      # and "After a run"). What the console prints meanwhile is the output
      # of the request it works on (spec agent-worker, "Send the output to
      # Goalner"; add-change-run-log design.md, decision 2).
      def work(request, project, notes = [])
        unfinished = 0
        loop do
          @console.request_id = request["id"]
          attached = attach(request, project, notes) or return
          if attached.is_a?(Array)
            outcome = attached # The attach hook was stopped.
          else
            outcome = run_request(request, project, attached, notes)
            checkpoint(attached)
          end
          case outcome.first
          when :none then return
          when :other then request, notes, unfinished = outcome[1], [], 0
          when :lease_lost then notes = [ :interrupted ]
          when :effort
            after = after_effort_change(request, project) or return
            request, notes, unfinished = after[:request], after[:notes], 0
          when :ended
            after = after_run(request, project, unfinished + 1) or return
            request, notes = after[:request], after[:notes]
            unfinished = after[:same] ? unfinished + 1 : 0
          end
        end
      ensure
        leave
      end

      # What follows a run that ended on its own: nil when its request is no
      # longer the agent's, or the request to run next and its notes.
      def after_run(request, project, unfinished)
        outcome = take_until_answered(project)
        case outcome.first
        when :none
          leave
          nil
        when :request
          next_request = outcome[1]
          if next_request["id"] != request["id"]
            leave
            return { request: next_request, notes: [], same: false }
          end
          return restarted_with_effort(next_request) if next_request["effort"] != request["effort"]
          if unfinished > @timings.retries.size
            fail_request(request, project, "The worker ran this request #{unfinished} times, and each run ended without finishing it. " \
              "The last run reported:\n\n```\n#{@last_report.to_s[-QUOTE..] || @last_report}\n```")
            return
          end

          wait = @timings.retries[unfinished - 1]
          @console.event("The run ended without finishing request #{request['id']}; continuing it in #{wait.round} seconds")
          retry_wait(next_request, project, wait)
        end
      end

      # What follows a run that was stopped because its request has another
      # effort (spec agent-worker, "Continue a step with another effort";
      # model-effort design.md, decision 5): the request to run next and its
      # notes, or nil when there is none. It takes again, as the agent may
      # have finished the request while the run was stopping.
      def after_effort_change(request, project)
        outcome = take_until_answered(project)
        return if outcome.first == :none

        { request: outcome[1], notes: outcome[1]["id"] == request["id"] ? [ :effort_changed ] : [] }
      end

      # Continues request, which a person restarted with another effort after
      # its run ended: at once, and counting its unfinished runs anew.
      def restarted_with_effort(request)
        @console.event("Request #{request['id']} was restarted with #{effort_name(request)}; continuing it now")
        { request:, notes: [ :effort_changed ], same: false }
      end

      def effort_name(request) = request["effort"] ? "the effort #{request['effort']}" : "the effort Auto"

      # Leaves a request that is no longer the agent's: what follows is the
      # output of no request, and any worker may remove its workspace once
      # its change is archived.
      def leave
        @console.request_id = nil
        @state.leave_workspace
      end

      # Waits before continuing request, taking requests as the heartbeat. It
      # continues the request as last taken, and at once when its effort
      # changed.
      def retry_wait(request, project, seconds)
        deadline = monotonic + seconds
        while monotonic < deadline
          pause([ @timings.heartbeat, deadline - monotonic ].min)
          outcome = take(project)
          case outcome.first
          when :none then return nil
          when :request
            return { request: outcome[1], notes: [], same: false } if outcome[1]["id"] != request["id"]
            return restarted_with_effort(outcome[1]) if outcome[1]["effort"] != request["effort"]

            request = outcome[1]
          when :unauthorized then lease_again!("its run token was refused")
          end
        end
        { request:, notes: [ :interrupted ], same: true }
      end

      # A take that waits out a Goalner that cannot be reached, and leases
      # again after a refused run token.
      def take_until_answered(project)
        loop do
          outcome = take(project)
          case outcome.first
          when :down then pause(backoff(outcome[1]))
          when :unauthorized then lease_again!("its run token was refused")
          else return outcome
          end
        end
      end

      def fail_request(request, project, comment)
        @console.event("Finishing request #{request['id']} as failed: #{comment.lines.first.strip}")
        response = @api.post("/api/projects/#{project['id']}/requests/#{request['id']}/finish", token: @token,
          body: { outcome: "failed", comment: })
        @console.event("Goalner did not take the failure (HTTP #{response.status})") unless response.ok?
        nil
      rescue Api::Unreachable => error
        @console.event("Could not finish request #{request['id']}: #{error.message}")
        nil
      end

      # Attaching

      # Settles the workspace of request's change (spec agent-worker, "Attach
      # to a workspace") and runs the attach hook, checking in meanwhile.
      # Returns the workspace; nil when the request was finished as failed or
      # cannot go on now; or, when a take during the hook stopped it, the
      # outcome that a stopped run gives: [:none] or [:other, request].
      def attach(request, project, notes)
        change = request.fetch("change")
        clone = File.expand_path(@runner.clones.fetch(project["short_name"]))
        workspace = change["workspace"]
        workspace = nil unless workspace && workspace["state"] == "active"
        enter(workspace ? workspace["path"] : path_for(project, change))
        failure = workspace ? reuse(clone, workspace, notes) : create(clone, project, change)
        return fail_request(request, project, failure) if failure.is_a?(String)

        workspace ||= record(request, project, change, failure)
        return unless workspace

        hook_failure = run_hook(workspace["path"], "goalner-attach", change, beat: -> { hook_beat(request, project) })
        return hook_failure if hook_failure.is_a?(Array)
        return fail_request(request, project, "The attach hook `bin/goalner-attach` failed:\n\n```\n#{hook_failure}\n```") if hook_failure

        workspace
      end

      # Keeps other workers from removing the workspace at path until this one
      # leaves the request (spec agent-worker, "Workspaces in use are not
      # removed"), once one that is removing it, as for a change reopened
      # just now, is through with it.
      def enter(path)
        pause(0.2) until @state.enter_workspace(path)
      end

      def path_for(project, change) = File.join(File.expand_path(@runner.workspaces), project["short_name"], change["name"])

      # A take while the attach hook of request runs, every heartbeat interval,
      # so that the agent stays online however long the hook takes (spec
      # agent-worker, "Check-ins during the attach hook";
      # agent-online-pinging-timings design.md, decision 3). nil lets the
      # hook go on; [:none] or [:other, request] stops it, as such a take
      # stops a run. A refused run token leases the agent again, and the
      # hook goes on.
      def hook_beat(request, project)
        outcome = take(project)
        case outcome.first
        when :none
          @console.event("Request #{request['id']} is no longer #{@agent['name']}'s: it was cancelled, the agent was released, or its change is blocked. Stopping the attach hook")
          [ :none ]
        when :request
          return if outcome[1]["id"] == request["id"]

          @console.event("Goalner hands #{@agent['name']} request #{outcome[1]['id']} instead. Stopping the attach hook")
          [ :other, outcome[1] ]
        when :unauthorized
          lease_again!("its run token was refused during the attach hook")
          nil
        end
      end

      # Creates the worktree of a change with no workspace, or finds the one
      # a killed worker created. Returns {path:, branch:}, or why it cannot.
      def create(clone, project, change)
        path = path_for(project, change)
        branch = change["name"]
        base = change.fetch("base_branch")
        if Git.branch?(clone, branch)
          return { path:, branch: } if Git.worktree_of?(clone, path, branch)

          return "The branch `#{branch}` already exists in #{clone}, and #{path} holds no worktree of it, so it may be someone " \
            "else's work. Rename the change or delete the branch, then ask for the step again."
        end
        return "#{path} exists, and it is no worktree of the branch `#{branch}`. Move it away, then ask for the step again." if File.exist?(path)
        return "The base branch `#{base}` does not exist in #{clone}." unless Git.commit?(clone, base)

        FileUtils.mkdir_p(File.dirname(path))
        output, ok = Git.run(clone, "worktree", "add", "-b", branch, path, base)
        return "Creating the worktree failed:\n\n```\n#{output.strip}\n```" unless ok

        @console.event("Created the workspace of #{change['name']} at #{path}, on the new branch #{branch} from #{base}")
        { path:, branch: }
      end

      # Uses an active workspace, creating its worktree again when its files
      # are gone. Returns nil, or why it cannot.
      def reuse(clone, workspace, notes)
        path = workspace["path"]
        branch = workspace["branch"]
        return "The branch `#{branch}` of this change's workspace no longer exists in #{clone}." unless Git.branch?(clone, branch)

        if File.exist?(path)
          return "#{path} is no worktree of the branch `#{branch}`." unless Git.worktree_of?(clone, path, branch)

          return
        end

        Git.run(clone, "worktree", "prune")
        FileUtils.mkdir_p(File.dirname(path))
        output, ok = Git.run(clone, "worktree", "add", path, branch)
        return "Creating the worktree again failed:\n\n```\n#{output.strip}\n```" unless ok

        @console.event("The workspace's files were gone; created the worktree again at #{path}")
        notes << :files_lost unless notes.include?(:files_lost)
        nil
      end

      def record(request, project, change, created)
        response = @api.put("/api/runner/changes/#{change['id']}/workspace", token: @runner.secret, body: created)
        return response.json if response.ok?

        if response.status == 422
          return fail_request(request, project, "Goalner refused to record the workspace at #{created[:path]}: #{response.body}")
        end

        @console.event("Goalner did not record the workspace of #{change['name']} (HTTP #{response.status}); trying again later")
        nil
      rescue Api::Unreachable => error
        @console.event("Could not record the workspace of #{change['name']}: #{error.message}")
        nil
      end

      # Runs bin/<name> of the workspace when it is there and executable,
      # with the run's environment. Returns the end of its output when it
      # fails, or nil.
      # Runs the hook bin/<name> of the workspace at path, when there is one.
      # Returns nil when it succeeds or there is none, and the end of its
      # output when it fails. beat, when given, is called every heartbeat
      # interval while the hook runs; when it returns an outcome, the hook is
      # stopped and that outcome returned.
      def run_hook(path, name, change, beat: nil)
        hook = File.join(path, "bin", name)
        return unless File.file?(hook) && File.executable?(hook)

        @console.event("Running bin/#{name} in #{path}")
        child = Child.new([ hook ], env: run_env(change), chdir: path, on_line: ->(line) { @console.event("  #{line.chomp}") }).start
        next_beat = monotonic + @timings.heartbeat
        while child.pump([ 1, @timings.heartbeat ].min)
          stop_child(child, "bin/#{name}") && raise(Stopping) if stopping?
          next unless beat && monotonic >= next_beat

          next_beat = monotonic + @timings.heartbeat
          if (outcome = beat.call)
            stop_child(child, "bin/#{name}")
            return outcome
          end
        end
        child.finish
        child.success? ? nil : child.tail
      end

      # Running

      def run_request(request, project, workspace, notes)
        change = request.fetch("change")
        session = change.fetch("session_id")
        resuming = transcript?(session)
        notes += new_session_notes(request, project, change) unless resuming
        command = claude_command(request, project, session, resuming:, notes:)
        log = File.join(@home, "log", "agents", @agent_id.to_s, "#{request['id']}.jsonl")
        @console.event("#{resuming ? 'Continuing' : 'Starting'} session #{session} for the #{request['kind']} request #{request['id']} " \
          "of #{change['name']} in #{workspace['path']}")
        @context_reader.start_run
        child = Child.new(command, env: run_env(change).merge(effort_env(request)), chdir: workspace["path"], log:, on_line: ->(line) { watch(line) }).start
        @state.record_run(child.pid)
        @last_report = nil
        watch_run(child, request, project)
      ensure
        @console.end_run
        @state.clear_run
      end

      # Pumps the run's output every second, and takes a request every
      # heartbeat interval while it runs, and at once after the run reports
      # a compaction: a blocked compaction does not stop the run, so the take
      # that finds its change blocked has to come before the run goes on to
      # finish its request. A take that returns the same request with another
      # effort than the run has stops the run too: a person restarted the step
      # (spec agent-worker, "Request with another effort during a run").
      def watch_run(child, request, project)
        next_beat = monotonic + @timings.heartbeat
        @take_now = false
        while child.pump([ 1, @timings.heartbeat ].min)
          if stopping?
            stop_child(child)
            raise Stopping
          end
          next if monotonic < next_beat && !@take_now

          @take_now = false
          next_beat = monotonic + @timings.heartbeat
          outcome = take(project)
          case outcome.first
          when :none
            @console.event("Request #{request['id']} is no longer #{@agent['name']}'s: it was cancelled, the agent was released, or its change is blocked. Stopping the run")
            stop_child(child)
            return [ :none ]
          when :request
            if outcome[1]["id"] == request["id"]
              next if outcome[1]["effort"] == request["effort"]

              @console.event("Request #{request['id']} was restarted with #{effort_name(outcome[1])}. Stopping the run to continue it")
              stop_child(child)
              return [ :effort ]
            end

            @console.event("Goalner hands #{@agent['name']} request #{outcome[1]['id']} instead. Stopping the run")
            stop_child(child)
            return [ :other, outcome[1] ]
          when :unauthorized
            stop_child(child)
            lease_again!("its run token was refused during a run")
            return [ :lease_lost ]
          end
        end
        child.finish
        @last_report ||= child.tail
        [ :ended ]
      end

      def stop_child(child, what = "the run")
        @console.event("Stopping #{what}")
        child.stop(interrupt_grace: @timings.interrupt, terminate_grace: @timings.terminate)
        @last_report ||= child.tail
        true
      end

      # Shows a line of the run's output, sends the reading of the run's
      # context it gives, if any, with the request's output (spec
      # agent-worker, "Send context readings"), and keeps what its result
      # says. A status line (compacting, and done compacting) asks for a take
      # at once.
      def watch(line)
        @console.run_line(line)
        message = JSON.parse(line)
        if (reading = @context_reader.read(message)) && (request_id = @console.request_id)
          @output&.reading(request_id, reading)
        end
        @last_report = [ message["subtype"], message["result"] ].compact.join(": ") if message["type"] == "result"
        @take_now = true if message["type"] == "system" && message["subtype"] == "status"
      rescue JSON::ParserError
        nil
      end

      def claude_command(request, project, session, resuming:, notes:)
        [ @env.fetch("CLAUDE_BIN", "claude"), "-p", prompt(request, project, first: !resuming, notes:),
          (resuming ? "--resume" : "--session-id"), session,
          "--settings", File.join(@home, ".claude", "goalner-worker.settings.json"),
          "--strict-mcp-config", "--mcp-config", File.join(@home, ".claude", "goalner-worker.mcp.json"),
          "--output-format", "stream-json", "--verbose",
          *([ "--model", @agent["model"] ] if @agent["model"]),
          *([ "--effort", request["effort"] ] if request["effort"]),
          *([ "--append-system-prompt", @agent["instructions"] ] if @agent["instructions"]) ]
      end

      # The request as JSON, after the worker's instructions on a session's
      # first run, and with the notes at the end. The prompt that creates an
      # implement request's session begins with the command of the skill that
      # implements the change: Claude Code expands it only at the very start
      # (spec agent-worker, "Implement in a new conversation";
      # implement-with-new-context design.md, decision 4).
      def prompt(request, project, first:, notes:)
        parts = []
        parts << "/openspec-apply-change #{request.dig('change', 'name')}" if first && request["kind"] == "implement"
        parts << File.read(File.join(__dir__, "instructions.md")) if first
        parts << "## Your request\n\nYou are #{@agent['name']} (user id #{@agent['id']}). The worker took this request for you " \
          "in project #{project['short_name']} (id #{project['id']}). Do its step, then finish it with `finishRequest`.\n\n" \
          "```json\n#{JSON.pretty_generate(request.merge('project' => project))}\n```"
        parts << "## Notes\n\n#{notes.uniq.map { |note| "- #{NOTES.fetch(note)}" }.join("\n")}" if notes.any?
        parts.join("\n\n")
      end

      def run_env(change)
        { "GOALNER_TOKEN" => @token, "GOALNER_URL" => @runner.url, "GOALNER_MCP_URL" => @lease["mcp_url"],
          "GOALNER_WORKER_HOME" => @home, "GOALNER_TEST_DB_SUFFIX" => "c#{change['id']}" }
      end

      # Takes CLAUDE_CODE_EFFORT_LEVEL, which would win over --effort, out of
      # the environment of a run whose request has an effort (spec
      # agent-worker, "Effort of a run"). With Auto it stays as it is.
      def effort_env(request) = request["effort"] ? { "CLAUDE_CODE_EFFORT_LEVEL" => nil } : {}

      # Whether Claude Code keeps a transcript of the session, under any
      # working directory: session ids are UUIDs, so the name is enough.
      def transcript?(session)
        claude_home = @env["CLAUDE_CONFIG_DIR"].to_s.empty? ? File.join(Dir.home, ".claude") : @env["CLAUDE_CONFIG_DIR"]
        Dir.glob(File.join(claude_home, "projects", "*", "#{session}.jsonl")).any?
      end

      # The notes for a run that creates its session: a restarted request's
      # (restart-exploring-on-idea-edit design.md, decision 5), which starts
      # over and so never lost a context; otherwise a lost context's, when
      # the stint had earlier runs. An implement request starts a new session
      # by design, so it lost none (implement-with-new-context design.md,
      # decision 5). A continued session needs neither: the restarted note
      # was in its first prompt.
      def new_session_notes(request, project, change)
        return [ :restarted ] if request["restart"]
        return [] if request["kind"] == "implement"

        earlier_requests_in_stint?(project, change) ? [ :context_lost ] : []
      end

      # Whether the agent took another request of change in this stint
      # before: then a missing transcript means a lost context.
      def earlier_requests_in_stint?(project, change)
        response = @api.get("/api/projects/#{project['id']}/changes/#{change['id']}", token: @token)
        return false unless response.ok?

        since = response.json.dig("agent", "since") or return false
        response.json.fetch("history", []).count do |entry|
          entry["kind"] == "request" && entry["state"] == "taken" && entry.dig("actor", "id") == @agent["id"] && entry["created_at"] >= since
        end > 1
      rescue Api::Unreachable
        false
      end

      # After a run: the commit the branch is at, and whether files are
      # uncommitted (spec agent-workspaces, "Checkpoints").
      def checkpoint(workspace)
        head = Git.head(workspace["path"]) or return
        @api.patch("/api/runner/workspaces/#{workspace['id']}", token: @runner.secret,
          body: { head_commit: head, uncommitted: Git.uncommitted?(workspace["path"]) })
      rescue Api::Unreachable => error
        @console.event("Could not report a checkpoint: #{error.message}")
      end

      # Removing workspaces

      # The runner's workspaces of archived changes (spec agent-worker,
      # "Remove finished workspaces"; merge-conflict-agent-communications
      # design.md, decision 7): each is removed without forcing after the
      # detach hook, or kept while it holds uncommitted changes. The branch
      # stays. One worker of the runner at a time does this on this machine,
      # and leaves alone the workspaces that others work in, for a later
      # round. This runs in every waiting round, so one that was kept, or
      # that this worker could not remove, is tried again only when a worker
      # is starting.
      def remove_finished_workspaces(starting: false)
        return if @down_since

        @state.removing do
          response = @api.get("/api/runner/workspaces", token: @runner.secret, query: { to_remove: "true" })
          next unless response.ok?

          @given_up &= response.json.map { |workspace| workspace["id"] }
          response.json.each do |workspace|
            raise Stopping if stopping?
            next if !starting && (workspace["state"] == "kept" || @given_up.include?(workspace["id"]))

            @state.removing_workspace(workspace["path"]) { remove(workspace) }
          end
        end
      rescue Api::Unreachable => error
        @console.event("Could not list the workspaces to remove: #{error.message}")
      end

      def remove(workspace)
        state = removal(workspace)
        @given_up |= [ workspace["id"] ] unless state == "removed"
        @api.patch("/api/runner/workspaces/#{workspace['id']}", token: @runner.secret, body: { state: }) if state
      end

      # What becomes of the workspace: removed, kept, or nil when its detach
      # hook failed.
      def removal(workspace)
        path = workspace["path"]
        return "removed" unless File.exist?(path)

        if Git.uncommitted?(path)
          @console.event("Keeping the workspace of #{workspace.dig('change', 'name')} at #{path}: it holds uncommitted changes")
          return "kept"
        end
        main = Git.main_worktree(path)
        if (failure = run_hook(path, "goalner-detach", workspace.fetch("change")))
          @console.event("bin/goalner-detach failed in #{path}; the workspace stays for now:\n#{failure}")
          return
        end
        output, ok = Git.run(main, "worktree", "remove", path)
        if ok
          @console.event("Removed the workspace of #{workspace.dig('change', 'name')} at #{path}; its branch stays")
          "removed"
        else
          @console.event("Keeping the workspace at #{path}: #{output.strip}")
          "kept"
        end
      end

      # Discarding workspaces

      # The runner's workspaces of reset changes (spec agent-worker, "Discard
      # workspaces of reset changes"; full-restart-button design.md, decision
      # 6): the worktree goes with everything in it, and so does the local
      # branch, and then Goalner is told, which lets the change's next step
      # start. As when removing, one worker of the runner at a time does this
      # on this machine, so that none acts on a list that another has worked
      # through, and a workspace that a worker still works in is left for a
      # later round. So is one that cannot be discarded, whose reason is
      # printed once. An older Goalner refuses the list, and has none; one
      # that cannot be reached is reported by the next take.
      def discard_reset_workspaces
        return if @down_since

        @state.removing do
          response = @api.get("/api/runner/workspaces", token: @runner.secret, query: { to_discard: "true" })
          next unless response.ok?

          response.json.each do |workspace|
            raise Stopping if stopping?

            @state.removing_workspace(workspace["path"]) { discard(workspace) }
          end
        end
      rescue Api::Unreachable
        nil
      end

      def discard(workspace)
        path, branch, name = *workspace.values_at("path", "branch"), workspace.dig("change", "name")
        failure = discard_files(workspace)
        if failure.nil?
          response = @api.delete("/api/runner/workspaces/#{workspace['id']}", token: @runner.secret)
          # Not found: its runner was revoked, or another worker confirmed it.
          return @console.event("Discarded the workspace of #{name}, which was reset: #{path} and the branch #{branch} are gone") if response.ok? || response.status == 404

          failure = "Goalner answered HTTP #{response.status}"
        end
        return if @undiscarded.include?([ workspace["id"], failure ])

        @undiscarded << [ workspace["id"], failure ]
        @console.event("Could not discard the workspace of #{name}, which was reset; trying again until it works, and no step of the change starts before:\n#{failure}")
      end

      # Removes the worktree of workspace and its local branch, or what is
      # left of them. Returns nil, or why it cannot.
      def discard_files(workspace)
        path, branch, project = *workspace.values_at("path", "branch"), workspace.dig("change", "project", "short_name")
        there = File.exist?(path) || File.symlink?(path)
        clone = @runner.clones[project]&.then { |configured| File.expand_path(configured) } || (Git.main_worktree(path) if File.directory?(path))
        return "This runner has no clone of #{project} any more. Register one: bin/goalner-worker register --clone #{project}=<path>" unless clone
        return "#{clone} is no git repository." unless File.directory?(clone) && Git.common_directory(clone)

        if there
          return "#{path} is no worktree of #{clone}, so it may be someone else's work. Move it away." unless Git.linked_worktree?(clone, path)

          detach(workspace)
          output, ok = Git.run(clone, "worktree", "remove", "--force", "--force", path)
        else
          output, ok = Git.run(clone, "worktree", "prune")
        end
        return output.strip unless ok
        return unless Git.branch?(clone, branch)

        output, ok = Git.run(clone, "branch", "-D", "--", branch)
        output.strip unless ok
      end

      # The detach hook of a workspace to discard, once in the life of this
      # worker. It may fail because of the very work that is thrown away, so
      # it stops nothing.
      def detach(workspace)
        return if @detached.include?(workspace["id"])

        @detached << workspace["id"]
        failure = run_hook(workspace["path"], "goalner-detach", workspace.fetch("change")) or return
        @console.event("bin/goalner-detach failed in #{workspace['path']}, which is discarded all the same:\n#{failure}")
      end

      # Merging

      # The runner's merges, one after another (spec agent-worker, "Merge
      # the changes of a runner"; merge-to-main-button
      # design.md, decision 7), while no other worker of the runner merges on
      # this machine. A merge whose outcome did not reach Goalner stays
      # running there and is handed out again, which does no harm. Goalner
      # answering anything but a merge, such as a 404 from one that does not
      # know merges, is none; so is a Goalner that cannot be reached, which
      # the next take of a request reports.
      def merge_changes
        return if @down_since

        @state.merging do
          until stopping?
            merge = take_merge or break
            break unless finish_merge(merge, carry_out(merge))
          end
        end
      end

      def take_merge
        response = @api.post("/api/runner/merges/claim", token: @runner.secret)
        response.json&.fetch("merge", nil) if response.ok?
      rescue Api::Unreachable
        nil
      end

      def carry_out(merge)
        name, branch, target, project = merge.dig("change", "name"), *merge.values_at("branch", "target_branch"), merge.dig("project", "short_name")
        clone = @runner.clones[project]
        unless clone
          return Merge::Outcome.new(outcome: "failed", reason: "error", files: [],
            detail: "Runner #{@runner.name} has no clone of #{project} any more. Register one: bin/goalner-worker register --clone #{project}=<path>")
        end

        @console.event("Merging #{branch} into #{target} (#{merge['strategy']}) in #{clone}")
        Merge.new(clone: File.expand_path(clone), name:, branch:, target:, strategy: merge["strategy"], workspaces: @runner.workspaces).run
      end

      # Tells Goalner what became of merge, and whether it took it.
      def finish_merge(merge, outcome)
        into = "#{merge['branch']} into #{merge['target_branch']}"
        @console.event(
          if !outcome.done? then [ "Could not merge #{into} (#{outcome.reason}); nothing was changed", *outcome.files, outcome.detail ].compact.join("\n")
          elsif outcome.commit then "Merged #{into}, which is now at #{outcome.commit[0, 7]}"
          else "Nothing to merge: #{merge['target_branch']} already has everything in #{merge['branch']}"
          end
        )
        params = outcome.to_params
        params["detail"] = @console.hide_secrets(params["detail"]) if params["detail"]
        response = @api.post("/api/runner/merges/#{merge['id']}/finish", token: @runner.secret, body: params)
        @console.event("Goalner did not take the outcome of the merge (HTTP #{response.status})") unless response.ok?
        response.ok?
      rescue Api::Unreachable => error
        @console.event("Could not report the outcome of the merge: #{error.message}")
        false
      end

      # Waits up to seconds, a little at a time, leaving at once when told
      # to stop.
      def pause(seconds)
        deadline = monotonic + seconds
        while (left = deadline - monotonic).positive?
          raise Stopping if stopping?

          sleep [ left, 0.2 ].min
        end
        raise Stopping if stopping?
      end

      def monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  # A run that a killed worker left: not this worker's child, so it is
  # watched by signals alone.
  class OrphanRun
    def initialize(pid)
      @pid = pid
    end

    def alive?
      Process.kill(0, -@pid)
      true
    rescue Errno::ESRCH
      false
    rescue Errno::EPERM
      true
    end

    def signal(name)
      Process.kill(name, -@pid)
    rescue Errno::ESRCH, Errno::EPERM
      nil
    end

    def wait(seconds)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      sleep 0.1 while alive? && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
    end
  end
end
