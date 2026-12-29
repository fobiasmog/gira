require "test_helper"
require "support/goalner_worker_harness"
require Rails.root.join("lib/goalner_worker/merge").to_s

# Spec agent-worker, "Merge strategies", "Check before merging", "Message of
# a squashed commit", "Target branch checked out" and "Failed merges change
# nothing"; merge-to-main-button design.md, decisions 5 and 6;
# merged-branch-is-showing-merge-button design.md, decisions 4 and 5. On real
# repositories in a temporary directory: a clone on main, with the branch
# export-csv.
class MergeTest < ActiveSupport::TestCase
  include GoalnerWorkerHarness

  CO_AUTHOR = "Co-Authored-By: Claude <noreply@anthropic.com>".freeze

  setup do
    @clone = create_clone(files: { "task.rb" => [ "one\ntwo\nthree\n" ] })
    { "user.name" => "Bob", "user.email" => "bob@example.com", "commit.gpgsign" => "false" }.each { |key, value| git(@clone, "config", key, value) }
    @start = sha("main")
  end

  def sha(ref) = git(@clone, "rev-parse", "--verify", ref).strip

  # Commits files on branch from another working copy, so that the clone's
  # own files and checkout stay as they are.
  def commit(branch, message, files, from: "main", author: "Fish <fish@example.com>")
    worktree = File.join(@tmp, "elsewhere")
    exists = system("git", "-C", @clone, "show-ref", "--verify", "--quiet", "refs/heads/#{branch}")
    git(@clone, "worktree", "add", "-q", "--detach", worktree, exists ? branch : from)
    files.each do |path, content|
      FileUtils.mkdir_p(File.dirname(File.join(worktree, path)))
      content ? File.write(File.join(worktree, path), content) : FileUtils.rm(File.join(worktree, path))
    end
    git(worktree, "add", "-A")
    git(worktree, "-c", "user.name=Committer", "commit", "-q", "--allow-empty", "-m", message, "--author", author)
    commit = git(worktree, "rev-parse", "HEAD").strip
    git(@clone, "update-ref", "refs/heads/#{branch}", commit)
    git(@clone, "worktree", "remove", "--force", worktree)
    commit
  end

  # Commits on main, which the clone has checked out, as a person there does.
  def commit_on_main(message, files)
    files.each { |path, content| File.write(File.join(@clone, path), content) }
    git(@clone, "add", *files.keys)
    git(@clone, "commit", "-q", "-m", message)
    sha("main")
  end

  def five_commits
    (1..5).map { |number| commit("export-csv", "Step #{number}", { "csv/#{number}.rb" => "#{number}\n" }, author: "Fish #{number} <fish#{number}@example.com>") }
  end

  def merge(strategy = "squash", target: "main", branch: "export-csv")
    GoalnerWorker::Merge.new(clone: @clone, name: "export-csv", branch:, target:, strategy:, workspaces: workspaces_root).run
  end

  def subjects(range) = git(@clone, "log", "--reverse", "--format=%s", range).lines.map(&:chomp)
  def parents(ref) = git(@clone, "log", "-1", "--format=%P", ref).split
  def message_at(ref) = git(@clone, "log", "-1", "--format=%B", ref).strip
  def status(directory = @clone) = git(directory, "status", "--porcelain", "--branch", "--untracked-files=all")
  def file(path, directory = @clone) = File.read(File.join(directory, path))

  # What git keeps in the clone while a merge, a rebase or a cherry-pick is
  # unfinished.
  def unfinished = Dir.children(File.join(@clone, ".git")).grep(/\A(?:MERGE_|CHERRY_PICK_HEAD|REBASE_HEAD|rebase-|sequencer|AUTO_MERGE)/)

  # Every branch, and the status and files of every working copy.
  def everything
    worktrees = GoalnerWorker::Git.worktrees(@clone).keys
    files = worktrees.to_h { |path| [ path, Dir.glob("**/*", base: path).select { |name| File.file?(File.join(path, name)) }.to_h { |name| [ name, file(name, path) ] } ] }
    [ git(@clone, "for-each-ref", "--format=%(refname) %(objectname)"), worktrees.map { |path| status(path) }, files ]
  end

  def assert_unchanged
    before = everything
    result = yield
    assert_equal before, everything
    result
  end

  # Merge strategies

  test "squash: one new commit on the earlier head of main, with everything the branch adds" do
    five_commits
    moved = commit_on_main("Main moves on", "README.md" => "# Changed\n")

    outcome = merge("squash")

    assert_equal [ "done", sha("main") ], [ outcome.outcome, outcome.commit ]
    assert_equal [ moved ], parents("main")
    assert_equal [ "1\n", "5\n", "# Changed\n" ], [ file("csv/1.rb"), file("csv/5.rb"), file("README.md") ]
    assert_equal "## main\n", status
  end

  test "merge commit: main has the earlier head of main and the branch's head as parents" do
    tip = five_commits.last
    moved = commit_on_main("Main moves on", "README.md" => "# Changed\n")

    outcome = merge("merge")

    assert_equal [ moved, tip ], parents("main")
    assert_equal [ sha("main"), "Merge branch 'export-csv'" ], [ outcome.commit, message_at("main") ]
    assert_equal "5\n", file("csv/5.rb")
  end

  test "fast-forward: main is at the branch's head, by merge and by rebase alike" do
    tip = five_commits.last

    %w[merge rebase].each do |strategy|
      git(@clone, "reset", "-q", "--hard", @start)
      assert_equal tip, merge(strategy).commit
      assert_equal tip, sha("main")
      assert_equal "5\n", file("csv/5.rb")
    end
  end

  test "rebase: five new commits with the authors, dates and messages of the five, and the branch where it was" do
    five = five_commits
    moved = commit_on_main("Main moves on", "README.md" => "# Changed\n")

    outcome = merge("rebase")

    assert outcome.done?
    facts = ->(range) { git(@clone, "log", "--reverse", "--format=%an %ae %ad %B", range) }
    assert_equal facts.("#{@start}..export-csv"), facts.("#{moved}..main")
    assert_equal (1..5).map { |number| "Step #{number}" }, subjects("#{moved}..main")
    assert_empty git(@clone, "rev-list", "--merges", "main")
    assert_equal five.last, sha("export-csv")
    assert_equal "## main\n", status
  end

  test "rebase leaves out merge commits, and commits main already has" do
    commit("export-csv", "Shared", { "shared.rb" => "shared\n" })
    commit("export-csv", "Own", { "own.rb" => "own\n" })
    moved = commit_on_main("Shared, picked by hand", "shared.rb" => "shared\n")
    tree = git(@clone, "merge-tree", "--write-tree", "main", "export-csv").strip
    merged = git(@clone, "commit-tree", tree, "-p", sha("export-csv"), "-p", moved, "-m", "Merge main").strip
    git(@clone, "update-ref", "refs/heads/export-csv", merged)
    commit("export-csv", "After the merge", { "after.rb" => "after\n" })

    merge("rebase")

    assert_equal [ "Own", "After the merge" ], subjects("#{moved}..main")
    assert_empty git(@clone, "rev-list", "--merges", "main")
  end

  test "nothing to merge: main is unchanged, and the merge is done without a commit, however it got there" do
    five_commits
    commit_on_main("Main moves on", "README.md" => "# Changed\n")

    %w[squash rebase merge].each do |first|
      before = sha("main")
      merge(first)
      %w[squash merge rebase].each do |again|
        outcome = assert_unchanged { merge(again) }
        assert_equal({ "outcome" => "done" }, outcome.to_params, "#{again} after #{first}")
      end
      git(@clone, "reset", "-q", "--hard", before)
    end
  end

  # Check before merging

  # Two commits on the branch that change the same line one after the other,
  # to first and then to second.
  def change_twice(first, second)
    commit("export-csv", "First", { "task.rb" => "#{first}\ntwo\nthree\n" })
    commit("export-csv", "Second", { "task.rb" => "#{second}\ntwo\nthree\n" })
  end

  def assert_nothing_to_merge(message = nil)
    %w[squash merge rebase].each do |strategy|
      outcome = assert_unchanged { merge(strategy) }
      assert_equal({ "outcome" => "done" }, outcome.to_params, [ strategy, message ].compact.join(", "))
    end
  end

  test "squashed by hand before: main is unchanged, and the merge is done without a commit, by every strategy" do
    change_twice("ONE", "UNO")
    git(@clone, "merge", "-q", "--squash", "export-csv")
    git(@clone, "commit", "-q", "-m", "Squashed by hand")

    assert_nothing_to_merge
  end

  test "commits that cancel out: main is unchanged, and the merge is done without a commit, whether or not main moved on" do
    change_twice("ONE", "one")

    assert_nothing_to_merge("main where it was")
    commit_on_main("Main moves on", "README.md" => "# Changed\n")
    assert_nothing_to_merge("main moved on")
  end

  test "first commit already there: the branch as a whole conflicts, and a rebase adds the second commit alone" do
    change_twice("ONE", "UNO")
    moved = commit_on_main("First, picked by hand", "task.rb" => "ONE\ntwo\nthree\n")
    assert_equal "conflict", assert_unchanged { merge("squash") }.reason

    outcome = merge("rebase")

    assert_equal [ "done", sha("main") ], [ outcome.outcome, outcome.commit ]
    assert_equal [ "Second" ], subjects("#{moved}..main")
    assert_equal "UNO\ntwo\nthree\n", file("task.rb")
  end

  # Message of a squashed commit

  test "several commits: the change's name, their first lines oldest first, and their co-author once, by the clone's identity" do
    commit("export-csv", "Add the export\n\nWith a header row.\n\n#{CO_AUTHOR}", { "a" => "a" })
    commit("export-csv", "Document the export\n\n#{CO_AUTHOR.sub('Authored', 'authored')}", { "b" => "b" })

    with_git_identity { merge("squash") }

    assert_equal "export-csv\n\n- Add the export\n- Document the export\n\n#{CO_AUTHOR}", message_at("main")
    assert_equal "Bob <bob@example.com>", git(@clone, "log", "-1", "--format=%an <%ae>").strip
  end

  test "one commit: its whole message" do
    commit("export-csv", "Fix the login redirect\n\n# Not a comment\n\n#{CO_AUTHOR}", { "a" => "a" })

    merge("squash")

    assert_equal "Fix the login redirect\n\n# Not a comment\n\n#{CO_AUTHOR}", message_at("main")
  end

  # The clone's own identity, not one from the environment of the tests.
  def with_git_identity
    saved = ENV.to_h.slice(*%w[GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL])
    saved.each_key { |key| ENV.delete(key) }
    yield
  ensure
    ENV.update(saved)
  end

  # Target branch checked out

  test "main is checked out: its files follow, and an uncommitted edit and a staged file are kept" do
    five_commits
    File.write(File.join(@clone, "README.md"), "# Mine\n")
    File.write(File.join(@clone, "notes.txt"), "staged\n")
    git(@clone, "add", "notes.txt")

    assert merge("squash").done?

    assert_equal [ "5\n", "# Mine\n", "staged\n" ], [ file("csv/5.rb"), file("README.md"), file("notes.txt") ]
    assert_equal "## main\n M README.md\nA  notes.txt\n", status
  end

  test "uncommitted work in the way: an edit, a staged edit or an untracked file fails the merge, and nothing changes" do
    commit("export-csv", "Change the task", { "task.rb" => "ONE\ntwo\nthree\n", "new.rb" => "theirs\n" })
    in_the_way = {
      "task.rb" => -> { File.write(File.join(@clone, "task.rb"), "one\ntwo\nmine\n") },
      "task.rb staged" => -> { File.write(File.join(@clone, "task.rb"), "one\ntwo\nmine\n") && git(@clone, "add", "task.rb") },
      "new.rb" => -> { File.write(File.join(@clone, "new.rb"), "mine\n") }
    }

    in_the_way.each do |name, prepare|
      prepare.call
      outcome = assert_unchanged { merge("squash") }
      assert_equal [ "failed", "uncommitted" ], [ outcome.outcome, outcome.reason ], name
      assert_includes outcome.detail, name.split.first
      git(@clone, "reset", "-q", "--hard")
      FileUtils.rm_f(File.join(@clone, "new.rb"))
    end
  end

  test "autostash in the person's configuration: uncommitted work in the way is refused all the same" do
    git(@clone, "config", "merge.autostash", "true")
    commit("export-csv", "Change the task", { "task.rb" => "ONE\ntwo\nthree\n" })
    File.write(File.join(@clone, "task.rb"), "MINE\ntwo\nthree\n")

    assert_equal "uncommitted", assert_unchanged { merge("squash") }.reason
  end

  test "an unfinished merge in the working copy, or a rebase of the target: refused, and nothing changes" do
    five_commits
    commit("side", "Side", { "side.rb" => "side\n" })
    commit_on_main("Main moves on", "README.md" => "# Changed\n")
    git(@clone, "merge", "-q", "--no-commit", "--no-ff", "side")
    assert_not_empty unfinished
    assert_equal "uncommitted", assert_unchanged { merge("squash") }.reason
    git(@clone, "merge", "--abort")

    Open3.capture2e({ "GIT_SEQUENCE_EDITOR" => "sed -i.bak s/^pick/edit/" }, "git", "-C", @clone, "rebase", "-q", "-i", "HEAD~1")
    assert File.directory?(File.join(@clone, ".git/rebase-merge"))
    assert_equal "uncommitted", assert_unchanged { merge("squash") }.reason
    git(@clone, "rebase", "--abort")
    assert merge("squash").done?
  end

  test "a target that is not checked out moves, and the clone's files stay, also when fetches prune" do
    git(@clone, "config", "fetch.prune", "true")
    five_commits
    git(@clone, "branch", "release/2.0")
    before = [ sha("main"), status, sha("export-csv") ]

    outcome = merge("squash", target: "release/2.0")

    assert_equal outcome.commit, sha("release/2.0")
    assert_equal [ @start ], parents("release/2.0")
    assert_equal before, [ sha("main"), status, sha("export-csv") ]
    assert_not File.exist?(File.join(@clone, ".git/FETCH_HEAD"))
  end

  test "another change's branch: refused while its workspace has it checked out, and the workspace is unchanged" do
    five_commits
    workspace = File.join(workspaces_root, "TEST", "add-tags")
    FileUtils.mkdir_p(File.dirname(workspace))
    git(@clone, "worktree", "add", "-q", "-b", "add-tags", workspace, "main")

    outcome = assert_unchanged { merge("squash", target: "add-tags") }

    assert_equal [ "failed", "target_in_use" ], [ outcome.outcome, outcome.reason ]
  end

  # Failed merges change nothing

  test "conflict: failed with the file, and main, its files and the branch are unchanged, by every strategy" do
    commit("export-csv", "Change the task", { "task.rb" => "ONE\ntwo\nthree\n", "ok.rb" => "ok\n" })
    commit_on_main("Change it too", "task.rb" => "eins\ntwo\nthree\n")
    File.write(File.join(@clone, "README.md"), "# Mine\n")

    %w[squash merge rebase].each do |strategy|
      outcome = assert_unchanged { merge(strategy) }
      assert_equal [ "failed", "conflict", [ "task.rb" ], nil ], [ outcome.outcome, outcome.reason, outcome.files, outcome.commit ], strategy
      assert_empty unfinished, strategy
      assert_equal "# Mine\n", file("README.md")
    end
  end

  # Resolving conflicts in a run (merge-conflict-agent-communications
  # design.md, decision 4; bug-with-conflicts-resolving design.md, decisions
  # 1, 3 and 7): the steps of the instructions, by hand.

  # The change's worktree, with a conflict in task.rb between its second
  # commit and main.
  def conflicting_workspace
    commit("export-csv", "Add the export", { "csv.rb" => "x\n" })
    commit("export-csv", "Ours", { "task.rb" => "one\nours\nthree\n" })
    commit_on_main("Theirs", { "task.rb" => "one\ntheirs\nthree\n" })
    File.join(workspaces_root, "TEST", "export-csv").tap do |path|
      FileUtils.mkdir_p(File.dirname(path))
      git(@clone, "worktree", "add", "-q", path, "export-csv")
    end
  end

  def resolve_by(workspace, *command)
    _output, status = Open3.capture2e(worker_env, "git", "-C", workspace, *command)
    assert_not status.success?, "git #{command.join(' ')} should conflict"
    File.write(File.join(workspace, "task.rb"), "one\nours and theirs\nthree\n")
    git(workspace, "add", "task.rb")
  end

  test "conflict resolved by merging main into the branch: main is unchanged until the same merge is done, by squash and by merge" do
    workspace = conflicting_workspace
    main = sha("main")
    assert_equal "conflict", merge("squash").reason

    resolve_by(workspace, "merge", "main")
    git(workspace, "commit", "-q", "--no-edit")
    assert_equal main, sha("main")
    assert_equal main, parents("export-csv").last

    %w[squash merge].each do |strategy|
      git(@clone, "reset", "-q", "--hard", main)
      result = merge(strategy)
      assert_equal [ "done", sha("main") ], [ result.outcome, result.commit ], strategy
      assert_equal "one\nours and theirs\nthree\n", file("task.rb")
      assert_equal "x\n", file("csv.rb")
    end
  end

  test "conflict resolved by rebasing the branch onto main: no merge commit, and main is unchanged until the same rebase is done" do
    workspace = conflicting_workspace
    main = sha("main")
    assert_equal "conflict", merge("rebase").reason

    resolve_by(workspace, "rebase", "main")
    git(workspace, "-c", "core.editor=true", "rebase", "--continue")
    assert_equal main, sha("main")
    assert_empty git(@clone, "rev-list", "--merges", "main..export-csv")
    assert_equal [ "Add the export", "Ours" ], subjects("main..export-csv")

    assert_equal [ "done", sha("export-csv") ], merge("rebase").then { |result| [ result.outcome, result.commit ] }
    assert_equal "one\nours and theirs\nthree\n", file("task.rb")
  end

  test "conflict left in place, as when the agent asks: the same merge fails with it again, and main and the branch are unchanged" do
    workspace = conflicting_workspace
    branch = sha("export-csv")
    { "squash" => "merge", "merge" => "merge", "rebase" => "rebase" }.each do |strategy, command|
      assert_equal "conflict", merge(strategy).reason

      resolve_by(workspace, command, "main")
      git(workspace, command, "--abort")

      assert_equal [ branch, "## export-csv\n" ], [ sha("export-csv"), status(workspace) ], strategy
      outcome = assert_unchanged { merge(strategy) }
      assert_equal [ "failed", "conflict", [ "task.rb" ] ], [ outcome.outcome, outcome.reason, outcome.files ], strategy
    end
  end

  test "the instructions say when to resolve conflicts: only in the request that the change's waiting merge waits for" do
    reply = Rails.root.join("lib/goalner_worker/instructions.md").read[/^### reply$.*?(?=^### )/m].squish

    assert_includes reply, 'Resolve the conflicts of a merge only when people asked for it with "Resolve conflicts"'
    assert_includes reply, "`merge` in `showChange` is `waiting`, and its `request_id` is the id of your request"
    assert_includes reply, "leave the conflicts as they are"
    assert_includes reply, "Goalner then merges the branch by itself, so do not merge into the target"
    assert_includes reply, "finish as `failed`"
    assert_no_match(/presses "Merge"/, reply)
  end

  test "the instructions name both commands, and never say to merge into the target" do
    instructions = Rails.root.join("lib/goalner_worker/instructions.md").read

    assert_includes instructions, "`squash` and `merge`, run `git merge <target>`"
    assert_includes instructions, "`rebase`, run `git rebase <target>`"
    assert_match(/Never\s+switch branches, push, open pull requests or merge into another branch/, instructions)
    assert_match(/Never archive the change in Goalner/, instructions)
  end

  test "conflict in the middle of a rebase: the files and the commit that conflicts, and main has none of the five" do
    commit("export-csv", "Step 1", { "1.rb" => "1\n" })
    commit("export-csv", "Step 2", { "2.rb" => "2\n" })
    third = commit("export-csv", "Step 3", { "task.rb" => "ONE\ntwo\nthree\n" })
    commit("export-csv", "Step 4", { "4.rb" => "4\n" })
    commit("export-csv", "Step 5", { "5.rb" => "5\n" })
    commit_on_main("Change it too", "task.rb" => "eins\ntwo\nthree\n")

    outcome = assert_unchanged { merge("rebase") }

    assert_equal [ "conflict", [ "task.rb" ] ], [ outcome.reason, outcome.files ]
    assert_match(/\A#{third[0, 7]}\h* Step 3\z/, outcome.detail)
    assert_empty unfinished
  end

  test "file names beyond ASCII and with spaces are named as they are" do
    commit("export-csv", "Add it", { "отчёт за май.txt" => "theirs\n" })
    commit_on_main("Add it too", "отчёт за май.txt" => "ours\n")

    assert_equal [ "отчёт за май.txt" ], merge("squash").files
  end

  test "unknown target branch, or no branch of the change: failed, and no branch is created" do
    five_commits

    [ "relase", "main@{1}", "HEAD" ].each { |name| assert_equal "target_missing", assert_unchanged { merge("squash", target: name) }.reason }
    assert_equal "branch_missing", assert_unchanged { merge("squash", branch: "export") }.reason
  end

  # A merge that calls before once, after it prepared its commit.
  def merge_interrupted_by(strategy, &before)
    merge = GoalnerWorker::Merge.new(clone: @clone, name: "export-csv", branch: "export-csv", target: "main", strategy:, workspaces: workspaces_root)
    merge.define_singleton_method(:move) do |base, commit|
      before&.call
      before = nil
      super(base, commit)
    end
    merge.run
  end

  test "someone commits meanwhile: the merge is prepared again from the new main, and their commit is kept" do
    five_commits

    %w[squash merge rebase].each do |strategy|
      git(@clone, "reset", "-q", "--hard", @start)
      theirs = nil
      outcome = merge_interrupted_by(strategy) { theirs = commit_on_main("Meanwhile", "README.md" => "# Meanwhile\n") }

      assert outcome.done?, strategy
      assert_equal sha("main"), outcome.commit
      assert_includes git(@clone, "rev-list", "main").split, theirs
      assert_equal [ "# Meanwhile\n", "5\n" ], [ file("README.md"), file("csv/5.rb") ]
    end
  end

  test "a target that moves each time: failed after three attempts" do
    five_commits
    attempts = 0
    merge = GoalnerWorker::Merge.new(clone: @clone, name: "export-csv", branch: "export-csv", target: "main", strategy: "squash", workspaces: workspaces_root)
    test = self
    merge.define_singleton_method(:move) do |base, commit|
      test.commit_on_main("Meanwhile #{attempts += 1}", "README.md" => "# #{attempts}\n")
      super(base, commit)
    end

    outcome = merge.run

    assert_equal [ 3, "failed", "error" ], [ attempts, outcome.outcome, outcome.reason ]
    assert_equal "Meanwhile 3", message_at("main")
  end

  test "a git too old to merge without a working copy: failed, saying so and naming its version" do
    five_commits
    old = File.join(@tmp, "old-git")
    FileUtils.mkdir_p(old)
    File.write(File.join(old, "git"), "#!/bin/sh\ncase \"$*\" in *version) echo 'git version 2.34.1';; *) echo 'usage: git merge-tree <base-tree> <branch1> <branch2>'; exit 129;; esac\n")
    File.chmod(0o755, File.join(old, "git"))
    path = ENV["PATH"]

    outcome = begin
      ENV["PATH"] = "#{old}:#{path}"
      merge("squash")
    ensure
      ENV["PATH"] = path
    end

    assert_equal "error", outcome.reason
    assert_includes outcome.detail, "too old to merge with"
    assert_includes outcome.detail, "git version 2.34.1"
    assert_equal @start, sha("main")
  end

  test "an unknown strategy of a newer Goalner: failed, and nothing changes" do
    five_commits

    assert_equal "error", assert_unchanged { merge("octopus") }.reason
  end
end
