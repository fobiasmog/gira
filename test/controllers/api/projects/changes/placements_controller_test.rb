require "test_helper"

# Spec changes, "Move an idea in the order" and "Moving an idea needs a
# session"; sorting-ideas-on-changes-page design.md, decisions 2 and 3.
# goal: one (owner) and two.
class Api::Projects::Changes::PlacementsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @project = projects(:goal)
    # Created oldest first, so each new idea goes first: add-labels,
    # export-csv, fix-login.
    @fix = create_idea("fix-login")
    @export = create_idea("export-csv")
    @labels = create_idea("add-labels")
  end

  def create_idea(name) = @project.project_changes.create!(name:)

  def place(change, headers: {}, **body)
    put api_project_change_placement_path(@project, change.respond_to?(:id) ? change.id : change), params: body, headers:, as: :json
  end

  def order = @project.project_changes.ideas.pluck(:name)

  def fields = response.parsed_body.dig("error", "fields")

  test "before another idea: 200 with the moved change in its new place" do
    sign_in_as users(:one)

    place @fix, before: @export.id

    assert_response :success
    assert_equal [ "fix-login", 1 ], response.parsed_body.values_at("name", "position")
    assert_equal %w[add-labels fix-login export-csv], order
  end

  test "after another idea, by any member and by the change's name" do
    sign_in_as users(:two)

    place "add-labels", after: @export.id

    assert_response :success
    assert_equal %w[export-csv add-labels fix-login], order
  end

  test "to the end, after the last idea; and an id given as digits" do
    sign_in_as users(:one)

    place @labels, after: @fix.id.to_s

    assert_response :success
    assert_equal %w[export-csv fix-login add-labels], order
  end

  test "before the idea it is already before: 200, and nothing moves" do
    sign_in_as users(:one)

    place @labels, before: @export.id

    assert_response :success
    assert_equal %w[add-labels export-csv fix-login], order
  end

  test "refused: a neighbour at work, archived, of another project, unknown, itself, both or neither; 422 and the order unchanged" do
    sign_in_as users(:one)
    at_work = create_idea("old-work").tap { it.move_to!("proposed", by: users(:one)) }
    archived = create_idea("gone").tap(&:archive!)
    theirs = projects(:side).project_changes.create!(name: "theirs")

    [ at_work, archived, theirs ].each do |neighbour|
      place @fix, before: neighbour.id
      assert_response :unprocessable_content
      assert fields["before"].present?, neighbour.name
    end
    place @fix, after: 0
    assert fields["after"].present?
    place @fix, before: @fix.id
    assert fields["before"].present?
    place @fix, before: "export-csv"
    assert fields["before"].present?
    place @fix, before: @labels.id, after: @export.id
    assert_response :unprocessable_content
    place @fix
    assert_response :unprocessable_content

    assert_equal %w[add-labels export-csv fix-login], order
  end

  test "not an idea: a change at work or an archived change cannot be moved; 422 and nothing changes" do
    sign_in_as users(:one)
    at_work = create_idea("old-work").tap { it.move_to!("implementing", by: users(:one)) }
    archived = create_idea("gone").tap(&:archive!)

    [ at_work, archived ].each do |change|
      place change, before: @labels.id
      assert_response :unprocessable_content
      assert response.parsed_body.dig("error", "message").present?
      assert_nil change.reload.position
    end
    assert_equal %w[add-labels export-csv fix-login], order
  end

  test "a stranger: 404, signed out: 401, and an unknown change: 404" do
    place @fix, before: @labels.id
    assert_response :unauthorized

    sign_in_as users(:stranger)
    place @fix, before: @labels.id
    assert_response :not_found

    sign_in_as users(:one)
    place "no-such-change", before: @labels.id
    assert_response :not_found
    assert_equal %w[add-labels export-csv fix-login], order
  end

  test "with a token: 403 for a personal token and an agent's, and the order unchanged" do
    agent = create_agent(@project, name: "Fish")
    tokens = [
      users(:one).api_tokens.issue(name: "CI", access: "read_write", expires_in_days: 30, project: @project).tap(&:save!).value,
      issue_agent_token(agent, issuer: users(:one)),
      create_connection_token(users(:one)).first.value
    ]

    tokens.each do |token|
      place @fix, before: @labels.id, headers: bearer(token)
      assert_response :forbidden
    end
    assert_equal %w[add-labels export-csv fix-login], order
  end
end
