require "test_helper"

# bin/gira's command groups (spec gira-cli, "Command groups", "Unknown groups,
# commands and options" and "Runs from any folder"; easy-project-adding
# design.md, decision 4), run as a process without the app's bundle.
class GiraCliTest < ActiveSupport::TestCase
  GIRA = Rails.root.join("bin/gira").to_s

  # [exit status, standard output, standard error], from an empty folder.
  def gira(*args)
    Dir.mktmpdir("gira") do |dir|
      env = { "GOALNER_URL" => nil, "GOALNER_TOKEN" => nil }
      out, err, status = Bundler.with_unbundled_env { Open3.capture3(env, GIRA, *args, chdir: dir) }
      [ status.exitstatus, out, err ]
    end
  end

  test "listing: bin/gira, help and --help list the group project with its command init" do
    [ [], [ "help" ], [ "--help" ] ].each do |args|
      status, out, = gira(*args)

      assert_equal 0, status, args.inspect
      assert_match(/^Usage: bin\/gira <group> <command> \[arguments\]$/, out)
      assert_match(/^  project init  Prepare a repository and its Goalner project for agents$/, out)
    end
  end

  test "group without a command: bin/gira project lists init with a one-line description" do
    status, out, = gira("project")

    assert_equal 0, status
    assert_match(/^Usage: bin\/gira project <command> \[arguments\]$/, out)
    assert_match(/^  init  Prepare a repository and its Goalner project for agents$/, out)
  end

  test "command usage: bin/gira project init --help shows the usage with its options" do
    status, out, = gira("project", "init", "--help")

    assert_equal 0, status
    assert_match(/\AUsage: bin\/gira project init KEY \[PATH\] \[--title <title>\] \[--agent <name or id>\]\.\.\. \[--yes\]$/, out)
    %w[--title --agent --yes GOALNER_URL GOALNER_TOKEN].each { |option| assert_includes out, option }
  end

  test "unknown group: exit status 1, naming it and listing the group project" do
    status, out, err = gira("projects", "init", "MNT")

    assert_equal 1, status
    assert_empty out
    assert_match(/\AUnknown group "projects"\./, err)
    assert_match(/^  project init /, err)
  end

  test "unknown command: exit status 1, naming it and listing init" do
    status, _out, err = gira("project", "add", "MNT")

    assert_equal 1, status
    assert_match(/\AUnknown command "add" of project\./, err)
    assert_match(/^  init  /, err)
  end

  test "unknown option: exit status 1, naming it, with the tool's or the command's usage" do
    status, _out, err = gira("--version")
    assert_equal 1, status
    assert_match(/\AUnknown option --version\./, err)
    assert_match(/^  project init /, err)

    status, _out, err = gira("project", "init", "MNT", "--force")
    assert_equal 1, status
    assert_match(/\Ainvalid option: --force$/, err)
    assert_match(/^Usage: bin\/gira project init KEY/, err)
  end
end
