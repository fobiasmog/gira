require "test_helper"

# Spec context-usage, "Context readings", "Send context readings" ("Readings
# sent again") and "Readings kept"; context-window-tracking design.md,
# decision 5.
class ContextReadingTest < ActiveSupport::TestCase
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

  def reading(seq, tokens: 1_000 * seq, window: 1_000_000, provider: "anthropic", model: "claude-opus-5-5", effort: nil, read_at: Time.current)
    { seq:, read_at:, provider:, model:, effort:, tokens:, window: }
  end

  def kept(request = @request) = request.context_readings.order(:seq).map { |row| row.as_api.except(:read_at) }

  def savepoint(&) = ActiveRecord::Base.transaction(requires_new: true, &)

  def insert(seq, stream: FIRST)
    ContextReading.create!(change_request: @request, change: @change, stream:, seq:, read_at: Time.current, provider: "anthropic", model: "m", tokens: 1)
  end

  test "the database refuses a second reading with the same request, stream and seq, and takes it from another stream" do
    insert(1)

    assert_raises(ActiveRecord::RecordNotUnique) { savepoint { insert(1) } }
    assert_nothing_raised { insert(1, stream: SECOND) }
  end

  test "reading with a window: kept with its provider, model, tokens and window, no effort, and by the request's taker" do
    travel_to Time.utc(2026, 12, 28, 10) do
      assert_equal 1, @request.add_output!(stream: FIRST, lines: [], readings: [ reading(1, tokens: 277_113) ]).readings
    end

    row = @request.context_readings.sole
    assert_equal({ provider: "anthropic", model: "claude-opus-5-5", effort: nil, tokens: 277_113, window: 1_000_000, read_at: Time.utc(2026, 12, 28, 10) }, row.as_api)
    assert_equal [ @fish, @change ], [ row.change_request.taken_by, row.change ]
  end

  test "reading without a window: kept with its tokens and no window" do
    @request.add_output!(stream: FIRST, lines: [], readings: [ reading(1, tokens: 41_200, window: nil) ])

    assert_equal [ { provider: "anthropic", model: "claude-opus-5-5", effort: nil, tokens: 41_200, window: nil } ], kept
  end

  test "another provider: kept with its values as sent" do
    @request.add_output!(stream: FIRST, lines: [], readings: [ reading(1, provider: "openai", model: "gpt-6", effort: "high", tokens: 9_000, window: 400_000) ])

    assert_equal [ { provider: "openai", model: "gpt-6", effort: "high", tokens: 9_000, window: 400_000 } ], kept
  end

  test "readings neither count as output nor mark the request as having output" do
    @request.add_output!(stream: FIRST, lines: [], readings: [ reading(1) ])

    assert_equal [ 0, nil ], @request.reload.values_at(:output_lines_count, :output_at)
    assert_not_includes ChangeRequest.with_output, @request
  end

  test "readings sent again: each is kept once, and only new readings of a batch that overlaps are added" do
    @request.add_output!(stream: FIRST, lines: [], readings: [ reading(1), reading(2) ])

    assert_equal 0, @request.add_output!(stream: FIRST, lines: [], readings: [ reading(1), reading(2) ]).readings
    assert_equal 1, @request.add_output!(stream: FIRST, lines: [], readings: [ reading(2), reading(3) ]).readings
    assert_equal 2, @request.add_output!(stream: SECOND, lines: [], readings: [ reading(1), reading(2) ]).readings

    assert_equal 5, @request.context_readings.count
  end

  test "long run: readings past 5,000 per request are dropped and the batch still succeeds" do
    rows = (1..4_990).map { |seq| { change_request_id: @request.id, change_id: @change.id, stream: FIRST, seq:, read_at: Time.current, provider: "anthropic", model: "m", tokens: seq, created_at: Time.current } }
    ContextReading.insert_all!(rows)

    received = @request.add_output!(stream: FIRST, lines: [ { seq: 1, text: "still added" } ], readings: (4_991..5_010).map { |seq| reading(seq) })

    assert_equal [ 1, 10 ], [ received.lines, received.readings ]
    assert_equal 5_000, @request.context_readings.count
    assert_equal 5_000, @request.context_readings.maximum(:seq)
  end

  test "change archived: the readings of its requests are still kept" do
    @request.add_output!(stream: FIRST, lines: [], readings: [ reading(1) ])
    @request.finish!(by: @fish, outcome: "done", comment: "Done.")

    @change.archive!(by: @member)

    assert_equal 1, @request.reload.context_readings.count
  end

  test "project deleted: the readings of its changes' requests go with it, and other projects' stay" do
    @request.add_output!(stream: FIRST, lines: [], readings: [ reading(1) ])
    other = projects(:side).project_changes.create!(name: "kept")
    ChangeRequest.ask!(change: other, kind: "explore", by: @member).add_output!(stream: FIRST, lines: [], readings: [ reading(1) ])

    @project.destroy!

    assert_equal [ other.id ], ContextReading.pluck(:change_id)
  end
end
