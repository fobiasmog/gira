require "test_helper"

# Spec change-merges, "Ask for a merge", "Nothing left to merge", "Merges that
# cannot be done", "Cancel a merge", "Resolve the conflicts of a merge" and
# "Conflicts that cannot be resolved"; merge-to-main-button design.md,
# decision 2; change-final-step-buttons design.md, decision 2;
# merge-conflict-agent-communications design.md, decision 2;
# bug-with-conflicts-resolving design.md, decision 2. goal: one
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
      users(:one).api_tokens.issue(name: "CI", access: "read_write", expires_in_days: 30).tap(&:save!).value,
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

  # Resolve the conflicts of a merge

  def resolve(merge, headers: {}, comment: "Please resolve the conflicts.")
    post resolution_api_project_merge_path(@project, merge), params: { comment: }, headers:, as: :json
  end

  # The latest merge of the change, failed with reason.
  def failed_merge(reason: "conflict")
    archive_specs(@change)
    ChangeMerge.ask!(change: @change, strategy: "rebase", target_branch: "main", by: users(:one))
    ChangeMerge.take!(runner: @laptop).finish!(outcome: "failed", reason:, files: [ "app/models/task.rb" ])
  end

  def assert_nothing_created(&) = assert_no_difference([ -> { ChangeMerge.count }, -> { ChangeRequest.count }, -> { Comment.count } ], &)

  test "resolve: any member gets the waiting merge, and the comment and the reply request are there" do
    failed = failed_merge
    sign_in_as users(:two)

    resolve failed

    assert_response :created
    body = response.parsed_body
    assert_equal [ "main", "rebase", "waiting", "User Two", nil ],
      [ *body.values_at("target_branch", "strategy", "state"), body.dig("requested_by", "name"), body["failure"] ]
    assert_equal body["id"], @change.reload.latest_merge.id
    assert_equal [ "reply", users(:two) ], [ @change.open_request.kind, @change.open_request.requested_by ]
    assert_equal [ "Please resolve the conflicts." ], @change.comments.pluck(:body)
  end

  test "resolve with any token: 403; a stranger: 404; signed out: 401; and nothing is created" do
    failed = failed_merge
    tokens = [
      AgentLease.lease!(agent: @agent, runner: @laptop).run_token_value,
      issue_agent_token(@agent, issuer: users(:one)),
      users(:one).api_tokens.issue(name: "CI", access: "read_write", expires_in_days: 30).tap(&:save!).value,
      create_connection_token(users(:one)).first.value
    ]

    assert_nothing_created do
      tokens.each do |token|
        resolve failed, headers: bearer(token)
        assert_response :forbidden
      end
      resolve failed
      assert_response :unauthorized
      sign_in_as users(:stranger)
      resolve failed
      assert_response :not_found
    end
  end

  test "resolve, another failure: 422 that says why, and nothing is created" do
    failed = failed_merge(reason: "uncommitted")
    sign_in_as users(:one)

    assert_nothing_created { resolve failed }

    assert_response :unprocessable_content
    assert_equal [ "Only the latest merge of a change can have its conflicts resolved, and only when it failed with a conflict" ], fields["base"]
  end

  test "resolve, asked twice: 422 for the second, and nothing more is created" do
    failed = failed_merge
    sign_in_as users(:one)
    resolve failed
    assert_response :created

    assert_nothing_created { resolve failed }

    assert_response :unprocessable_content
    assert_includes fields["base"], "This change already has a merge that has not ended"
    assert_includes fields["base"], "This change already has a request that is not finished"
  end

  test "resolve with an open request, a revoked runner or no comment: 422 that says why, and nothing is created" do
    failed = failed_merge
    sign_in_as users(:one)

    request = @change.requests.create!(kind: "reply", requested_by: users(:one))
    assert_nothing_created { resolve failed }
    assert_response :unprocessable_content
    assert_equal [ "This change already has a request that is not finished" ], fields["base"]
    request.cancel!(by: users(:one))

    [ nil, "", " " ].each do |comment|
      assert_nothing_created { resolve failed, comment: }
      assert_response :unprocessable_content
      assert fields["comment"].present?
    end

    @laptop.revoke!
    assert_nothing_created { resolve failed }
    assert_response :unprocessable_content
    assert_equal [ "The runner that has this change's branch was revoked" ], fields["base"]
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
