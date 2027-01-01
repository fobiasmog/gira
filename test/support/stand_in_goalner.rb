require "json"
require "socket"

# A stand-in for Goalner's API, for tests of bin/goalner-worker (spec
# agent-worker): the runner endpoints, taking and finishing requests,
# opening a change, reporting a full context, and the output of requests,
# served over HTTP from a thread, with the state a test arranges and reads.
# Requests are recorded with their Authorization header.
#
# One agent, one runner secret and one project by default. The agent's
# requests: #waiting are handed out by takes, #taken is the one it holds.
# A request comes with the session of the agent's stint on its change:
# #sessions names it by change id, #session_id for other changes. A full
# context blocks the change of #taken, whose request #blocked then holds:
# it stays taken, and takes hand out the agent's waiting requests of other
# changes instead (agents-can-switch-between-changes design.md, decision 4).
#
# Output batches are recorded in #output_batches, their lines kept once per
# stream and number with the call each shows (#output, #output_lines),
# their tool results once per call (#results), and their context readings
# once per stream and number (#readings), as Goalner keeps them. As told, the
# output endpoint answers #output_refusal (such as 404), closes the
# connection without an answer (#output_unreachable), or does not answer
# until told otherwise or stopped (#output_hang).
class StandInGoalner
  SECRET = "glnr_runner_#{'s' * 40}".freeze
  PROJECT = { "id" => 1, "short_name" => "TEST" }.freeze

  attr_reader :requests, :finished, :workspaces, :leases, :checkpoints, :output_batches, :sessions
  attr_accessor :agent, :projects, :waiting, :taken, :lease_refusal, :claim_status, :down, :blocked, :session_id, :earlier_takes
  attr_accessor :output_refusal, :output_unreachable, :output_hang
  # The runner's merges (spec change-merges): #merges are handed out in
  # turn, one that waits for an archive request (after:) once that is
  # finished, and the one #merging until it is finished; their outcomes are
  # in #merged. A Goalner that does not know
  # merges answers #merge_refusal, a status.
  attr_reader :merges, :merged
  attr_accessor :merging, :merge_refusal
  # Whether this Goalner is one from before changes could be reset, which
  # refuses to list workspaces to discard.
  attr_accessor :discards_unknown
  # The agents the runner can run, when a test lists others than the one agent.
  attr_accessor :agent_list

  def initialize
    @mutex = Mutex.new
    @requests = []
    @finished = []
    @workspaces = {}
    @leases = []
    @checkpoints = []
    @output_batches = []
    @output_lines = Hash.new { |hash, key| hash[key] = [] }
    @results = Hash.new { |hash, key| hash[key] = {} }
    @readings = Hash.new { |hash, key| hash[key] = [] }
    @agent = { "id" => 6, "name" => "Fish", "model" => nil, "instructions" => nil }
    @projects = [ PROJECT ]
    @waiting = []
    @taken = nil
    @merges = []
    @merged = []
    @session_id = "11111111-2222-4333-8444-555555555555"
    @sessions = {}
    @earlier_takes = 0
    @server = TCPServer.new("127.0.0.1", 0)
    @thread = Thread.new { loop { Thread.new(@server.accept) { |client| serve(client) } } }
  end

  def url = "http://127.0.0.1:#{@server.addr[1]}"

  def stop
    @stopped = true
    @thread.kill
    @server.close
  end

  def synchronize(&) = @mutex.synchronize(&)

  # A request of the agent's, as Goalner returns a taken one; restart marks
  # the explore request a restart of exploring created, which comes with a
  # new #session_id; effort is the one its step runs with.
  def self.request(id, kind: "explore", change_id: 42, change: "export-csv", base_branch: "main", restart: false, effort: nil)
    { "id" => id, "kind" => kind, "state" => "waiting", "restart" => restart, "effort" => effort,
      "change" => { "id" => change_id, "name" => change, "phase" => "exploring", "base_branch" => base_branch } }
  end

  # A merge as Goalner hands it to the runner; after is the id of the
  # archive request it waits for.
  def self.merge(id, branch: "export-csv", target: "main", strategy: "squash", change_id: 42, project: PROJECT, after: nil)
    { "id" => id, "target_branch" => target, "strategy" => strategy, "branch" => branch, "change" => { "id" => change_id, "name" => branch }, "project" => project,
      "after" => after }
  end

  # Archives the change with id, as a person does: its workspace is then to
  # remove, and its request is no longer the agent's.
  def archive(change_id)
    synchronize do
      @workspaces[change_id]&.store("to_remove", true)
      @taken = nil if @taken&.dig("change", "id") == change_id
    end
  end

  # A person restarts the step of the request in progress with effort.
  def restart_step(effort) = synchronize { @taken = @taken.merge("effort" => effort) }

  def live_lease = synchronize { @leases.reverse.find { |lease| !lease["ended"] } }

  def run_token = live_lease&.fetch("token")

  # Takes with tokens, in order.
  def claims = synchronize { @requests.select { |request| request[:path].end_with?("/requests/claim") } }

  def calls(method, pattern) = synchronize { @requests.select { |request| request[:method] == method && request[:path].match?(pattern) } }

  # The output of the request with id as Goalner keeps it: its lines' texts,
  # in the order received.
  def output(id) = synchronize { @output_lines[id].map { |line| line["text"] } }

  # The same lines, each as [text, the id of the call it shows or nil].
  def output_lines(id) = synchronize { @output_lines[id].map { |line| line.values_at("text", "call_id") } }

  # The tool results of the request with id: call id => { "text", "error",
  # "cut" }, the first one received for each call.
  def results(id) = synchronize { @results[id].dup }

  # The context readings of the request with id, in the order received,
  # each as sent without its number.
  def readings(id) = synchronize { @readings[id].map { |reading| reading.except("seq", "stream") } }

  # Calls to the output endpoint, answered or not.
  def output_calls = calls("POST", %r{\A/api/runner/requests/\d+/output\z})

  # A person resets the change with change_id: its requests are gone, its
  # workspace, if any, is left to discard, and its next stint has session.
  def reset(change_id = 42, session: "99999999-2222-4333-8444-555555555555")
    synchronize do
      @taken = nil if @taken&.dig("change", "id") == change_id
      @waiting.reject! { |request| request.dig("change", "id") == change_id }
      @workspaces[change_id]&.store("state", "discarding")
      @sessions[change_id] = session
      @earlier_takes = 0
      @reset_requests = (@reset_requests || []) | @requests.filter_map { |request| request[:path][%r{\A/api/runner/requests/(\d+)/output}, 1]&.to_i }
    end
  end

  private
    def serve(client)
      method, target = client.gets.to_s.split(" ")
      headers = {}
      while (line = client.gets) && line != "\r\n"
        name, value = line.split(":", 2)
        headers[name.downcase] = value.to_s.strip
      end
      body = headers["content-length"] ? client.read(headers["content-length"].to_i) : nil
      path, query = target.to_s.split("?", 2)
      token = headers["authorization"].to_s.delete_prefix("Bearer ")
      params = body.to_s.empty? ? {} : JSON.parse(body)
      return unless answer_output?(method, path, query, token, params)

      status, answer = synchronize do
        @requests << { method:, path:, query:, token:, params: }
        down ? [ 503, { "error" => { "code" => "internal_error" } } ] : route(method, path, query, token, params)
      end
      text = answer.nil? ? "" : JSON.generate(answer)
      client.write("HTTP/1.1 #{status} X\r\nContent-Type: application/json\r\nContent-Length: #{text.bytesize}\r\nConnection: close\r\n\r\n#{text}")
    rescue IOError, SystemCallError
      nil
    ensure
      client.close
    end

    def route(method, path, query, token, params)
      runner_path = path.start_with?("/api/runner")
      return [ 401, { "error" => { "code" => runner_path ? "invalid_runner_secret" : "invalid_token" } } ] unless authorized?(runner_path, token)

      case [ method, path ]
      in [ "GET", "/api/runner" ] then [ 200, { "id" => 1, "name" => "laptop", "owner" => { "name" => "Bob" } } ]
      in [ "GET", "/api/runner/agents" ] then [ 200, @agent_list || [ listed_agent ] ]
      in [ "POST", %r{\A/api/runner/agents/(\d+)/lease\z} ] then lease(Integer($1))
      in [ "DELETE", %r{\A/api/runner/leases/(\d+)\z} ] then release(Integer($1))
      in [ "PUT", %r{\A/api/runner/changes/(\d+)/workspace\z} ] then record(Integer($1), params)
      in [ "PATCH", %r{\A/api/runner/workspaces/(\d+)\z} ] then report(Integer($1), params)
      in [ "GET", "/api/runner/workspaces" ] if query == "to_discard=true" then to_discard
      in [ "DELETE", %r{\A/api/runner/workspaces/(\d+)\z} ] then discarded(Integer($1))
      in [ "GET", "/api/runner/workspaces" ] then [ 200, @workspaces.values.select { |workspace| workspace["to_remove"] && %w[active kept].include?(workspace["state"]) } ]
      in [ "POST", %r{\A/api/projects/(\d+)/requests/claim\z} ] then claim
      in [ "POST", %r{\A/api/projects/(\d+)/requests/(\d+)/finish\z} ] then finish(Integer($2), params)
      in [ "POST", %r{\A/api/projects/(\d+)/requests/context_full\z} ] then block
      in [ "GET", "/api/projects" ] then [ 200, @projects ]
      in [ "GET", %r{\A/api/projects/(\d+)/changes/(\d+)\z} ] then change_detail
      in [ "POST", %r{\A/api/runner/requests/(\d+)/output\z} ] then add_output(Integer($1), params)
      in [ "POST", %r{\A/api/runner/merges/} ] if @merge_refusal then [ @merge_refusal, { "error" => { "code" => "not_found" } } ]
      in [ "POST", "/api/runner/merges/claim" ] then claim_merge
      in [ "POST", %r{\A/api/runner/merges/(\d+)/finish\z} ] then finish_merge(Integer($1), params)
      else [ 404, { "error" => { "code" => "not_found" } } ]
      end
    end

    def authorized?(runner_path, token)
      runner_path ? token == SECRET : token == @leases.reverse.find { |lease| !lease["ended"] }&.fetch("token")
    end

    def lease(agent_id)
      return [ 404, { "error" => { "code" => "not_found" } } ] unless agent_id == @agent["id"]
      return @lease_refusal if @lease_refusal

      @leases.each { |lease| lease["ended"] = true }
      lease = { "id" => @leases.size + 1, "token" => "glnr_run_#{@leases.size + 1}_#{'t' * 30}" }
      @leases << lease
      change = @taken && @taken["change"].merge("project" => PROJECT, "session_id" => session_of(@taken), "workspace" => workspace_of(@taken),
        "request" => @taken.merge("state" => "taken"))
      [ 201, { "lease" => { "id" => lease["id"], "run_token" => lease["token"], "started_at" => "2026-11-27T14:05:00Z" }, "agent" => @agent,
        "projects" => @projects, "mcp_url" => "http://127.0.0.1:1/mcp", "change" => change } ]
    end

    def listed_agent
      lease = @leases.reverse.find { |each| !each["ended"] }
      { "id" => @agent["id"], "name" => @agent["name"], "projects" => @projects.map { |project| project["short_name"] },
        "lease" => lease && { "runner" => { "name" => "laptop" }, "this_runner" => true, "since" => "2026-11-27T14:05:00Z" } }
    end

    def release(id)
      @leases.find { |lease| lease["id"] == id }&.store("ended", true)
      [ 204, nil ]
    end

    def claim
      return [ @claim_status, { "error" => {} } ] if @claim_status

      if @taken.nil? || @taken.equal?(@blocked)
        following = @waiting.find { |request| !blocked?(request) && !held?(request) }
        @taken = @waiting.delete(following) if following
      end
      in_progress = @taken unless @taken.equal?(@blocked)
      [ 200, { "request" => in_progress && taken_json(in_progress) } ]
    end

    # A full context blocks the change of the request in progress, if any.
    def block
      @blocked = @taken if @taken
      [ 200, { "blocked" => !@blocked.nil? } ]
    end

    def blocked?(request) = !@blocked.nil? && request.dig("change", "id") == @blocked.dig("change", "id")

    # Its change was reset, and its workspace is not discarded yet.
    def held?(request) = @workspaces[request.dig("change", "id")]&.fetch("state") == "discarding"

    def to_discard
      return [ 422, { "error" => { "code" => "validation_failed" } } ] if @discards_unknown

      [ 200, @workspaces.values.select { |workspace| workspace["state"] == "discarding" } ]
    end

    def discarded(id)
      change_id, workspace = @workspaces.find { |_, each| each["id"] == id }
      return [ 404, { "error" => { "code" => "not_found" } } ] unless workspace
      return [ 422, { "error" => { "code" => "validation_failed" } } ] unless workspace["state"] == "discarding"

      @workspaces.delete(change_id)
      [ 204, nil ]
    end

    def claim_merge
      @merging ||= @merges.find { |merge| merge["after"].nil? || @finished.any? { |request| request["id"] == merge["after"] } }
        &.tap { |merge| @merges.delete(merge) }
      [ 200, { "merge" => @merging&.except("after") } ]
    end

    def finish_merge(id, params)
      return [ 422, { "error" => { "code" => "validation_failed" } } ] unless @merging && @merging["id"] == id

      @merged << params.merge("id" => id)
      @merging = nil
      [ 200, { "id" => id, "state" => params["outcome"] } ]
    end

    def taken_json(request)
      request.merge("state" => "taken", "change" => request["change"].merge("session_id" => session_of(request), "workspace" => workspace_of(request)))
    end

    def session_of(request) = @sessions.fetch(request.dig("change", "id"), @session_id)

    def workspace_of(request)
      @workspaces[request.dig("change", "id")]&.reject { |key, _| key == "to_remove" }
    end

    def finish(id, params)
      return [ 422, { "error" => { "code" => "validation_failed" } } ] unless @taken && @taken["id"] == id

      @finished << { "id" => id, "outcome" => params["outcome"], "comment" => params["comment"] }
      @taken = nil
      [ 200, { "id" => id, "state" => params["outcome"] } ]
    end

    def record(change_id, params)
      existing = @workspaces[change_id]
      if existing
        return [ 422, { "error" => { "code" => "validation_failed", "fields" => { "path" => [ "is fixed" ] } } } ] unless existing.values_at("path", "branch") == params.values_at("path", "branch")

        return [ 200, existing ]
      end
      @workspaces[change_id] = { "id" => change_id + 1000, "runner" => { "name" => "laptop" }, "path" => params["path"], "branch" => params["branch"],
        "base_branch" => "main", "state" => "active", "checkpoint" => nil, "change" => { "id" => change_id, "name" => params["branch"], "project" => PROJECT } }
      [ 200, @workspaces[change_id] ]
    end

    def report(id, params)
      workspace = @workspaces.values.find { |each| each["id"] == id } or return [ 404, { "error" => { "code" => "not_found" } } ]
      if params.key?("state")
        workspace["state"] = params["state"]
      else
        @checkpoints << params
        workspace["checkpoint"] = { "head_commit" => params["head_commit"], "uncommitted" => params["uncommitted"], "at" => "2026-11-27T14:10:00Z" }
      end
      [ 200, workspace ]
    end

    # Whether to answer a call: a call to the output endpoint that is told
    # to fail without an answer is recorded, and is closed at once or held
    # until the hang is over.
    def answer_output?(method, path, query, token, params)
      return true unless method == "POST" && path.match?(%r{\A/api/runner/requests/\d+/output\z})

      unreachable, hang = synchronize { [ @output_unreachable, @output_hang ] }
      return true unless unreachable || hang

      synchronize { @requests << { method:, path:, query:, token:, params: } }
      sleep 0.05 while synchronize { @output_hang } && !@stopped if hang
      false
    end

    def add_output(id, params)
      @output_batches << { "request_id" => id, "stream" => params["stream"], "lines" => params["lines"], "results" => params["results"],
        "readings" => params["readings"], "at" => Process.clock_gettime(Process::CLOCK_MONOTONIC) }
      return [ @output_refusal, { "error" => { "code" => "not_found" } } ] if @output_refusal
      return [ 404, { "error" => { "code" => "not_found" } } ] if @reset_requests&.include?(id)

      kept = @output_lines[id]
      fresh = params["lines"].reject { |line| kept.any? { |each| each.values_at("stream", "seq") == [ params["stream"], line["seq"] ] } }
      kept.concat(fresh.map { |line| line.merge("stream" => params["stream"]) })
      results = Array(params["results"]).reject { |result| @results[id].key?(result["call_id"]) }
      results.each { |result| @results[id][result["call_id"]] = result.slice("text", "error", "cut") }
      readings = Array(params["readings"]).reject { |reading| @readings[id].any? { |each| each.values_at("stream", "seq") == [ params["stream"], reading["seq"] ] } }
      @readings[id].concat(readings.map { |reading| reading.merge("stream" => params["stream"]) })
      [ 200, { "received" => fresh.size, "cut" => false, "results_received" => results.size, "results_cut" => false, "readings_received" => readings.size } ]
    end

    def change_detail
      history = Array.new(@earlier_takes + 1) { { "kind" => "request", "state" => "taken", "actor" => { "id" => @agent["id"] }, "created_at" => "2026-11-27T14:00:00.000Z" } }
      [ 200, { "agent" => { "since" => "2026-11-27T13:00:00.000Z" }, "history" => history } ]
    end
end
