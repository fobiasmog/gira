require "test_helper"

# Spec changes, "Reopen a change" and "Changes that cannot be reopened";
# merge-conflict-agent-communications design.md, decision 6. goal: one
# (owner) and two.
class Api::Projects::Changes::ReopeningsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @project = projects(:goal)
    @laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    @change = @project.project_changes.create!(name: "export-csv", idea: "Export it.")
    Workspace.create!(change: @change, runner: @laptop, path: "/w/export-csv", branch: "export-csv", base_branch: "main")
    archive_specs(@change)
    @change.archive!
  end

  def reopen(ref = @change.id, headers: {}) = post(api_project_change_reopening_path(@project, ref), headers:, as: :json)

  def base_errors = response.parsed_body.dig("error", "fields", "base")

  test "any member: 200 with the open change as it is opened, its workspace active" do
    @change.workspace.mark!("removed")
    sign_in_as users(:two)

    reopen

    assert_response :ok
    body = response.parsed_body
    assert_equal [ "export-csv", nil, nil, "Export it.", true, true ], body.values_at("name", "archived_at", "agent", "idea", "specs_archived", "left_to_merge")
    assert_equal "active", body.dig("workspace", "state")
    assert_equal [ "reopen", "User Two" ], [ body["history"].last["kind"], body["history"].last.dig("actor", "name") ]
    assert_not @change.reload.archived?
  end

  test "an open change, by its name: 200, and nothing changes" do
    @change.reopen!(by: users(:one))
    sign_in_as users(:one)

    reopen "export-csv"

    assert_response :ok
    assert_equal 1, @change.events.count
  end

  test "with a token, an agent's or a person's: 403, and it stays archived" do
    agent = create_agent(@project, name: "Fish")
    tokens = [
      issue_agent_token(agent, issuer: users(:one)),
      AgentLease.lease!(agent:, runner: @laptop).run_token_value,
      users(:one).api_tokens.issue(name: "CI", access: "read_write", expires_in_days: 30, project: @project).tap(&:save!).value
    ]

    tokens.each do |token|
      reopen headers: bearer(token)
      assert_response :forbidden
    end
    assert @change.reload.archived?
  end

  test "signed out: 401, and a stranger: 404" do
    reopen
    assert_response :unauthorized

    sign_in_as users(:stranger)
    reopen
    assert_response :not_found
    assert @change.reload.archived?
  end

  test "merged into its base branch: 422 that says why" do
    @change.merges.create!(strategy: "squash", target_branch: "main", requested_by: users(:one), state: "done", taken_at: Time.current, finished_at: Time.current)
    sign_in_as users(:one)

    reopen
    assert_response :unprocessable_content
    assert_equal [ "Nothing is left to merge of this change, so it stays archived" ], base_errors
    assert @change.reload.archived?
  end

  test "name taken by an open change: 422 that names it" do
    @project.project_changes.create!(name: "export-csv")
    sign_in_as users(:one)

    reopen

    assert_response :unprocessable_content
    assert_equal [ "Another open change is named export-csv; archive it first" ], base_errors
    assert @change.reload.archived?
  end
end
