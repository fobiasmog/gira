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
    assert_equal [ false, implement.reload.output_at.as_json ], body.first["output"].values_at("cut", "last_at")
    assert body.first["taken_at"].present?
    assert_nil body.first["finished_at"]
    assert body.second["finished_at"].present?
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

  test "API token: 403 for the list and the output" do
    explore = request_with_output("explore", state: "done", count: 1)
    sign_out

    get api_project_change_requests_path(@project, "export-csv"), headers: bearer("glnr_one_goal_read_write")
    assert_response :forbidden
    assert_equal "token_not_allowed", response.parsed_body.dig("error", "code")
    get api_project_change_request_output_path(@project, "export-csv", explore), headers: bearer("glnr_one_goal_read_write")
    assert_response :forbidden
  end
end
