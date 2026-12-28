require "test_helper"
require "support/sync_specs_harness"

# bin/sync-specs (spec openspec-sync; check-and-sync-for-specs-in-repo
# design.md), run as a process in a temporary working copy against this
# test's application, or against a ScriptedGoalner. two's tokens reach GOAL.
class SyncSpecsTest < ActiveSupport::TestCase
  include SyncSpecsHarness

  # Run the command

  test "unknown option: exit status 1 with the usage, and no request" do
    goalner = scripted
    write_change("export-csv")

    status, output = sync("--force", url: goalner.url)

    assert_equal 1, status
    assert_match(/invalid option: --force/, output)
    assert_match(/Usage: bin\/sync-specs/, output)
    assert_empty goalner.requests
  end

  test "--help: the usage with --project, exit status 0, and no request" do
    goalner = scripted

    status, output = sync("--help", url: goalner.url)

    assert_equal 0, status
    assert_match(/\AUsage: bin\/sync-specs \[<change>\.\.\.\] \[--project <id>\] \[--dry-run\]$/, output)
    assert_empty goalner.requests
  end

  test "run inside a repository: the nearest openspec/changes/ at or above the current directory is used" do
    write_change("export-csv")
    nested = File.join(@repo, "app", "models")
    FileUtils.mkdir_p(nested)

    status, output = sync("--dry-run", dir: nested)

    assert_equal 0, status, output
    assert_includes output, "Syncing the changes of #{changes_dir} into GOAL"
    assert_match(/^export-csv: would import proposal\.md, tasks\.md$/, output)
  end

  test "uncommitted change: a folder never committed is taken as it is on disk" do
    git("init", "-q", "-b", "main")
    write_change("add-labels")
    git("add", ".")
    git("commit", "-q", "-m", "First")
    write_change("export-csv", { "proposal.md" => "# Not committed\n" })

    status, output = sync("--dry-run")

    assert_equal 0, status, output
    assert_match(/^add-labels: would import proposal\.md, tasks\.md$/, output)
    assert_match(/^export-csv: would import proposal\.md$/, output)
  end

  test "every folder: change folders in name order, without archive, dot folders or files" do
    write_change("export-csv", { "proposal.md" => "x", "design.md" => "x", "tasks.md" => TASKS,
      "specs/identity/user-auth/spec.md" => "x", "specs/export/spec.md" => "x", "notes.txt" => "x" })
    write_change("add-labels")
    write_change("archive/2026-11-01-old-change")
    write_change(".drafts")
    File.write(File.join(changes_dir, "README.md"), "x")

    status, output = sync("--dry-run")

    assert_equal 0, status, output
    assert_equal [ "add-labels: would import proposal.md, tasks.md\n",
      "export-csv: would import proposal.md, design.md, specs/export/spec.md, specs/identity/user-auth/spec.md, tasks.md\n" ], folder_lines(output)
  end

  test "no OpenSpec folder: exit status 1 saying so, with the usage, and no request" do
    goalner = scripted

    status, output = sync(url: goalner.url, dir: @tmp)

    assert_equal 1, status
    assert_match(/No openspec\/changes\/ folder in #{Regexp.escape(@tmp)} or above it/, output)
    assert_match(/Usage: bin\/sync-specs/, output)
    assert_empty goalner.requests
  end

  # Change folders

  test "named folder: only that folder is taken, once however often named" do
    write_change("add-labels")
    write_change("export-csv")

    status, output = sync("export-csv", "--dry-run", "export-csv")

    assert_equal 0, status, output
    assert_equal [ "export-csv: would import proposal.md, tasks.md\n" ], folder_lines(output)
  end

  test "unknown name: exit status 1 naming it and listing the folders, and nothing imported or sent" do
    goalner = scripted
    write_change("add-labels")
    write_change("export-csv")

    status, output = sync("export-csv", "no-such-change", url: goalner.url)

    assert_equal 1, status
    assert_match(/No change folder named no-such-change in #{Regexp.escape(changes_dir)}\. The change folders of openspec\/changes\/ are: add-labels, export-csv\./, output)
    assert_empty goalner.requests
    assert_equal TASKS, change_file("export-csv", "tasks.md")
  end

  test "archive is no change folder" do
    write_change("export-csv")
    write_change("archive/2026-11-01-old-change")

    status, output = sync("archive")

    assert_equal 1, status
    assert_match(/No change folder named archive/, output)
  end

  # Files that cannot be sent

  test "not UTF-8: refused naming the file, nothing sent for it, and the command goes on" do
    goalner = scripted(imports: [ ScriptedGoalner.imported(7, TASKS) ])
    write_change("add-labels")
    write_change("export-csv", { "proposal.md" => "x", "design.md" => "caf\xE9\n".b, "tasks.md" => TASKS })

    status, output = sync(url: goalner.url)

    assert_equal 1, status
    assert_match(/^export-csv: refused, design\.md is not valid UTF-8 text\.$/, output)
    assert_match(/^add-labels: imported with 1 card/, output)
    assert_equal [ "add-labels" ], goalner.requests.select { |request| request[:method] == "POST" }.map { |request| request[:body]["name"] }
  end

  test "no OpenSpec files: skipped with a message, and nothing sent for it" do
    goalner = scripted
    write_change("notes", { "README.txt" => "Ideas.\n" })

    status, output = sync(url: goalner.url)

    assert_equal 0, status, output
    assert_match(/^notes: skipped, it holds no OpenSpec file \(proposal\.md, design\.md, tasks\.md or specs\/<capability>\/spec\.md\)\.$/, output)
    assert_empty goalner.requests.select { |request| request[:method] == "POST" }
  end

  # Goalner address and token

  test "token missing: exit status 1 naming GOALNER_TOKEN and how to create one, and no request" do
    goalner = scripted
    write_change("export-csv")

    status, output = sync(token: nil, url: goalner.url)

    assert_equal 1, status
    assert_match(/GOALNER_TOKEN is not set/, output)
    assert_match(/read-write personal API token .* Settings, API tokens/, output)
    assert_empty goalner.requests
  end

  test "address missing: exit status 1 naming GOALNER_URL" do
    write_change("export-csv")

    status, output = sync(url: nil)

    assert_equal 1, status
    assert_match(/GOALNER_URL is not set/, output)
  end

  test "the token never appears in the output" do
    write_change("export-csv")
    write_change("Add_Labels")

    _, dry_run = sync("--dry-run")
    _, output = sync
    _, rejected = sync(token: "glnr_not_a_token")
    write_change("fix-login")
    _, read_only = sync(token: "glnr_two_goal_read")

    assert_match(/^export-csv: imported/, output)
    assert_match(/^Add_Labels: refused by Goalner/, output)
    assert_not_includes dry_run, "glnr_two_goal_read_write"
    assert_not_includes output, "glnr_two_goal_read_write"
    assert_not_includes rejected, "glnr_not_a_token"
    assert_not_includes read_only, "glnr_two_goal_read"
  end

  # Only encrypted or local addresses

  test "unencrypted address: exit status 1 asking for https://" do
    write_change("export-csv")

    status, output = sync(url: "http://goalner.example.com")

    assert_equal 1, status
    assert_match(/token would travel unencrypted/, output)
    assert_match(/must be reached over https:\/\//, output)
  end

  test "unencrypted address on the local network: refused in the same way" do
    write_change("export-csv")

    status, output = sync(url: "http://192.168.1.20:3000")

    assert_equal 1, status
    assert_match(/192\.168\.1\.20 over http:\/\/, so the token would travel unencrypted/, output)
  end

  test "local address: localhost and 127.0.0.1 are reached over http://" do
    goalner = scripted(projects: [ { "id" => 1, "short_name" => "TEST" } ], changes: [ { "name" => "export-csv" } ])
    write_change("export-csv")
    port = URI(goalner.url).port

    [ "http://localhost:#{port}", "http://127.0.0.1:#{port}/" ].each do |url|
      status, output = sync(url:)

      assert_equal 0, status, output
      assert_no_match(/unencrypted/, output)
      assert_match(/^export-csv: skipped, already open in Goalner\.$/, output)
    end
    assert_equal 4, goalner.requests.size
  end

  test "https address: accepted, and contacted" do
    write_change("export-csv")

    status, output = sync(url: "https://127.0.0.1:1")

    assert_equal 1, status
    assert_match(/Goalner at https:\/\/127\.0\.0\.1:1 cannot be reached/, output)
  end

  test "other scheme or none: exit status 1 saying the address must start with https://" do
    write_change("export-csv")

    [ "ftp://goalner.example.com", "goalner.example.com" ].each do |url|
      status, output = sync(url:)

      assert_equal 1, status
      assert_match(/GOALNER_URL must start with https:\/\/, or with http:\/\/ for a Goalner on this machine/, output)
    end
  end

  # The token's project

  test "personal token: --project picks one of the projects the token reaches, and the command says so" do
    projects(:side).update!(archived_at: nil)
    write_change("export-csv")

    status, output = sync("--dry-run", "--project", goal.id.to_s)

    assert_equal 0, status, output
    assert_match(/into GOAL at #{Regexp.escape(goalner_url)}\./, output)
    assert_match(/^GOAL \(dry run\): 1 to import, 0 skipped, 0 refused$/, output)
  end

  test "one project reached: the command syncs into it without --project, and says so" do
    write_change("export-csv")

    status, output = sync("--dry-run")

    assert_equal 0, status, output
    assert_match(/into GOAL at #{Regexp.escape(goalner_url)}\./, output)
    assert_match(/^GOAL \(dry run\): 1 to import, 0 skipped, 0 refused$/, output)
  end

  test "rejected token: exit status 1 saying so, and nothing imported" do
    write_change("export-csv")

    [ "glnr_two_goal_expired", "glnr_not_a_token" ].each do |token|
      status, output = sync(token:)

      assert_equal 1, status
      assert_match(/Goalner rejected GOALNER_TOKEN: it is unknown, expired or revoked/, output)
      assert_match(/Nothing was imported\./, output)
    end
    assert_nil open_change("export-csv")
  end

  test "token of several projects: exit status 1 listing them with their ids, and nothing imported" do
    write_change("export-csv")
    projects(:side).update!(archived_at: nil)

    status, output = sync

    assert_equal 1, status
    assert_includes output, "GOALNER_TOKEN reaches 2 projects, and bin/sync-specs syncs into one. Choose one with --project <id>:"
    assert_includes output, "  #{goal.id}  GOAL  Goalner\n"
    assert_includes output, "  #{projects(:side).id}  SIDE  Side project\n"
    assert_nil open_change("export-csv")
  end

  test "project out of reach: exit status 1 listing the projects the token reaches, and nothing imported" do
    write_change("export-csv")
    missing = Project.maximum(:id) + 1

    status, output = sync("--project", missing.to_s)

    assert_equal 1, status
    assert_includes output, "GOALNER_TOKEN reaches no project with the id #{missing}. Choose one with --project <id>:"
    assert_includes output, "  #{goal.id}  GOAL  Goalner\n"
    assert_nil open_change("export-csv")
  end

  test "invalid project id: exit status 1 saying --project takes an id, with the usage, and no request" do
    goalner = scripted
    write_change("export-csv")

    [ "MNT", "0", "-3" ].each do |value|
      status, output = sync("--project", value, url: goalner.url)

      assert_equal 1, status, value
      assert_match(/--project takes the project's id/, output)
      assert_match(/Usage: bin\/sync-specs/, output)
    end
    assert_empty goalner.requests
  end

  # Changes already in Goalner

  # An open change of GOAL imported as its people would: by two, with the
  # harness's tasks.md.
  def import_change(name, artifacts = { "tasks" => TASKS, "proposal" => "# In Goalner\n" })
    Change::Import.new(project: goal, user: users(:two), name:, artifacts:).run!.change
  end

  def posts(goalner) = goalner.requests.select { |request| request[:method] == "POST" }

  test "open change of that name: skipped as already open, and Goalner's change unchanged" do
    change = import_change("add-labels")
    write_change("add-labels", { "proposal.md" => "# Rewritten in a terminal\n", "tasks.md" => TASKS + "- [ ] 1.3 More\n" })
    write_change("export-csv")

    assert_no_difference -> { change.events.count } do
      status, output = sync

      assert_equal 0, status, output
      assert_match(/^add-labels: skipped, already open in Goalner\.$/, output)
      assert_match(/^export-csv: imported/, output)
    end
    assert_equal [ "# In Goalner\n" ], change.files.pluck(:text)
    assert_equal 1, change.tasks.roots.count
    assert_equal 2, change.tasks.where.not(parent_id: nil).count
    assert_equal TASKS + "- [ ] 1.3 More\n", change_file("add-labels", "tasks.md")
  end

  test "named and already open: skipped with that message, and exit status 0" do
    import_change("add-labels")
    write_change("add-labels")
    write_change("export-csv")

    status, output = sync("add-labels")

    assert_equal 0, status, output
    assert_equal [ "add-labels: skipped, already open in Goalner.\n" ], folder_lines(output)
    assert_match(/^GOAL: 0 imported, 1 skipped, 0 refused$/, output)
    assert_nil open_change("export-csv")
  end

  test "marked tasks.md: skipped as marked by a change no longer open, and nothing sent for it" do
    goalner = scripted
    marked = TASKS.sub("## 1. Model", "## 1. Model <!-- goalner:TEST-40 -->")
    write_change("fix-login", { "proposal.md" => "x", "tasks.md" => marked })

    status, output = sync(url: goalner.url)

    assert_equal 0, status, output
    assert_match(/^fix-login: skipped, its tasks\.md carries Goalner marks of a change that is no longer open in Goalner/, output)
    assert_empty posts(goalner)
    assert_equal marked, change_file("fix-login", "tasks.md")
  end

  test "name of an archived change: an unmarked folder is imported as a new open change" do
    archived = import_change("add-tags")
    archived.archive!(by: users(:two))
    write_change("add-tags")

    status, output = sync

    assert_equal 0, status, output
    assert_match(/^add-tags: imported with 1 card/, output)
    assert_not_equal archived, open_change("add-tags")
    assert open_change("add-tags")
  end

  test "the open changes are listed once for every folder" do
    goalner = scripted(changes: [ { "name" => "add-labels" }, { "name" => "export-csv" } ])
    write_change("add-labels")
    write_change("export-csv")

    status, output = sync(url: goalner.url)

    assert_equal 0, status, output
    assert_equal [ [ "GET", "/api/projects" ], [ "GET", "/api/projects/1/changes" ] ], goalner.requests.map { |request| request.values_at(:method, :path) }
  end

  # Import a folder

  test "every file: the change is imported with its files as read, its cards, and by the token's owner" do
    tasks = TASKS + "\n## 2. API\n\n- [ ] 2.1 Add the route\n"
    files = { "proposal.md" => "# Proposal\n\nCaf\u00e9, with \u201cquotes\u201d.\r\n", "design.md" => "# Design\n", "specs/export/spec.md" => "# Export\n",
      "specs/identity/user-auth/spec.md" => "# User auth\n", "tasks.md" => tasks }
    write_change("export-csv", files)

    status, output = sync

    assert_equal 0, status, output
    assert_match(/^export-csv: imported with 2 cards/, output)
    change = open_change("export-csv")
    assert_equal "proposed", change.phase
    assert_equal users(:two), change.imported_by
    assert_equal [ "export-csv: 1. Model", "export-csv: 2. API" ], change.tasks.roots.in_column_order.map(&:title)
    assert_equal files.except("tasks.md").to_a, change.files.in_order.pluck(:path, :text)
  end

  test "no tasks.md: the change is imported with its files and no cards, and no tasks.md is written" do
    write_change("add-tags", { "proposal.md" => "# Tags\n" })

    status, output = sync

    assert_equal 0, status, output
    assert_match(/^add-tags: imported with 0 cards: \S+\.$/, output)
    change = open_change("add-tags")
    assert_equal [ [ "proposal.md", "# Tags\n" ] ], change.files.pluck(:path, :text)
    assert_empty change.tasks
    assert_not File.exist?(File.join(changes_dir, "add-tags", "tasks.md"))
  end

  test "only the files that exist are sent, and an empty tasks text without tasks.md" do
    goalner = scripted(imports: [ ScriptedGoalner.imported(7, "", cards: 0), ScriptedGoalner.imported(8, TASKS) ])
    write_change("add-tags", { "design.md" => "# Design\n" })
    write_change("export-csv", { "specs/export/spec.md" => "# Export\n", "tasks.md" => TASKS })

    status, output = sync(url: goalner.url)

    assert_equal 0, status, output
    assert_equal [ { "name" => "add-tags", "artifacts" => { "tasks" => "", "design" => "# Design\n" } },
      { "name" => "export-csv", "artifacts" => { "tasks" => TASKS, "specs" => { "export" => "# Export\n" } } } ], posts(goalner).map { |request| request[:body] }
  end

  # Marks written back

  test "marked: tasks.md is replaced by the marked text Goalner returned, and is otherwise unchanged" do
    write_change("export-csv")
    File.chmod(0o640, File.join(changes_dir, "export-csv", "tasks.md"))

    status, output = sync

    assert_equal 0, status, output
    assert_match(/^export-csv: imported with 1 card: \S+\. Its tasks\.md now carries Goalner's marks: commit it\.$/, output)
    change = open_change("export-csv")
    card = change.tasks.roots.sole
    marked = change_file("export-csv", "tasks.md")
    assert_equal change.current_tasks_text, marked
    assert_includes marked, "## 1. Model <!-- goalner:#{card.key} -->\n"
    assert_includes marked, "- [ ] 1.1 Add the table <!-- goalner:#{card.subtasks.first.key} -->\n"
    assert_equal TASKS, marked.gsub(/ <!-- goalner:GOAL-\d+ -->/, "")
    assert_equal 0o640, File.stat(File.join(changes_dir, "export-csv", "tasks.md")).mode & 0o7777
    assert_equal [ "proposal.md", "tasks.md" ], Dir.children(File.join(changes_dir, "export-csv")).sort
  end

  test "synced again: the imported folder is skipped as already open, and no card is created" do
    write_change("export-csv")
    sync

    assert_no_difference -> { Task.count } do
      status, output = sync

      assert_equal 0, status, output
      assert_equal [ "export-csv: skipped, already open in Goalner.\n" ], folder_lines(output)
    end
  end

  test "not committed: the marked tasks.md is changed in the working copy, and nothing is staged or committed" do
    git("init", "-q", "-b", "main")
    write_change("export-csv")
    git("add", ".")
    git("commit", "-q", "-m", "First")
    head = git("rev-parse", "HEAD")

    status, output = sync

    assert_equal 0, status, output
    assert_equal " M openspec/changes/export-csv/tasks.md\n", git("status", "--porcelain")
    assert_equal head, git("rev-parse", "HEAD")
  end

  test "a failed write: the folder is reported as failed, saying where its marks are, and the command goes on" do
    write_change("export-csv")
    write_change("fix-login")
    locked = File.join(changes_dir, "export-csv")
    File.chmod(0o555, locked)

    status, output = sync
    File.chmod(0o755, locked)

    assert_equal 1, status, output
    assert_match(/^export-csv: failed: imported with 1 card: \S+, but writing tasks\.md failed \(.*Permission denied.*\)\. Copy its marked text from the change in Goalner into tasks\.md before you edit it\.$/, output)
    assert_match(/^fix-login: imported with 1 card/, output)
    assert_match(/^GOAL: 1 imported, 0 skipped, 0 refused, 1 failed$/, output)
    assert open_change("export-csv")
    assert_equal TASKS, change_file("export-csv", "tasks.md")
    assert_equal [ "proposal.md", "tasks.md" ], Dir.children(locked).sort
  end

  # Refused imports

  test "invalid name: refused with Goalner's validation error on the name, and the next folder imported" do
    write_change("Add_Labels")
    write_change("export-csv")

    status, output = sync

    assert_equal 1, status, output
    assert_match(/^Add_Labels: refused by Goalner: Some fields are invalid\.\n    name: Name is invalid$/, output)
    assert_match(/^export-csv: imported with 1 card/, output)
    assert_equal TASKS, change_file("Add_Labels", "tasks.md")
    assert open_change("export-csv")
  end

  test "over a limit: refused with Goalner's error on the proposal, tasks.md unchanged, and the command goes on" do
    write_change("export-csv", { "proposal.md" => "x" * 100_001, "tasks.md" => TASKS })
    write_change("import-csv")

    status, output = sync

    assert_equal 1, status, output
    assert_match(/^export-csv: refused by Goalner: Some fields are invalid\.\n    proposal: Proposal is too long \(maximum is 100000 characters\)$/, output)
    assert_match(/^import-csv: imported with 1 card/, output)
    assert_nil open_change("export-csv")
    assert_equal TASKS, change_file("export-csv", "tasks.md")
  end

  test "a conflict or a missing project refuses only that folder, with Goalner's message" do
    goalner = scripted(imports: [ [ 409, { "error" => { "code" => "keys_missing", "message" => "This change already has tasks." }, "tasks_text" => "x" } ],
      [ 404, { "error" => { "code" => "not_found", "message" => "Not found." } } ], ScriptedGoalner.imported(9, TASKS) ])
    write_change("add-labels")
    write_change("export-csv")
    write_change("fix-login")

    status, output = sync(url: goalner.url)

    assert_equal 1, status, output
    assert_equal [ "add-labels: refused by Goalner: This change already has tasks.\n", "export-csv: refused by Goalner: Not found.\n" ], folder_lines(output).first(2)
    assert_match(/^fix-login: imported with 1 card/, output)
    assert_equal TASKS, change_file("add-labels", "tasks.md")
  end

  # Problems that stop the command

  test "read-only token: stops asking for a read-write token, and imports nothing" do
    write_change("add-labels")
    write_change("export-csv")

    status, output = sync(token: "glnr_two_goal_read")

    assert_equal 1, status, output
    assert_match(/^Stopped: GOALNER_TOKEN is read-only, and importing needs a read-write token\./, output)
    assert_match(/^Nothing was imported\.$/, output)
    assert_empty folder_lines(output)
    assert_nil open_change("add-labels")
    assert_nil open_change("export-csv")
    assert_equal TASKS, change_file("add-labels", "tasks.md")
  end

  test "Goalner goes away: stops saying so and naming the folders imported, and takes no further folder" do
    marked = TASKS.sub("## 1. Model", "## 1. Model <!-- goalner:TEST-20 -->")
    goalner = scripted(imports: [ ScriptedGoalner.imported(7, marked), :close, ScriptedGoalner.imported(8, TASKS) ])
    write_change("add-labels")
    write_change("export-csv")
    write_change("fix-login")

    status, output = sync(url: goalner.url)

    assert_equal 1, status, output
    assert_match(/^Stopped: Goalner at #{Regexp.escape(goalner.url)} cannot be reached \(.+\)\.$/, output)
    assert_match(/^Imported before stopping: add-labels\. Commit their tasks\.md\.$/, output)
    assert_equal [ "add-labels", "export-csv" ], posts(goalner).map { |request| request[:body]["name"] }
    assert_equal marked, change_file("add-labels", "tasks.md")
    assert_equal TASKS, change_file("fix-login", "tasks.md")
  end

  test "a server error or a rate limit stops the command before the next folder" do
    { 500 => /^Stopped: Goalner answered HTTP 500\. Try again later\.$/,
      503 => /^Stopped: Goalner answered HTTP 503\. Try again later\.$/,
      429 => /^Stopped: Goalner's request limit for this token is reached\. Try again in a minute\.$/ }.each do |answer, message|
      goalner = scripted(imports: [ [ answer, { "error" => { "code" => "x", "message" => "x" } } ], ScriptedGoalner.imported(8, TASKS) ])
      write_change("add-labels")
      write_change("export-csv")

      status, output = sync(url: goalner.url)
      goalner.stop

      assert_equal 1, status, output
      assert_match message, output
      assert_match(/^Nothing was imported\.$/, output)
      assert_equal [ "add-labels" ], posts(goalner).map { |request| request[:body]["name"] }
    end
  end

  # Report and exit status

  test "mixed run: a line for each folder, the imported one with its page, the summary, and exit status 1" do
    import_change("add-labels")
    write_change("add-labels")
    write_change("Add_Labels")
    write_change("export-csv")

    status, output = sync

    assert_equal 1, status, output
    page = "#{goalner_url}/app/projects/#{goal.id}/changes/#{open_change('export-csv').id}"
    assert_equal [ "Add_Labels: refused by Goalner: Some fields are invalid.\n", "add-labels: skipped, already open in Goalner.\n",
      "export-csv: imported with 1 card: #{page}. Its tasks.md now carries Goalner's marks: commit it.\n" ], folder_lines(output)
    assert_equal({ controller: "spa", action: "show", path: "projects/#{goal.id}/changes/#{open_change('export-csv').id}" },
      Rails.application.routes.recognize_path(URI(page).path))
    assert_equal "GOAL: 1 imported, 1 skipped, 1 refused\n", output.lines.last
  end

  test "nothing to do: every folder is listed as skipped, and exit status 0" do
    import_change("add-labels")
    import_change("export-csv")
    write_change("add-labels")
    write_change("export-csv")

    status, output = sync

    assert_equal 0, status, output
    assert_equal [ "add-labels: skipped, already open in Goalner.\n", "export-csv: skipped, already open in Goalner.\n" ], folder_lines(output)
    assert_equal "GOAL: 0 imported, 2 skipped, 0 refused\n", output.lines.last
  end

  test "no change folder: nothing is imported, and exit status 0" do
    status, output = sync

    assert_equal 0, status, output
    assert_empty folder_lines(output)
    assert_equal "GOAL: 0 imported, 0 skipped, 0 refused\n", output.lines.last
  end

  # Dry run

  test "dry run: the open change is skipped, the other listed with its files, and nothing imported or written" do
    import_change("add-labels")
    write_change("add-labels")
    write_change("export-csv")

    assert_no_difference -> { Change.count } do
      status, output = sync("--dry-run")

      assert_equal 0, status, output
      assert_match(/^Dry run: nothing is changed\. Syncing the changes of /, output)
      assert_equal [ "add-labels: skipped, already open in Goalner.\n", "export-csv: would import proposal.md, tasks.md\n" ], folder_lines(output)
      assert_equal "GOAL (dry run): 1 to import, 1 skipped, 0 refused\n", output.lines.last
    end
    assert_nil open_change("export-csv")
    assert_equal TASKS, change_file("export-csv", "tasks.md")
  end

  test "dry run: only the GET requests are sent, and local refusals and skips are reported" do
    goalner = scripted
    write_change("add-labels", { "proposal.md" => "caf\xE9\n".b, "tasks.md" => TASKS })
    write_change("export-csv", { "tasks.md" => TASKS.sub("## 1. Model", "## 1. Model <!-- goalner:TEST-40 -->") })
    write_change("fix-login")
    write_change("notes", { "README.txt" => "x" })
    before = change_files

    status, output = sync("--dry-run", url: goalner.url)

    assert_equal 1, status, output
    assert_equal [ "add-labels: refused, proposal.md is not valid UTF-8 text.\n",
      "export-csv: skipped, its tasks.md carries Goalner marks of a change that is no longer open in Goalner, such as one archived there. Remove the marks to import it as a new change.\n",
      "fix-login: would import proposal.md, tasks.md\n",
      "notes: skipped, it holds no OpenSpec file (proposal.md, design.md, tasks.md or specs/<capability>/spec.md).\n" ], folder_lines(output)
    assert_equal "TEST (dry run): 1 to import, 2 skipped, 1 refused\n", output.lines.last
    assert_equal [ "GET" ], goalner.requests.map { |request| request[:method] }.uniq
    assert_equal before, change_files
  end
end
