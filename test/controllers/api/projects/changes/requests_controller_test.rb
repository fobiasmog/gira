require "test_helper"

# Spec change-requests, "Ask for a step" and "Requests for the steps of a
# change"; add-change-requests design.md, decision 6.
class Api::Projects::Changes::RequestsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @project = projects(:goal)
    @change = @project.project_changes.create!(name: "export-csv")
    @fish = create_agent(@project, name: "Fish").user
    sign_in_as users(:one)
  end

  def ask(kind, ref: "export-csv", **params)
    post api_project_change_requests_path(@project, ref), params: { kind:, **params }, as: :json
  end

  def fields = response.parsed_body.dig("error", "fields")

  test "start exploring: 201 with a waiting explore request asked for by the member, and the change still in Idea" do
    ask "explore"

    assert_response :created
    body = response.parsed_body
    assert_equal [ "explore", "waiting", "User One", nil, nil ], [ body["kind"], body["state"], body.dig("requested_by", "name"), body["taken_by"], body["taken_at"] ]
    assert_equal({ "id" => @change.id, "name" => "export-csv", "phase" => "idea" }, body["change"])
    assert body["created_at"].present?
    assert_equal "idea", @change.reload.phase
  end

  test "with a comment: posted by the member, and the change's only open request is the waiting implement request" do
    @change.update!(phase: "proposed")

    ask "implement", comment: "Start with the API."

    assert_response :created
    assert_equal [ [ "Start with the API.", users(:one) ] ], @change.comments.map { |comment| [ comment.body, comment.author ] }
    assert_equal [ [ "implement", "waiting" ] ], @change.requests.unfinished.pluck(:kind, :state)
  end

  test "replacing a reply request that is still waiting" do
    @change.update!(phase: "exploring")
    post api_project_change_comments_path(@project, "export-csv"), params: { body: "No archived tasks." }, as: :json
    reply = @change.requests.sole

    ask "implement"

    assert_response :created
    assert_equal "cancelled", reply.reload.state
    assert_equal "implement", @change.reload.open_request.kind
  end

  test "one open request, or a taken request: 422, and the open request stays as it is" do
    ask "explore"
    ChangeRequest.take!(project: @project, agent: @fish)

    ask "propose"

    assert_response :unprocessable_content
    assert fields["base"].present?
    assert_equal [ [ "explore", "taken" ] ], @change.requests.pluck(:kind, :state)
  end

  test "archived change: 422, and no request is created" do
    @change.archive!

    ask "explore", ref: @change.id

    assert_response :unprocessable_content
    assert fields["base"].present?
    assert_empty @change.requests
  end

  test "reply asked for directly, an unknown kind, or none: 422 on the kind" do
    @change.update!(phase: "exploring")

    [ { kind: "reply" }, { kind: "deploy" }, { kind: nil } ].each do |params|
      post api_project_change_requests_path(@project, "export-csv"), params:, as: :json
      assert_response :unprocessable_content
      assert fields["kind"].present?, params.inspect
    end
    assert_empty @change.requests
  end

  test "an empty, too long or non-text comment: 422 on the comment, nothing created" do
    [ "", "a" * 10_001, { text: "x" } ].each do |comment|
      ask "explore", comment: comment
      assert_response :unprocessable_content
      assert fields["comment"].present?, comment.inspect
    end
    assert_empty @change.requests
    assert_empty @change.comments
  end

  test "a change of another project: 404" do
    foreign = projects(:side).project_changes.create!(name: "theirs")

    post api_project_change_requests_path(projects(:side), foreign.id), params: { kind: "explore" }, as: :json

    assert_response :not_found
    assert_empty foreign.requests
  end

  # Read output (spec run-logs, "Read output"; add-change-run-log design.md,
  # decision 6)

  STREAM = "aaaaaaaa-1111-4111-8111-111111111111".freeze

  # A request of kind on @change, taken by Fish, ended as state, with count
  # lines of output.
  def request_with_output(kind, state:, count:)
    request = @change.requests.create!(kind:, requested_by: users(:one), state: "taken", taken_by: @fish, taken_at: Time.current)
    request.update!(state:, finished_by: @fish, finished_at: Time.current) unless state == "taken"
    request.add_output!(stream: STREAM, lines: (1..count).map { |seq| { seq:, text: "#{kind} #{seq}" } }) if count.positive?
    request
  end

  def read_output(request, after: nil, change: @change)
    get api_project_change_request_output_path(@project, change.archived? ? change.id : change.name, request), params: { after: }.compact
  end

  test "requests with output: newest first, each with its step, state, agent, times and number of lines, and none without output" do
    explore = request_with_output("explore", state: "done", count: 3)
    request_with_output("reply", state: "cancelled", count: 0)
    propose = request_with_output("propose", state: "done", count: 2)
    implement = request_with_output("implement", state: "taken", count: 1)

    get api_project_change_requests_path(@project, "export-csv")

    assert_response :success
    body = response.parsed_body
    assert_equal [ implement.id, propose.id, explore.id ], body.map { |request| request["id"] }
    assert_equal [ [ "implement", "taken", "Fish", true, 1 ], [ "propose", "done", "Fish", true, 2 ], [ "explore", "done", "Fish", true, 3 ] ],
      body.map { |request| [ request["kind"], request["state"], request.dig("taken_by", "name"), request.dig("taken_by", "agent"), request.dig("output", "lines_count") ] }
    assert_equal [ false, implement.reload.output_at.as_json, false ], body.first["output"].values_at("cut", "last_at", "results_cut")
    assert body.first["taken_at"].present?
    assert_nil body.first["finished_at"]
    assert body.second["finished_at"].present?
  end

  test "requests with output: each says whether its tool results were cut" do
    request_with_output("explore", state: "done", count: 1).update_columns(results_cut: true)
    request_with_output("implement", state: "taken", count: 1)

    get api_project_change_requests_path(@project, "export-csv")

    assert_equal [ false, true ], response.parsed_body.map { |request| request.dig("output", "results_cut") }
  end

  test "failed calls listed: a request lists the ids of its calls that failed, in the order they arrived, and not the others" do
    explore = request_with_output("explore", state: "done", count: 1)
    implement = request_with_output("implement", state: "taken", count: 1)
    implement.add_output!(stream: STREAM, lines: [], results: [
      { call_id: "toolu_ls", text: "ls: /no/such/directory: No such file or directory", error: true, cut: false },
      { call_id: "toolu_test", text: "40 runs, 0 failures", error: false, cut: false },
      { call_id: "toolu_read", text: "File does not exist.", error: true, cut: false }
    ])

    get api_project_change_requests_path(@project, "export-csv")

    assert_equal({ implement.id => %w[toolu_ls toolu_read], explore.id => [] },
      response.parsed_body.to_h { |request| [ request["id"], request.dig("output", "failed_calls") ] })
  end

  test "lines with their call: the lines of a tool call come with its id, and the other lines with none" do
    implement = request_with_output("implement", state: "taken", count: 1)
    implement.add_output!(stream: STREAM, lines: [ { seq: 2, text: "→ Bash: bin/rails test", call_id: "toolu_01" }, { seq: 3, text: "Done." } ])

    read_output(implement)

    assert_equal [ [ "implement 1", nil ], [ "→ Bash: bin/rails test", "toolu_01" ], [ "Done.", nil ] ],
      response.parsed_body["lines"].map { |line| line.values_at("text", "call_id") }
    assert_equal %w[call_id id text], response.parsed_body["lines"].first.keys.sort
  end

  test "a change with no output: an empty list" do
    get api_project_change_requests_path(@project, "export-csv")

    assert_response :success
    assert_equal [], response.parsed_body
  end

  test "output from its start, and new lines only after a given line" do
    implement = request_with_output("implement", state: "taken", count: 3)

    read_output(implement)
    assert_response :success
    body = response.parsed_body
    assert_equal [ "implement 1", "implement 2", "implement 3" ], body["lines"].map { |line| line["text"] }
    assert_equal [ false, false ], body.values_at("more", "cut")

    implement.add_output!(stream: STREAM, lines: (4..8).map { |seq| { seq:, text: "implement #{seq}" } })
    read_output(implement, after: body["lines"].last["id"])

    assert_equal (4..8).map { |seq| "implement #{seq}" }, response.parsed_body["lines"].map { |line| line["text"] }
  end

  test "at most 1,000 lines at a time, with more when others follow, and cut when the output was cut" do
    implement = request_with_output("implement", state: "taken", count: 1_001)
    implement.update_columns(output_cut: true)

    read_output(implement)
    first = response.parsed_body
    read_output(implement, after: first["lines"].last["id"])
    rest = response.parsed_body

    assert_equal [ 1_000, true, true ], [ first["lines"].size, first["more"], first["cut"] ]
    assert_equal [ [ "implement 1001" ], false ], [ rest["lines"].map { |line| line["text"] }, rest["more"] ]
  end

  test "archived change: its requests with output and their lines are read" do
    explore = request_with_output("explore", state: "done", count: 2)
    @change.archive!(by: users(:one))

    get api_project_change_requests_path(@project, @change.id)
    assert_equal [ explore.id ], response.parsed_body.map { |request| request["id"] }
    read_output(explore)
    assert_equal [ "explore 1", "explore 2" ], response.parsed_body["lines"].map { |line| line["text"] }
  end

  test "a request of another change: 404; a line id that is no number: 422" do
    other = @project.project_changes.create!(name: "add-tags")
    theirs = other.requests.create!(kind: "explore", requested_by: users(:one))

    read_output(theirs)
    assert_response :not_found

    read_output(request_with_output("explore", state: "taken", count: 1), after: "x")
    assert_response :unprocessable_content
  end

  test "not a member: 404 for the list and the output" do
    explore = request_with_output("explore", state: "done", count: 1)
    sign_in_as users(:stranger)

    get api_project_change_requests_path(@project, "export-csv")
    assert_response :not_found
    read_output(explore)
    assert_response :not_found
  end

  # Read a tool result (spec run-logs, "Read a tool result";
  # add-tool-results-to-run-log design.md, decision 7)

  def with_result(request, call_id = "toolu_01", text = "40 runs, 0 failures", error: false)
    request.add_output!(stream: STREAM, lines: [], results: [ { call_id:, text:, error:, cut: false } ])
    request
  end

  def read_result(request, call_id = "toolu_01", change: @change)
    get api_project_change_request_output_call_path(@project, change.archived? ? change.id : change.name, request, call_id)
  end

  test "read a result: the call's text, and whether it failed and was cut" do
    implement = with_result(request_with_output("implement", state: "taken", count: 1))
    with_result(implement, "toolu_02", "x" * 100_001, error: true)

    read_result(implement)
    assert_response :success
    assert_equal({ "text" => "40 runs, 0 failures", "error" => false, "cut" => false }, response.parsed_body)

    read_result(implement, "toolu_02")
    assert_equal [ 100_000, true, true ], response.parsed_body.values_at("text", "error", "cut").then { |text, error, cut| [ text.size, error, cut ] }
  end

  test "a result holding markup comes back as the text it is" do
    implement = with_result(request_with_output("implement", state: "taken", count: 1), "toolu_01", "<script>alert(1)</script>")

    read_result(implement)

    assert_equal "<script>alert(1)</script>", response.parsed_body["text"]
    assert_equal "application/json", response.media_type
  end

  test "archived change: a result is still read" do
    explore = with_result(request_with_output("explore", state: "done", count: 1))
    @change.archive!(by: users(:one))

    read_result(explore)

    assert_response :success
  end

  test "no result yet, a call of another request or change, or an unreadable file: 404" do
    explore = request_with_output("explore", state: "done", count: 1)
    implement = with_result(request_with_output("implement", state: "taken", count: 1))
    read_result(implement, "toolu_running")
    assert_response :not_found

    read_result(explore)
    assert_response :not_found

    other = @project.project_changes.create!(name: "add-tags")
    theirs = with_result(other.requests.create!(kind: "explore", requested_by: users(:one)), "toolu_theirs")
    read_result(theirs, "toolu_theirs")
    assert_response :not_found

    File.binwrite(ToolResultFile.new(implement).path, "not gzip")
    assert_error_reported(Zlib::Error) { read_result(implement) }
    assert_response :not_found
  end

  test "not a member: 404 for a result" do
    explore = with_result(request_with_output("explore", state: "done", count: 1))
    sign_in_as users(:stranger)

    read_result(explore)

    assert_response :not_found
  end

  test "API token: 403 for the list, the output and a result" do
    explore = request_with_output("explore", state: "done", count: 1)
    sign_out

    get api_project_change_requests_path(@project, "export-csv"), headers: bearer("glnr_one_goal_read_write")
    assert_response :forbidden
    assert_equal "token_not_allowed", response.parsed_body.dig("error", "code")
    get api_project_change_request_output_path(@project, "export-csv", explore), headers: bearer("glnr_one_goal_read_write")
    assert_response :forbidden
    with_result(explore)
    get api_project_change_request_output_call_path(@project, "export-csv", explore, "toolu_01"), headers: bearer("glnr_one_goal_read_write")
    assert_response :forbidden
    assert_equal "token_not_allowed", response.parsed_body.dig("error", "code")
  end
end
