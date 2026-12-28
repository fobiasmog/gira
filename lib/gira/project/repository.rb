require "digest"
require "fileutils"
require "open3"
require_relative "../../goalner_worker/git"
require_relative "../error"

module Gira
  module Project
    # The folder `bin/gira project init` prepares, and its git repository:
    # what the checks read (spec gira-cli, "Checks before changes"), and the
    # steps that change it, each of which does nothing when it is done
    # already.
    class Repository
      Git = GoalnerWorker::Git

      attr_reader :path

      def initialize(path)
        @path = path
      end

      def exist? = File.exist?(@path)

      # Whether the folder is the top of a git repository of its own.
      def own_repository? = File.directory?(@path) && Git.toplevel(@path) == Git.real(@path)

      # The top of another repository the folder lies in, or nil: the folder
      # itself when it exists, else its nearest existing parent.
      def enclosing_repository
        return if own_repository?

        existing = @path
        existing = File.dirname(existing) until File.exist?(existing) || existing == File.dirname(existing)
        Git.toplevel(existing)
      end

      def commits? = own_repository? && Git.commit?(@path, "HEAD")

      def main? = own_repository? && Git.commit?(@path, "refs/heads/main")

      # The branch checked out, born or not, or nil for a detached HEAD.
      def current_branch
        output, ok = Git.run(@path, "symbolic-ref", "--quiet", "--short", "HEAD")
        output.strip if ok
      end

      def openspec_on_main? = main? && Git.run(@path, "cat-file", "-e", "main:openspec").last

      # The folder, a git repository in it and a first commit on main (spec
      # gira-cli, "Prepare the repository"): what was done, or nil when the
      # repository already had commits on main. The first commit is empty and
      # made without the index, so that whatever is staged stays staged.
      def prepare!
        done = []
        unless File.directory?(@path)
          FileUtils.mkdir_p(@path)
          done << "created the folder"
        end
        unless own_repository?
          git!("init", "--quiet", "--initial-branch=main")
          done << "initialized git on main"
        end
        unless commits?
          git!("symbolic-ref", "HEAD", "refs/heads/main") unless current_branch == "main"
          tree = git!("mktree", stdin: "").strip
          commit = git!("commit-tree", tree, "-m", "Initial commit").strip
          git!("update-ref", "refs/heads/main", commit)
          done << "made a first, empty commit on main"
        end
        done.empty? ? nil : done
      end

      # Runs `openspec init` and commits to main exactly the files it
      # created or changed that were unchanged before (spec gira-cli, "Set up
      # OpenSpec"), leaving the person's own work as it was: [the files
      # committed, the files it changed that already had changes, which stay
      # uncommitted].
      def set_up_openspec!
        before = changes
        output, status = Open3.capture2e("openspec", "init", "--tools", "claude", "--scope", "project", ".", chdir: @path)
        raise Error, "openspec init failed:\n#{output.strip}" unless status.success?

        after = changes
        created = (after.keys - before.keys).sort
        raise Error, "openspec init changed no file in #{@path}." if created.empty?

        git!("add", "--", *created)
        git!("commit", "--quiet", "--only", "-m", "Set up OpenSpec", "--", *created)
        [ created, before.keys.select { |path| after[path] != before[path] }.sort ]
      end

      private
        # Every path with uncommitted changes, staged or not, with a digest of
        # its content (nil for a deleted file), from git's porcelain status.
        def changes
          entries = git!("status", "--porcelain=v1", "-z", "--untracked-files=all").split("\0")
          paths = []
          until entries.empty?
            entry = entries.shift
            paths << entry[3..]
            entries.shift if entry[0] == "R" || entry[0] == "C"
          end
          paths.to_h do |path|
            full = File.join(@path, path)
            [ path, File.file?(full) ? Digest::SHA256.file(full).hexdigest : nil ]
          end
        end

        # The output of a git command, or Error.
        def git!(*args, stdin: nil)
          output, status = Open3.capture2e("git", "-C", @path, *args, stdin_data: stdin.to_s)
          raise Error, "git #{args.first} failed in #{@path}:\n#{output.strip}" unless status.success?

          output
        end
    end
  end
end
