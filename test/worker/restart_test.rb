require "test_helper"
require "support/goalner_worker_harness"
require Rails.root.join("lib/goalner_worker/local_state").to_s

# Stopping and restarting the worker, and removing finished workspaces
# (spec agent-worker, "Stop and restart the worker" and "Remove finished
# workspaces", "Workspaces that cannot be removed" and "Workspaces in use
# are not removed"; add-runners-and-workspaces design.md, decision 6;
# merge-conflict-agent-communications design.md, decision 7).
class GoalnerWorkerRestartTest < ActiveSupport::TestCase
  include GoalnerWorkerHarness

  SESSION = "11111111-2222-4333-8444-555555555555".freeze
  DETACH_HOOK = "#!/bin/sh\necho \"detached $GOALNER_TEST_DB_SUFFIX\" >> \"$GOALNER_WORKER_HOME_MARKS/detach.log\"\n".freeze

  def workspace_path(change = "export-csv") = File.join(workspaces_root, "TEST", change)

  def marks = File.join(@tmp, "marks").tap { |path| FileUtils.mkdir_p(path) }

  # Stop and restart the worker

  test "Ctrl-C and start again: the worker stops the run, releases its lease and exits 0, and the next one resumes the session with the interrupted note" do
    configure
    modes("hang", "finish")
    give_request(12, effort: "high")
    first = start_worker(agent_id.to_s)
    wait_until("the run") { fake_calls.any? }

    assert_equal 0, stop_worker(first, "INT")
    assert_not alive?(fake_calls.first["pid"])
    assert_equal 1, @api.calls("DELETE", %r{/api/runner/leases/1}).size
    assert_nil @api.live_lease
    assert_equal 12, @api.taken["id"]

    second = start_worker(agent_id.to_s)
    wait_until("the request to be finished") { @api.finished.any? }
    assert_equal 0, stop_worker(second, "TERM")

    resumed = fake_calls.last
    assert_equal SESSION, option(resumed, "--resume")
    assert_match(/Your previous run of this request was interrupted/, prompt_of(resumed))
    assert_match(/"id": 12/, prompt_of(resumed))
    assert_equal [ "high", "high" ], fake_calls.map { |call| option(call, "--effort") }
  end

  test "killed with its run left going: the next worker leases Fish at once, stops the old run first, and continues the taken request" do
    configure
    modes("hang", "finish")
    give_request(12)
    first = start_worker(agent_id.to_s)
    wait_until("the run") { fake_calls.any? }
    orphan = fake_calls.first["pid"]

    stop_process(first, "KILL")
    @workers.delete(first)
    assert alive?(orphan)

    second = start_worker(agent_id.to_s)
    wait_until("the request to be finished") { @api.finished.any? }
    assert_equal 0, stop_worker(second)

    assert_not alive?(orphan)
    assert_equal 2, @api.leases.size
    assert_match(/A run left by a worker that was killed is still going \(pid #{orphan}\); stopping it first/, output_of(second))
    assert_equal SESSION, option(fake_calls.last, "--resume")
  end

  # Remove finished workspaces

  def archived_workspace(change: "export-csv", change_id: 42, path: workspace_path(change))
    FileUtils.mkdir_p(File.dirname(path))
    git(@clone, "worktree", "add", "-q", "-b", change, path, "main")
    @api.workspaces[change_id] = { "id" => change_id + 1000, "runner" => { "name" => "laptop" }, "path" => path, "branch" => change, "base_branch" => "main",
      "state" => "active", "checkpoint" => nil, "to_remove" => true, "change" => { "id" => change_id, "name" => change, "project" => StandInGoalner::PROJECT } }
  end

  def start_and_settle
    before = @api.claims.size
    pid = start_worker(agent_id.to_s, env: { "GOALNER_WORKER_HOME_MARKS" => marks })
    wait_until("a take") { @api.claims.size > before }
    assert_equal 0, stop_worker(pid)
  end

  test "at start: an archived change's clean worktree is removed after the detach hook, its branch stays, and the workspace is removed" do
    @clone = create_clone(files: { "bin/goalner-detach" => [ DETACH_HOOK, 0o755 ] })
    configure
    archived_workspace

    start_and_settle

    assert_not File.exist?(workspace_path)
    assert git(@clone, "branch", "--list", "export-csv").include?("export-csv")
    assert_equal "removed", @api.workspaces[42]["state"]
    assert_equal [ "detached c42" ], File.readlines(File.join(marks, "detach.log"), chomp: true)
  end

  test "uncommitted changes: the worktree stays in place, and the workspace is kept" do
    @clone = create_clone(files: { "bin/goalner-detach" => [ DETACH_HOOK, 0o755 ] })
    configure
    archived_workspace(change: "fix-login", change_id: 43)
    File.write(File.join(workspace_path("fix-login"), "notes.md"), "not committed\n")

    start_and_settle

    assert File.exist?(File.join(workspace_path("fix-login"), "notes.md"))
    assert_equal "kept", @api.workspaces[43]["state"]
    assert_not File.exist?(File.join(marks, "detach.log"))
  end

  test "a workspace whose path is gone is marked removed" do
    @clone = create_clone
    configure
    archived_workspace
    git(@clone, "worktree", "remove", workspace_path)

    start_and_settle

    assert_equal "removed", @api.workspaces[42]["state"]
  end

  def state_of(change_id = 42) = @api.synchronize { @api.workspaces[change_id]&.fetch("state") }

  # Rounds of the worker's from now on: each takes once.
  def wait_for_rounds(count = 3)
    before = @api.claims.size
    wait_until("#{count} rounds") { @api.claims.size >= before + count }
  end

  test "specs archived: the workspace stays; once a person archives the change, the waiting worker removes it after the detach hook" do
    @clone = create_clone(files: { "bin/goalner-detach" => [ DETACH_HOOK, 0o755 ] })
    configure
    modes("finish")
    give_request(12, kind: "archive")
    pid = start_worker(agent_id.to_s, env: { "GOALNER_WORKER_HOME_MARKS" => marks })
    wait_until("the request to be finished") { @api.finished.any? }
    wait_for_rounds
    assert File.exist?(workspace_path)
    assert_equal "active", state_of

    @api.archive(42)

    wait_until("the workspace to be removed") { state_of == "removed" }
    assert_equal 0, stop_worker(pid)
    assert_not File.exist?(workspace_path)
    assert git(@clone, "branch", "--list", "export-csv").include?("export-csv")
    assert_equal [ "detached c42" ], File.readlines(File.join(marks, "detach.log"), chomp: true)
  end

  # Workspaces that cannot be removed

  test "kept while it waits: said once in several rounds, and tried again by the next worker" do
    @clone = create_clone
    configure
    archived_workspace(change: "fix-login", change_id: 43)
    draft = File.join(workspace_path("fix-login"), "notes.md")
    File.write(draft, "not committed\n")

    pid = start_worker(agent_id.to_s)
    wait_until("the workspace to be kept") { state_of(43) == "kept" }
    wait_for_rounds(5)
    FileUtils.rm(draft)
    wait_for_rounds
    assert File.exist?(workspace_path("fix-login"))
    assert_equal 0, stop_worker(pid)
    assert_equal 1, output_of(pid).scan("Keeping the workspace of fix-login").size

    start_and_settle
    assert_equal "removed", state_of(43)
    assert_not File.exist?(workspace_path("fix-login"))
  end

  test "detach hook failed: said once in several rounds, and tried again by the next worker" do
    @clone = create_clone(files: { "bin/goalner-detach" => [ "#!/bin/sh\ntest -e \"$GOALNER_WORKER_HOME_MARKS/ready\"\n", 0o755 ] })
    configure
    archived_workspace

    pid = start_worker(agent_id.to_s, env: { "GOALNER_WORKER_HOME_MARKS" => marks })
    wait_for_rounds(5)
    assert_equal 0, stop_worker(pid)
    assert_equal 1, output_of(pid).scan("bin/goalner-detach failed").size
    assert_equal "active", state_of

    FileUtils.touch(File.join(marks, "ready"))
    start_and_settle
    assert_equal "removed", state_of
  end

  # Workspaces in use are not removed

  # What another worker of the runner on this machine holds.
  def other_worker = GoalnerWorker::LocalState.new(env: worker_env, url: @api.url, agent_id: 1)

  test "archived during a run: another worker leaves the workspace, and it is removed once the run has stopped" do
    @clone = create_clone
    configure
    modes("ignore_int")
    give_request(12)
    pid = start_worker(agent_id.to_s, env: { "GOALNER_WORKER_HEARTBEAT_SECONDS" => "2" })
    wait_until("the run") { fake_calls.any? }
    run = fake_calls.first["pid"]
    tried = 0

    @api.archive(42)
    while alive?(run)
      other_worker.removing_workspace(workspace_path) { flunk "removable while the run goes on" if alive?(run) }
      tried += 1
      sleep 0.05
    end

    assert_operator tried, :>, 5
    wait_until("the workspace to be removed") { state_of == "removed" }
    assert_equal 0, stop_worker(pid)
    assert_equal 1, output_of(pid).scan("Removed the workspace of export-csv").size
  end

  test "archived during the attach hook: another worker leaves the workspace until the hook has stopped" do
    @clone = create_clone(files: { "bin/goalner-attach" => [ "#!/bin/sh\ntouch \"$GOALNER_WORKER_HOME_MARKS/attaching\"\nexec sleep 30\n", 0o755 ] })
    configure
    give_request(12)
    pid = start_worker(agent_id.to_s, env: { "GOALNER_WORKER_HOME_MARKS" => marks, "GOALNER_WORKER_HEARTBEAT_SECONDS" => "2" })
    wait_until("the hook") { File.exist?(File.join(marks, "attaching")) }

    other_worker.removing_workspace(workspace_path) { flunk "removable while the hook runs" }
    @api.archive(42)

    wait_until("the workspace to be removed") { state_of == "removed" }
    assert_equal 0, stop_worker(pid)
    assert_empty fake_calls
  end

  test "in use by another worker: left alone round after round, and removed once that worker is through" do
    @clone = create_clone
    configure
    archived_workspace
    other = other_worker
    assert other.enter_workspace(workspace_path)

    pid = start_worker(agent_id.to_s)
    wait_for_rounds(5)
    assert File.exist?(workspace_path)
    assert_equal "active", state_of

    other.leave_workspace
    wait_until("the workspace to be removed") { state_of == "removed" }
    assert_equal 0, stop_worker(pid)
  end

  test "another worker removes workspaces: this one takes requests and lists none meanwhile" do
    @clone = create_clone
    configure
    archived_workspace
    pid = nil

    other_worker.removing do
      pid = start_worker(agent_id.to_s)
      wait_for_rounds
      assert_empty @api.calls("GET", %r{\A/api/runner/workspaces\z})
    end

    wait_until("the workspace to be removed") { state_of == "removed" }
    assert_equal 0, stop_worker(pid)
  end

  test "reopened while another worker removes the workspace: the request waits for that, then works in a worktree created again" do
    @clone = create_clone
    configure
    archived_workspace["to_remove"] = false
    pid = nil

    other_worker.removing_workspace(workspace_path) do
      give_request(12)
      pid = start_worker(agent_id.to_s)
      wait_until("the request to be taken") { @api.synchronize { @api.taken } }
      sleep 0.5
      assert_empty fake_calls
      git(@clone, "worktree", "remove", workspace_path)
    end

    wait_until("the request to be finished") { @api.finished.any? }
    assert_equal 0, stop_worker(pid)
    assert_match(/The workspace's files were lost/, prompt_of(fake_calls.sole))
  end
end
