require "open3"
require_relative "git"

module GoalnerWorker
  # Merges the branch of a change into a target branch of the clone (spec
  # agent-worker, "Merge strategies" to "Failed merges change nothing";
  # merge-to-main-button design.md, decisions 5 and 6), with git alone and
  # without a working copy of its own, in two steps:
  #
  # - it prepares the new head of the target branch, writing only objects
  #   that nothing refers to yet, so that a conflict is known while every
  #   branch and file is still as it was;
  # - it moves the target branch there. Git does this as a whole or refuses,
  #   as when uncommitted work is in the way.
  #
  # When the target branch moved between the two, it starts over. A branch
  # that would change nothing in the target leaves it as it is (spec
  # agent-worker, "Check before merging"), so a merge done twice, as after a
  # crash, does no harm.
  class Merge
    # What became of a merge, as Goalner takes it: outcome is done, with the
    # commit the target branch is at now, or nil when there was nothing to
    # merge; or failed, with the reason, the files that conflict and a text.
    Outcome = Struct.new(:outcome, :commit, :reason, :files, :detail, keyword_init: true) do
      def done? = outcome == "done"
      def to_params = to_h.compact.transform_keys(&:to_s)
    end

    class Failed < StandardError
      attr_reader :reason, :files

      def initialize(reason, detail = nil, files: [])
        super(detail.to_s)
        @reason = reason
        @files = files
      end
    end

    ATTEMPTS = 3

    # name: the change's, for the message of its squashed commit;
    # workspaces: the directory that holds the changes' workspaces.
    def initialize(clone:, name:, branch:, target:, strategy:, workspaces:)
      @clone = clone
      @name = name
      @branch = branch
      @target = target
      @strategy = strategy
      @workspaces = workspaces
    end

    def run
      check_git
      ATTEMPTS.times do
        base = head(@target) or raise Failed.new("target_missing")
        tip = head(@branch) or raise Failed.new("branch_missing")
        commit = prepare(base, tip)
        return Outcome.new(outcome: "done") if commit.nil?
        return Outcome.new(outcome: "done", commit:) if move(base, commit)
      end
      raise Failed.new("error", "#{@target} kept moving while it was merged into.")
    rescue Failed => failure
      Outcome.new(outcome: "failed", reason: failure.reason, files: failure.files, detail: failure.message.empty? ? nil : failure.message)
    end

    private
      # Merging without a working copy needs a git whose merge-tree takes
      # --merge-base; its usage says whether it does.
      def check_git
        output, error = git("merge-tree", "-h")
        return if "#{output}#{error}".include?("merge-base")

        raise Failed.new("error", "The git on the worker's machine is too old to merge with: its `git merge-tree` has no --merge-base option. " \
          "It is #{git!('version').strip}. Update it, then merge again.")
      end

      # The commit a branch is at, or nil when there is no such branch. The
      # whole ref is named, so that no name is read as an option or a
      # revision expression.
      def head(branch)
        output, _error, ok = git("show-ref", "--verify", "--hash", "refs/heads/#{branch}")
        output.strip if ok
      end

      # The commit to move the target branch to from base, or nil when the
      # branch would change nothing there, by any strategy.
      def prepare(base, tip)
        return if changes_nothing?(base, tip)

        case @strategy
        when "squash" then squash(base, tip)
        when "merge" then merge(base, tip)
        when "rebase" then rebase(base, tip)
        else raise Failed.new("error", "This worker does not know the strategy #{@strategy.inspect}. Update its checkout and start it again.")
        end
      end

      # Whether the branch as a whole would leave the target's files as they
      # are (merged-branch-is-showing-merge-button design.md, decision 4).
      # Only a clean result says so. After a conflict the strategy goes on:
      # a rebase leaves out the commits the target already has, and may add
      # the others without one.
      def changes_nothing?(base, tip)
        return true if ancestor?(tip, base)

        output, _error, clean = merge_tree(base, tip)
        clean && output.split("\0").first == tree_of(base)
      end

      def squash(base, tip) = commit_tree(merged_tree(base, tip), [ base ], squash_message(base, tip))

      def merge(base, tip)
        return tip if ancestor?(base, tip)

        commit_tree(merged_tree(base, tip), [ base, tip ], "Merge branch '#{@branch}'\n")
      end

      # The branch's commits one by one on top of base, as a cherry-pick of
      # each would put them there, without those that change nothing.
      def rebase(base, tip)
        return tip if ancestor?(base, tip) && git!("rev-list", "--merges", "#{base}..#{tip}").empty?

        new_head = commits(base, tip).inject(base) do |onto, commit|
          tree = merged_tree(onto, commit, parent: parent_of(commit), picking: true)
          next onto if tree == tree_of(onto)

          commit_tree(tree, [ onto ], message_of(commit), author_of(commit))
        end
        new_head unless new_head == base
      end

      # The branch's own commits, oldest first, without its merge commits.
      def commits(base, tip) = git!("rev-list", "--reverse", "--topo-order", "--no-merges", "#{base}..#{tip}").split

      # Merges theirs into ours, from their merge base or from parent, and
      # returns the tree, or fails with the files that conflict.
      def merged_tree(ours, theirs, parent: nil, picking: false)
        output, error, _ok, status = merge_tree(ours, theirs, parent:)
        tree, *files = output.split("\0")
        return tree if status.zero?
        raise Failed.new("error", error.strip) unless status == 1

        raise Failed.new("conflict", (log(theirs, "%h %s").strip if picking), files: files.reject(&:empty?).uniq)
      end

      # The merged tree, then the files that conflict. It writes only objects
      # that nothing refers to, and so changes no branch and no file.
      def merge_tree(ours, theirs, parent: nil)
        git("merge-tree", "--write-tree", "--name-only", "--no-messages", "-z", *("--merge-base=#{parent}" if parent), ours, theirs)
      end

      def commit_tree(tree, parents, message, author = {})
        git!("commit-tree", tree, *parents.flat_map { |parent| [ "-p", parent ] }, "-F", "-", input: message, env: author).strip
      end

      # One commit keeps its message. Several are listed under the change's
      # name, with their co-authors.
      def squash_message(base, tip)
        commits = commits(base, tip)
        return message_of(commits.first) if commits.one?

        subjects = commits.map { |commit| "- #{log(commit, '%s').strip}" }
        co_authors = commits.flat_map { |commit| log(commit, "%(trailers:key=Co-authored-by,only=true,unfold=true)").lines.map(&:strip) }
        [ @name, subjects.join("\n"), co_authors.reject(&:empty?).uniq(&:downcase).join("\n") ].reject(&:empty?).join("\n\n") + "\n"
      end

      # Moves the target branch from base to commit. False when it is no
      # longer at base; a refusal while it still is there is uncommitted
      # work, or an unfinished git operation, in the way.
      def move(base, commit)
        worktree = Git.worktrees(@clone).key(@target)
        raise Failed.new("target_in_use") if worktree && workspace?(worktree)

        _output, error, ok = worktree ? move_checked_out(worktree, commit) : move_ref(commit)
        return true if ok
        raise Failed.new("uncommitted", error.strip) if head(@target) == base

        false
      end

      # Git updates the files, keeps uncommitted changes to others, and
      # refuses to overwrite any.
      def move_checked_out(worktree, commit)
        git("merge", "--quiet", "--ff-only", "--no-autostash", commit, directory: worktree)
      end

      # A fetch from the clone itself only moves a branch forward, and not
      # one that is checked out or being rebased somewhere.
      def move_ref(commit)
        git("fetch", "--quiet", "--no-write-fetch-head", "--no-tags", "--no-prune", "--no-prune-tags", "--no-recurse-submodules", "--no-auto-maintenance",
          ".", "#{commit}:refs/heads/#{@target}")
      end

      def workspace?(worktree) = worktree.start_with?("#{Git.real(File.expand_path(@workspaces))}/")

      def ancestor?(commit, descendant) = git("merge-base", "--is-ancestor", commit, descendant)[2]

      def tree_of(commit) = git!("rev-parse", "--verify", "#{commit}^{tree}").strip

      # The parent to pick a commit from; a commit without one, as of
      # another history, is picked from the empty tree.
      def parent_of(commit)
        output, _error, ok = git("rev-parse", "--verify", "--quiet", "#{commit}^")
        ok ? output.strip : git!("hash-object", "-t", "tree", "--stdin").strip
      end

      # As it was written: log ends it with a line break of its own.
      def message_of(commit) = log(commit, "%B").delete_suffix("\n")

      def author_of(commit)
        name, email, date = log(commit, "%an%x00%ae%x00%ad", "--date=raw").chomp.split("\0")
        { "GIT_AUTHOR_NAME" => name, "GIT_AUTHOR_EMAIL" => email, "GIT_AUTHOR_DATE" => "@#{date}" }
      end

      def log(commit, format, *options) = git!("log", "-1", "--no-show-signature", "--no-color", *options, "--format=#{format}", commit)

      # Output, error output, whether it succeeded, and the exit status. It
      # gets no terminal to ask anything on, and a process group of its own,
      # so that Ctrl-C in the worker's terminal does not stop it halfway
      # through a working copy's files.
      def git(*args, directory: @clone, input: "", env: {})
        output, error, status = Open3.capture3({ "GIT_TERMINAL_PROMPT" => "0", **env }, "git", "-C", directory, *args, stdin_data: input, pgroup: true)
        [ text(output), text(error), status.success?, status.exitstatus.to_i ]
      end

      def git!(*args, **options)
        output, error, ok = git(*args, **options)
        raise Failed.new("error", "git #{args.first} failed: #{error.strip}") unless ok

        output
      end

      def text(bytes) = bytes.force_encoding(Encoding::UTF_8).scrub
  end
end
