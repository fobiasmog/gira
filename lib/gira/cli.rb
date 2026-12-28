require_relative "error"
require_relative "project/init"

module Gira
  # bin/gira's command line (spec gira-cli, "Command groups" and "Unknown
  # groups, commands and options"; easy-project-adding design.md, decision
  # 4): `bin/gira <group> <command> [arguments]`. A group is a table of
  # commands, each a class with a SUMMARY, a USAGE and #run, built with the
  # command's arguments and the process's surroundings, so that tests run it
  # in the process or as one. Groups such as `runner` or `worker` join the
  # table later.
  class Cli
    GROUPS = {
      "project" => { "init" => Project::Init }
    }.freeze
    HELP = %w[help --help -h].freeze

    def initialize(argv, env: ENV, stdin: $stdin, out: $stdout, err: $stderr, dir: Dir.pwd)
      @argv = argv.dup
      @surroundings = { env:, stdin:, out:, err:, dir: }
      @out = out
      @err = err
    end

    def run
      group_name, command_name, *arguments = @argv
      return show(listing) if group_name.nil? || HELP.include?(group_name)
      raise Error, "Unknown option #{group_name}.\n\n#{listing}" if group_name.start_with?("-")

      commands = GROUPS[group_name] or raise Error, "Unknown group #{group_name.inspect}.\n\n#{listing}"
      return show(group_listing(group_name)) if command_name.nil? || HELP.include?(command_name)

      command = commands[command_name] or raise Error, "Unknown command #{command_name.inspect} of #{group_name}.\n\n#{group_listing(group_name)}"
      command.new(arguments, **@surroundings).run
    rescue Error => error
      @err.puts error.message
      1
    end

    private
      def show(text)
        @out.puts text
        0
      end

      def listing
        lines = GROUPS.flat_map { |group, commands| commands.map { |name, command| [ "#{group} #{name}", command::SUMMARY ] } }
        <<~TEXT
          Usage: bin/gira <group> <command> [arguments]

          Commands:
          #{table(lines)}
          Run bin/gira <group> <command> --help for a command's usage.
        TEXT
      end

      def group_listing(group)
        lines = GROUPS.fetch(group).map { |name, command| [ name, command::SUMMARY ] }
        <<~TEXT
          Usage: bin/gira #{group} <command> [arguments]

          Commands:
          #{table(lines)}
          Run bin/gira #{group} <command> --help for a command's usage.
        TEXT
      end

      def table(lines)
        width = lines.map { |name, _| name.size }.max
        lines.map { |name, summary| "  #{name.ljust(width)}  #{summary}\n" }.join
      end
  end
end
