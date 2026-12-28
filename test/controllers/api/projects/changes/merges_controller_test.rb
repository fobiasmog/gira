require "test_helper"

# Spec change-merges, "Ask for a merge", "Nothing left to merge", "Merges that
# cannot be done" and "Cancel a merge"; merge-to-main-button design.md,
# decision 2; change-final-step-buttons design.md, decision 2;
# merge-conflict-agent-communications design.md, decision 2. goal: one
# (owner, "Bob") and two.
class Api::Projects::Changes::MergesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @project = projects(:goal)
    @agent = create_agent(@project, name: "Fish")
    @laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    @change = @project.project_changes.create!(name: "export-csv")
    Workspace.create!(change: @change, runner: @laptop, path: "/home/bob/goalner/workspaces/GOAL/export-csv", branch: "export-csv", base_branch: "main")
  end

  def ask(ref = @change.id, headers: {}, **params)
    post api_project_change_merges_path(@project, ref), params: { strategy: "squash", target_branch: "main", **params }, headers:, as: :json
  end

  def cancel(merge, headers: {}) = post(cancellation_api_project_merge_path(@project, merge), headers:, as: :json)

  def fields = response.parsed_body.dig("error", "fields")

  test "ask: 201 with a waiting merge into main, asked for by the member" do
    sign_in_as users(:one)
    archive_specs(@change)

    ask

    assert_response :created
    body = response.parsed_body
    assert_equal [ "main", "squash", "waiting", "User One", nil, nil, nil ],
      [ body["target_branch"], body["strategy"], body["state"], body.dig("requested_by", "name"), body["finished_at"], body["commit"], body["failure"] ]
    assert_equal body["id"], @change.merges.sole.id
  end

  test "a rebase into another branch" do
    sign_in_as users(:one)
    archive_specs(@change)

    ask strategy: "rebase", target_branch: "release/2.0"

    assert_response :created
    assert_equal [ [ "rebase", "release/2.0", "waiting" ] ], @change.merges.pluck(:strategy, :target_branch, :state)
  end

  test "specs not archived, by the change's name: 422 saying to archive them first, and neither a merge nor an archive request" do
    sign_in_as users(:one)

    ask "export-csv", comment: "Ship it."

    assert_response :unprocessable_content
    assert_equal [ "Archive and sync the specs first: the merge takes them along" ], fields["base"]
    assert_empty @change.requests
    assert_empty @change.merges
    assert_empty @change.comments
  end

  test "archived change, or an agent at work: 422 that says why, and no merge" do
    sign_in_as users(:one)
    archive_specs(@change)
    request = @change.requests.create!(kind: "reply", requested_by: users(:one))
    ChangeRequest.take!(project: @project, agent: @agent.user, runner: @laptop)

    ask
    assert_response :unprocessable_content
    assert_equal [ "An agent is working on this change; wait until it has finished" ], fields["base"]
    request.reload.cancel!(by: users(:one))
    @change.reload.archive!
    ask
    assert_response :unprocessable_content
    assert_equal [ "This change is archived: reopen it first" ], fields["base"]
    assert_empty @change.merges
  end

  test "one open merge: 422, and the first one still waits" do
    sign_in_as users(:one)
    archive_specs(@change)
    ask

    ask target_branch: "release"

    assert_response :unprocessable_content
    assert_equal [ "This change already has a merge that has not ended" ], fields["base"]
    assert_equal [ [ "main", "waiting" ] ], @change.merges.pluck(:target_branch, :state)
  end

  test "nothing left to merge: 422 that says why, and no merge" do
    sign_in_as users(:one)
    archive_specs(@change)
    refusals = {
      { state: "done" } => "This change is already merged into main",
      { state: "failed", failure_reason: "branch_missing" } => "The runner's clone no longer has this change's branch"
    }

    refusals.each do |outcome, text|
      @change.merges.delete_all
      @change.merges.create!(strategy: "squash", target_branch: "main", requested_by: users(:one), finished_at: Time.current, **outcome)
      ask
      assert_response :unprocessable_content
      assert_equal [ text ], fields["base"]
      assert_equal [ outcome[:state] ], @change.merges.pluck(:state)
    end
  end

  test "a refusal for a member who reads Russian: 422 as well" do
    users(:one).update!(lang: "ru")
    sign_in_as users(:one)
    archive_specs(@change)
    @change.merges.create!(strategy: "squash", target_branch: "main", requested_by: users(:one), state: "done", finished_at: Time.current)

    ask

    assert_response :unprocessable_content
    assert fields["base"].present?
  end

  test "an invalid branch name: 422 on the target branch, and no merge" do
    sign_in_as users(:one)
    archive_specs(@change)

    [ "--force", "my branch", "", nil, { name: "main" }, "export-csv" ].each do |name|
      ask target_branch: name
      assert_response :unprocessable_content
      assert fields["target_branch"].present?, name.inspect
    end
    assert_empty @change.merges
  end

  test "a comment, of any kind: ignored, and the merge waits" do
    sign_in_as users(:one)
    archive_specs(@change)

    ask comment: { body: "Ship it." }
    assert_response :created
    @change.merges.sole.cancel!(by: users(:one))
    ask comment: "Ship it."
    assert_response :created

    assert_equal [ "cancelled", "waiting" ], @change.merges.order(:id).pluck(:state)
    assert_empty @change.comments
  end

  test "with a token: 403 for a run token, an agent's token, a personal one and a connected app's, and no merge is created or cancelled" do
    archive_specs(@change)
    merge = ChangeMerge.ask!(change: @change, strategy: "squash", target_branch: "main", by: users(:one))
    other = @project.project_changes.create!(name: "add-tags")
    tokens = [
      AgentLease.lease!(agent: @agent, runner: @laptop).run_token_value,
      issue_agent_token(@agent, issuer: users(:one)),
      users(:one).api_tokens.issue(name: "CI", access: "read_write", expires_in_days: 30, project: @project).tap(&:save!).value,
      create_connection_token(users(:one)).first.value
    ]

    tokens.each do |token|
      ask other.id, headers: bearer(token)
      assert_response :forbidden
      cancel merge, headers: bearer(token)
      assert_response :forbidden
    end
    assert_empty other.merges
    assert_equal "waiting", merge.reload.state
  end

  test "a stranger: 404, and signed out: 401" do
    archive_specs(@change)
    merge = ChangeMerge.ask!(change: @change, strategy: "squash", target_branch: "main", by: users(:one))
    ask
    assert_response :unauthorized

    sign_in_as users(:stranger)
    ask
    assert_response :not_found
    cancel merge
    assert_response :not_found
    assert_equal [ "waiting" ], @change.merges.pluck(:state)
  end

  # Cancel a merge

  test "cancel: any member, and the archive request of a merge asked for with one goes on" do
    request = ChangeRequest.ask!(change: @change, kind: "archive", by: users(:one))
    merge = @change.merges.create!(strategy: "squash", target_branch: "main", requested_by: users(:one), change_request: request)
    sign_in_as users(:two)

    cancel merge

    assert_response :ok
    assert_equal "cancelled", response.parsed_body["state"]
    assert_equal users(:two), merge.reload.cancelled_by
    assert_equal "waiting", merge.change_request.state
  end

  test "cancelling a running merge leaves it running, and a merge of another project is a 404" do
    archive_specs(@change)
    merge = ChangeMerge.ask!(change: @change, strategy: "squash", target_branch: "main", by: users(:one))
    ChangeMerge.take!(runner: @laptop)
    sign_in_as users(:one)

    cancel merge
    assert_response :ok
    assert_equal "running", response.parsed_body["state"]

    foreign = projects(:side).project_changes.create!(name: "theirs")
    theirs = foreign.merges.create!(strategy: "squash", target_branch: "main", requested_by: users(:one))
    cancel theirs
    assert_response :not_found
  end
end
