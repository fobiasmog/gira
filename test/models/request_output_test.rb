require "test_helper"

# Spec run-logs, "Output of a request", "Send output" ("Lines arrive",
# "Batch sent again", "After the request was finished") and "Output cap";
# add-change-run-log design.md, decisions 4 and 5.
class RequestOutputTest < ActiveSupport::TestCase
  FIRST = "aaaaaaaa-1111-4111-8111-111111111111".freeze
  SECOND = "bbbbbbbb-2222-4222-8222-222222222222".freeze

  setup do
    @project = projects(:goal)
    @member = users(:one)
    @fish = create_agent(@project, name: "Fish").user
    @change = @project.project_changes.create!(name: "export-csv")
    @request = ChangeRequest.ask!(change: @change, kind: "implement", by: @member)
    @request.taken_by!(@fish)
  end

  def lines(range, prefix: "line") = range.map { |seq| { seq:, text: "#{prefix} #{seq}" } }

  def texts(request = @request) = request.output_lines.pluck(:text)

  def savepoint(&) = ActiveRecord::Base.transaction(requires_new: true, &)

  test "the database refuses a second line with the same request, stream and seq, and takes it from another stream" do
    RequestOutputLine.create!(change_request: @request, stream: FIRST, seq: 1, text: "one")

    assert_raises(ActiveRecord::RecordNotUnique) { savepoint { RequestOutputLine.create!(change_request: @request, stream: FIRST, seq: 1, text: "again") } }
    assert_nothing_raised { RequestOutputLine.create!(change_request: @request, stream: SECOND, seq: 1, text: "other worker") }
  end

  test "no output: no lines, a count of 0, not cut, and no time of a last line" do
    assert_equal [ [], 0, false, nil ], [ texts, @request.output_lines_count, @request.output_cut, @request.output_at ]
    assert_not_includes ChangeRequest.with_output, @request
  end

  # Send output

  test "lines arrive: the output ends with them in order, with the count and the time of the last line" do
    @request.add_output!(stream: FIRST, lines: lines(1..2))

    travel 1.minute do
      assert_equal 3, @request.add_output!(stream: FIRST, lines: lines(3..5)).lines

      assert_equal [ "line 1", "line 2", "line 3", "line 4", "line 5" ], texts
      assert_equal [ 5, false, Time.current ], @request.reload.values_at(:output_lines_count, :output_cut, :output_at)
      assert_equal Time.current, @request.output_lines.last.created_at
      assert_includes ChangeRequest.with_output, @request
    end
  end

  test "batch sent again: its lines are kept once, and only new lines of a batch that overlaps are added" do
    @request.add_output!(stream: FIRST, lines: lines(1..3))

    assert_equal 0, @request.add_output!(stream: FIRST, lines: lines(1..3)).lines
    assert_equal 1, @request.add_output!(stream: FIRST, lines: lines(2..4)).lines

    assert_equal [ "line 1", "line 2", "line 3", "line 4" ], texts
    assert_equal 4, @request.reload.output_lines_count
  end

  test "a batch out of order or holding a line twice is kept once each, by number" do
    @request.add_output!(stream: FIRST, lines: [ { seq: 2, text: "two" }, { seq: 1, text: "one" }, { seq: 2, text: "two" } ])

    assert_equal %w[one two], texts
  end

  test "after the request was finished, and after its change was archived, lines are still added" do
    @request.finish!(by: @fish, outcome: "done", comment: "Done.")
    @request.add_output!(stream: FIRST, lines: [ { seq: 1, text: "The run ended after 1m 1s" } ])
    @change.archive!(by: @member)
    @request.add_output!(stream: FIRST, lines: [ { seq: 2, text: "Released Fish" } ])

    assert_equal [ "The run ended after 1m 1s", "Released Fish" ], texts
  end

  test "a line longer than 4,000 characters is cut to 4,000, and null characters are dropped" do
    @request.add_output!(stream: FIRST, lines: [ { seq: 1, text: "x" * 5_000 }, { seq: 2, text: "a\u0000b" } ])

    long, nulls = texts
    assert_equal "x" * 4_000, long
    assert_equal "ab", nulls
  end

  # Output of a request

  test "two runs of one request: the lines of the first worker, then those of the second, as received" do
    @request.add_output!(stream: FIRST, lines: lines(1..2, prefix: "first"))
    @request.add_output!(stream: SECOND, lines: lines(1..2, prefix: "second"))

    assert_equal [ "first 1", "first 2", "second 1", "second 2" ], texts
  end

  test "archived change: the output of its requests is kept" do
    @request.add_output!(stream: FIRST, lines: lines(1..3))

    @change.archive!(by: @member)

    assert_equal 3, @request.reload.output_lines.count
  end

  test "the output goes with its request" do
    @request.add_output!(stream: FIRST, lines: lines(1..3))

    @change.requests.delete_all

    assert_equal 0, RequestOutputLine.where(change_request_id: @request.id).count
  end

  # Output cap

  test "runaway run: 50 lines on 19,990 are cut to 20,000, the batch succeeds, and the output is marked as cut" do
    now = Time.current
    RequestOutputLine.insert_all!((1..19_990).map { |seq| { change_request_id: @request.id, stream: FIRST, seq:, text: "line #{seq}", created_at: now } })
    @request.update_columns(output_lines_count: 19_990, output_at: now)

    assert_equal 10, @request.add_output!(stream: FIRST, lines: lines(19_991..20_040)).lines

    assert_equal [ 20_000, true ], @request.reload.values_at(:output_lines_count, :output_cut)
    assert_equal 20_000, @request.output_lines.count
    assert_equal "line 20000", @request.output_lines.last.text
  end

  test "a full output takes no more lines, and stays cut" do
    @request.update_columns(output_lines_count: 20_000, output_at: 1.hour.ago)

    assert_equal 0, @request.add_output!(stream: FIRST, lines: lines(1..2)).lines

    assert_equal [ 20_000, true ], @request.reload.values_at(:output_lines_count, :output_cut)
    assert_equal 0, @request.output_lines.count
  end
end
