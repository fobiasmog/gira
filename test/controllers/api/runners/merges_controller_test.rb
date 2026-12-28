require "test_helper"

# Spec change-merges, "Take a merge" and "Outcome of a merge"; spec
# agent-runners, "Merge endpoints of runners"; merge-to-main-button
# design.md, decision 4. goal: one (owner, "Bob") and two.
class Api::Runners::MergesControllerTest < ActionDispatch::IntegrationTest
  COMMIT = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678".freeze

  setup do
    @project = projects(:goal)
    @laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    @desktop = Runner.issue(user: users(:one), name: "desktop").tap(&:save!)
    @change = @project.project_changes.create!(name: "export-csv")
    Workspace.create!(change: @change, runner: @laptop, path: "/home/bob/goalner/workspaces/GOAL/export-csv", branch: "export-csv", base_branch: "main")
    archive_specs(@change)
    @merge = ChangeMerge.ask!(change: @change, strategy: "squash", target_branch: "main", by: users(:one))
  end

  def claim(secret = @laptop.secret) = post(api_runner_merge_claim_path, headers: bearer(secret), as: :json)

  def finish(merge = @merge, runner: @laptop, **params)
    post api_runner_merge_finish_path(merge), params:, headers: bearer(runner.secret), as: :json
  end

  test "take, without a lease: the merge with its target, strategy, branch, change and project, now running" do
    claim

    assert_response :ok
    assert_equal({ "id" => @merge.id, "target_branch" => "main", "strategy" => "squash", "branch" => "export-csv",
      "change" => { "id" => @change.id, "name" => "export-csv" }, "project" => { "id" => @project.id, "short_name" => @project.short_name } },
      response.parsed_body["merge"])
    assert_equal "running", @merge.reload.state
  end

  test "taken before a crash: the same merge again" do
    2.times do
      claim
      assert_equal @merge.id, response.parsed_body.dig("merge", "id")
    end
  end

  test "other runner: none, and the merge still waits" do
    claim @desktop.secret

    assert_response :ok
    assert_equal({ "merge" => nil }, response.parsed_body)
    assert_equal "waiting", @merge.reload.state
  end

  test "a session, an agent's token or a revoked runner's secret: 401, and no merge is taken" do
    sign_in_as users(:one)
    post api_runner_merge_claim_path, as: :json
    assert_response :unauthorized

    agent = create_agent(@project, name: "Fish")
    secret = @laptop.secret
    [ issue_agent_token(agent, issuer: users(:one)), AgentLease.lease!(agent:, runner: @laptop).run_token_value ].each do |token|
      claim token
      assert_response :unauthorized
    end
    @laptop.revoke!
    claim secret
    assert_response :unauthorized
    assert_equal "waiting", @merge.reload.state
  end

  test "done: with its commit" do
    claim
    finish outcome: "done", commit: COMMIT

    assert_response :ok
    assert_equal [ "done", COMMIT ], [ @merge.reload.state, @merge.commit_sha ]
  end

  test "conflict: failed with the reason, the file and the text" do
    claim
    finish outcome: "failed", reason: "conflict", files: [ "app/models/task.rb", 1, nil ], detail: "a1b2c3d Change the task"

    assert_response :ok
    assert_equal [ "failed", "conflict", [ "app/models/task.rb" ], "a1b2c3d Change the task" ],
      [ @merge.reload.state, @merge.failure_reason, @merge.failure_files, @merge.failure_detail ]
  end

  test "not running, or an unknown outcome or reason: 422, and the merge is unchanged" do
    finish outcome: "done", commit: COMMIT
    assert_response :unprocessable_content
    assert_equal "waiting", @merge.reload.state

    claim
    [ {}, { outcome: "cancelled" }, { outcome: "failed" }, { outcome: "failed", reason: "bad luck" }, { outcome: "done", commit: "main" } ].each do |params|
      finish(**params)
      assert_response :unprocessable_content
      assert response.parsed_body.dig("error", "fields").present?, params.inspect
    end
    assert_equal "running", @merge.reload.state
  end

  test "another runner's merge: 404, and it still runs" do
    claim
    finish runner: @desktop, outcome: "done", commit: COMMIT

    assert_response :not_found
    assert_equal "running", @merge.reload.state
  end
end
