require "json"

module GoalnerWorker
  # What the worker shows in its terminal (spec agent-worker, "Run a
  # request" and "Tool call lines"): a line with the time for each of its own
  # events, the run's text, the lines of each tool call, and the run's
  # duration and cost at its end.
  #
  # While the worker works on a request (request_id), each line it prints is
  # also handed to the sink, as printed, with the request's id and, for the
  # lines of a tool call, the call's id: the request's output in Goalner
  # (spec agent-worker, "Send the output to Goalner"; add-change-run-log
  # design.md, decisions 1 and 2; add-tool-results-to-run-log design.md,
  # decision 1). Lines printed while no request is current are only printed.
  #
  # The results of the run's tool calls are never printed: each goes to the
  # sink's result as the agent received it, with its call's id, cut to
  # RESULT_LENGTH characters (spec agent-worker, "Send tool results"). A call
  # that changes a file sends the change it made instead (spec agent-worker,
  # "File changes as results"; design.md, decisions 1 and 3), from its input,
  # kept until its result arrives or the run ends.
  #
  # The secrets the worker knows, each run token it held and its runner's
  # secret, are hidden in every line before it is printed, and in every
  # result before it is sent (spec agent-worker, "Hidden secrets"; design.md,
  # decision 4). Nothing else is.
  class Console
    # Characters of a result sent; the rest is cut.
    RESULT_LENGTH = 100_000
    # The call ids Goalner takes; a call with another id is sent as plain
    # lines and no result, so that its batch is not refused.
    CALL_ID_FORMAT = /\A[A-Za-z0-9_-]{1,100}\z/
    # The tools whose result only says that a file changed.
    FILE_TOOLS = %w[Edit MultiEdit Write NotebookEdit].freeze
    # What a tool call works on, by tool, for its line
    # (add-tool-results-to-run-log design.md, decision 2): the input's key
    # that names it. Grep and Glob add where they search.
    TOOL_DETAILS = {
      "Bash" => "command", "Read" => "file_path", "Edit" => "file_path", "MultiEdit" => "file_path",
      "Write" => "file_path", "NotebookEdit" => "notebook_path", "Grep" => "pattern", "Glob" => "pattern"
    }.freeze
    # The input keys that name what any other tool works on, the first one
    # the input has.
    OTHER_DETAILS = %w[command file_path path pattern url query skill description].freeze

    # The request the worker works on, or nil.
    attr_accessor :request_id
    # Takes call(request_id, line, call_id) for each line printed for a
    # request, call_id naming the tool call the line shows, or nil, and
    # result(request_id, call_id, text, error:, cut:) for each tool result.
    attr_accessor :sink

    def initialize(out = $stdout, sink: nil)
      @out = out
      @out.sync = true if @out.respond_to?(:sync=)
      @sink = sink
      @file_calls = {}
      @secrets = [].freeze
    end

    # Hides a run token as [run token] from now on; earlier tokens stay
    # hidden, since a run started under one still has it.
    def hide_run_token(token) = hide(token, "[run token]")

    # Hides the runner's secret as [runner secret].
    def hide_runner_secret(secret) = hide(secret, "[runner secret]")

    # A text that is sent without being printed, with the secrets hidden.
    def hide_secrets(text) = hidden(text)

    # Forgets the inputs of file changes still waiting for their result,
    # once their run ended.
    def end_run
      @file_calls.clear
    end

    def event(message)
      say "[#{Time.now.strftime('%H:%M:%S')}] #{message}"
    end

    # One line of a run's stream-json output.
    def run_line(line)
      message = JSON.parse(line)
      case message["type"]
      when "assistant" then assistant(message)
      when "user" then user(message)
      when "system" then system(message)
      when "result" then result(message)
      end
    rescue JSON::ParserError
      say "  #{line.chomp}" unless line.strip.empty?
    end

    private
      def say(text, call_id: nil)
        text = hidden(text.to_s)
        @out.puts text
        request_id = @request_id
        return unless @sink && request_id

        lines = text.to_s.chomp.split("\n", -1)
        (lines.empty? ? [ "" ] : lines).each { |line| @sink.call(request_id, line, call_id) }
      end

      def assistant(message)
        Array(message.dig("message", "content")).each do |block|
          case block["type"]
          when "text" then say block["text"].to_s.strip.gsub(/^/, "  ") unless block["text"].to_s.strip.empty?
          when "tool_use" then tool_call(block)
          end
        end
      end

      def system(message)
        return unless message["subtype"] == "init"

        Array(message["mcp_servers"]).each do |server|
          event("MCP server #{server['name']} is #{server['status']}") unless server["status"] == "connected"
        end
      end

      def result(message)
        end_run
        seconds = message["duration_ms"].to_i / 1000
        cost = message["total_cost_usd"] ? format(", $%.2f for the session so far", message["total_cost_usd"]) : ""
        outcome = message["is_error"] ? "ended with an error (#{message['subtype']})" : "ended"
        event("The run #{outcome} after #{seconds / 60}m #{seconds % 60}s#{cost}")
      end

      # A tool call's lines: "  → <tool>: <detail>", never cut. A detail of
      # several lines goes on as many lines, each later one indented to start
      # under the detail's first character.
      def tool_call(block)
        prefix = "  → #{block['name']}"
        detail = tool_detail(block["name"], block["input"])
        text = if detail
          prefix += ": "
          first, *rest = detail.chomp.split("\n", -1)
          ([ prefix + first.to_s ] + rest.map { |line| (" " * prefix.length) + line }).join("\n")
        else
          prefix
        end
        call_id = call_id(block["id"])
        @file_calls[call_id] = [ block["name"], block["input"] ] if call_id && FILE_TOOLS.include?(block["name"]) && block["input"].is_a?(Hash)
        say text, call_id:
      end

      def call_id(id) = (id if id.is_a?(String) && CALL_ID_FORMAT.match?(id))

      # The tool_result blocks of a user message, of the run's calls or a
      # subagent's.
      def user(message)
        content = message.dig("message", "content")
        return unless content.is_a?(Array)

        content.each do |block|
          next unless block.is_a?(Hash) && block["type"] == "tool_result" && (call_id = call_id(block["tool_use_id"]))

          error = block["is_error"] == true
          text = result_text(block["content"])
          if (file_call = @file_calls.delete(call_id))
            text = [ file_change(*file_call), (text if error) ].compact.join("\n\n")
          end
          send_result(call_id, text, error)
        end
      end

      # A result's content as the agent got it: a string as it is, and in a
      # list, text blocks joined by newlines, images as [image], and other
      # blocks by their type and tool.
      def result_text(content)
        return content.to_s unless content.is_a?(Array)

        content.map do |block|
          next block.to_s unless block.is_a?(Hash)

          case block["type"]
          when "text" then block["text"].to_s
          when "image" then "[image]"
          else "[#{[ block['type'], block['tool_name'] ].compact.join(': ')}]"
          end
        end.join("\n")
      end

      # What a call changed in a file (design.md, decision 3): an edit's
      # replaced lines marked "- " and new lines marked "+ ", the edits of a
      # MultiEdit apart by a blank line, a Write's content, and a notebook
      # cell's new source.
      def file_change(name, input)
        case name
        when "Edit" then edit_change(input)
        when "MultiEdit" then Array(input["edits"]).select { |edit| edit.is_a?(Hash) }.map { |edit| edit_change(edit) }.join("\n\n")
        when "Write" then input["content"].to_s
        when "NotebookEdit" then marked(input["new_source"], "+ ")
        end
      end

      def edit_change(edit) = [ marked(edit["old_string"], "- "), marked(edit["new_string"], "+ ") ].reject(&:empty?).join("\n")

      def marked(text, mark) = text.to_s.lines(chomp: true).map { |line| mark + line }.join("\n")

      def send_result(call_id, text, error)
        request_id = @request_id
        return unless @sink.respond_to?(:result) && request_id

        cut = text.length > RESULT_LENGTH
        @sink.result(request_id, call_id, hidden(cut ? text[0, RESULT_LENGTH] : text), error:, cut:)
      end

      # Longest first, so that a secret holding another is hidden whole.
      def hide(value, label)
        value = value.to_s
        return if value.empty?

        @secrets = (@secrets.reject { |known, _| known == value } + [ [ value, label ] ]).sort_by { |known, _| -known.length }.freeze
      end

      def hidden(text)
        @secrets.reduce(text) { |shown, (value, label)| shown.include?(value) ? shown.gsub(value, label) : shown }
      end

      def tool_detail(name, input)
        return unless input.is_a?(Hash)

        if (key = TOOL_DETAILS[name])
          detail = input[key]&.to_s
          return detail unless %w[Grep Glob].include?(name) && detail

          detail += " in #{input['path']}" if input["path"]
          detail += " (#{input['glob']})" if name == "Grep" && input["glob"]
          detail
        else
          OTHER_DETAILS.lazy.map { |key| input[key] }.find { |value| !value.nil? }&.to_s
        end
      end
  end
end
