require "ipaddr"
require "optparse"
require "uri"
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
      Usage: bin/sync-specs [<change>...] [--dry-run]

      Run it inside a project's repository. It imports into Goalner each change
      folder of openspec/changes/ that the project has no open change of (only
      the changes named, when you name some), and writes the marked tasks.md that
      Goalner returns into the folder, for you to commit.

        GOALNER_URL    Goalner's address: https://..., or http://localhost:<port>
                       for a Goalner on this machine
        GOALNER_TOKEN  a read-write personal API token for the project, created
                       in Goalner under Settings, API tokens
        --dry-run      list what would be imported and skipped, and change nothing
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
      names = OptionParser.new { |parser| parser.on("--dry-run") { dry_run = true } }.parse(@argv)
      repository = Repository.find(@dir)
      raise Error, "No openspec/changes/ folder in #{@dir} or above it: run bin/sync-specs inside a project's repository.\n\n#{USAGE}" unless repository

      url = address(@env["GOALNER_URL"])
      token = @env["GOALNER_TOKEN"].to_s.strip
      raise Error, "GOALNER_TOKEN is not set. #{TOKEN_HELP}" if token.empty?

      folders = repository.select(names)
      Sync.new(api: GoalnerWorker::Api.new(url, user_agent: USER_AGENT), token:, url:, repository:, folders:, dry_run:, out: @out).run
    rescue OptionParser::ParseError => error
      @err.puts "#{error.message}\n\n#{USAGE}"
      1
    rescue Error => error
      @err.puts error.message
      1
    end

    private
      # Goalner's address without a trailing slash: https://, or http:// to
      # this machine, so that the token never travels unencrypted to another
      # one. Names are compared as written, never resolved.
      def address(value)
        value = value.to_s.strip
        raise Error, "GOALNER_URL is not set: set it to Goalner's address, such as https://goalner.example.com, or http://localhost:3000 for a Goalner on this machine." if value.empty?

        uri = begin
          URI.parse(value)
        rescue URI::InvalidURIError
          nil
        end
        unless uri && %w[http https].include?(uri.scheme) && !uri.hostname.to_s.empty?
          raise Error, "GOALNER_URL must start with https://, or with http:// for a Goalner on this machine (localhost, 127.0.0.1 or ::1), such as https://goalner.example.com."
        end
        return value.chomp("/") if uri.scheme == "https" || local?(uri.hostname)

        raise Error, "GOALNER_URL reaches #{uri.hostname} over http://, so the token would travel unencrypted. A Goalner on another machine must be reached over https://; " \
          "http:// is only for localhost, 127.0.0.1 and ::1."
      end

      def local?(host)
        return true if host.casecmp?("localhost")

        IPAddr.new(host).loopback?
      rescue IPAddr::InvalidAddressError
        false
      end
  end
end
