require "capybara"
require "fileutils"
require "json"
require "open3"
require "socket"
require "tmpdir"

# Runs bin/sync-specs as people do, in a process of its own and without the
# app's bundle, in a temporary working copy (spec openspec-sync;
# check-and-sync-for-specs-in-repo design.md, decision 9). It talks to this
# test's application served by Puma, as test/mcp/http_transport_test.rb does,
# or to a ScriptedGoalner for answers the application does not give on
# demand: an unreachable Goalner, a server error, a rate limit.
module SyncSpecsHarness
  SYNC = Rails.root.join("bin/sync-specs").to_s
  TASKS = <<~MARKDOWN.freeze
    # Tasks

    ## 1. Model

    - [ ] 1.1 Add the table
    - [ ] 1.2 Add the model
  MARKDOWN

  def self.included(base)
    base.setup do
      # A personal token reaches every project of its owner (spec api-tokens,
      # "Token reach"): SIDE is archived so that two's tokens reach GOAL alone.
      projects(:side).archive!
      @tmp = File.realpath(Dir.mktmpdir("sync-specs"))
      @repo = File.join(@tmp, "repo")
      FileUtils.mkdir_p(File.join(@repo, "openspec", "changes", "archive"))
    end

    base.teardown do
      @scripted&.stop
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

  def changes_dir = File.join(@repo, "openspec", "changes")

  # Writes a change folder of the working copy: each file by its path in
  # the folder.
  def write_change(name, files = { "proposal.md" => "# Proposal\n\nWhy.\n", "tasks.md" => TASKS })
    files.each do |path, text|
      full = File.join(changes_dir, name, path)
      FileUtils.mkdir_p(File.dirname(full))
      File.binwrite(full, text)
    end
  end

  def change_file(name, path) = File.binread(File.join(changes_dir, name, path))

  # Every file under openspec/changes/ with its bytes, to show that a run
  # wrote nothing.
  def change_files
    Dir.glob("**/*", File::FNM_DOTMATCH, base: changes_dir).sort.filter_map do |path|
      full = File.join(changes_dir, path)
      [ path, File.binread(full) ] if File.file?(full)
    end
  end

  # Runs git in the working copy, as a stand-in committer.
  def git(*args)
    env = { "GIT_AUTHOR_NAME" => "Test", "GIT_AUTHOR_EMAIL" => "test@example.com", "GIT_COMMITTER_NAME" => "Test",
      "GIT_COMMITTER_EMAIL" => "test@example.com", "GIT_CONFIG_GLOBAL" => File::NULL }
    output, status = Open3.capture2e(env, "git", "-C", @repo, *args)
    assert status.success?, "git #{args.join(' ')}: #{output}"
    output
  end

  # Runs bin/sync-specs to its end: [exit status, output]. A nil token or
  # url leaves the variable unset.
  def sync(*args, token: "glnr_two_goal_read_write", url: goalner_url, dir: @repo)
    env = { "GOALNER_URL" => url, "GOALNER_TOKEN" => token }
    output, status = Bundler.with_unbundled_env { Open3.capture2e(env, SYNC, *args, chdir: dir) }
    [ status.exitstatus, output ]
  end

  # The output's line for each folder, without the header and the summary.
  def folder_lines(output) = output.lines.grep(/\A\S+: (imported|skipped|refused|failed|would import)\b/)

  def goal = projects(:goal)

  def open_change(name) = goal.project_changes.kept.find_by(name:)

  # A Goalner that answers the project list and the open changes, and each
  # import with the next of #imports: [status, body], or :close to drop the
  # connection without an answer. Requests are recorded.
  class ScriptedGoalner
    attr_accessor :projects, :changes, :imports
    attr_reader :requests

    def initialize(projects: [ { "id" => 1, "short_name" => "TEST" } ], changes: [], imports: [])
      @projects, @changes, @imports = projects, changes, imports
      @requests = []
      @server = TCPServer.new("127.0.0.1", 0)
      @thread = Thread.new { loop { Thread.new(@server.accept) { |client| serve(client) } } }
    end

    def url = "http://127.0.0.1:#{@server.addr[1]}"

    def stop
      @thread.kill
      @server.close
    end

    # An import's answer, as Goalner gives it.
    def self.imported(id, tasks_text, cards: 1)
      [ 201, { "id" => id, "tasks_text" => tasks_text, "cards" => Array.new(cards) { |index| { "id" => index } } } ]
    end

    private
      def serve(client)
        method, target = client.gets.to_s.split(" ")
        length = 0
        while (line = client.gets) && line != "\r\n"
          name, value = line.split(":", 2)
          length = value.to_i if name.casecmp?("content-length")
        end
        body = length.positive? ? JSON.parse(client.read(length)) : nil
        @requests << { method:, path: target, body: }
        answer = case [ method, target ]
        in [ "GET", "/api/projects" ] then [ 200, projects ]
        in [ "GET", %r{\A/api/projects/\d+/changes\z} ] then [ 200, changes ]
        in [ "POST", _ ] then imports.shift || [ 500, {} ]
        else [ 404, {} ]
        end
        return if answer == :close

        text = JSON.generate(answer[1])
        client.write("HTTP/1.1 #{answer[0]} X\r\nContent-Type: application/json\r\nContent-Length: #{text.bytesize}\r\nConnection: close\r\n\r\n#{text}")
      rescue IOError, SystemCallError
        nil
      ensure
        client.close
      end
  end

  def scripted(**options) = @scripted = ScriptedGoalner.new(**options)
end
