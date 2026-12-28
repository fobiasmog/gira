require "optparse"
require_relative "../goalner_worker/address"
require_relative "../goalner_worker/api"
require_relative "repository"
require_relative "sync"

module GoalnerSync
  # A problem found before anything is imported: the command ends with exit
  # status 1 and its message.
  class Error < StandardError; end

  # bin/sync-specs's command line (spec openspec-sync, "Run the command",
  # "Goalner address and token" and "Only encrypted or local addresses";
  # check-and-sync-for-specs-in-repo design.md, decisions 1 and 8):
  #
  #   bin/sync-specs [<change>...] [--dry-run]
  #
  # Everything here is checked before any request: the options, the
  # working copy, the address, the token and the names.
  class Cli
    USAGE = <<~TEXT.freeze
      Usage: bin/sync-specs [<change>...] [--project <id>] [--dry-run]

      Run it inside a project's repository. It imports into Goalner each change
      folder of openspec/changes/ that the project has no open change of (only
      the changes named, when you name some), and writes the marked tasks.md that
      Goalner returns into the folder, for you to commit.

        GOALNER_URL    Goalner's address: https://..., or http://localhost:<port>
                       for a Goalner on this machine
        GOALNER_TOKEN  a read-write personal API token, created in Goalner under
                       Settings, API tokens
        --project <id> the id of the project to sync into, needed when the token
                       reaches several projects (a personal token reaches all
                       of yours); without it, the token's one project
        --dry-run      list what would be imported and skipped, and change nothing
        --help         show this text
    TEXT
    USER_AGENT = "goalner-sync-specs".freeze
    TOKEN_HELP = "Create a read-write personal API token for the project in Goalner, under Settings, API tokens, " \
      "and set GOALNER_TOKEN to it.".freeze

    def initialize(argv, env: ENV, out: $stdout, err: $stderr, dir: Dir.pwd)
      @argv = argv.dup
      @env = env
      @out = out
      @err = err
      @dir = dir
    end

    def run
      dry_run = false
      project_id = nil
      names = OptionParser.new do |parser|
        parser.on("--dry-run") { dry_run = true }
        parser.on("-h", "--help") { return help }
        parser.on("--project ID") { |value| project_id = project_id(value) }
      end.parse(@argv)
      repository = Repository.find(@dir)
      raise Error, "No openspec/changes/ folder in #{@dir} or above it: run bin/sync-specs inside a project's repository.\n\n#{USAGE}" unless repository

      url = address(@env["GOALNER_URL"])
      token = @env["GOALNER_TOKEN"].to_s.strip
      raise Error, "GOALNER_TOKEN is not set. #{TOKEN_HELP}" if token.empty?

      folders = repository.select(names)
      Sync.new(api: GoalnerWorker::Api.new(url, user_agent: USER_AGENT), token:, url:, repository:, folders:, dry_run:, project_id:, out: @out).run
    rescue OptionParser::ParseError => error
      @err.puts "#{error.message}\n\n#{USAGE}"
      1
    rescue Error => error
      @err.puts error.message
      1
    end

    private
      def help
        @out.puts USAGE
        0
      end

      # The id --project gives (spec openspec-sync, "Run the command").
      def project_id(value)
        id = Integer(value, 10, exception: false)
        raise Error, "--project takes the project's id, a positive whole number, such as --project 4.\n\n#{USAGE}" unless id&.positive?

        id
      end

      # Goalner's address without a trailing slash (GoalnerWorker::Address).
      def address(value)
        GoalnerWorker::Address.check!(value)
      rescue GoalnerWorker::Address::Invalid => error
        raise Error, error.message
      end
  end
end
