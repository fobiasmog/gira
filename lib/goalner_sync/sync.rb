require_relative "../goalner_worker/api"

module GoalnerSync
  # Works through the change folders against Goalner: finds the token's
  # project and its open changes, skips what Goalner already has, imports the
  # rest one folder at a time and writes the marked tasks.md back, then
  # reports (spec openspec-sync; check-and-sync-for-specs-in-repo design.md,
  # decisions 3 to 7). Returns the exit status.
  class Sync
    # Goalner's mark of a task in tasks.md (spec openspec-changes, "Goalner
    # keys in the tasks text").
    MARK = /<!--\s*goalner:[A-Z][A-Z0-9]*-\d+\s*-->/
    TOKEN_HELP = "Create a read-write personal API token for the project in Goalner, under Settings, API tokens.".freeze

    # A problem that would fail every import: the run stops at once.
    class Stop < StandardError; end

    def initialize(api:, token:, url:, repository:, folders:, dry_run:, out:, project_id: nil)
      @api = api
      @token = token
      @url = url
      @repository = repository
      @folders = folders
      @dry_run = dry_run
      @project_id = project_id
      @out = out
      @counts = Hash.new(0)
      @imported = []
    end

    def run
      @project = project
      open = open_changes
      @out.puts "#{@dry_run ? 'Dry run: nothing is changed. ' : ''}Syncing the changes of #{@repository.changes_dir} into #{@project['short_name']} at #{@url}."
      @folders.each { |folder| take(folder, open) }
      summary
      @counts[:refused].zero? && @counts[:failed].zero? ? 0 : 1
    rescue Stop => stop
      @out.puts "Stopped: #{stop.message}"
      @out.puts @imported.empty? ? "Nothing was imported." : "Imported before stopping: #{@imported.join(', ')}. Commit their tasks.md."
      summary if @project
      1
    end

    private
      # The project --project names, or else the one project the token
      # reaches (spec openspec-sync, "The token's project"). A personal token
      # reaches every project of its owner, so naming one is usual.
      def project
        response = call(:get, "/api/projects")
        projects = response.json
        raise Stop, "Goalner answered HTTP #{response.status} when listing the token's projects." unless response.ok? && projects.is_a?(Array)

        if @project_id
          chosen = projects.find { |project| project["id"] == @project_id }
          return chosen if chosen

          raise Stop, "GOALNER_TOKEN reaches no project with the id #{@project_id}. #{choices(projects)}"
        end
        return projects.first if projects.size == 1

        raise Stop, "GOALNER_TOKEN reaches #{projects.size} projects, and bin/sync-specs syncs into one. #{choices(projects)}"
      end

      # The projects to choose from with --project, one per line.
      def choices(projects)
        return "It reaches no project at all. #{TOKEN_HELP}" if projects.empty?

        lines = projects.map { |project| "  #{project['id']}  #{project['short_name']}  #{project['title']}" }
        "Choose one with --project <id>:\n#{lines.join("\n")}"
      end

      # The names of the project's open changes.
      def open_changes
        response = call(:get, "/api/projects/#{@project['id']}/changes")
        changes = response.json
        raise Stop, "Goalner answered HTTP #{response.status} when listing the open changes." unless response.ok? && changes.is_a?(Array)

        changes.map { |change| change["name"] }
      end

      def take(folder, open)
        return report(folder, :skipped, "skipped, already open in Goalner.") if open.include?(folder.name)
        return report(folder, :skipped, "skipped, it holds no OpenSpec file (proposal.md, design.md, tasks.md or specs/<capability>/spec.md).") if folder.files.empty?

        artifacts = folder.artifacts
        if artifacts["tasks"].match?(MARK)
          return report(folder, :skipped, "skipped, its tasks.md carries Goalner marks of a change that is no longer open in Goalner, such as one archived there. " \
            "Remove the marks to import it as a new change.")
        end
        return report(folder, :would_import, "would import #{folder.files.join(', ')}") if @dry_run

        import(folder, artifacts)
      rescue Folder::Unreadable => error
        report(folder, :refused, "refused, #{error.message}.")
      end

      def import(folder, artifacts)
        response = call(:post, "/api/projects/#{@project['id']}/openspec_changes", body: { name: folder.name, artifacts: })
        return report(folder, :refused, "refused by Goalner: #{refusal(response)}") unless response.ok?

        change = response.json
        @imported << folder.name
        # The change's page in the web app, which serves every page under
        # /app; a change's id always names it.
        page = "#{@url}/app/projects/#{@project['id']}/changes/#{change['id']}"
        cards = change["cards"].size
        imported = "imported with #{cards} #{cards == 1 ? 'card' : 'cards'}: #{page}"
        return report(folder, :imported, "#{imported}.") unless folder.tasks?

        begin
          folder.write_tasks(change.fetch("tasks_text"))
        rescue SystemCallError => error
          return report(folder, :failed, "failed: #{imported}, but writing tasks.md failed (#{error.message}). " \
            "Copy its marked text from the change in Goalner into tasks.md before you edit it.")
        end
        report(folder, :imported, "#{imported}. Its tasks.md now carries Goalner's marks: commit it.")
      end

      # Goalner's reason for refusing one folder, with the fields it names.
      def refusal(response)
        error = response.json.is_a?(Hash) ? response.json["error"] : nil
        return "Goalner answered HTTP #{response.status}." unless error.is_a?(Hash)

        fields = (error["fields"] || {}).flat_map do |field, messages|
          Array(messages).map { |message| "\n    #{field}: #{message}" }
        end
        "#{error['message']}#{fields.join}"
      end

      # A request to Goalner. Answers that would fail every request stop the
      # run (design decision 5); the others are the caller's.
      def call(method, path, body: nil)
        response = method == :get ? @api.get(path, token: @token) : @api.post(path, token: @token, body:)
        case response.status
        when 401 then raise Stop, "Goalner rejected GOALNER_TOKEN: it is unknown, expired or revoked. #{TOKEN_HELP}"
        when 403
          raise Stop, "GOALNER_TOKEN is read-only, and importing needs a read-write token. #{TOKEN_HELP}" if response.error_code == "insufficient_scope"

          raise Stop, "Goalner refused the request: #{response.json&.dig('error', 'message') || 'HTTP 403'}"
        when 429 then raise Stop, "Goalner's request limit for this token is reached. Try again in a minute."
        when 500.. then raise Stop, "Goalner answered HTTP #{response.status}. Try again later."
        end
        response
      rescue GoalnerWorker::Api::Unreachable => error
        raise Stop, "Goalner at #{@url} cannot be reached (#{error.message})."
      end

      # One line for the folder, counted under its outcome; text starts with
      # the outcome (design decision 7).
      def report(folder, outcome, text)
        @counts[outcome] += 1
        @out.puts "#{folder.name}: #{text}"
      end

      def summary
        counts = if @dry_run
          "#{@counts[:would_import]} to import, #{@counts[:skipped]} skipped, #{@counts[:refused]} refused"
        else
          "#{@counts[:imported]} imported, #{@counts[:skipped]} skipped, #{@counts[:refused]} refused"
        end
        counts += ", #{@counts[:failed]} failed" if @counts[:failed].positive?
        @out.puts "#{@project['short_name']}#{' (dry run)' if @dry_run}: #{counts}"
      end
  end
end
