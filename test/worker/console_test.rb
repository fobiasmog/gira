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
    @calls = []
    @results = []
    sent, calls, results = @sent, @calls, @results
    sink = Object.new
    sink.define_singleton_method(:call) { |request_id, line, call_id| sent << [ request_id, line ] && calls << call_id }
    sink.define_singleton_method(:result) { |request_id, call_id, text, error:, cut:| results << [ request_id, call_id, text, error, cut ] }
    @console = GoalnerWorker::Console.new(@out, sink:)
  end

  def tool_result(id, content, error: nil, parent: nil)
    block = { type: "tool_result", tool_use_id: id, content: }
    block[:is_error] = error unless error.nil?
    JSON.generate(type: "user", parent_tool_use_id: parent, message: { role: "user", content: [ block ] })
  end

  def tool_use(name, input, id: "toolu_01") = JSON.generate(type: "assistant", message: { content: [ { type: "tool_use", id:, name:, input: } ] })

  def printed = @out.string.lines(chomp: true)

  def run_lines
    @console.event("Starting session 1111 for the implement request 12 of export-csv")
    @console.run_line(JSON.generate(type: "system", subtype: "init", mcp_servers: [ { name: "goalner", status: "failed" } ]))
    @console.run_line(JSON.generate(type: "assistant", message: { content: [
      { type: "text", text: "Reading the model.\n\n| a | b |\n|---|---|\n<b>bold</b>" },
      { type: "tool_use", id: "toolu_read", name: "Read", input: { file_path: "app/models/change.rb" } }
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
    assert_equal [ nil ] * 7 + [ "toolu_read" ] + [ nil ] * 2, @calls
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

  # Tool call lines (spec agent-worker, "Tool call lines";
  # add-tool-results-to-run-log design.md, decision 2)

  test "long command: the whole command on one line, with the call's id" do
    command = "bin/rails test #{(1..12).map { |index| "test/models/model_#{index}_test.rb" }.join(' ')}"
    assert_operator command.size, :>, 180
    @console.request_id = 12

    @console.run_line(tool_use("Bash", { command:, description: "Run the model tests" }))

    assert_equal [ "  → Bash: #{command}" ], printed
    assert_equal [ [ 12, "  → Bash: #{command}" ] ], @sent
    assert_equal [ "toolu_01" ], @calls
  end

  test "command of several lines: as many lines, each later one under the command's first character, every one with the call's id" do
    @console.request_id = 12

    @console.run_line(tool_use("Bash", { command: "cat > notes.txt <<'EOF'\none\n  two\nEOF\n" }, id: "toolu_heredoc"))

    assert_equal [ "  → Bash: cat > notes.txt <<'EOF'", "          one", "            two", "          EOF" ], printed
    assert_equal printed.map { |line| [ 12, line ] }, @sent
    assert_equal [ "toolu_heredoc" ] * 4, @calls
    assert_equal printed.first.index("cat"), printed[1].index("one")
  end

  test "search: the pattern, the path it searches and the files it looks at" do
    @console.run_line(tool_use("Grep", { pattern: "toast", path: "app/frontend", glob: "*.vue", output_mode: "content" }))
    @console.run_line(tool_use("Grep", { pattern: "toast" }))
    @console.run_line(tool_use("Glob", { pattern: "**/*.rb", path: "lib" }))

    assert_equal [ "  → Grep: toast in app/frontend (*.vue)", "  → Grep: toast", "  → Glob: **/*.rb in lib" ], printed
  end

  test "files: the path a call reads or changes, whole" do
    path = "app/frontend/components/changes/#{'nested/' * 20}ChangeLog.vue"
    @console.run_line(tool_use("Read", { file_path: path, offset: 10 }))
    @console.run_line(tool_use("Edit", { file_path: "a.rb", old_string: "x", new_string: "y" }))
    @console.run_line(tool_use("MultiEdit", { file_path: "b.rb", edits: [] }))
    @console.run_line(tool_use("Write", { file_path: "c.rb", content: "z" }))
    @console.run_line(tool_use("NotebookEdit", { notebook_path: "d.ipynb", new_source: "1" }))

    assert_equal [ "  → Read: #{path}", "  → Edit: a.rb", "  → MultiEdit: b.rb", "  → Write: c.rb", "  → NotebookEdit: d.ipynb" ], printed
  end

  test "other tools: their main argument when they have one, and the tool alone otherwise" do
    @console.run_line(tool_use("WebFetch", { url: "https://example.com/docs", prompt: "Summarise" }))
    @console.run_line(tool_use("Skill", { skill: "openspec-apply-change" }))
    @console.run_line(tool_use("Agent", { description: "Find the callers", prompt: "Look for..." }))
    @console.run_line(tool_use("mcp__goalner__showChange", { project_id: 1, id: 6 }))
    @console.run_line(tool_use("TodoWrite", nil))

    assert_equal [ "  → WebFetch: https://example.com/docs", "  → Skill: openspec-apply-change", "  → Agent: Find the callers", "  → mcp__goalner__showChange", "  → TodoWrite" ], printed
  end

  # Tool results (spec agent-worker, "Send tool results" and "File changes as
  # results"; add-tool-results-to-run-log design.md, decisions 1 and 3)

  test "command output: the result goes to Goalner with its call's id, and the terminal shows only the call's line" do
    @console.request_id = 12
    output = (1..40).map { |index| "test #{index} passed" }.join("\n")

    @console.run_line(tool_use("Bash", { command: "bin/rails test test/models/change_test.rb" }))
    @console.run_line(tool_result("toolu_01", output, error: false))

    assert_equal [ "  → Bash: bin/rails test test/models/change_test.rb" ], printed
    assert_equal [ [ 12, "toolu_01", output, false, false ] ], @results
  end

  test "a result's list: text blocks joined by newlines, images as [image], and other blocks by their type" do
    @console.request_id = 12

    @console.run_line(tool_result("toolu_01", [ { type: "text", text: "first" }, { type: "image", source: { data: "abc" } }, { type: "text", text: "last" } ]))
    @console.run_line(tool_result("toolu_02", [ { type: "tool_reference", tool_name: "mcp__goalner__showChange" } ]))

    assert_equal [ "first\n[image]\nlast", "[tool_reference: mcp__goalner__showChange]" ], @results.map { |result| result[2] }
  end

  test "failed call: the error the agent got, marked as failed" do
    @console.request_id = 12

    @console.run_line(tool_use("Read", { file_path: "missing.rb" }))
    @console.run_line(tool_result("toolu_01", "<tool_use_error>File does not exist.</tool_use_error>", error: true))

    assert_equal [ [ 12, "toolu_01", "<tool_use_error>File does not exist.</tool_use_error>", true, false ] ], @results
  end

  test "long result: its first 100,000 characters, marked as cut" do
    @console.request_id = 12

    @console.run_line(tool_result("toolu_01", "é" * 250_000))
    @console.run_line(tool_result("toolu_02", "x" * 100_000))

    assert_equal [ [ 100_000, true ], [ 100_000, false ] ], @results.map { |result| [ result[2].length, result[4] ] }
  end

  test "edit: the replaced lines and the new lines, each marked, in place of the result" do
    @console.request_id = 12

    @console.run_line(tool_use("Edit", { file_path: "app/models/change.rb", old_string: "  def a\n  end\n", new_string: "  def a\n    b\n  end" }))
    @console.run_line(tool_result("toolu_01", "The file app/models/change.rb has been updated successfully."))

    assert_equal [ [ 12, "toolu_01", "-   def a\n-   end\n+   def a\n+     b\n+   end", false, false ] ], @results
  end

  test "failed edit: the change, a blank line and the error, marked as failed" do
    @console.request_id = 12

    @console.run_line(tool_use("Edit", { file_path: "a.rb", old_string: "x = 1", new_string: "x = 2" }))
    @console.run_line(tool_result("toolu_01", "<tool_use_error>String to replace not found in file.</tool_use_error>", error: true))

    assert_equal [ [ 12, "toolu_01", "- x = 1\n+ x = 2\n\n<tool_use_error>String to replace not found in file.</tool_use_error>", true, false ] ], @results
  end

  test "multi-edit, write and notebook edit: their changes" do
    @console.request_id = 12

    @console.run_line(tool_use("MultiEdit", { file_path: "a.rb", edits: [ { old_string: "a", new_string: "b" }, { old_string: "", new_string: "c" } ] }, id: "toolu_multi"))
    @console.run_line(tool_use("Write", { file_path: "b.rb", content: "line 1\nline 2\n" }, id: "toolu_write"))
    @console.run_line(tool_use("NotebookEdit", { notebook_path: "c.ipynb", new_source: "print(1)" }, id: "toolu_cell"))
    %w[toolu_multi toolu_write toolu_cell].each { |id| @console.run_line(tool_result(id, "Updated.")) }

    assert_equal [ "- a\n+ b\n\n+ c", "line 1\nline 2\n", "+ print(1)" ], @results.map { |result| result[2] }
  end

  test "a subagent's call: its line and its result, like the run's own" do
    @console.request_id = 12

    @console.run_line(JSON.generate(type: "assistant", parent_tool_use_id: "toolu_agent", message: { content: [ { type: "tool_use", id: "toolu_sub", name: "Grep", input: { pattern: "toast" } } ] }))
    @console.run_line(tool_result("toolu_sub", "app/frontend/toast.ts", parent: "toolu_agent"))

    assert_equal [ "toolu_sub" ], @calls
    assert_equal [ [ 12, "toolu_sub", "app/frontend/toast.ts", false, false ] ], @results
  end

  test "with no current request, results are not sent; a call id Goalner would refuse sends plain lines and no result" do
    @console.run_line(tool_result("toolu_01", "output"))
    @console.request_id = 12
    @console.run_line(tool_use("Bash", { command: "ls" }, id: "toolu 01/../x"))
    @console.run_line(tool_result("toolu 01/../x", "output"))

    assert_empty @results
    assert_equal [ nil ], @calls
  end

  test "an edit's input is forgotten when its run ends, so a later result of the same id is sent as it is" do
    @console.request_id = 12
    @console.run_line(tool_use("Edit", { file_path: "a.rb", old_string: "a", new_string: "b" }))

    @console.end_run
    @console.run_line(tool_result("toolu_01", "Updated."))

    assert_equal [ "Updated." ], @results.map { |result| result[2] }
  end

  # Hidden secrets (spec agent-worker, "Hidden secrets";
  # add-tool-results-to-run-log design.md, decision 4)

  TOKEN = "glnr_run_#{'t' * 36}".freeze
  OLD_TOKEN = "glnr_run_#{'o' * 36}".freeze
  SECRET = "glnr_runner_#{'s' * 40}".freeze

  def hiding
    @console.hide_runner_secret(SECRET)
    @console.hide_run_token(OLD_TOKEN)
    @console.hide_run_token(TOKEN)
    @console.request_id = 12
  end

  test "environment printed: the result holds [run token], and not the token" do
    hiding

    @console.run_line(tool_use("Bash", { command: "env" }))
    @console.run_line(tool_result("toolu_01", "HOME=/Users/fish\nGOALNER_TOKEN=#{TOKEN}\nOLD=#{OLD_TOKEN}"))

    assert_equal "HOME=/Users/fish\nGOALNER_TOKEN=[run token]\nOLD=[run token]", @results.sole[2]
  end

  test "runner configuration read: the result shows [runner secret] in place of the secret" do
    hiding

    @console.run_line(tool_result("toolu_01", "runners:\n- url: https://goalner.com\n  secret: #{SECRET}\n"))

    assert_equal "runners:\n- url: https://goalner.com\n  secret: [runner secret]\n", @results.sole[2]
  end

  test "other secrets: left as they are" do
    hiding

    @console.run_line(tool_result("toolu_01", "STRIPE_KEY=sk_test_123\nglnr_run_another"))

    assert_equal "STRIPE_KEY=sk_test_123\nglnr_run_another", @results.sole[2]
  end

  test "a line holding a token or the secret: the terminal and Goalner show it hidden, events and tool calls alike" do
    hiding

    @console.event("Token #{TOKEN}")
    @console.run_line(tool_use("Bash", { command: "curl -H 'Authorization: Bearer #{TOKEN}' \\\n  --data #{SECRET}" }))
    @console.run_line(JSON.generate(type: "assistant", message: { content: [ { type: "text", text: "The token is #{OLD_TOKEN}." } ] }))

    assert_match(/\A\[\d\d:\d\d:\d\d\] Token \[run token\]\z/, printed.first)
    assert_equal [ "  → Bash: curl -H 'Authorization: Bearer [run token]' \\", "            --data [runner secret]", "  The token is [run token]." ], printed[1..]
    assert_equal printed.map { |line| [ 12, line ] }, @sent
    assert_no_match(/glnr_/, @out.string)
  end
end
