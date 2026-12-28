require "test_helper"
require "support/gira_harness"

# bin/gira project init (spec gira-cli; easy-project-adding design.md,
# decision 6), run as a process against this test's application. two's
# tokens reach GOAL and SIDE.
class GiraProjectInitTest < ActiveSupport::TestCase
  include GiraHarness

  test "the harness runs bin/gira project init --help without the bundle" do
    status, out, err = gira("project", "init", "--help")

    assert_equal 0, status, err
    assert_match(/\AUsage: bin\/gira project init KEY/, out)
  end

  # Project init arguments

  test "default title: the folder's name" do
    _status, out, = gira("project", "init", "MNT", @folder)

    assert_includes out, "Project MNT \"mynewthing\" in #{@folder}."
  end

  test "given title: --title names the project" do
    _status, out, = gira("project", "init", "MNT", @folder, "--title", "My new thing")

    assert_includes out, "Project MNT \"My new thing\" in #{@folder}."
  end

  test "invalid short name: exit status 1 saying what a short name may contain, and nothing changed" do
    [ "mnt-1", "M", "MNT_1", "ABCDEFGHIJK" ].each do |key|
      status, _out, err = gira("project", "init", key, @folder)

      assert_equal 1, status, key
      assert_includes err, "#{key} is no short name: a short name has 2 to 10 uppercase Latin letters and digits, starting with a letter"
    end
    assert_not File.exist?(@folder)
  end

  test "no short name, or an argument too many: exit status 1 with the usage" do
    status, _out, err = gira("project", "init")
    assert_equal 1, status
    assert_match(/\AGive the project's short name/, err)

    status, _out, err = gira("project", "init", "MNT", @folder, "extra")
    assert_equal 1, status
    assert_match(/\AUnexpected argument "extra"/, err)
  end

  # Confirmation for the current folder

  test "confirmed: y at the terminal works on the current folder" do
    FileUtils.mkdir_p(@folder)

    _status, output = gira_on_terminal("project", "init", "MNT", answer: "y", dir: @folder)

    assert_includes output, "Init project MNT in #{@folder}? [y/N]"
    assert_includes output, "Project MNT \"mynewthing\" in #{@folder}."
  end

  test "confirmed in any letter case: YES goes on too" do
    FileUtils.mkdir_p(@folder)

    _status, output = gira_on_terminal("project", "init", "MNT", answer: "YES", dir: @folder)

    assert_includes output, "Project MNT \"mynewthing\" in #{@folder}."
  end

  test "declined: an empty answer ends with exit status 1 and changes nothing" do
    FileUtils.mkdir_p(@folder)

    [ "", "n", "yep" ].each do |answer|
      status, output = gira_on_terminal("project", "init", "MNT", answer:, dir: @folder)

      assert_equal 1, status, answer.inspect
      assert_includes output, "Not confirmed. Nothing was changed."
      assert_not_includes output, "Project MNT"
    end
    assert_empty Dir.children(@folder)
  end

  test "given a folder: no question" do
    _status, out, = gira("project", "init", "MNT", @folder)

    assert_not_includes out, "[y/N]"
  end

  test "from a script: without PATH or --yes, exit status 1 saying to give PATH or --yes" do
    FileUtils.mkdir_p(@folder)

    status, out, err = gira("project", "init", "MNT", dir: @folder, stdin_data: "y\n")

    assert_equal 1, status
    assert_includes err, "Give PATH, such as . for the current folder, or add --yes. Nothing was changed."
    assert_not_includes out, "Project MNT"
  end

  test "--yes: the current folder without a question" do
    FileUtils.mkdir_p(@folder)

    _status, out, = gira("project", "init", "MNT", "--yes", dir: @folder)

    assert_not_includes out, "[y/N]"
    assert_includes out, "Project MNT \"mynewthing\" in #{@folder}."
  end

  # Goalner address and token

  test "token missing: exit status 1 naming GOALNER_TOKEN and how to create one, and nothing changed" do
    status, _out, err = gira("project", "init", "MNT", @folder, token: nil)

    assert_equal 1, status
    assert_includes err, "GOALNER_TOKEN is not set. Create a read-write personal API token in Goalner, under Settings, API tokens"
    assert_not File.exist?(@folder)
  end

  test "address missing: exit status 1 naming GOALNER_URL, and nothing changed" do
    status, _out, err = gira("project", "init", "MNT", @folder, url: nil)

    assert_equal 1, status
    assert_match(/\AGOALNER_URL is not set/, err)
    assert_not File.exist?(@folder)
  end

  test "unencrypted address: exit status 1 saying a non-local Goalner needs https://, and nothing changed" do
    status, _out, err = gira("project", "init", "MNT", @folder, url: "http://192.168.1.20:3000")

    assert_equal 1, status
    assert_includes err, "A Goalner on another machine must be reached over https://"
    assert_not File.exist?(@folder)
  end

  test "rejected token: exit status 1 saying so, the token never printed, and nothing changed" do
    [ "glnr_two_goal_expired", "glnr_not_a_token" ].each do |token|
      status, out, err = gira("project", "init", "MNT", @folder, token:)

      assert_equal 1, status, token
      assert_includes err, "Goalner rejected GOALNER_TOKEN: it is unknown, expired or revoked."
      assert_not_includes out + err, token
    end
    assert_not File.exist?(@folder)
    assert_not Project.exists?(short_name: "MNT")
  end

  test "Goalner unreachable: exit status 1 saying so, and nothing changed" do
    status, _out, err = gira("project", "init", "MNT", @folder, url: unreachable_url)

    assert_equal 1, status
    assert_match(/cannot be reached/, err)
    assert_not File.exist?(@folder)
  end

  # Checks before changes

  # A repository at dir with one commit on branch.
  def make_repository(dir, branch: "main")
    FileUtils.mkdir_p(dir)
    git(dir, "init", "-q", "-b", branch)
    File.write(File.join(dir, "README.md"), "Hello\n")
    git(dir, "add", "README.md")
    git(dir, "commit", "-q", "-m", "First")
  end

  def assert_nothing_changed(err, commits: nil)
    assert_not Project.exists?(short_name: "MNT"), err
    assert_equal commits, commits(@folder), err if commits
    assert_not File.exist?(@folder), err unless commits
    assert_not File.exist?(runners_path), err
    assert_empty openspec_calls.grep(/\Ainit/), err
  end

  test "branch other than main: exit status 1 saying every change is cut from main and how to rename, and nothing changed" do
    make_repository(@folder, branch: "master")

    status, _out, err = gira("project", "init", "MNT", @folder)

    assert_equal 1, status
    assert_includes err, "has no main branch, and every change is cut from main. Rename its branch with: git branch -m master main"
    assert_nothing_changed(err, commits: [ "First" ])
  end

  test "folder inside another repository: exit status 1 naming that repository, and nothing changed" do
    outer = File.join(@tmp, "outer")
    make_repository(outer)
    inside = File.join(outer, "tmp", "new")

    status, _out, err = gira("project", "init", "MNT", inside)

    assert_equal 1, status
    assert_includes err, "#{inside} is inside the repository #{outer}."
    assert_not File.exist?(File.join(outer, "tmp"))
    assert_equal [ "First" ], commits(outer)
  end

  test "unknown agent: exit status 1 naming it and listing the agents one can see, and neither a commit nor a project" do
    create_agent(projects(:goal), name: "Fish")

    status, _out, err = gira("project", "init", "MNT", @folder, "--agent", "Pike")

    assert_equal 1, status
    assert_includes err, "You can see no agent Pike. The agents you can see:"
    assert_match(/^  \d+  Fish  \(GOAL\)$/, err)
    assert_nothing_changed(err)
  end

  test "agent name shared: exit status 1 listing both with their ids and projects, and nothing changed" do
    fish = create_agent(projects(:goal), name: "Fish")
    other = create_agent(projects(:side), name: "fish")

    status, _out, err = gira("project", "init", "MNT", @folder, "--agent", "FISH")

    assert_equal 1, status
    assert_includes err, "Several agents you can see are named FISH; name one by its id:"
    assert_includes err, "  #{fish.user_id}  Fish  (GOAL)"
    assert_includes err, "  #{other.user_id}  fish  (SIDE)"
    assert_nothing_changed(err)
  end

  test "several projects with the short name: exit status 1 listing them, and nothing changed" do
    2.times { |n| Project.create!(title: "Thing #{n}", short_name: "MNT", owner: users(:two)) }

    status, _out, err = gira("project", "init", "MNT", @folder)

    assert_equal 1, status
    assert_includes err, "Several of your projects have the short name MNT"
    assert_not File.exist?(@folder)
  end

  test "OpenSpec missing on another branch: exit status 1 saying to check out main, and nothing changed" do
    make_repository(@folder)
    git(@folder, "checkout", "-q", "-b", "feature")

    status, _out, err = gira("project", "init", "MNT", @folder)

    assert_equal 1, status
    assert_includes err, "main has no openspec/ folder, and feature is checked out in #{@folder}. Check out main and run this again"
    assert_nothing_changed(err, commits: [ "First" ])
  end

  test "no openspec command: exit status 1 saying how to install OpenSpec, and nothing changed" do
    status, _out, err = gira("project", "init", "MNT", @folder, openspec: false)

    assert_equal 1, status
    assert_includes err, "The openspec command is not installed. Install OpenSpec with: npm install -g @fission-ai/openspec"
    assert_nothing_changed(err)
  end

  test "short name taken by another clone: exit status 1 naming its folder, and nothing changed" do
    register_runner(clones: { "MNT" => File.join(@tmp, "other") })

    status, _out, err = gira("project", "init", "MNT", @folder)

    assert_equal 1, status
    assert_includes err, "The runner \"laptop\" already has the clone MNT at #{File.join(@tmp, 'other')}."
    assert_equal({ "MNT" => File.join(@tmp, "other") }, runner.clones)
    assert_not File.exist?(@folder)
    assert_not Project.exists?(short_name: "MNT")
  end

  test "unreadable runner configuration: exit status 1 saying so, and nothing changed" do
    register_runner
    File.chmod(0o644, runners_path)

    status, _out, err = gira("project", "init", "MNT", @folder)

    assert_equal 1, status
    assert_match(/The runner configuration cannot be read: .*chmod 600/, err)
    assert_not File.exist?(@folder)
  end

  # Prepare the repository

  # A repository at dir whose main already has openspec/.
  def make_openspec_repository(dir)
    make_repository(dir)
    FileUtils.mkdir_p(File.join(dir, "openspec"))
    File.write(File.join(dir, "openspec", "config.yaml"), "schema: spec-driven\n")
    git(dir, "add", "openspec")
    git(dir, "commit", "-q", "-m", "OpenSpec")
  end

  test "new folder: created as a git repository whose main has a first commit" do
    _status, out, err = gira("project", "init", "MNT", @folder)

    assert_includes out, "Repository: created the folder, initialized git on main, made a first, empty commit on main.", err
    assert_equal "Initial commit", commits(@folder, "main").last
    assert_equal "main", git(@folder, "symbolic-ref", "--short", "HEAD").strip
  end

  test "existing repository: no commit is added for it" do
    make_openspec_repository(@folder)

    _status, out, err = gira("project", "init", "MNT", @folder)

    assert_includes out, "Repository: already a git repository with commits on main.", err
    assert_equal [ "OpenSpec", "First" ], commits(@folder)
  end

  test "repository without a commit: its first commit goes to main, and what was staged stays staged" do
    FileUtils.mkdir_p(@folder)
    git(@folder, "init", "-q", "-b", "master")
    File.write(File.join(@folder, "app.rb"), "puts 1\n")
    git(@folder, "add", "app.rb")

    _status, out, err = gira("project", "init", "MNT", @folder)

    assert_includes out, "Repository: made a first, empty commit on main.", err
    assert_equal "Initial commit", commits(@folder, "main").last
    assert_equal "main", git(@folder, "symbolic-ref", "--short", "HEAD").strip
    assert_includes git(@folder, "status", "--porcelain"), "A  app.rb"
    assert_empty git(@folder, "ls-tree", "-r", "--name-only", "main^{tree}").lines.grep(/app\.rb/)
  end

  # Set up OpenSpec

  def files_of(dir, ref) = git(dir, "show", "--name-only", "--format=", ref).lines.map(&:chomp).reject(&:empty?).sort

  test "new repository: one commit on main holding the openspec/ and .claude/ files openspec init created" do
    _status, out, err = gira("project", "init", "MNT", @folder)

    assert_includes out, "OpenSpec: set up, and committed to main (2 files).", err
    assert_equal [ "Set up OpenSpec", "Initial commit" ], commits(@folder, "main")
    assert_equal [ ".claude/skills/openspec-propose/SKILL.md", "openspec/config.yaml" ], files_of(@folder, "main")
    assert_includes openspec_calls, "init --tools claude --scope project ."
    assert_empty git(@folder, "status", "--porcelain")
  end

  test "work in progress kept out: only the files openspec init created are committed, and the person's changes stay" do
    make_repository(@folder)
    File.write(File.join(@folder, "README.md"), "Changed\n")
    File.write(File.join(@folder, "app.rb"), "puts 1\n")
    git(@folder, "add", "app.rb")

    _status, out, err = gira("project", "init", "MNT", @folder)

    assert_includes out, "OpenSpec: set up, and committed to main (2 files).", err
    assert_equal [ ".claude/skills/openspec-propose/SKILL.md", "openspec/config.yaml" ], files_of(@folder, "main")
    status = git(@folder, "status", "--porcelain")
    assert_includes status, " M README.md"
    assert_includes status, "A  app.rb"
  end

  test "a file openspec init changed that already had changes stays uncommitted, and is named" do
    make_repository(@folder)
    FileUtils.mkdir_p(File.join(@folder, "openspec"))
    File.write(File.join(@folder, "openspec", "config.yaml"), "mine\n")

    _status, out, err = gira("project", "init", "MNT", @folder)

    assert_includes out, "OpenSpec: set up, and committed to main (1 file).", err
    assert_includes out, "OpenSpec: left uncommitted, as they had changes before: openspec/config.yaml."
    assert_equal [ ".claude/skills/openspec-propose/SKILL.md" ], files_of(@folder, "main")
  end

  test "OpenSpec already set up: openspec init does not run and no commit is added" do
    make_openspec_repository(@folder)

    _status, out, err = gira("project", "init", "MNT", @folder)

    assert_includes out, "OpenSpec: already on main.", err
    assert_empty openspec_calls.grep(/\Ainit/)
    assert_equal [ "OpenSpec", "First" ], commits(@folder)
  end

  # Create or reuse the project

  test "new project: created with the folder's name, owned by the person, and its address printed" do
    _status, out, err = gira("project", "init", "MNT", @folder)

    project = Project.find_by!(short_name: "MNT")
    assert_equal [ "mynewthing", users(:two), [ users(:two) ] ], [ project.title, project.owner, project.members.to_a ], err
    assert_includes out, "Project MNT: created: #{goalner_url}/app/projects/#{project.id}"
  end

  test "given title: the project is created with it" do
    gira("project", "init", "MNT", @folder, "--title", "My new thing")

    assert_equal "My new thing", Project.find_by!(short_name: "MNT").title
  end

  test "existing project: none created, the command says it reuses MNT" do
    project = Project.create!(title: "Old", short_name: "MNT", owner: users(:one))
    project.memberships.create!(user: users(:two))

    assert_no_difference -> { Project.count } do
      _status, out, err = gira("project", "init", "MNT", @folder)
      assert_includes out, "Project MNT: already yours, reused: #{goalner_url}/app/projects/#{project.id}", err
    end
  end

  test "read-only token: exit status 1 saying a read-write token is needed, and the repository steps stay done" do
    status, _out, err = gira("project", "init", "MNT", @folder, token: "glnr_two_goal_read")

    assert_equal 1, status
    assert_includes err, "Project MNT: GOALNER_TOKEN is read-only, and this needs a read-write token."
    assert_not Project.exists?(short_name: "MNT")
    assert_equal [ "Set up OpenSpec", "Initial commit" ], commits(@folder, "main")
  end

  # Add agents to the project

  test "agent added: --agent names it in any letter case, and it becomes a member" do
    fish = create_agent(projects(:goal), name: "Fish")

    _status, out, err = gira("project", "init", "MNT", @folder, "--agent", "fish")

    assert_includes out, "Agent Fish: added to MNT.", err
    assert Project.find_by!(short_name: "MNT").member?(fish.user)
  end

  test "agents by id, and one already a member: added once, the member reported as such" do
    fish = create_agent(projects(:goal), name: "Fish")
    owl = create_agent(projects(:side), name: "Owl")
    project = Project.create!(title: "Old", short_name: "MNT", owner: users(:two))
    project.memberships.create!(user: owl.user)

    _status, out, err = gira("project", "init", "MNT", @folder, "--agent", fish.user_id.to_s, "--agent", "Owl", "--agent", "Fish")

    assert_includes out, "Agent Fish: added to MNT.", err
    assert_includes out, "Agent Owl: already a member of MNT."
    assert_equal 1, out.scan("Agent Fish:").size
    assert project.member?(fish.user)
  end

  test "no agent named: none is added, and the command says how to add one" do
    _status, out, err = gira("project", "init", "MNT", @folder)

    assert_includes out, "Agents: none named. Add one with --agent <name> when you run this again.", err
    assert_equal [ users(:two) ], Project.find_by!(short_name: "MNT").members.to_a
  end

  # Register the clone

  test "runner present: the clone is added, the other clones and the file's permissions kept" do
    register_runner(clones: { "TEST" => File.join(@tmp, "goalner") })

    status, out, err = gira("project", "init", "MNT", @folder)

    assert_equal 0, status, err
    assert_includes out, "Clone: MNT registered at #{@folder} for the runner \"laptop\"."
    assert_equal({ "TEST" => File.join(@tmp, "goalner"), "MNT" => @folder }, runner.clones)
    assert_equal 0o600, File.stat(runners_path).mode & 0o777
  end

  test "no runner: the configuration is unchanged, and the register command is printed" do
    register_runner(url: "https://goalner.example.com")
    before = File.read(runners_path)

    status, out, err = gira("project", "init", "MNT", @folder)

    assert_equal 0, status, err
    assert_equal before, File.read(runners_path)
    assert_includes out, "Clone: this machine has no runner for #{goalner_url}."
    assert_includes out, "  #{GiraHarness::WORKER} register --url #{goalner_url} --token <runner secret> --clone MNT=#{@folder}"
  end

  # Report and next steps, and running again

  test "next steps: the command that starts each agent, the restart reminder, and exit status 0" do
    create_agent(projects(:goal), name: "Fish")
    register_runner

    status, out, err = gira("project", "init", "MNT", @folder, "--agent", "Fish")

    assert_equal 0, status, err
    assert_includes out, "Next: start the agents on this machine:\n  #{GiraHarness::WORKER} Fish\n"
    assert_includes out, "A worker of Fish that is already running must be restarted to see MNT."
  end

  test "next steps with several runners: the start command names the address" do
    create_agent(projects(:goal), name: "Fish")
    register_runner(url: "https://goalner.example.com", name: "hosted")
    register_runner

    _status, out, err = gira("project", "init", "MNT", @folder, "--agent", "Fish")

    assert_includes out, "  #{GiraHarness::WORKER} Fish --url #{goalner_url}\n", err
  end

  test "run twice: the second run reports every step as already done, changes nothing, and ends with exit status 0" do
    fish = create_agent(projects(:goal), name: "Fish")
    register_runner
    gira("project", "init", "MNT", @folder, "--agent", "Fish")
    commits = commits(@folder)
    clones = runner.clones

    status, out, err = gira("project", "init", "MNT", @folder, "--agent", "Fish")

    assert_equal 0, status, err
    project = Project.find_by!(short_name: "MNT")
    [ "Repository: already a git repository with commits on main.", "OpenSpec: already on main.",
      "Project MNT: already yours, reused: #{goalner_url}/app/projects/#{project.id}", "Agent Fish: already a member of MNT.",
      "Clone: MNT is already registered at #{@folder} for the runner \"laptop\"." ].each { |line| assert_includes out, line }
    assert_equal commits, commits(@folder)
    assert_equal clones, runner.clones
    assert_equal 1, Project.where(short_name: "MNT").count
    assert_equal 1, project.memberships.where(user: fish.user).count
  end

  test "Goalner down halfway: the first run names the step and the reason, and the second creates the project without a commit" do
    halfway = HalfwayGoalner.new

    status, _out, err = gira("project", "init", "MNT", @folder, url: halfway.url)

    assert_equal 1, status
    assert_match(/\AProject MNT: Goalner at #{Regexp.escape(halfway.url)} cannot be reached/, err)
    commits = commits(@folder)
    assert_equal [ "Set up OpenSpec", "Initial commit" ], commits

    status, out, err = gira("project", "init", "MNT", @folder)

    assert_equal 0, status, err
    assert_includes out, "Project MNT: created:"
    assert_equal commits, commits(@folder)
  ensure
    halfway&.stop
  end

  # A Goalner that answers the checks of project init, and drops the
  # connection when the project is to be created.
  class HalfwayGoalner
    ANSWERS = { "GET /api/me" => {}, "GET /api/projects" => [] }.freeze

    def initialize
      @server = TCPServer.new("127.0.0.1", 0)
      @thread = Thread.new { loop { Thread.new(@server.accept) { |client| serve(client) } } }
    end

    def url = "http://127.0.0.1:#{@server.addr[1]}"

    def stop
      @thread.kill
      @server.close
    end

    private
      def serve(client)
        method, target = client.gets.to_s.split(" ")
        nil while (line = client.gets) && line != "\r\n"
        answer = ANSWERS["#{method} #{target}"]
        return unless answer

        body = JSON.generate(answer)
        client.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
      ensure
        client.close
      end
  end
end
