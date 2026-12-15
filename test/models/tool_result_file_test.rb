require "test_helper"

# The index of tool results and the file that holds them
# (add-tool-results-to-run-log design.md, decision 6).
class ToolResultFileTest < ActiveSupport::TestCase
  setup do
    @project = projects(:goal)
    @change = @project.project_changes.create!(name: "export-csv")
    @request = ChangeRequest.ask!(change: @change, kind: "implement", by: users(:one))
    @file = ToolResultFile.new(@request)
  end

  def savepoint(&) = ActiveRecord::Base.transaction(requires_new: true, &)

  def index(call_id) = RequestToolResult.create!(change_request: @request, call_id:, offset: 0, length: 1, size: 0)

  test "the database refuses a second result with the same request and call id, and takes it for another request" do
    index("toolu_1")
    other = @project.project_changes.create!(name: "add-tags").then { |change| ChangeRequest.ask!(change:, kind: "explore", by: users(:one)) }

    assert_raises(ActiveRecord::RecordNotUnique) { savepoint { index("toolu_1") } }
    assert_nothing_raised { RequestToolResult.create!(change_request: other, call_id: "toolu_1", offset: 0, length: 1, size: 0) }
  end

  test "the file of a request is under the root, in its change's directory" do
    assert_equal ToolResultFile.root.join(@change.id.to_s, "#{@request.id}.gz"), @file.path
    assert_equal Rails.root.join("tmp/storage/tool_results/#{Process.pid}"), ToolResultFile.root
  end

  test "two results appended in one batch and one in a later batch each read back exactly" do
    first, second = @file.append([ "line one\nline two\n", "Привет, мир ✓" ])
    third, = @file.append([ "x" * 100_000 ])

    assert_equal [ 0, first[1] ], first
    assert_equal first.sum, second[0]
    assert_equal second.sum, third[0]
    assert_equal "line one\nline two\n", @file.read(*first)
    assert_equal "Привет, мир ✓", @file.read(*second)
    assert_equal "x" * 100_000, @file.read(*third)
    assert_operator third[1], :<, 1_000, "the file holds results compressed"
    assert_equal Encoding::UTF_8, @file.read(*second).encoding
  end

  test "an empty result reads back as empty" do
    span, = @file.append([ "" ])

    assert_equal "", @file.read(*span)
  end

  test "a missing file reads as no result, reported" do
    assert_error_reported(Errno::ENOENT) { assert_nil @file.read(0, 20) }
  end

  test "bad bytes, or a span past the file's end, read as no result, reported" do
    span, = @file.append([ "kept" ])
    File.binwrite(@file.path, "not gzip at all", span[0])

    assert_error_reported(Zlib::Error) { assert_nil @file.read(*span) }
    assert_error_reported(Zlib::DataError) { assert_nil @file.read(span[0], span[1] + 100) }
  end
end
