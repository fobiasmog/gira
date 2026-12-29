require "test_helper"
require "support/goalner_worker_harness"
require Rails.root.join("lib/goalner_worker/local_state").to_s

# Discarding the workspaces of reset changes (spec agent-worker, "Discard
# workspaces of reset changes", "No discard under a running step" and
# "Discard that cannot be done"; full-restart-button design.md, decisions 5
# to 7), against a temporary git repository.
class GoalnerWorkerDiscardTest < ActiveSupport::TestCase
  include GoalnerWorkerHarness

  # Says which run is alive while it runs, besides where it ran.
  DETACH_HOOK = <<~SH.freeze
    #!/bin/sh
    pid=$(cat "$MARKS/run.pid" 2>/dev/null)
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && echo "run still alive" >> "$MARKS/detach.log"
    echo "detached $GOALNER_TEST_DB_SUFFIX" >> "$MARKS/detach.log"
  SH

  setup do
    @clone = create_clone(files: { "bin/goalner-detach" => [ DETACH_HOOK, 0o755 ] })
    configure
  end

  def workspace_path(change = "export-csv") = File.join(workspaces_root, "TEST", change)

  def marks = File.join(@tmp, "marks").tap { |path| FileUtils.mkdir_p(path) }

  def detach_log = File.exist?(File.join(marks, "detach.log")) ? File.readlines(File.join(marks, "detach.log"), chomp: true) : []

  def start = start_worker(agent_id.to_s, env: { "MARKS" => marks })

  def branch?(name = "export-csv") = git(@clone, "branch", "--list", name).include?(name)

  def state(agent = 1) = GoalnerWorker::LocalState.new(env: worker_env, url: @api.url, agent_id: agent)

  # The workspace of a change that was reset, with a commit and uncommitted
  # and untracked files in its worktree.
  def discarding_workspace(change: "export-csv", change_id: 42, path: workspace_path(change))
    FileUtils.mkdir_p(File.dirname(path))
    git(@clone, "worktree", "add", "-q", "-b", change, path, "main")
    File.write(File.join(path, "export.rb"), "x\n")
    git(path, "add", "export.rb")
    git(path, "commit", "-q", "-m", "Abandoned")
    File.write(File.join(path, "README.md"), "changed\n")
    File.write(File.join(path, "draft.md"), "untracked\n")
    record_discarding(change:, change_id:, path:)
  end

  def record_discarding(change: "export-csv", change_id: 42, path: workspace_path(change))
    @api.synchronize do
      @api.workspaces[change_id] = { "id" => change_id + 1000, "runner" => { "name" => "laptop" }, "path" => path, "branch" => change, "base_branch" => "main",
        "state" => "discarding", "checkpoint" => nil, "change" => { "id" => change_id, "name" => change, "project" => StandInGoalner::PROJECT } }
    end
  end

  def discarded?(change_id = 42) = @api.synchronize { !@api.workspaces.key?(change_id) }

  def wait_for_discard(change_id = 42) = wait_until("the workspace to be discarded") { discarded?(change_id) }

  # Some rounds of takes from now on.
  def let_rounds_pass(count = 4)
    from = @api.claims.size
    wait_until("takes") { @api.claims.size >= from + count }
  end

  # Discard workspaces of reset changes

  test "worker was stopped: at start, before a request is taken, the detach hook runs, and the worktree with all its files and the branch are gone" do
    discarding_workspace
    worker = start
    wait_until("a take") { @api.claims.any? }

    assert discarded?
    assert_not File.exist?(workspace_path)
    assert_not branch?
    assert_equal [ "detached c42" ], detach_log
    confirmed = @api.calls("DELETE", %r{/api/runner/workspaces/1042}).sole
    assert_equal StandInGoalner::SECRET, confirmed[:token]
    assert_equal "# clone\n", File.read(File.join(@clone, "README.md"))
    assert_equal 0, stop_worker(worker)
    assert_match(/Discarded the workspace of export-csv, which was reset/, output_of(worker))
  end

  test "while it waits: discarded in a later round, whatever branch the worktree is at" do
    worker = start
    wait_until("a take") { @api.claims.any? }
    discarding_workspace
    git(workspace_path, "checkout", "-q", "--detach")

    wait_for_discard

    assert_not File.exist?(workspace_path)
    assert_not branch?
    stop_worker(worker)
  end

  test "files already gone: the branch is deleted and the discard confirmed; and so with the branch gone too" do
    discarding_workspace
    FileUtils.rm_rf(workspace_path)
    record_discarding(change: "add-tags", change_id: 43)
    worker = start

    wait_for_discard
    wait_for_discard(43)

    assert_not branch?
    assert_empty detach_log
    assert_equal 1, git(@clone, "worktree", "list").lines.size
    stop_worker(worker)
  end

  test "detach hook fails: its output is printed, and the worktree and the branch are removed all the same" do
    discarding_workspace
    File.write(File.join(workspace_path, "bin/goalner-detach"), "#!/bin/sh\necho 'no such database'\nexit 1\n")
    worker = start

    wait_for_discard

    assert_not File.exist?(workspace_path)
    assert_not branch?
    stop_worker(worker)
    assert_match(/bin\/goalner-detach failed in .*discarded all the same:\n.*no such database/, output_of(worker))
  end

  test "a clone that is not registered any more: found from the worktree" do
    other = create_clone("other")
    discarding_workspace
    configure(clones: { "OPS" => other })
    @api.projects = [ { "id" => 2, "short_name" => "OPS" } ]
    worker = start

    wait_for_discard

    assert_not File.exist?(workspace_path)
    assert_not branch?
    stop_worker(worker)
  end

  # Discard that cannot be done

  test "path holds something else: a directory, another repository or the clone itself stays with the branch, the reason is printed once, and other requests go on" do
    git(@clone, "branch", "export-csv")
    FileUtils.mkdir_p(workspace_path)
    File.write(File.join(workspace_path, "mine.md"), "mine\n")
    other = create_clone("other")
    record_discarding(change: "add-tags", change_id: 43, path: other)
    record_discarding(change: "fix-login", change_id: 44, path: @clone)
    record_discarding
    give_request(12, change_id: 45, change: "add-docs")
    worker = start
    wait_until("the other change's request") { @api.finished.any? }
    let_rounds_pass

    assert_equal "mine\n", File.read(File.join(workspace_path, "mine.md"))
    assert File.exist?(File.join(other, ".git"))
    assert File.exist?(File.join(@clone, "README.md"))
    assert branch?
    assert_empty @api.calls("DELETE", %r{/api/runner/workspaces/})
    assert_empty detach_log
    stop_worker(worker)
    [ workspace_path, other, @clone ].each { |path| assert_equal 1, output_of(worker).scan("#{path} is no worktree of").size, path }
  end

  test "branch checked out by a person: it stays and the reason is printed once; once it is free, it is deleted and the discard confirmed" do
    discarding_workspace
    git(@clone, "worktree", "remove", "--force", workspace_path)
    git(@clone, "checkout", "-q", "export-csv")
    worker = start
    let_rounds_pass(6)

    assert_not discarded?
    assert branch?
    assert File.exist?(File.join(@clone, "export.rb"))
    assert_equal 1, output_of(worker).scan("Could not discard the workspace of export-csv").size

    git(@clone, "checkout", "-q", "main")
    wait_for_discard
    assert_not branch?
    stop_worker(worker)
  end

  test "a Goalner that knows no resets: the worker goes on taking requests" do
    @api.discards_unknown = true
    give_request(12)
    worker = start

    wait_until("the request") { @api.finished.any? }

    assert_equal 0, stop_worker(worker)
    assert_no_match(/discard/i, output_of(worker))
  end

  # No discard under a running step

  # What discarding does first: :free, or nil while a worker works there.
  def free?(change = "export-csv") = state.removing_workspace(workspace_path(change)) { :free }

  test "the workspace's lock is held during the attach hook and the run, and free after them" do
    hook = "#!/bin/sh\ntouch \"$MARKS/attaching\"\nwhile [ ! -e \"$MARKS/go\" ]; do sleep 0.05; done\n"
    @clone = create_clone("hooked", files: { "bin/goalner-attach" => [ hook, 0o755 ] })
    configure(clones: { "TEST" => @clone })
    modes("hang")
    give_request(12)
    worker = start

    wait_until("the attach hook") { File.exist?(File.join(marks, "attaching")) }
    assert_nil free?
    assert_equal :free, free?("add-tags")

    FileUtils.touch(File.join(marks, "go"))
    wait_until("the run") { fake_calls.any? }
    assert_nil free?

    @api.synchronize { @api.taken = nil }
    wait_until("the lock to be free") { free? }
    assert_not alive?(fake_calls.sole["pid"])
    assert_equal 1, @api.checkpoints.size
    stop_worker(worker)
  end

  test "another worker of the machine still works in it: left alone, and discarded once that has ended" do
    discarding_workspace
    other = state.tap { |each| each.enter_workspace(workspace_path) }
    worker = start
    let_rounds_pass
    assert File.exist?(File.join(workspace_path, "draft.md"))
    assert_empty @api.calls("DELETE", %r{/api/runner/workspaces/})
    other.leave_workspace

    wait_for_discard
    assert_not File.exist?(workspace_path)
    stop_worker(worker)
  end

  test "reset during a run: the run is stopped before the worktree goes, and the next explore starts over on a new branch from main in a new session without notes" do
    modes("ignore_int", "finish")
    give_request(12, kind: "implement")
    worker = start
    wait_until("the run") { fake_calls.any? }
    run = fake_calls.first
    File.write(File.join(marks, "run.pid"), run["pid"].to_s)
    File.write(File.join(workspace_path, "draft.md"), "untracked\n")
    git(workspace_path, "commit", "-q", "--allow-empty", "-m", "Abandoned")
    wait_until("output") { @api.output(12).any? }

    @api.reset(42)
    give_request(13)

    wait_until("the explore request") { @api.finished.any? }
    assert_equal [ "detached c42" ], detach_log
    assert_not alive?(run["pid"])
    assert_not File.exist?(File.join(workspace_path, "draft.md"))
    assert_equal git(@clone, "rev-parse", "main"), git(workspace_path, "rev-parse", "export-csv")
    assert_equal 13, @api.finished.sole["id"]
    explore = fake_calls.last
    assert_equal "99999999-2222-4333-8444-555555555555", option(explore, "--session-id")
    assert_no_match(/## Notes/, prompt_of(explore))
    wait_until("the output of the explore request") { @api.output(13).any? }
    assert_equal 0, stop_worker(worker)
  end
end
