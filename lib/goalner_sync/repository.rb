module GoalnerSync
  # The OpenSpec changes of a working copy, read from disk as they are,
  # uncommitted ones included, without git (spec openspec-sync, "Run the
  # command" and "Change folders"; check-and-sync-for-specs-in-repo
  # design.md, decision 2).
  class Repository
    CHANGES = File.join("openspec", "changes").freeze
    ARCHIVE = "archive".freeze

    # The nearest directory at or above dir that holds openspec/changes/, or
    # nil.
    def self.find(dir)
      path = File.expand_path(dir)
      loop do
        return new(path) if File.directory?(File.join(path, CHANGES))

        parent = File.dirname(path)
        return if parent == path

        path = parent
      end
    end

    attr_reader :root

    def initialize(root)
      @root = root
    end

    def changes_dir = File.join(root, CHANGES)

    # The change folders' names, in name order: every directory directly
    # under openspec/changes/ but archive and those starting with a dot.
    def names
      Dir.children(changes_dir).select do |name|
        name != ARCHIVE && !name.start_with?(".") && File.directory?(File.join(changes_dir, name))
      end.sort
    end

    # The folders to take: every one without names, or those named, each
    # once, in the order given. A name of no change folder ends the command
    # before anything is sent.
    def select(requested)
      found = names
      return found.map { |name| folder(name) } if requested.empty?

      unknown = requested.uniq - found
      unless unknown.empty?
        listing = found.empty? ? "#{CHANGES}/ holds no change folder." : "The change folders of #{CHANGES}/ are: #{found.join(', ')}."
        raise Error, "No change folder named #{unknown.join(', ')} in #{changes_dir}. #{listing}"
      end

      requested.uniq.map { |name| folder(name) }
    end

    def folder(name) = Folder.new(name, File.join(changes_dir, name))
  end

  # One change folder and the OpenSpec files in it.
  class Folder
    # A file that cannot be sent: not UTF-8, or not readable.
    class Unreadable < StandardError; end

    DOCUMENTS = { "proposal.md" => "proposal", "design.md" => "design" }.freeze
    TASKS = "tasks.md".freeze
    SPECS = "specs/**/spec.md".freeze

    attr_reader :name, :path

    def initialize(name, path)
      @name = name
      @path = path
    end

    def tasks_path = File.join(path, TASKS)
    def tasks? = File.file?(tasks_path)

    # The paths of its OpenSpec files, relative to the folder: the proposal,
    # the design, the delta specs by path, then tasks.md.
    def files
      @files ||= DOCUMENTS.keys.select { |file| File.file?(File.join(path, file)) } +
        Dir.glob(SPECS, base: path).select { |file| File.file?(File.join(path, file)) }.sort +
        (tasks? ? [ TASKS ] : [])
    end

    # The import's artifacts: each file's text exactly as read, and an empty
    # tasks text when there is no tasks.md. Raises Unreadable naming the
    # first file that cannot be sent.
    def artifacts
      artifacts = { "tasks" => (tasks? ? read(TASKS) : "") }
      DOCUMENTS.each { |file, key| artifacts[key] = read(file) if files.include?(file) }
      # Keyed by the path between specs/ and /spec.md, sent as it is: Goalner
      # names a key that is no capability path when it refuses the import.
      specs = files.select { |file| file.start_with?("specs/") }.to_h { |file| [ File.dirname(file).delete_prefix("specs").delete_prefix("/"), read(file) ] }
      artifacts["specs"] = specs unless specs.empty?
      artifacts
    end

    # Replaces tasks.md with text through a temporary file and a rename, so
    # that an interruption never leaves half of it.
    def write_tasks(text)
      mode = File.stat(tasks_path).mode & 0o7777
      temporary = File.join(path, ".#{TASKS}.#{Process.pid}.tmp")
      File.open(temporary, "wb", mode) { |file| file.write(text) }
      File.chmod(mode, temporary)
      File.rename(temporary, tasks_path)
    ensure
      File.delete(temporary) if temporary && File.exist?(temporary)
    end

    private
      def read(file)
        text = File.binread(File.join(path, file)).force_encoding(Encoding::UTF_8)
        raise Unreadable, "#{file} is not valid UTF-8 text" unless text.valid_encoding?

        text
      rescue SystemCallError => error
        raise Unreadable, "#{file} cannot be read (#{error.message})"
      end
  end
end
