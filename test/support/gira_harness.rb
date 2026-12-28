require "open3"
require "pty"
require_relative "../../lib/goalner_worker/config"

# For tests of bin/gira (spec gira-cli), run as a process without the app's
# bundle: a temporary folder with a private XDG_CONFIG_HOME for the runner
# configuration, a stub `openspec` on PATH, git without the user's own
# configuration, and the test application served over HTTP. two's tokens
# reach GOAL and SIDE.
module GiraHarness
  GIRA = Rails.root.join("bin/gira").to_s
  WORKER = Rails.root.join("bin/goalner-worker").to_s
  GIT_ENV = {
    "GIT_AUTHOR_NAME" => "Test", "GIT_AUTHOR_EMAIL" => "test@example.com", "GIT_COMMITTER_NAME" => "Test",
    "GIT_COMMITTER_EMAIL" => "test@example.com", "GIT_CONFIG_GLOBAL" => File::NULL, "GIT_CONFIG_NOSYSTEM" => "1"
  }.freeze
  # What `openspec init --tools claude --scope project <path>` writes, in
  # short: a file under openspec/ and one under .claude/. Every call is
  # logged.
  OPENSPEC = <<~SH.freeze
    #!/bin/sh
    echo "$*" >> "$GIRA_TEST_OPENSPEC_LOG"
    case "$1" in
      --version) echo 2.3.0 ;;
      init)
        for dir in "$@"; do :; done
        mkdir -p "$dir/openspec/specs" "$dir/.claude/skills/openspec-propose"
        printf 'schema: spec-driven\\n' > "$dir/openspec/config.yaml"
        printf '# Propose\\n' > "$dir/.claude/skills/openspec-propose/SKILL.md"
        ;;
    esac
  SH

  def self.included(base)
    base.setup do
      @tmp = File.realpath(Dir.mktmpdir("gira"))
      @config_home = File.join(@tmp, "config")
      @stub_bin = File.join(@tmp, "bin")
      @openspec_log = File.join(@tmp, "openspec.log")
      @folder = File.join(@tmp, "mynewthing")
      FileUtils.mkdir_p(@stub_bin)
      File.write(File.join(@stub_bin, "openspec"), OPENSPEC)
      File.chmod(0o755, File.join(@stub_bin, "openspec"))
    end

    base.teardown do
      FileUtils.rm_rf(@tmp)
    end
  end

  # The application, served over HTTP on 127.0.0.1.
  def goalner_url
    @goalner_url ||= begin
      Capybara.server = :puma, { Silent: true }
      server = Capybara::Server.new(Rails.application).boot
      "http://#{server.host}:#{server.port}"
    end
  end

  # An address where nothing answers.
  def unreachable_url
    server = TCPServer.new("127.0.0.1", 0)
    port = server.addr[1]
    server.close
    "http://127.0.0.1:#{port}"
  end

  # The process's environment. A nil token or url leaves the variable unset;
  # openspec: false leaves the openspec command out of PATH.
  def gira_env(token:, url:, openspec:)
    tools = [ File.dirname(RbConfig.ruby), "/usr/bin", "/bin" ]
    tools.unshift(@stub_bin) if openspec
    { "GOALNER_URL" => url, "GOALNER_TOKEN" => token, "XDG_CONFIG_HOME" => @config_home, "PATH" => tools.join(File::PATH_SEPARATOR),
      "GIRA_TEST_OPENSPEC_LOG" => @openspec_log }.merge(GIT_ENV)
  end

  # Runs bin/gira to its end, its input a pipe that gives stdin_data:
  # [exit status, standard output, standard error].
  def gira(*args, token: "glnr_two_goal_read_write", url: goalner_url, dir: @tmp, stdin_data: "", openspec: true)
    env = gira_env(token:, url:, openspec:)
    out, err, status = Bundler.with_unbundled_env { Open3.capture3(env, GIRA, *args, chdir: dir, stdin_data:) }
    [ status.exitstatus, out, err ]
  end

  # Runs bin/gira on a terminal, typing answer once it asks "[y/N]":
  # [exit status, everything the terminal showed].
  def gira_on_terminal(*args, answer:, token: "glnr_two_goal_read_write", url: goalner_url, dir: @tmp)
    env = gira_env(token:, url:, openspec: true)
    result = nil
    Bundler.with_unbundled_env do
      PTY.spawn(env, GIRA, *args, chdir: dir) do |reader, writer, pid|
        output = read_terminal(reader, until_text: "[y/N]")
        writer.puts(answer)
        output << read_terminal(reader)
        Process.wait(pid)
        result = [ $?.exitstatus, output.delete("\r") ]
      end
    end
    result
  end

  def read_terminal(reader, until_text: nil, timeout: 30)
    output = +""
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    loop do
      break if until_text && output.include?(until_text)

      remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
      flunk "the terminal showed no #{until_text.inspect} in time: #{output}" if remaining <= 0 && until_text
      break if remaining <= 0 || !reader.wait_readable(remaining)

      output << reader.readpartial(4096)
    end
    output
  rescue EOFError, Errno::EIO
    output
  end

  # Runs git in dir, as a stand-in committer.
  def git(dir, *args)
    output, status = Open3.capture2e(GIT_ENV, "git", "-C", dir, *args)
    assert status.success?, "git #{args.join(' ')}: #{output}"
    output
  end

  # The subjects of the commits of ref, newest first; of every branch by default.
  def commits(dir, ref = "--all") = git(dir, "log", "--format=%s", ref).lines.map(&:chomp)

  def runners_path = File.join(@config_home, "goalner", "runners.yml")

  # Registers a runner for url, as bin/goalner-worker register does.
  def register_runner(url: goalner_url, clones: {}, name: "laptop")
    config = GoalnerWorker::Config.load(runners_path)
    config.put(GoalnerWorker::Runner.new(url:, secret: "glnr_runner_#{'x' * 40}", name:, workspaces: File.join(@tmp, "workspaces"), clones:))
    config.write
  end

  def runner(url: goalner_url) = GoalnerWorker::Config.load(runners_path).find(url)

  def openspec_calls = File.exist?(@openspec_log) ? File.readlines(@openspec_log, chomp: true) : []
end
