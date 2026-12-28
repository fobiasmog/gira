require "test_helper"
require "support/goalner_worker_harness"
require Rails.root.join("lib/goalner_worker/local_state").to_s

# The worker taking, doing and finishing merges (spec agent-worker, "Merge
# the changes of a runner"; merge-to-main-button design.md, decision 7). How a
# merge is done: merge_test.rb.
class GoalnerWorkerMergingTest < ActiveSupport::TestCase
  include GoalnerWorkerHarness

  # The clone, with a commit on the branch export-csv, or another.
  def clone_with(branch = "export-csv")
    configure
    git(@clone, "branch", branch, "main") unless branch == "main"
    worktree = File.join(@tmp, "elsewhere")
    git(@clone, "worktree", "add", "-q", worktree, branch)
    File.write(File.join(worktree, "#{branch}.rb"), "x\n")
    git(worktree, "add", ".")
    git(worktree, "commit", "-q", "-m", "Add #{branch}")
    git(@clone, "worktree", "remove", worktree)
    @clone
  end

  def give_merge(id = 7, **options) = @api.synchronize { @api.merges << StandInGoalner.merge(id, **options) }

  def sha(ref) = git(@clone, "rev-parse", ref).strip
  def merged = @api.synchronize { @api.merged.dup }
  def commits(ref = "main") = git(@clone, "rev-list", "--count", ref).to_i

  test "while it waits: the branch is merged in the clone, the merge is done with main's commit, and no Claude Code runs" do
    clone_with
    worker = start_worker(agent_id.to_s)
    wait_until("the worker to wait") { @api.claims.any? }
    give_merge

    wait_until("the merge") { merged.any? }

    assert_equal [ { "id" => 7, "outcome" => "done", "commit" => sha("main") } ], merged
    assert File.exist?(File.join(@clone, "export-csv.rb"))
    assert_equal 2, commits
    assert_empty fake_calls
    assert_equal 0, stop_worker(worker)
    assert_match(/Merging export-csv into main \(squash\) in #{Regexp.escape(@clone)}/, output_of(worker))
    assert_match(/Merged export-csv into main, which is now at #{sha('main')[0, 7]}/, output_of(worker))
  end

  test "one after another, each once, and a failed one with its reason and text" do
    clone_with
    clone_with("add-tags")
    worker = start_worker(agent_id.to_s)
    give_merge(7)
    give_merge(8, branch: "add-tags", change_id: 43, target: "relase")
    give_merge(9, branch: "add-tags", change_id: 43, strategy: "rebase")

    wait_until("the merges") { merged.size == 3 }
    stop_worker(worker)

    assert_equal [ [ 7, "done", nil ], [ 8, "failed", "target_missing" ], [ 9, "done", nil ] ], merged.map { |merge| merge.values_at("id", "outcome", "reason") }
    assert_equal 3, commits
    assert_match(/Could not merge add-tags into relase \(target_missing\); nothing was changed/, output_of(worker))
  end

  test "after archiving the specs: the branch is merged by each strategy with its worktree in place, which stays as it is" do
    configure
    modes("finish")
    give_request(12, kind: "archive")
    worker = start_worker(agent_id.to_s)
    wait_until("the request to be finished") { @api.finished.any? }
    workspace = File.join(workspaces_root, "TEST", "export-csv")

    %w[squash merge rebase].each_with_index do |strategy, index|
      # Main moves on, so that no strategy just fast-forwards.
      git(@clone, "commit", "-q", "--allow-empty", "-m", "On main #{index}")
      File.write(File.join(workspace, "#{strategy}.rb"), "x\n")
      git(workspace, "add", "#{strategy}.rb")
      git(workspace, "commit", "-q", "-m", "Add #{strategy}")
      File.write(File.join(workspace, "README.md"), "edited for #{strategy}\n")
      File.write(File.join(workspace, "draft.md"), "a draft\n")
      before = [ sha("export-csv"), git(workspace, "status", "--porcelain", "--branch"), File.read(File.join(workspace, "README.md")) ]

      give_merge(index, strategy:)
      wait_until("the merge by #{strategy}") { merged.size == index + 1 }

      assert_equal [ "done", sha("main") ], merged.last.values_at("outcome", "commit")
      assert File.exist?(File.join(@clone, "#{strategy}.rb"))
      assert_equal before, [ sha("export-csv"), git(workspace, "status", "--porcelain", "--branch"), File.read(File.join(workspace, "README.md")) ]
    end
    stop_worker(worker)
    assert_equal "active", @api.workspaces[42]["state"]
  end

  test "busy worker: the merge waits while a request runs, and is done after it" do
    clone_with
    git(@clone, "branch", "-m", "export-csv", "old")
    modes("hang")
    give_request(12)
    worker = start_worker(agent_id.to_s)
    wait_until("the run") { fake_calls.any? }
    give_merge(7, branch: "old", change_id: 44)

    sleep 1
    assert_empty merged
    @api.synchronize { @api.taken = nil }

    wait_until("the merge") { merged.any? }
    assert_equal "done", merged.sole["outcome"]
    stop_worker(worker)
  end

  test "two workers on one machine: while another one merges, this one takes requests and no merge, and then merges" do
    clone_with
    state = GoalnerWorker::LocalState.new(env: worker_env, url: @api.url, agent_id: 1)
    give_merge
    worker = nil

    state.merging do
      worker = start_worker(agent_id.to_s)
      wait_until("takes of requests") { @api.claims.size > 3 }
      assert_empty @api.calls("POST", %r{/merges/})
    end

    wait_until("the merge") { merged.any? }
    assert_equal 2, commits
    stop_worker(worker)
  end

  test "killed after main moved and before the outcome was reported: the next worker finds nothing to merge, and the merge is done" do
    clone_with
    moved = File.join(@tmp, "moved")
    hook = File.join(@clone, ".git/hooks/post-merge")
    FileUtils.mkdir_p(File.dirname(hook))
    File.write(hook, "#!/bin/sh\ntouch #{moved}\nsleep 2\n")
    File.chmod(0o755, hook)
    give_merge
    first = start_worker(agent_id.to_s)
    wait_until("main to move") { File.exist?(moved) }
    stop_process(first, "KILL")
    @workers.delete(first)
    at = sha("main")
    assert_empty merged

    second = start_worker(agent_id.to_s)
    wait_until("the merge") { merged.any? }
    stop_worker(second)

    assert_equal [ { "id" => 7, "outcome" => "done" } ], merged
    assert_equal [ at, 2 ], [ sha("main"), commits ]
    assert_match(/Nothing to merge: main already has everything in export-csv/, output_of(second))
  end

  test "stopped while merging: the merge is finished and reported first" do
    clone_with
    moving = File.join(@tmp, "moving")
    hook = File.join(@clone, ".git/hooks/post-merge")
    FileUtils.mkdir_p(File.dirname(hook))
    File.write(hook, "#!/bin/sh\ntouch #{moving}\nsleep 1\n")
    File.chmod(0o755, hook)
    give_merge
    worker = start_worker(agent_id.to_s)
    wait_until("the merge to start") { File.exist?(moving) }

    assert_equal 0, stop_worker(worker)
    assert_equal sha("main"), merged.sole["commit"]
  end

  test "no clone of the project any more: failed, naming the project" do
    clone_with
    give_merge(7, project: { "id" => 2, "short_name" => "OPS" })
    worker = start_worker(agent_id.to_s)

    wait_until("the merge") { merged.any? }
    stop_worker(worker)

    assert_equal [ "failed", "error" ], merged.sole.values_at("outcome", "reason")
    assert_includes merged.sole["detail"], "no clone of OPS"
  end

  test "a Goalner that does not know merges: requests are taken and finished as before" do
    configure
    @api.merge_refusal = 404
    modes("finish")
    give_request(12)
    worker = start_worker(agent_id.to_s)

    wait_until("the request") { @api.finished.any? }
    assert_equal 0, stop_worker(worker)
    assert_no_match(/erge/, output_of(worker))
  end
end
