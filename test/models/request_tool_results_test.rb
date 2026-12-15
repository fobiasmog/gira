require "test_helper"

# Spec run-logs, "Send output" ("Lines of a tool call"), "Tool results of a
# request", "Send tool results" and "Tool results cap";
# add-tool-results-to-run-log design.md, decision 6.
class RequestToolResultsTest < ActiveSupport::TestCase
  STREAM = "aaaaaaaa-1111-4111-8111-111111111111".freeze

  setup do
    @project = projects(:goal)
    @member = users(:one)
    @fish = create_agent(@project, name: "Fish").user
    @change = @project.project_changes.create!(name: "export-csv")
    @request = ChangeRequest.ask!(change: @change, kind: "implement", by: @member)
    @request.taken_by!(@fish)
  end

  def result(call_id, text = "output of #{call_id}", error: false, cut: false) = { call_id:, text:, error:, cut: }

  def kept(call_id, request = @request)
    row = request.tool_results.find_by!(call_id:)
    { text: row.text, error: row.error, cut: row.cut, size: row.size }
  end

  test "no results: none indexed, a size of 0 and not cut" do
    assert_equal [ 0, 0, false ], [ @request.tool_results.count, @request.results_size, @request.results_cut ]
  end

  test "lines of a tool call: the output ends with its four lines, each with the call id, and other lines have none" do
    @request.add_output!(stream: STREAM, lines: [ { seq: 1, text: "Session started" } ])
    call = [ "→ Bash: cat > notes.txt <<'EOF'", "        one", "        two", "        EOF" ]

    @request.add_output!(stream: STREAM, lines: call.each_with_index.map { |text, index| { seq: index + 2, text:, call_id: "toolu_01" } })

    assert_equal [ [ "Session started", nil ] ] + call.map { |text| [ text, "toolu_01" ] }, @request.output_lines.pluck(:text, :call_id)
  end

  test "result arrives: it is kept with its text, whether the call failed and was cut, and the request's results grow by its size" do
    received = @request.add_output!(stream: STREAM, lines: [ { seq: 1, text: "→ Bash: bin/rails test", call_id: "toolu_01" } ],
      results: [ result("toolu_01", "40 runs, 0 failures\n"), result("toolu_02", "No such file", error: true) ])

    assert_equal [ 1, 2 ], [ received.lines, received.results ]
    assert_equal({ text: "40 runs, 0 failures\n", error: false, cut: false, size: 20 }, kept("toolu_01"))
    assert_equal({ text: "No such file", error: true, cut: false, size: 12 }, kept("toolu_02"))
    assert_equal [ 32, false ], @request.reload.values_at(:results_size, :results_cut)
    assert_path_exists ToolResultFile.new(@request).path
  end

  test "a batch with results and no lines adds the results" do
    assert_equal 1, @request.add_output!(stream: STREAM, lines: [], results: [ result("toolu_01") ]).results

    assert_equal 0, @request.reload.output_lines_count
    assert_equal "output of toolu_01", kept("toolu_01")[:text]
  end

  test "result sent again: a batch sent again, or a result twice in a batch, keeps the call's result once" do
    batch = { stream: STREAM, lines: [ { seq: 1, text: "→ Read: a.rb", call_id: "toolu_01" } ], results: [ result("toolu_01"), result("toolu_01", "again") ] }

    assert_equal 1, @request.add_output!(**batch).results
    assert_equal 0, @request.add_output!(**batch).results
    assert_equal 0, @request.add_output!(stream: STREAM, lines: [], results: [ result("toolu_01", "a different text") ]).results

    assert_equal 1, @request.tool_results.count
    assert_equal [ "output of toolu_01", 18 ], [ kept("toolu_01")[:text], @request.reload.results_size ]
  end

  test "a result over 100,000 characters is cut to 100,000 and marked as cut, and one the worker cut stays cut" do
    @request.add_output!(stream: STREAM, lines: [], results: [ result("toolu_01", "é" * 250_000), result("toolu_02", "y" * 100_000, cut: true) ])

    assert_equal({ text: "é" * 100_000, error: false, cut: true, size: 100_000 }, kept("toolu_01"))
    assert_equal({ text: "y" * 100_000, error: false, cut: true, size: 100_000 }, kept("toolu_02"))
    assert_equal [ 200_000, false ], @request.reload.values_at(:results_size, :results_cut)
  end

  test "runaway results: a result that would pass 5,000,000 characters is dropped, the batch's lines are added, and the results are marked as cut" do
    @request.update_columns(results_size: 4_990_000)

    received = @request.add_output!(stream: STREAM, lines: (1..5).map { |seq| { seq:, text: "line #{seq}" } },
      results: [ result("toolu_big", "z" * 20_000), result("toolu_small", "z" * 10_000) ])

    assert_equal [ 5, 1 ], [ received.lines, received.results ]
    assert_equal 5, @request.reload.output_lines_count
    assert_equal [ 5_000_000, true ], @request.values_at(:results_size, :results_cut)
    assert_equal [ "toolu_small" ], @request.tool_results.pluck(:call_id)
  end

  test "the results cap and the output cap do not count toward each other" do
    @request.update_columns(output_lines_count: 20_000, output_at: 1.hour.ago)

    received = @request.add_output!(stream: STREAM, lines: [ { seq: 1, text: "dropped" } ], results: [ result("toolu_01") ])

    assert_equal [ 0, 1 ], [ received.lines, received.results ]
    assert_equal [ true, false ], @request.reload.values_at(:output_cut, :results_cut)
  end

  test "an error after the file was written leaves no index row and no size, and the next batch still reads back" do
    @request.define_singleton_method(:update_columns) { |*| raise "disk full" }

    assert_raises(RuntimeError) { @request.add_output!(stream: STREAM, lines: [], results: [ result("toolu_01", "lost") ]) }

    request = ChangeRequest.find(@request.id)
    assert_equal [ 0, 0 ], [ request.tool_results.count, request.results_size ]
    assert_operator File.size(ToolResultFile.new(request).path), :>, 0, "the unused bytes stay in the file"

    request.add_output!(stream: STREAM, lines: [], results: [ result("toolu_01", "kept") ])
    assert_equal "kept", kept("toolu_01", request)[:text]
  end

  test "archived change: its requests' results are kept and can still be read" do
    @request.add_output!(stream: STREAM, lines: [], results: [ result("toolu_01") ])
    @request.finish!(by: @fish, outcome: "done", comment: "Done.")

    @change.archive!(by: @member)

    assert_equal "output of toolu_01", kept("toolu_01", @request.reload)[:text]
  end

  test "project deleted: the results of its changes' requests go with it, their files and rows" do
    @request.add_output!(stream: STREAM, lines: [], results: [ result("toolu_01") ])
    other = @project.project_changes.create!(name: "add-tags")
    ChangeRequest.ask!(change: other, kind: "explore", by: @member).add_output!(stream: STREAM, lines: [], results: [ result("toolu_02") ])
    kept_elsewhere = projects(:side).project_changes.create!(name: "kept")
    kept_request = ChangeRequest.ask!(change: kept_elsewhere, kind: "explore", by: @member)
    kept_request.add_output!(stream: STREAM, lines: [], results: [ result("toolu_03") ])
    directories = [ @change, other ].map { |change| ToolResultFile.directory(change.id) }
    directories.each { |directory| assert_path_exists directory }

    @project.destroy!

    directories.each { |directory| assert_not File.exist?(directory), "#{directory} is removed" }
    assert_equal [ "toolu_03" ], RequestToolResult.pluck(:call_id)
    assert_equal "output of toolu_03", kept("toolu_03", kept_request)[:text]
  end

  test "the results go with their request" do
    @request.add_output!(stream: STREAM, lines: [], results: [ result("toolu_01") ])

    @change.requests.delete_all

    assert_equal 0, RequestToolResult.where(change_request_id: @request.id).count
  end
end
