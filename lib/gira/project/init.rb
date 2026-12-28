require "optparse"
require_relative "../error"
require_relative "../goalner"
require_relative "../../goalner_worker/agents"
require_relative "../../goalner_worker/config"
require_relative "repository"

module Gira
  module Project
    # `bin/gira project init` (spec gira-cli): prepares a repository and its
    # Goalner project for agents.
    class Init
      SUMMARY = "Prepare a repository and its Goalner project for agents".freeze
      USAGE = <<~TEXT.freeze
        Usage: bin/gira project init KEY [PATH] [--title <title>] [--agent <name or id>]... [--yes]

        Prepares the repository at PATH, and the Goalner project KEY, for Goalner's
        agents: the folder and its git repository with a commit on main, OpenSpec
        set up and committed, the project created (or yours with that short name
        reused), the agents added to it, and the clone registered for this
        machine's runner. Running it again does nothing twice.

          KEY            the project's short name: 2 to 10 uppercase letters and
                         digits, starting with a letter, such as MNT
          PATH           the repository's folder, created when missing; without it,
                         the current folder, after you confirm it
          --title        the project's title; by default the folder's name
          --agent        an agent to add to the project, by name or id; repeat it
                         for several
          --yes          use the current folder without asking, when PATH is left out
          --help         show this text

          GOALNER_URL    Goalner's address: https://..., or http://localhost:<port>
                         for a Goalner on this machine
          GOALNER_TOKEN  a read-write personal API token, created in Goalner under
                         Settings, API tokens
      TEXT

      def initialize(argv, env: ENV, stdin: $stdin, out: $stdout, err: $stderr, dir: Dir.pwd)
        @argv = argv.dup
        @env = env
        @stdin = stdin
        @out = out
        @err = err
        @dir = dir
      end

      WORKER = File.expand_path("../../../bin/goalner-worker", __dir__)
      SHORT_NAME = /\A[A-Z][A-Z0-9]{1,9}\z/
      YES = %w[y yes].freeze

      def run
        options = parse
        return options if options.is_a?(Integer)

        key, path = arguments(options)
        goalner = Goalner.from_env(@env)
        folder = path ? File.expand_path(path, @dir) : confirmed_folder(key, options)
        title = options[:title] || File.basename(folder)
        @out.puts "Project #{key} \"#{title}\" in #{folder}."
        goalner.get("/api/me")
        plan = plan(key, Repository.new(folder), goalner, options[:agents])

        step("Repository") { prepare_repository(plan[:repository]) }
        step("OpenSpec") { set_up_openspec(plan[:repository], plan[:openspec]) }
        project = step("Project #{key}") { create_or_reuse(goalner, key, title, plan[:project]) }
        step("Agents") { add_agents(goalner, key, project, plan[:agents]) }
        config = step("Clone") { register_clone(goalner.url, key, plan[:repository].path) }
        next_steps(goalner.url, key, plan[:agents], config)
        0
      end

      private
        # Runs one step: a failure names it (spec gira-cli, "Running again").
        def step(name)
          yield
        rescue Error => error
          raise Error, "#{name}: #{error.message}"
        end

        def prepare_repository(repository)
          done = repository.prepare!
          @out.puts done ? "Repository: #{done.join(', ')}." : "Repository: already a git repository with commits on main."
        end

        def set_up_openspec(repository, needed)
          return @out.puts("OpenSpec: already on main.") unless needed && !repository.openspec_on_main?

          committed, kept = repository.set_up_openspec!
          @out.puts "OpenSpec: set up, and committed to main (#{committed.size} #{committed.size == 1 ? 'file' : 'files'})."
          @out.puts "OpenSpec: left uncommitted, as they had changes before: #{kept.join(', ')}." if kept.any?
        end

        # Spec gira-cli, "Create or reuse the project".
        def create_or_reuse(goalner, key, title, existing)
          if existing
            @out.puts "Project #{key}: already yours, reused: #{goalner.url}/app/projects/#{existing['id']}"
            return existing
          end

          project = goalner.post("/api/projects", { title:, short_name: key })
          @out.puts "Project #{key}: created: #{goalner.url}/app/projects/#{project['id']}"
          project
        end

        # Spec gira-cli, "Add agents to the project".
        def add_agents(goalner, key, project, agents)
          return @out.puts("Agents: none named. Add one with --agent <name> when you run this again.") if agents.empty?

          members = goalner.get("/api/projects/#{project['id']}/members").map { |member| member["id"] }
          agents.each do |agent|
            if members.include?(agent["id"])
              @out.puts "Agent #{agent['name']}: already a member of #{key}."
            else
              goalner.post("/api/projects/#{project['id']}/agent_memberships", { agent_id: agent["id"] })
              @out.puts "Agent #{agent['name']}: added to #{key}."
            end
          end
        end

        # This machine's runner for Goalner's address gets the folder as the
        # clone of KEY, or the command to register one is printed (spec
        # gira-cli, "Register the clone"). The configuration is read again
        # here, keeping whatever changed in it since the checks.
        def register_clone(url, key, folder)
          config = GoalnerWorker::Config.load(GoalnerWorker::Config.default_path(@env))
          runner = config.find(url)
          folder = GoalnerWorker::Git.real(folder)
          unless runner
            @out.puts "Clone: this machine has no runner for #{url}. Create one in Goalner (Settings, Runners), and register it with this clone:"
            @out.puts "  #{command(WORKER, 'register', '--url', url)} --token <runner secret> #{command('--clone', "#{key}=#{folder}")}"
            return config
          end

          if runner.clones[key] && GoalnerWorker::Git.real(runner.clones[key]) == folder
            @out.puts "Clone: #{key} is already registered at #{folder} for the runner #{runner.name.inspect}."
          else
            runner.clones = runner.clones.merge(key => folder)
            config.put(runner)
            config.write
            @out.puts "Clone: #{key} registered at #{folder} for the runner #{runner.name.inspect}."
          end
          config
        end

        # The commands that start the agents, and that running workers need a
        # restart to see the project (spec gira-cli, "Report and next steps").
        def next_steps(url, key, agents, config)
          return if agents.empty?

          url_option = config.runners.size > 1 ? [ "--url", url ] : []
          @out.puts "Next: start the agents on this machine:"
          agents.each { |agent| @out.puts "  #{command(WORKER, agent['name'], *url_option)}" }
          names = agents.map { |agent| agent["name"] }
          @out.puts "A worker of #{names.join(' or ')} that is already running must be restarted to see #{key}."
        end

        def command(*words) = words.map { |word| GoalnerWorker.shell_word(word) }.join(" ")

        # Everything checked before anything changes (spec gira-cli, "Checks
        # before changes"; easy-project-adding design.md, decision 6). Any
        # problem ends the command with nothing changed.
        def plan(key, repository, goalner, agent_names)
          check_folder(repository)
          openspec = !repository.openspec_on_main?
          check_openspec(repository) if openspec
          runner = runner_for(goalner.url, key, repository.path)
          { key:, repository:, openspec:, runner:, project: existing_project(goalner, key), agents: agents(goalner, agent_names) }
        end

        def check_folder(repository)
          raise Error, "#{repository.path} is a file, not a folder." if repository.exist? && !File.directory?(repository.path)
          if (enclosing = repository.enclosing_repository)
            raise Error, "#{repository.path} is inside the repository #{enclosing}. Give the top folder of a repository of its own, or a folder outside any repository."
          end
          return unless repository.commits? && !repository.main?

          raise Error, "The repository at #{repository.path} has no main branch, and every change is cut from main. " \
            "Rename its branch with: git branch -m #{repository.current_branch || '<branch>'} main"
        end

        def check_openspec(repository)
          if repository.main? && repository.current_branch != "main"
            raise Error, "main has no openspec/ folder, and #{repository.current_branch || 'a detached HEAD'} is checked out in #{repository.path}. " \
              "Check out main and run this again, so that OpenSpec is set up on main."
          end
          return if system("openspec", "--version", out: File::NULL, err: File::NULL)

          raise Error, "The openspec command is not installed. Install OpenSpec with: npm install -g @fission-ai/openspec, then run this again."
        rescue Errno::ENOENT
          raise Error, "The openspec command is not installed. Install OpenSpec with: npm install -g @fission-ai/openspec, then run this again."
        end

        # This machine's runner for Goalner's address, if any (spec gira-cli,
        # "Register the clone"). A short name registered with another folder
        # is refused.
        def runner_for(url, key, folder)
          config = GoalnerWorker::Config.load(GoalnerWorker::Config.default_path(@env))
          runner = config.find(url)
          clone = runner&.clones&.[](key)
          if clone && GoalnerWorker::Git.real(clone) != GoalnerWorker::Git.real(folder)
            raise Error, "The runner #{runner.name.inspect} already has the clone #{key} at #{clone}. Use that folder, or change the clone with: " \
              "bin/goalner-worker register --clone #{key}=#{folder}"
          end

          { config:, runner: }
        rescue GoalnerWorker::Error, Psych::Exception => error
          raise Error, "The runner configuration cannot be read: #{error.message}"
        end

        # The one project of the token's with the short name, or nil.
        def existing_project(goalner, key)
          projects = goalner.get("/api/projects").select { |project| project["short_name"] == key }
          return projects.first if projects.size <= 1

          listed = projects.map { |project| "  #{project['id']}  #{project['title']}" }.join("\n")
          raise Error, "Several of your projects have the short name #{key}, so it is not clear which to use:\n#{listed}"
        end

        # The agents --agent names, by name in any letter case or by id
        # (spec gira-cli, "Add agents to the project").
        def agents(goalner, names)
          return [] if names.empty?

          visible = goalner.get("/api/agents")
          names.map do |name|
            found = visible.select { |agent| name.match?(/\A\d+\z/) ? agent["id"] == name.to_i : agent["name"].casecmp?(name) }
            next found.first if found.size == 1

            raise Error, found.empty? ? "You can see no agent #{name}. #{agent_list(visible)}" : "Several agents you can see are named #{name}; name one by its id:\n#{agent_lines(found)}"
          end.uniq { |agent| agent["id"] }
        end

        def agent_list(agents) = agents.empty? ? "You can see no agent at all: create one on a project's Agents screen." : "The agents you can see:\n#{agent_lines(agents)}"

        def agent_lines(agents)
          agents.map { |agent| "  #{agent['id']}  #{agent['name']}  (#{agent['projects'].map { it['short_name'] }.join(', ')})" }.join("\n")
        end

        # KEY and PATH (spec gira-cli, "Project init arguments").
        def arguments(options)
          key, path, *extra = options[:arguments]
          raise Error, "Give the project's short name, such as MNT.\n\n#{USAGE}" if key.nil?
          raise Error, "Unexpected argument #{extra.first.inspect}.\n\n#{USAGE}" if extra.any?
          unless key.match?(SHORT_NAME)
            raise Error, "#{key} is no short name: a short name has 2 to 10 uppercase Latin letters and digits, starting with a letter, such as MNT."
          end

          [ key, path ]
        end

        # The current folder, once confirmed (spec gira-cli, "Confirmation for
        # the current folder"): --yes, or y or yes typed at a terminal.
        def confirmed_folder(key, options)
          return @dir if options[:yes]
          unless @stdin.tty?
            raise Error, "Without PATH, bin/gira project init works on the current folder once you confirm it, and nobody can answer here. " \
              "Give PATH, such as . for the current folder, or add --yes. Nothing was changed."
          end

          @out.print "Init project #{key} in #{@dir}? [y/N] "
          @out.flush
          raise Error, "Not confirmed. Nothing was changed." unless YES.include?(@stdin.gets.to_s.strip.downcase)

          @dir
        end

        # The options, or 0 once --help showed the usage.
        def parse
          options = { agents: [], yes: false }
          arguments = OptionParser.new do |parser|
            parser.on("--title TITLE") { |value| options[:title] = value }
            parser.on("--agent AGENT") { |value| options[:agents] << value }
            parser.on("--yes") { options[:yes] = true }
            parser.on("-h", "--help") { @out.puts USAGE; return 0 }
          end.parse(@argv)
          options.merge(arguments:)
        rescue OptionParser::ParseError => error
          raise Error, "#{error.message}\n\n#{USAGE}"
        end
    end
  end
end
