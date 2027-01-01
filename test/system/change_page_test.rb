require "application_system_test_case"

# Spec web-client, "Change page", "Requests on the change page", "Log tab",
# "Context meter on the change page", "Details of the context meter",
# "Context meter states" and "Context in the history lines"; spec markdown-content, "One feature set for editing and display" and
# "Markdown shown without editing"; add-change-run-log design.md, decision 7.
class ChangePageTest < ApplicationSystemTestCase
  TASKS = "## 1. Export\n\n- [ ] 1.1 Add the endpoint\n- [ ] 1.2 Add the button\n"
  PROPOSAL = "# Proposal\n\n## Why\n\nPeople want CSV.\n\n- one row per task\n- no archived tasks\n"
  DESIGN = "# Design\n\n| Option | Chosen |\n|---|---|\n| Streaming | yes |\n"

  # Agents checked in a minute ago stay online however long a test runs: the
  # default online window of 15 seconds is for live workers
  # (agent-online-pinging-timings design.md, decision 6).
  setup do
    @online_window = Rails.configuration.x.agents.online_window
    Rails.configuration.x.agents.online_window = 5.minutes
  end

  teardown { Rails.configuration.x.agents.online_window = @online_window }

  setup do
    @project = projects(:goal)
    @user = users(:one)
    @fish = create_agent(@project, name: "Fish").user
    sign_in @user.email_address, "correct horse battery"
  end

  def page_path(ref) = "/app/projects/#{@project.id}/changes/#{ref}"

  def visit_change(ref, marker = "Thread")
    visit page_path(ref)
    assert_selector "h2", text: marker
  end

  def import(name = "export-csv", user: @fish, **files)
    Change::Import.new(project: @project, user:, name:, artifacts: { "tasks" => TASKS, **files.transform_keys(&:to_s) }).run!.change
  end

  def steps = find("ol[aria-label='Phases']")

  def thread = find("section[aria-labelledby='change-thread']")

  def files = find("section[aria-labelledby='change-files']")

  def page_tabs = find("[role=tablist][aria-label='Sections of the change']")

  def show_tab(name) = within(page_tabs) { find("[role=tab]", text: /\A#{name}\b/).click }

  def request_area = find("section[aria-labelledby='change-request']")

  def ask(change, kind) = ChangeRequest.ask!(change:, kind:, by: @user)

  # agent is on change, and checked in a minute ago.
  def put_on(change, agent)
    change.update!(agent:, agent_taken_at: Time.current)
    check_in(agent)
    change
  end

  def check_in(agent, at: 1.minute.ago) = @project.memberships.find_by!(user: agent).update!(checked_in_at: at)

  STREAM = "aaaaaaaa-1111-4111-8111-111111111111".freeze

  def log = find("section[aria-labelledby='change-log-title']")

  # Lines added to request's output, as a worker sends them.
  def print_lines(request, *texts)
    first = request.reload.output_lines_count + 1
    request.add_output!(stream: STREAM, lines: texts.each_with_index.map { |text, index| { seq: first + index, text: } })
  end

  # A step of change that Fish took and printed lines for, finished as done
  # unless told otherwise.
  def run_step(change, kind, *texts, finish: true)
    ask(change, kind)
    request = ChangeRequest.take!(project: @project, agent: @fish)
    print_lines(request, *texts) if texts.any?
    request.finish!(by: @fish, outcome: "done", comment: "Did the #{kind} step.") if finish
    request
  end

  def scroll_state(selector) = evaluate_script("(() => { const box = document.querySelector(#{selector.to_json}); " \
    "return { top: box.scrollTop, height: box.scrollHeight, client: box.clientHeight } })()")

  # Review a proposal; Source of a file; Table in a change file

  test "review a proposal: Idea and Exploring passed, Proposed current, a tab per file, the proposal formatted" do
    change = @project.project_changes.create!(name: "export-csv", idea: "CSV for weekly reports")
    change.move_to!("exploring", by: @fish)
    import(proposal: PROPOSAL, design: DESIGN, specs: { "export" => "## ADDED Requirements\n" })
    visit_change("export-csv")
    show_tab "OpenSpec"

    within(steps) do
      assert_selector "li", text: /\AIdea\s+\(passed\)\z/
      assert_selector "li", text: /\AExploring\s+\(passed\)\z/
      assert_selector "li[aria-current=step]", text: /\AProposed\s+\(current\)\z/
      assert_selector "li", text: /\AImplementing\z/
      assert_selector "li", text: /\ADone\z/
    end
    within(files) do
      assert_equal %w[proposal.md design.md specs/export/spec.md tasks.md], all("[role=tab]").map(&:text)
      assert_selector "[role=tab][aria-selected=true]", text: "proposal.md"
      within("[role=tabpanel]") do
        assert_selector "h2", text: "Why"
        assert_selector "li", text: "no archived tasks"
        assert_no_text "## Why"
      end
      assert_text "Imported by Fish (agent) on"
    end
  end

  test "source of a file: the design with its table, formatted without a table, then exactly as imported" do
    import(proposal: PROPOSAL, design: DESIGN)
    visit_change("export-csv")
    show_tab "OpenSpec"

    within(files) do
      click_on "design.md"
      within("[role=tabpanel]") do
        assert_selector "h1", text: "Design"
        assert_no_selector "table"
        assert_text "Streaming"
      end

      click_button "Source"
      assert_selector "button[aria-pressed=true]", text: "Source"
      assert_equal DESIGN.chomp, find("[role=tabpanel] pre").text
      click_on "tasks.md"
      assert_includes find("[role=tabpanel] pre").text, "- [ ] 1.1 Add the endpoint <!-- goalner:GOAL-"
    end
  end

  test "file tabs work by keyboard" do
    import(proposal: PROPOSAL, design: DESIGN)
    visit_change("export-csv")
    show_tab "OpenSpec"

    within(files) { find("[role=tab][aria-selected=true]").send_keys(:arrow_right) }

    within(files) do
      assert_selector "[role=tab][aria-selected=true]", text: "design.md"
      assert_selector "[role=tabpanel] h1", text: "Design"
    end
    assert_equal "design.md", evaluate_script("document.activeElement.textContent.trim()")
  end

  # Phases

  test "phase menu: an open change shows its phases and offers no menu to choose one" do
    @project.project_changes.create!(name: "export-csv", phase: "proposed")
    visit_change("export-csv")

    within(steps) { assert_selector "li[aria-current=step]", text: "Proposed" }
    assert_no_field "Phase"
    within(".change-header") { assert_no_select }
  end

  test "a change whose cards are all done is reported Done" do
    change = @project.project_changes.create!(name: "add-labels")
    @project.tasks.create!(title: "Card", creator: @user, change:, status: statuses(:goal_done))
    change.update!(phase: "implementing")
    visit_change("add-labels")

    within(steps) do
      assert_selector "li[aria-current=step]", text: "Done"
      assert_selector "li", text: /\AImplementing\s+\(passed\)\z/
    end
    assert_text "1 of 1 cards done"
  end

  # Steps on the change page; Steps under way on the change page
  # (more-verbose-working-status design.md, decisions 2 to 4)

  # The steps as they read, marks and the spinner's hidden name included.
  def step_texts = within(steps) { all("li").map { |step| step.text.squish } }

  def assert_steps(*expected) = assert_equal(expected, step_texts)

  # The spinner on the current step, in white, named for the agent and the step.
  def assert_working_step(text)
    within(steps) do
      assert_selector "li[aria-current=step] .working-marker[title='#{text}'] .working-ring--inverse", count: 1
      assert_selector ".working-marker", count: 1
    end
  end

  def assert_no_working_step = within(steps) { assert_no_selector ".working-marker", visible: :all }

  def ring_animation = evaluate_script("getComputedStyle(document.querySelector('.phase-steps .working-marker .working-ring')).animationName")

  # kind asked for on change and taken by Fish, who checks in as it takes it.
  def take_step(change, kind)
    ask(change, kind)
    ChangeRequest.take!(project: @project, agent: @fish).tap { |request| assert_equal change, request.change }
  end

  def after_refresh(&) = using_wait_time(15, &)

  test "open change: Idea passed, Exploring current, and Proposed to Archived neither" do
    @project.project_changes.create!(name: "export-csv", phase: "exploring")
    visit_change("export-csv")

    assert_steps "Idea (passed)", "Exploring (current)", "Proposed", "Implementing", "Done", "Archived"
    assert_no_working_step
  end

  test "archived change: Idea to Done passed, and Archived current" do
    change = done_change("fix-login", workspace: false).tap { |done| done.archive!(by: @user) }
    visit_change(change.id)

    assert_steps "Idea (passed)", "Exploring (passed)", "Proposed (passed)", "Implementing (passed)", "Done (passed)", "Archived (current)"
  end

  test "archived before it was done: Idea to Proposed passed, Implementing and Done neither, and Archived current" do
    change = @project.project_changes.create!(name: "old-idea", phase: "proposed").tap { |old| old.archive!(by: @user) }
    visit_change(change.id)

    assert_steps "Idea (passed)", "Exploring (passed)", "Proposed (passed)", "Implementing", "Done", "Archived (current)"
  end

  test "reopened from the page: without reloading, Idea to Implementing passed, Done current and Archived neither" do
    change = ready_change.tap { |ready| ready.archive!(by: @user) }
    visit_change(change.id)
    assert_steps "Idea (passed)", "Exploring (passed)", "Proposed (passed)", "Implementing (passed)", "Done (passed)", "Archived (current)"

    click_button "Reopen"

    assert_button "Archive only"
    assert_steps "Idea (passed)", "Exploring (passed)", "Proposed (passed)", "Implementing (passed)", "Done (current)", "Archived"
  end

  test "writing the proposal: Idea and Exploring passed, and Proposing current with the spinner" do
    take_step(@project.project_changes.create!(name: "export-csv", phase: "exploring"), "propose")
    visit_change("export-csv")

    assert_steps "Idea (passed)", "Exploring (passed)", "Proposing (current) Fish is working: writing the proposal", "Implementing", "Done", "Archived"
    assert_working_step "Fish is working: writing the proposal"
    assert_not_equal "none", ring_animation
  end

  test "proposal written: without reloading, Proposed current and no spinner" do
    request = take_step(@project.project_changes.create!(name: "export-csv", phase: "exploring"), "propose")
    visit_change("export-csv")
    assert_working_step "Fish is working: writing the proposal"

    import(proposal: PROPOSAL)
    request.finish!(by: @fish, outcome: "done", comment: "The proposal is written.")

    after_refresh { within(steps) { assert_selector "li[aria-current=step]", text: /\AProposed\s+\(current\)\z/ } }
    assert_steps "Idea (passed)", "Exploring (passed)", "Proposed (current)", "Implementing", "Done", "Archived"
    assert_no_working_step
  end

  test "archiving: Idea to Done passed, and Archiving current with the spinner" do
    take_step(done_change("fix-login", workspace: false), "archive")
    visit_change("fix-login")

    assert_steps "Idea (passed)", "Exploring (passed)", "Proposed (passed)", "Implementing (passed)", "Done (passed)",
      "Archiving (current) Fish is working: archiving and syncing specs"
    assert_working_step "Fish is working: archiving and syncing specs"
  end

  test "archiving before it was done: Idea to Proposed passed, Implementing and Done neither, and Archiving current" do
    take_step(@project.project_changes.create!(name: "old-idea", phase: "proposed"), "archive")
    visit_change("old-idea")

    assert_steps "Idea (passed)", "Exploring (passed)", "Proposed (passed)", "Implementing", "Done",
      "Archiving (current) Fish is working: archiving and syncing specs"
  end

  test "implementing: Implementing current with its name and the spinner" do
    take_step(@project.project_changes.create!(name: "export-csv", phase: "proposed"), "implement")
    visit_change("export-csv")

    assert_steps "Idea (passed)", "Exploring (passed)", "Proposed (passed)", "Implementing (current) Fish is working: implementing", "Done", "Archived"
    assert_working_step "Fish is working: implementing"
  end

  test "replying: Proposed current with its name and the spinner" do
    export = put_on(@project.project_changes.create!(name: "export-csv", phase: "proposed"), @fish)
    export.ask_reply_after(export.comments.create!(author: @user, body: "No archived tasks, please."))
    assert_equal export, ChangeRequest.take!(project: @project, agent: @fish).change
    visit_change("export-csv")

    assert_steps "Idea (passed)", "Exploring (passed)", "Proposed (current) Fish is working: replying", "Implementing", "Done", "Archived"
    assert_working_step "Fish is working: replying"
  end

  test "request still waiting: Exploring current, no Proposing and no spinner" do
    ask(@project.project_changes.create!(name: "export-csv", phase: "exploring"), "propose")
    visit_change("export-csv")

    assert_steps "Idea (passed)", "Exploring (current)", "Proposed", "Implementing", "Done", "Archived"
    assert_no_working_step
  end

  test "worker stopped: Done current, no Archiving and no spinner, though the request is still taken" do
    request = take_step(done_change("fix-login", workspace: false), "archive")
    check_in(@fish, at: 10.minutes.ago)
    visit_change("fix-login")

    assert_steps "Idea (passed)", "Exploring (passed)", "Proposed (passed)", "Implementing (passed)", "Done (current)", "Archived"
    assert_no_working_step
    assert_equal "taken", request.reload.state
  end

  test "blocked change: Exploring current and no spinner" do
    take_step(@project.project_changes.create!(name: "export-csv", phase: "exploring"), "propose")
    assert Change.block_for_full_context!(project: @project, agent: @fish)
    visit_change("export-csv")

    assert_steps "Idea (passed)", "Exploring (current)", "Proposed", "Implementing", "Done", "Archived"
    assert_no_working_step
  end

  test "reduced motion: the spinner on Implementing with the same name, not turning" do
    take_step(@project.project_changes.create!(name: "export-csv", phase: "proposed"), "implement")
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
    visit_change("export-csv")

    assert_working_step "Fish is working: implementing"
    assert_equal "none", ring_animation
  ensure
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
  end

  # Idea

  test "edit the idea of a change in Idea" do
    @project.project_changes.create!(name: "export-csv", idea: "First thoughts")
    visit_change("export-csv")
    assert_text "First thoughts"

    click_button "Edit idea"
    find_field("Idea").set("People want **CSV** for reports.")
    click_button "Save"

    within("section[aria-labelledby='change-idea']") { assert_selector "strong", text: "CSV" }
    assert_equal "People want **CSV** for reports.", @project.project_changes.find_by!(name: "export-csv").idea
  end

  test "idea fixed: in Proposed the idea is shown without an edit action" do
    change = @project.project_changes.create!(name: "export-csv", idea: "CSV for weekly reports")
    change.move_to!("proposed", by: @fish)
    visit_change("export-csv")

    assert_text "CSV for weekly reports"
    assert_no_button "Edit idea"
  end

  # Restart exploring by editing the idea (restart-exploring-on-idea-edit
  # design.md, decision 7)

  def idea_section = find("section[aria-labelledby='change-idea']")

  # export-csv in Exploring with the idea "CSV for weekly reports", its
  # explore request taken by Fish.
  def explored_by_fish
    change = @project.project_changes.create!(name: "export-csv", idea: "CSV for weekly reports")
    ask(change, "explore")
    ChangeRequest.take!(project: @project, agent: @fish)
    check_in(@fish)
    change.reload
  end

  test "edit the idea while exploring: confirmed, the new idea, a restart line in the thread, and the explore request waiting for Fish" do
    change = explored_by_fish
    visit_change("export-csv")
    within(request_area) { assert_selector "[role=status]", text: "Fish has been working on it since" }

    click_button "Edit idea"
    find_field("Idea").set("CSV **and** JSON for weekly reports")
    click_button "Save"
    within("dialog[open]") { click_button "Save and restart" }

    within(idea_section) { assert_selector "strong", text: "and" }
    within(thread) { assert_text "User One edited the idea and restarted exploring" }
    within(request_area) { assert_selector "[role=status]", text: "Queued for Fish" }
    assert_equal "CSV **and** JSON for weekly reports", change.reload.idea
    assert_equal [ "explore", "waiting", true ], change.open_request.then { |request| [ request.kind, request.state, request.restart ] }
  end

  test "confirmation names the agent: Fish's work stops and exploring starts over" do
    explored_by_fish
    visit_change("export-csv")

    click_button "Edit idea"
    find_field("Idea").set("CSV and JSON")
    click_button "Save"

    within("dialog[open]") do
      assert_text "Restart exploring?"
      assert_text "The work of Fish stops, and exploring starts over with the new idea."
    end
  end

  test "restart not confirmed: the edited text stays in the field, and the idea, request and thread are unchanged" do
    change = explored_by_fish
    request = change.open_request
    visit_change("export-csv")

    click_button "Edit idea"
    find_field("Idea").set("CSV and JSON")
    click_button "Save"
    within("dialog[open]") { click_button "Cancel" }

    assert_no_selector "dialog[open]"
    assert_equal "CSV and JSON", find_field("Idea").value
    within(thread) { assert_no_text "restarted exploring" }
    assert_equal [ "CSV for weekly reports", "taken" ], [ change.reload.idea, request.reload.state ]
    assert_equal 0, change.events.where(kind: "restart").count
  end

  test "an unchanged idea while exploring is saved without asking, and nothing restarts" do
    change = explored_by_fish
    visit_change("export-csv")

    click_button "Edit idea"
    click_button "Save"

    assert_no_field "Idea"
    assert_no_selector "dialog[open]"
    assert_equal "taken", change.open_request.reload.state
  end

  test "no agent working: the confirmation says only that exploring starts over" do
    change = @project.project_changes.create!(name: "export-csv", idea: "CSV for weekly reports")
    change.move_to!("exploring", by: @user)
    visit_change("export-csv")

    click_button "Edit idea"
    find_field("Idea").set("")
    click_button "Save"

    within("dialog[open]") do
      assert_text "Exploring starts over with the new idea."
      assert_no_text "Fish"
      click_button "Save and restart"
    end
    within(idea_section) { assert_text "No idea was written for this change." }
    within(thread) { assert_text "User One edited the idea and restarted exploring" }
  end

  # Thread

  test "history in the thread: Fish's move to Exploring above Fish's question, with the agent marked" do
    change = @project.project_changes.create!(name: "export-csv")
    travel_to(2.minutes.ago) { change.move_to!("exploring", by: @fish) }
    change.comments.create!(author: @fish, body: "Should archived tasks go into the file?")
    visit_change("export-csv")

    within(thread) do
      items = all("ol > li").map(&:text)
      assert_equal 2, items.size
      assert_match(/Fish \(agent\) moved the change to Exploring/, items.first)
      assert_match(/Should archived tasks go into the file\?/, items.last)
      within(".comment") { assert_text "Agent" }
    end
  end

  test "answer in the thread: the reply is last, and the change is no longer waiting for people" do
    change = @project.project_changes.create!(name: "export-csv")
    change.comments.create!(author: @fish, body: "Should archived tasks go into the file?")
    visit_change("export-csv")
    assert_selector ".waiting-status", text: "Waiting for you"

    within(thread) do
      fill_in "Comment", with: "No archived tasks."
      click_button "Post comment"
      assert_selector ".comment", count: 2
      assert_equal "No archived tasks.", all(".comment").last.find(".comment__text").text
    end

    assert_no_selector ".waiting-status"
    assert_not change.reload.waiting_for_people?
    visit "/app/projects/#{@project.id}/board/changes/export-csv"
    assert_no_selector "[role=tab] .waiting-marker"
  end

  # Thread order (change-spec-thread-order)

  def order_switch = find("[role=group][aria-label='Thread order']")

  def choose_order(name)
    within(order_switch) do
      click_button name
      assert_selector "button[aria-pressed='true']", text: name
    end
  end

  # The idea, the comment field and the thread's entries, top to bottom.
  def thread_layout = evaluate_script(<<~JS)
    Array.from(document.querySelectorAll("[aria-labelledby='change-idea'], form.comment-form, ol.thread > li"))
      .map((node) => node.matches("form") ? "comment field" : node.matches("section") ? "idea" : node.textContent.replace(/\\s+/g, " ").trim())
  JS

  # Fish moved the change to Exploring and asked a question, and the member
  # replied.
  def answered(name = "export-csv")
    change = @project.project_changes.create!(name:, idea: "CSV for weekly reports")
    travel_to(3.minutes.ago) { change.move_to!("exploring", by: @fish) }
    travel_to(2.minutes.ago) { change.comments.create!(author: @fish, body: "Should archived tasks go into the file?") }
    travel_to(1.minute.ago) { change.comments.create!(author: @user, body: "No archived tasks.") }
    change
  end

  test "newest first: the idea, the comment field, then the reply, Fish's question and the move to Exploring" do
    answered
    visit_change("export-csv")
    choose_order "Newest first"

    within(order_switch) { assert_selector "button[aria-pressed='false']", text: "Oldest first" }
    layout = thread_layout
    assert_equal 5, layout.size, layout.inspect
    assert_equal [ "idea", "comment field" ], layout.first(2)
    assert_match(/No archived tasks\./, layout[2])
    assert_match(/Should archived tasks go into the file\?/, layout[3])
    assert_match(/Fish \(agent\) moved the change to Exploring/, layout[4])
  end

  test "back to oldest first: the move to Exploring, Fish's question, the reply, then the comment field" do
    answered
    visit_change("export-csv")
    choose_order "Newest first"
    choose_order "Oldest first"

    layout = thread_layout
    assert_equal 5, layout.size, layout.inspect
    assert_equal "idea", layout[0]
    assert_match(/Fish \(agent\) moved the change to Exploring/, layout[1])
    assert_match(/Should archived tasks go into the file\?/, layout[2])
    assert_match(/No archived tasks\./, layout[3])
    assert_equal "comment field", layout[4]
  end

  test "reply with newest first: the comment field stays on top, and the reply is the thread's first comment" do
    change = @project.project_changes.create!(name: "export-csv")
    travel_to(2.minutes.ago) { change.move_to!("exploring", by: @fish) }
    travel_to(1.minute.ago) { change.comments.create!(author: @fish, body: "Should archived tasks go into the file?") }
    visit_change("export-csv")
    choose_order "Newest first"

    within(thread) do
      fill_in "Comment", with: "No archived tasks."
      click_button "Post comment"
      assert_selector ".comment", count: 2
      assert_equal [ "No archived tasks.", "Should archived tasks go into the file?" ], all(".comment .comment__text").map(&:text)
    end
    assert_equal [ "idea", "comment field" ], thread_layout.first(2)
  end

  test "archived change newest first: the thread from newest to oldest right below the idea, with no comment field" do
    change = answered("fix-login")
    change.archive!
    visit_change(change.id)
    choose_order "Newest first"

    layout = thread_layout
    assert_equal 4, layout.size, layout.inspect
    assert_equal "idea", layout[0]
    assert_match(/No archived tasks\./, layout[1])
    assert_match(/Should archived tasks go into the file\?/, layout[2])
    assert_match(/Fish \(agent\) moved the change to Exploring/, layout[3])
    assert_no_field "Comment"
  end

  test "switching the order keeps the text and the files in the comment field" do
    answered
    visit_change("export-csv")
    within(thread) do
      fill_in "Comment", with: "See the plan"
      attach_file "Attach files", Rails.root.join("tmp", "plan.txt").tap { |path| File.write(path, "step one\n") }.to_s, make_visible: true
      assert_text "plan.txt"
    end

    choose_order "Newest first"

    assert_equal [ "idea", "comment field" ], thread_layout.first(2)
    within(thread) do
      assert_field "Comment", with: "See the plan"
      assert_selector ".file-chip", text: "plan.txt"
    end
  end

  # Remembered thread order (change-spec-thread-order)

  test "first visit: Oldest first is chosen, and the comment field is below the thread" do
    answered
    visit_change("export-csv")

    within(order_switch) do
      assert_selector "button[aria-pressed='true']", text: "Oldest first"
      assert_selector "button[aria-pressed='false']", text: "Newest first"
    end
    assert_equal "comment field", thread_layout.last
  end

  test "choice remembered: newest first after a reload, and on another change's page" do
    answered
    @project.project_changes.create!(name: "add-tags").comments.create!(author: @fish, body: "Tags per project?")
    visit_change("export-csv")
    choose_order "Newest first"

    page.driver.browser.navigate.refresh
    assert_selector "h2", text: "Thread"
    within(order_switch) { assert_selector "button[aria-pressed='true']", text: "Newest first" }
    assert_equal [ "idea", "comment field" ], thread_layout.first(2)
    assert_match(/No archived tasks\./, thread_layout[2])

    visit_change("add-tags")
    within(order_switch) { assert_selector "button[aria-pressed='true']", text: "Newest first" }
    layout = thread_layout
    assert_equal "comment field", layout[1]
    assert_match(/Tags per project\?/, layout[2])
  end

  test "storage unavailable: oldest first, newest first once chosen, and oldest first again after a reload" do
    answered
    blocker = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)
      Object.defineProperty(window, "localStorage", { configurable: true, get() { throw new DOMException("Storage is blocked", "SecurityError") } })
    JS
    begin
      visit_change("export-csv")
      assert evaluate_script("(() => { try { window.localStorage; return false } catch { return true } })()"), "local storage is blocked"
      within(order_switch) { assert_selector "button[aria-pressed='true']", text: "Oldest first" }
      assert_equal "comment field", thread_layout.last

      choose_order "Newest first"
      assert_equal [ "idea", "comment field" ], thread_layout.first(2)

      page.driver.browser.navigate.refresh
      assert_selector "h2", text: "Thread"
      within(order_switch) { assert_selector "button[aria-pressed='true']", text: "Oldest first" }
      assert_equal "comment field", thread_layout.last
    ensure
      page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: blocker["identifier"])
    end
  end

  # Jump to newest (change-spec-thread-order)

  # Where the element matching selector is, relative to the window.
  def in_window(selector) = evaluate_script(<<~JS)
    (() => {
      const box = document.querySelector(#{selector.to_json}).getBoundingClientRect()
      return { top: box.top, bottom: box.bottom, height: window.innerHeight }
    })()
  JS

  test "jump to the newest comment: it is in view and focused, and the comment field below it is in view and not focused" do
    change = @project.project_changes.create!(name: "export-csv")
    (1..20).each do |index|
      travel_to((30 - index).minutes.ago) { change.comments.create!(author: @fish, body: "Question #{index}\n\n#{'A long paragraph. ' * 40}") }
    end
    change.comments.create!(author: @user, body: "The newest answer.")
    visit_change("export-csv")
    assert_operator in_window("form.comment-form")["top"], :>, in_window("form.comment-form")["height"], "the thread is longer than the window"

    click_button "Jump to newest"

    newest = in_window("ol.thread > li:last-child")
    assert_operator newest["top"], :>=, 0
    assert_operator newest["bottom"], :<=, newest["height"]
    field = in_window("form.comment-form textarea")
    assert_operator field["top"], :<, field["height"]
    assert_equal "The newest answer.", evaluate_script("document.activeElement.querySelector('.comment__text')?.textContent.trim()")
    assert_equal "LI", evaluate_script("document.activeElement.tagName")
    assert_not evaluate_script("document.activeElement.matches('textarea')")
  end

  test "jump to newest is not offered with newest first" do
    answered
    visit_change("export-csv")
    assert_button "Jump to newest"

    choose_order "Newest first"
    assert_no_button "Jump to newest"
  end

  test "jump to newest is not offered on a thread with no comments and no history lines" do
    @project.project_changes.create!(name: "add-tags")
    visit_change("add-tags")

    within(thread) { assert_text "No comments yet" }
    within(order_switch) { assert_selector "button[aria-pressed='true']", text: "Oldest first" }
    assert_no_button "Jump to newest"
  end

  # Archived and unknown changes

  test "archived change: its idea, thread, files and log, and no idea editing, comment field or Archive" do
    change = @project.project_changes.create!(name: "fix-login", idea: "Fix the login")
    change.comments.create!(author: @user, body: "Done with it")
    import("fix-login", proposal: PROPOSAL)
    run_step(change, "explore", "[10:00:00] Starting session for the explore request")
    change.reload.archive!
    visit_change(change.id)

    assert_text "Fix the login"
    within(thread) { assert_text "Done with it" }
    show_tab "OpenSpec"
    within(files) { assert_selector "[role=tab]", text: "proposal.md" }
    show_tab "Log"
    within(log) { assert_selector ".change-log__output", text: "Starting session for the explore request" }
    assert_text "This change was archived on"
    assert_no_field "Phase"
    assert_no_button "Edit idea"
    assert_no_field "Comment"
    assert_no_button "Archive only"
    assert_no_button "Comment actions"
    assert_no_selector "section[aria-labelledby='change-request']"
    assert_no_button "Start exploring"
    assert_no_button "Cancel request"
    assert_no_field "Agent"
  end

  test "archived change with its agent: no request button, Cancel request, Release or agent menu" do
    change = put_on(@project.project_changes.create!(name: "fix-login", phase: "implementing"), @fish)
    ask(change, "archive")
    change.archive!(by: @user)
    visit_change(change.id)

    assert_text "This change was archived on"
    assert_no_button "Archive and sync specs"
    assert_no_button "Cancel request"
    assert_no_button "Release Fish"
    assert_no_field "Agent"
  end

  # Requests on the change page

  test "start exploring: the request waits for a free agent, with Cancel request instead of Start exploring" do
    change = @project.project_changes.create!(name: "export-csv")
    visit_change("export-csv")

    within(request_area) { assert_field "Agent", with: "" }
    click_button "Start exploring"

    within(request_area) do
      assert_select "Agent", selected: "Any free agent"
      assert_text "will take it"
      assert_button "Cancel request"
    end
    assert_no_button "Start exploring"
    assert_equal [ [ "explore", "waiting" ] ], change.requests.pluck(:kind, :state)
  end

  test "button for the phase: Implement in Proposed" do
    @project.project_changes.create!(name: "export-csv", phase: "proposed")
    visit_change("export-csv")

    assert_button "Implement"
    assert_no_button "Start exploring"
  end

  test "comment with the step: the comment is in the thread, the field is empty, and the implement request is open" do
    change = @project.project_changes.create!(name: "export-csv", phase: "proposed")
    visit_change("export-csv")

    within(thread) { fill_in "Comment", with: "Start with the API." }
    within(request_area) do
      assert_text "Your comment below goes with it."
      click_button "Implement"
    end

    within(thread) do
      assert_selector ".comment", text: "Start with the API."
      assert_field "Comment", with: ""
    end
    within(request_area) { assert_button "Cancel request" }
    assert_equal [ [ "implement", "waiting" ] ], change.requests.pluck(:kind, :state)
    assert_equal [ "Start with the API." ], change.comments.pluck(:body)
  end

  # Spec web-client, "Keyboard shortcut to post a comment"

  test "Cmd+Enter in the comment field: the comment is in the thread, the field is empty, and no implement request was asked for" do
    change = @project.project_changes.create!(name: "export-csv", phase: "proposed")
    visit_change("export-csv")

    within(thread) do
      fill_in "Comment", with: "No archived tasks."
      find_field("Comment").send_keys([ :meta, :enter ])
      assert_selector ".comment", text: "No archived tasks."
      assert_field "Comment", with: ""
    end

    # The comment asks for a reply, as one posted with the button does, and for no step.
    assert_equal [ "No archived tasks." ], change.comments.pluck(:body)
    assert_equal [ "reply" ], change.requests.pluck(:kind)
  end

  # Spec web-client, "Keyboard shortcut to save an edited comment"

  test "Cmd+Enter in the edit form of a comment: the thread shows the comment with the new text" do
    change = @project.project_changes.create!(name: "export-csv", phase: "proposed")
    comment = change.comments.create!(author: @user, body: "No archived tasks.")
    visit_change("export-csv")

    within(thread) do
      within(".comment") do
        click_button "Comment actions"
        click_button "Edit comment"
        find("textarea").set("No archived tasks, please.").send_keys([ :meta, :enter ])
        assert_selector ".comment__text", text: "No archived tasks, please."
        assert_no_selector "textarea"
      end
      assert_selector ".comment", count: 1
    end
    assert_equal "No archived tasks, please.", comment.reload.body
  end

  test "queued for a busy agent: the request is queued for Fish, who is working on export-csv" do
    run_step(@project.project_changes.create!(name: "export-csv", phase: "proposed"), "implement", finish: false)
    @project.project_changes.create!(name: "add-tags", agent: @fish)
    visit_change("add-tags")

    click_button "Start exploring"

    within(request_area) do
      assert_button "Cancel request"
      assert_select "Agent", selected: "Fish — working on export-csv"
      assert_text "will take it"
    end
  end

  test "queued while the agent works elsewhere: the reply request of export-csv is queued for Fish, working on add-tags" do
    export = put_on(@project.project_changes.create!(name: "export-csv", phase: "exploring"), @fish)
    tags = @project.project_changes.create!(name: "add-tags", phase: "proposed", agent: @fish)
    assert_equal tags, run_step(tags, "implement", finish: false).change
    export.ask_reply_after(export.comments.create!(author: @user, body: "No archived tasks, please."))
    visit_change("export-csv")

    within(request_area) do
      assert_selector "[role=status]", text: "Queued for Fish, working on add-tags"
      assert_button "Cancel request"
    end
    assert_equal [ [ "reply", "waiting" ] ], export.requests.pluck(:kind, :state)
  end

  test "queued while the agent works in a project the member does not share: the reply request is queued for Fish, busy elsewhere" do
    export = put_on(@project.project_changes.create!(name: "export-csv", phase: "exploring"), @fish)
    projects(:side).memberships.create!(user: @fish)
    sync = projects(:side).project_changes.create!(name: "sync-docs")
    ChangeRequest.ask!(change: sync, kind: "explore", by: users(:two))
    assert_equal sync, ChangeRequest.take!(project: projects(:side), agent: @fish).change
    export.ask_reply_after(export.comments.create!(author: @user, body: "No archived tasks, please."))
    visit_change("export-csv")

    within(request_area) { assert_selector "[role=status]", text: "Queued for Fish, busy in another project" }
  end

  test "taken request: Fish has been working on it since it took it, with Cancel request and Release Fish" do
    change = @project.project_changes.create!(name: "export-csv", phase: "proposed")
    ask(change, "implement")
    ChangeRequest.take!(project: @project, agent: @fish)
    visit_change("export-csv")

    within(request_area) do
      assert_selector "[role=status]", text: "Fish has been working on it since"
      assert_button "Cancel request"
      assert_button "Release Fish"
      assert_no_field "Agent"
    end
  end

  test "blocked: the tab shows the waiting marker, and the page says Fish's context is full and offers Release Fish" do
    change = @project.project_changes.create!(name: "export-csv", phase: "proposed")
    ask(change, "implement")
    ChangeRequest.take!(project: @project, agent: @fish)
    Change.block_for_full_context!(project: @project, agent: @fish)

    visit "/app/projects/#{@project.id}/board/changes/export-csv"
    assert_selector "[role=tab] .waiting-marker"
    visit_change("export-csv")

    within(request_area) do
      assert_selector "[role=status]", text: "The context of Fish is full. The change is blocked until you release Fish."
      assert_button "Release Fish"
    end
  end

  # Context meter (context-window-tracking design.md, decision 7)

  # A reading of request's context, as Fish's worker sends it.
  def add_reading(request, tokens:, window: 1_000_000, at: Time.current, effort: nil)
    seq = request.context_readings.count + 1
    request.add_output!(stream: STREAM, lines: [],
      readings: [ { seq:, read_at: at, provider: "anthropic", model: "claude-opus-5-5", effort:, tokens:, window: } ])
  end

  def implementing(name = "export-csv")
    ask(@project.project_changes.create!(name:, phase: "proposed"), "implement")
    ChangeRequest.take!(project: @project, agent: @fish)
  end

  def meter = within(request_area) { find("[data-testid=context-meter]") }

  test "context meter, agent at work: a bar filled to 28%, with 277k / 1M · 28% and the model" do
    add_reading(implementing, tokens: 277_113)
    visit_change("export-csv")

    assert_equal [ "meter", "0", "1000000", "277113", "277k / 1M · 28%" ], %w[role aria-valuemin aria-valuemax aria-valuenow aria-valuetext].map { |name| meter[name] }
    assert_equal [ "277k / 1M · 28%", "claude-opus-5-5" ], [ meter.find(".context-meter__text", visible: :all).text, meter.find(".context-meter__model", visible: :all).text ]
    assert_match(/inline-size: 28%/, meter.find(".context-meter__fill", visible: :all)[:style])
  end

  test "context meter, no reading yet: none" do
    implementing
    visit_change("export-csv")

    within(request_area) do
      assert_selector "[role=status]", text: "Fish has been working on it since"
      assert_no_selector "[data-testid=context-meter]"
    end
  end

  test "context meter, agent released: the meter goes with the agent" do
    add_reading(implementing, tokens: 277_113)
    visit_change("export-csv")
    within(request_area) { assert_selector "[role=meter]" }

    click_button "Release Fish"

    within(request_area) do
      assert_field "Agent", with: ""
      assert_no_selector "[data-testid=context-meter]"
    end
  end

  test "context meter, tooltip: provider, model, that no effort was reported, the exact tokens and window, and when" do
    add_reading(implementing, tokens: 277_113, at: 2.minutes.ago)
    visit_change("export-csv")

    expected = "anthropic · claude-opus-5-5 · effort: not reported · 277,113 of 1,000,000 tokens · 2 minutes ago"
    assert_equal [ expected, expected ], [ meter[:title], meter["aria-label"] ]
  end

  test "context meter, window not known: 41k tokens and no bar" do
    add_reading(implementing, tokens: 41_200, window: nil, effort: "high")
    visit_change("export-csv")

    assert_match(/\A41k tokens/, meter.text)
    assert_nil meter[:role]
    assert_no_selector "[data-testid=context-meter] .context-meter__track", visible: :all
    assert_match(/effort: high · 41,200 tokens, window not known yet/, meter[:title])
  end

  test "context meter, near the limit: 830k / 1M · 83% in the warning colour" do
    add_reading(implementing, tokens: 830_000)
    visit_change("export-csv")

    assert_equal "830k / 1M · 83%", meter["aria-valuetext"]
    assert_includes meter[:class], "context-meter--warning"
    assert_equal "rgba(138, 83, 0, 1)", meter.find(".context-meter__text", visible: :all).native.css_value("color")
  end

  test "context meter, blocked: a full bar in the danger colour that says full" do
    add_reading(implementing, tokens: 900_000)
    Change.block_for_full_context!(project: @project, agent: @fish)
    visit_change("export-csv")

    assert_equal [ "900k / 1M · full", "1000000" ], [ meter["aria-valuetext"], meter["aria-valuenow"] ]
    assert_includes meter[:class], "context-meter--full"
    assert_match(/inline-size: 100%/, meter.find(".context-meter__fill", visible: :all)[:style])
    assert_equal "rgba(179, 38, 30, 1)", meter.find(".context-meter__fill", visible: :all).native.css_value("background-color")
  end

  test "context in the history: Fish finished exploring · 96k / 1M (10%)" do
    change = @project.project_changes.create!(name: "export-csv")
    ask(change, "explore")
    request = ChangeRequest.take!(project: @project, agent: @fish)
    add_reading(request, tokens: 96_400)
    request.finish!(by: @fish, outcome: "done", comment: "Archived tasks too?")
    visit_change("export-csv")

    within(thread) { assert_selector ".thread-event", text: "Fish (agent) finished exploring · 96k / 1M (10%)" }
  end

  # Effort (spec web-client, "Effort slider", "Effort on the change page" and
  # "Restart a step from the change page"; model-effort design.md, decision 6)

  def slider = find_field("Effort", type: "range")

  # The slider's level, as shown and as given to assistive technology.
  def assert_effort(name)
    assert_field("Effort", type: "range") { |field| field["aria-valuetext"] == name }
    assert_selector ".effort-slider__name", text: /\A#{name}\z/
  end

  def press(*keys) = slider.send_keys(*keys)

  def wait_for_effort(change, effort)
    Timeout.timeout(5) { sleep 0.05 until change.reload.effort == effort }
  end

  # export-csv's implement request, taken by Fish with effort.
  def implementing_with(effort)
    change = @project.project_changes.create!(name: "export-csv", phase: "proposed", effort:)
    [ change, take_step(change, "implement") ]
  end

  NEXT_STEP = "applies from the next step".freeze
  RESTART_STEP = "Restart step with this effort".freeze

  test "effort by keyboard: from medium the right arrow gives high, Home gives Auto by name, and each is saved" do
    change = @project.project_changes.create!(name: "export-csv", effort: "medium")
    visit_change("export-csv")
    assert_effort "medium"

    press :right
    assert_effort "high"
    wait_for_effort(change, "high")
    press :home
    assert_effort "Auto"
    wait_for_effort(change, nil)
    press :end
    assert_effort "max"
    wait_for_effort(change, "max")
  end

  test "several presses in a row: the last one is saved, and the slider stays at it" do
    change = @project.project_changes.create!(name: "export-csv")
    visit_change("export-csv")

    press :right, :right, :right, :right, :left

    assert_effort "high"
    wait_for_effort(change, "high")
    visit_change("export-csv")
    assert_effort "high"
  end

  test "effort that cannot be saved: an error, and the slider is back at Auto" do
    change = @project.project_changes.create!(name: "export-csv")
    visit_change("export-csv")
    execute_script(<<~JS)
      const send = window.fetch
      window.fetch = (url, options) => options?.method === "PATCH" ? Promise.reject(new TypeError("offline")) : send(url, options)
    JS

    press :right, :right, :right

    assert_selector ".toast", text: /connection|network|offline/i
    assert_effort "Auto"
    assert_nil change.reload.effort
  end

  test "effort of an archived change: as text, without a slider" do
    change = @project.project_changes.create!(name: "fix-login", effort: "high")
    change.archive!
    visit_change(change.id)

    assert_selector ".change-header__meta", text: "Effort: high"
    assert_no_field "Effort"
  end

  test "moved during a step: the step keeps medium and max applies next; restarted, Fish still works on it and the note is gone" do
    change, request = implementing_with("medium")
    visit_change("export-csv")
    within(request_area) { assert_no_text NEXT_STEP }

    press :end

    within(request_area) do
      assert_text "The running step keeps medium; max applies from the next step."
      assert_text "The agent is interrupted, and then carries on."
      assert_equal "medium", request.reload.effort
      click_button RESTART_STEP
      assert_no_button RESTART_STEP
      assert_no_text NEXT_STEP
      assert_selector "[role=status]", text: "Fish has been working on it since"
    end
    assert_effort "max"
    assert_equal [ "max", "taken", @fish ], request.reload.then { |step| [ step.effort, step.state, step.taken_by ] }
    assert_equal "max", change.reload.effort
  end

  test "moved back: neither the note nor the button" do
    change, = implementing_with("medium")
    visit_change("export-csv")
    press :right
    assert_button RESTART_STEP

    press :left

    assert_no_button RESTART_STEP
    assert_no_text NEXT_STEP
    wait_for_effort(change, "medium")
  end

  test "no running step: moving the slider of a change whose request waits shows neither the note nor the button" do
    change = @project.project_changes.create!(name: "add-tags")
    ask(change, "explore")
    visit_change("add-tags")

    press :end

    wait_for_effort(change, "max")
    assert_effort "max"
    assert_no_button RESTART_STEP
    assert_no_text NEXT_STEP
  end

  test "blocked change with another effort: the note without a restart" do
    change, = implementing_with("medium")
    Change.block_for_full_context!(project: @project, agent: @fish)
    change.reload.update!(effort: "max")
    visit_change("export-csv")

    within(request_area) { assert_text NEXT_STEP }
    assert_no_button RESTART_STEP
  end

  test "step finished before the restart: the page says why it is refused, and shows the change as it is" do
    change, request = implementing_with("medium")
    visit_change("export-csv")
    press :end
    wait_for_effort(change, "max")
    assert_button RESTART_STEP
    request.reload.finish!(by: @fish, outcome: "done", comment: "Done.")

    click_button RESTART_STEP

    assert_selector ".toast", text: "No agent is working on this request"
    assert_no_button RESTART_STEP
  end

  test "a slider being dragged stays where it is held while the page reloads, and its level is saved once it is let go" do
    change, = implementing_with(nil)
    visit_change("export-csv")
    width = slider.evaluate_script("this.getBoundingClientRect().width").to_i
    thumb = -(width / 2) + 8
    mouse = page.driver.browser.action
    mouse.move_to(slider.native, thumb, 0).click_and_hold.move_by(width - 16, 0).perform
    assert_effort "max"
    assert_nil change.reload.effort

    # Another member's choice comes with the reload.
    change.update!(effort: "low")
    after_refresh { assert_text "The running step keeps Auto; low applies from the next step." }
    assert_effort "max"

    page.driver.browser.action.release.perform
    wait_for_effort(change, "max")
    assert_effort "max"
  end

  test "a slider let go where it was: nothing is saved, and it follows the change again" do
    change, = implementing_with(nil)
    visit_change("export-csv")
    width = slider.evaluate_script("this.getBoundingClientRect().width").to_i
    page.driver.browser.action.move_to(slider.native, -(width / 2) + 8, 0).click_and_hold.move_by(width - 16, 0).move_by(16 - width, 0).release.perform
    assert_effort "Auto"

    change.update!(effort: "high")
    after_refresh { assert_effort "high" }
  end

  test "agent picks it up: without reloading, the page shows Fish working, then Fish's questions and no open request" do
    change = @project.project_changes.create!(name: "export-csv")
    ask(change, "explore")
    visit_change("export-csv")
    within(request_area) { assert_select "Agent", selected: "Any free agent" }

    request = ChangeRequest.take!(project: @project, agent: @fish)
    using_wait_time(15) do
      within(request_area) { assert_selector "[role=status]", text: "Fish has been working on it since" }
    end

    request.finish!(by: @fish, outcome: "done", comment: "Should archived tasks go into the file?")
    using_wait_time(15) do
      within(thread) { assert_selector ".comment", text: "Should archived tasks go into the file?" }
    end
    assert_no_button "Cancel request"
    assert_button "Write the proposal"
  end

  test "cancel: no open request, and Start exploring again" do
    change = @project.project_changes.create!(name: "export-csv")
    ask(change, "explore")
    visit_change("export-csv")

    click_button "Cancel request"

    assert_button "Start exploring"
    assert_no_button "Cancel request"
    assert_equal "cancelled", change.requests.sole.state
  end

  test "pick another agent: Heron is picked" do
    heron = create_agent(@project, name: "Heron").user
    check_in(heron)
    change = @project.project_changes.create!(name: "add-tags", agent: @fish)
    visit_change("add-tags")
    within(request_area) { assert_select "Agent", selected: "Fish — offline" }

    within(request_area) { select "Heron — free", from: "Agent" }

    within(request_area) { assert_select "Agent", selected: "Heron — free" }
    assert_text "Heron is picked"
    assert_equal heron, change.reload.agent
  end

  test "release: no agent, the agent menu, and a line saying that the member released Fish" do
    change = put_on(@project.project_changes.create!(name: "export-csv", phase: "exploring"), @fish)
    visit_change("export-csv")
    within(request_area) { assert_selector "[role=status]", text: "Fish is on this change" }

    click_button "Release Fish"

    within(request_area) do
      assert_field "Agent", with: ""
      assert_no_button "Release Fish"
    end
    within(thread) { assert_selector ".thread-event", text: "User One released Fish (agent)" }
    assert_nil change.reload.agent
  end

  test "reply note: posting asks Fish to reply" do
    put_on(@project.project_changes.create!(name: "export-csv", phase: "exploring"), @fish)
    visit_change("export-csv")

    within(thread) { assert_text "Posting asks Fish to reply." }
  end

  test "request lines in the thread: the member asking for exploring, Fish taking and finishing it, then Fish's questions" do
    change = @project.project_changes.create!(name: "export-csv")
    ask(change, "explore")
    ChangeRequest.take!(project: @project, agent: @fish).finish!(by: @fish, outcome: "done", comment: "Archived tasks too?")
    visit_change("export-csv")

    within(thread) do
      items = all("ol > li").map(&:text)
      assert_match(/User One asked for exploring/, items[0])
      assert_match(/Fish \(agent\) started exploring/, items[1])
      assert_match(/Fish \(agent\) moved the change to Exploring/, items[2])
      assert_match(/Fish \(agent\) finished exploring/, items[3])
      assert_match(/Archived tasks too\?/, items[4])
    end
  end

  # Changes screen after archiving

  def changes_path = "/app/projects/#{@project.id}/changes"

  test "archive from the page: the changes screen lists the change under the archived ones, with a message and no dialog" do
    change = @project.project_changes.create!(name: "fix-login")
    visit_change("fix-login")

    click_button "Archive only"
    within("dialog[open]") { click_button "Archive only" }

    assert_text "“fix-login” was archived"
    assert_current_path changes_path
    assert_no_open_dialog
    assert_no_selector ".change", text: "fix-login"
    find("summary", text: "Archived changes (1)").click
    assert_selector ".archived-change", text: "fix-login"
    assert change.reload.archived?
  end

  test "archive from the page opened by its id, with an idea being edited: going back does not show the change as open" do
    change = @project.project_changes.create!(name: "fix-login", idea: "People cannot sign in")
    ask(change, "explore")
    visit changes_path
    visit_change(change.id)
    within(request_area) { assert_button "Cancel request" }
    click_button "Edit idea"
    find_field("Idea").set("Nobody can sign in")

    click_button "Archive only"
    within("dialog[open]") { click_button "Archive only" }
    assert_text "“fix-login” was archived"
    assert_current_path changes_path
    assert_equal [ true, "People cannot sign in" ], change.reload.then { |archived| [ archived.archived?, archived.idea ] }

    go_back
    # The browser may bring the screen back as it was; its next refresh puts it right.
    using_wait_time(20) { assert_selector "summary", text: "Archived changes (1)" }
    assert_no_selector ".change", text: "fix-login"
    assert_no_button "Archive only"

    visit_change(change.id)
    assert_text "This change was archived on"
    within(idea_section) { assert_text "People cannot sign in" }
    within(thread) { assert_text "User One cancelled" }
    assert_no_field "Comment"
    assert_no_button "Archive only"
    assert_no_button "Cancel request"
  end

  test "archiving while the server cannot be reached: the dialog stays open with an error, and the change stays open" do
    change = @project.project_changes.create!(name: "fix-login")
    visit_change("fix-login")
    execute_script(<<~JS)
      const send = window.fetch
      window.fetch = (url, options) => String(url).includes("/archival") ? Promise.reject(new TypeError("offline")) : send(url, options)
    JS

    click_button "Archive only"
    within("dialog[open]") { click_button "Archive only" }

    assert_selector ".toast", text: /connection|network|offline/i
    assert_selector "dialog[open]", text: "Archive only: “fix-login”"
    assert_current_path page_path("fix-login")
    assert_not change.reload.archived?
  end

  # Archiving a change: what the dialog says

  NOT_SYNCED = "No agent is asked: the OpenSpec change is not archived and its specs are not synced."

  test "last step: with the specs archived and the branch merged, the dialog warns of nothing" do
    change = ready_change
    ask_merge(change)
    finish_merge(outcome: "done", commit: MERGED)
    visit_change "export-csv"

    click_button "Archive only"

    within("dialog[open]") do
      assert_text "“export-csv” leaves the board, and its tasks stay with it."
      assert_no_text NOT_SYNCED
      assert_no_text "not merged"
      click_button "Archive only"
    end
    assert_text "“export-csv” was archived"
    assert change.reload.archived?
  end

  test "not merged: after a conflict the dialog says that the branch has work that is not merged, and the change can still be archived" do
    change = failed_merge
    visit_change "export-csv"

    click_button "Archive only"

    within("dialog[open]") do
      assert_text "The branch export-csv has work that is not merged."
      assert_text "Its worktree on laptop is removed, and the branch stays."
      assert_no_text NOT_SYNCED
      click_button "Archive only"
    end
    assert_text "“export-csv” was archived"
    assert change.reload.archived?
  end

  test "specs not archived and not merged: the dialog says both" do
    done_change
    visit_change "export-csv"

    click_button "Archive only"

    within("dialog[open]") do
      assert_text "The branch export-csv has work that is not merged."
      assert_text NOT_SYNCED
    end
  end

  # Confirmations on the change page (double-archive-dialog design.md,
  # decision 3)

  # Also counts a dialog that has just opened: it fades in from opacity 0, at
  # which Selenium takes it for hidden.
  def assert_no_open_dialog = assert_no_selector("dialog[open]", visible: :all)

  # The page of other, then that of name through the changes screen, in one
  # document: going back two entries shows other on the same page component.
  def visit_after(other, name)
    visit_change(other)
    within(".side-nav") { click_link "Changes" }
    within(".change", text: name) { click_link name }
    assert_selector "h1", text: name
  end

  def go_back_to(other)
    execute_script("history.go(-2)")
    assert_current_path page_path(other)
    assert_selector "h1", text: other
  end

  test "archiving cancelled: the dialog closes, and the change stays open" do
    change = @project.project_changes.create!(name: "fix-login")
    visit_change("fix-login")

    click_button "Archive only"
    within("dialog[open]") { click_button "Cancel" }

    assert_no_open_dialog
    assert_button "Archive only"
    assert_not change.reload.archived?
  end

  test "another change while the archive dialog is open: its page shows no dialog, and both changes stay open" do
    changes = %w[add-labels fix-login].map { |name| @project.project_changes.create!(name:) }
    visit_after("add-labels", "fix-login")
    click_button "Archive only"
    assert_selector "dialog[open]", text: "Archive only: “fix-login”"

    go_back_to("add-labels")

    assert_no_open_dialog
    assert changes.none? { |change| change.reload.archived? }
  end

  test "another change while the restart confirmation is open: its page shows no dialog, and both ideas are unchanged" do
    labels = @project.project_changes.create!(name: "add-labels", idea: "Labels for tasks")
    export = explored_by_fish
    visit_after("add-labels", "export-csv")
    click_button "Edit idea"
    find_field("Idea").set("CSV and JSON")
    click_button "Save"
    assert_selector "dialog[open]", text: "Restart exploring?"

    go_back_to("add-labels")

    assert_no_open_dialog
    assert_equal [ "Labels for tasks", "CSV for weekly reports" ], [ labels, export ].map { |change| change.reload.idea }
  end

  test "unknown change: the page says it is archived or does not exist" do
    visit page_path("no-such-change")

    assert_selector "[role=status]", text: "The change “no-such-change” is archived or does not exist."
  end

  test "the board summary and the changes screen link to the page" do
    @project.project_changes.create!(name: "export-csv")
    visit "/app/projects/#{@project.id}/board"

    within("section[aria-label='Change']") { click_link "Open the change" }
    assert_current_path page_path("export-csv")
    assert_selector "h1", text: "export-csv"

    click_link "Changes", match: :first
    within(".change", text: "export-csv") { click_link "export-csv" }
    assert_current_path page_path("export-csv")
  end

  test "the page in Russian: phases and history lines in the viewer's language" do
    @user.update!(lang: "ru")
    change = @project.project_changes.create!(name: "export-csv")
    change.move_to!("exploring", by: @fish)
    visit page_path("export-csv")

    within("ol[aria-label='Фазы']") { assert_selector "li[aria-current=step]", text: "Исследование" }
    assert_text "Fish (агент): изменение переведено в фазу «Исследование»"

    click_button "Написать предложение"
    assert_text "User One: запрошено — написание предложения"
    assert_text "возьмётся за работу"
  end

  # Tabs (spec web-client, "Change page")

  test "thread first: the Thread tab is shown, with the idea and the thread across the width of the page" do
    @project.project_changes.create!(name: "export-csv", idea: "CSV for weekly reports")
    import(proposal: PROPOSAL)
    visit_change("export-csv")

    within(page_tabs) do
      assert_equal [ "Thread", "OpenSpec", "Log" ], all("[role=tab]").map(&:text)
      assert_selector "[role=tab][aria-selected=true]", text: "Thread"
    end
    within("[role=tabpanel][aria-labelledby='change-tab-thread']") { assert_text "CSV for weekly reports" }
    assert_no_selector "section[aria-labelledby='change-files']"
    widths = evaluate_script("[document.querySelector('.change-header').getBoundingClientRect().width, " \
      "document.getElementById('change-panel-thread').closest('.panel').getBoundingClientRect().width]")
    assert_in_delta widths.first, widths.last, 1
  end

  test "tab in the address: OpenSpec is shown again after a reload, and choosing tabs adds nothing to the history" do
    import(proposal: PROPOSAL)
    visit_change("export-csv")
    history = evaluate_script("history.length")

    show_tab "OpenSpec"
    within(files) { assert_selector "[role=tab][aria-selected=true]", text: "proposal.md" }
    assert_equal "tab=openspec", URI(current_url).query
    refresh

    within(page_tabs) { assert_selector "[role=tab][aria-selected=true]", text: "OpenSpec" }
    within(files) { assert_selector "[role=tabpanel] h1", text: "Proposal" }
    show_tab "Thread"
    assert_selector "h2", text: "Idea"
    assert_nil URI(current_url).query
    assert_equal history, evaluate_script("history.length")
  end

  test "page tabs work by keyboard" do
    import(proposal: PROPOSAL)
    visit_change("export-csv")

    within(page_tabs) { find("[role=tab][aria-selected=true]").send_keys(:arrow_right) }

    within(page_tabs) { assert_selector "[role=tab][aria-selected=true]", text: "OpenSpec" }
    assert_selector "section[aria-labelledby='change-files']"
    assert_equal "OpenSpec", evaluate_script("document.activeElement.textContent.trim()")
    within(page_tabs) { find("[role=tab][aria-selected=true]").send_keys(:arrow_left, :arrow_left) }
    within(page_tabs) { assert_selector "[role=tab][aria-selected=true]", text: "Log" }
  end

  test "comment kept across tabs: it goes with the implement request from the OpenSpec tab, and the field is empty after" do
    change = @project.project_changes.create!(name: "export-csv", phase: "proposed")
    visit_change("export-csv")

    within(thread) { fill_in "Comment", with: "Start with the API." }
    show_tab "OpenSpec"
    within(request_area) { click_button "Implement" }
    within(request_area) { assert_button "Cancel request" }
    show_tab "Thread"

    within(thread) do
      assert_selector ".comment", text: "Start with the API."
      assert_field "Comment", with: ""
    end
    assert_equal [ "implement" ], change.requests.pluck(:kind)
    assert_equal [ "Start with the API." ], change.comments.pluck(:body)
  end

  # Log tab

  test "no output yet: the tab says no agent has worked on the change through a worker, and is not live" do
    @project.project_changes.create!(name: "add-tags")
    visit_change("add-tags")

    show_tab "Log"

    within(log) { assert_text "No agent has worked on this change through bin/goalner-worker yet." }
    within(page_tabs) { assert_selector "[role=tab][aria-selected=true]", text: /\ALog\z/ }
  end

  test "earlier requests: the propose request's output is shown, and the explore request's when it is opened" do
    change = @project.project_changes.create!(name: "export-csv")
    run_step(change, "explore", "[10:00:00] Starting session for the explore request", "  Explored.")
    run_step(change, "propose", "[11:00:00] Continuing session for the propose request", "  Proposed.")
    visit_change("export-csv")

    show_tab "Log"

    within(log) do
      proposal, exploring = all("li")
      within(proposal) do
        assert_selector "button[aria-expanded=true]", text: "Writing the proposal"
        assert_text(/Fish \(agent\) · started .* · finished .* · Done/)
        assert_equal "[11:00:00] Continuing session for the propose request\n  Proposed.", find(".change-log__output").text
      end
      within(exploring) do
        assert_selector "button[aria-expanded=false]", text: "Exploring"
        assert_no_selector ".change-log__output"
        click_button "Exploring"
        assert_selector ".change-log__output", text: "  Explored."
      end
    end
  end

  test "output is text: markup and a Markdown table show as the characters the worker printed" do
    change = @project.project_changes.create!(name: "export-csv")
    run_step(change, "explore", "  <b>bold</b> and <script>window.injected = true</script>", "  | a | b |", "  |---|---|", "  | 1 | 2 |")
    visit_change("export-csv")

    show_tab "Log"

    within(log) do
      assert_equal "  <b>bold</b> and <script>window.injected = true</script>\n  | a | b |\n  |---|---|\n  | 1 | 2 |", find(".change-log__output").text
      assert_no_selector ".change-log__output b"
      assert_no_selector ".change-log__output table"
    end
    assert_nil evaluate_script("window.injected")
  end

  test "watch a run: the tab is live, and the lines Fish's worker prints appear at the end without reloading" do
    change = put_on(@project.project_changes.create!(name: "export-csv", phase: "proposed"), @fish)
    implement = run_step(change, "implement", "[14:05:00] Starting session for the implement request", finish: false)
    visit_change("export-csv")

    show_tab "Log"
    within(page_tabs) { assert_selector "[role=tab][aria-selected=true]", text: /\ALog\s+\(live\)\z/ }
    within(log) { assert_selector ".change-log__output", text: "Starting session for the implement request" }

    print_lines(implement, "  → Read: app/models/change.rb", "  Reading the model.")
    using_wait_time(6) do
      within(log) { assert_selector ".change-log__output", text: /Starting session.*\n  → Read: app\/models\/change\.rb\n  Reading the model\.\z/ }
    end
    assert_current_path(/tab=log/)
  end

  test "reading back: lines a member reads stay in place while new ones arrive, and the tab offers a way back to the end" do
    change = put_on(@project.project_changes.create!(name: "export-csv", phase: "proposed"), @fish)
    implement = run_step(change, "implement", *(1..200).map { |index| "  line #{index}" }, finish: false)
    visit_change("export-csv")
    show_tab "Log"
    within(log) { assert_selector ".change-log__output", text: "line 200" }
    box = "#change-log-output-#{implement.id} .change-log__output"
    following = scroll_state(box)
    assert_in_delta following["height"] - following["client"], following["top"], 4, "a new output shows its end"

    execute_script("document.querySelector(#{box.to_json}).scrollTop = 100")
    print_lines(implement, "  line 201")

    using_wait_time(6) { within(log) { assert_button "Jump to the end" } }
    within(log) { assert_selector ".change-log__output", text: "line 201" }
    assert_equal 100, scroll_state(box)["top"]
    within(log) { click_button "Jump to the end" }
    within(log) { assert_no_button "Jump to the end" }
    at_end = scroll_state(box)
    assert_in_delta at_end["height"] - at_end["client"], at_end["top"], 4
  end

  # Tool calls in the Log tab (spec web-client, "Tool calls in the Log tab";
  # add-tool-results-to-run-log design.md, decision 9)

  # The lines of a tool call, as a worker sends them, and its result.
  def print_call(request, call_id, *texts)
    first = request.reload.output_lines_count + 1
    request.add_output!(stream: STREAM, lines: texts.each_with_index.map { |text, index| { seq: first + index, text:, call_id: } })
  end

  def send_result(request, call_id, text, error: false, cut: false)
    request.add_output!(stream: STREAM, lines: [], results: [ { call_id:, text:, error:, cut: } ])
  end

  def call_button(text) = find("button.change-log__call", text:)

  # export-csv's implement request, done, that ran bin/rails test.
  def tested_change
    change = @project.project_changes.create!(name: "export-csv")
    implement = run_step(change, "implement", "[14:05:00] Starting session for the implement request")
    print_call(implement, "toolu_test", "  → Bash: bin/rails test")
    print_lines(implement, "  The tests pass.")
    send_result(implement, "toolu_test", "Running 40 tests\n40 runs, 0 failures")
    implement
  end

  test "open a command's output: clicking the call shows its result below it, and clicking again hides it" do
    implement = tested_change
    visit_change("export-csv")
    show_tab "Log"

    within(log) do
      button = call_button("→ Bash: bin/rails test")
      assert_equal "false", button["aria-expanded"]
      assert_equal "change-log-result-#{implement.id}-#{implement.output_lines.second.id}", button["aria-controls"]
      button.click
      assert_selector "##{button['aria-controls']} pre", text: /\ARunning 40 tests\n40 runs, 0 failures\z/
      assert_equal "true", button["aria-expanded"]
      assert_text(/→ Bash: bin\/rails test\s+Running 40 tests\s+40 runs, 0 failures\s+The tests pass\./)

      button.click
      assert_no_selector "##{button['aria-controls']} pre"
      assert_equal "false", button["aria-expanded"]
    end
  end

  test "keyboard: Enter on a tool call's line opens its result, and the line says it is open" do
    tested_change
    visit_change("export-csv")
    show_tab "Log"

    within(log) do
      call_button("→ Bash: bin/rails test").send_keys(:enter)
      assert_selector "button.change-log__call[aria-expanded=true]", text: "→ Bash: bin/rails test"
      assert_selector ".change-log__result pre", text: "40 runs, 0 failures"
    end
  end

  test "call of several lines: the four lines form one control, and clicking it opens the call's result" do
    change = @project.project_changes.create!(name: "export-csv")
    implement = run_step(change, "implement", "[14:05:00] Starting session")
    print_call(implement, "toolu_heredoc", "  → Bash: cat > notes.txt <<'EOF'", "          one", "          two", "          EOF")
    send_result(implement, "toolu_heredoc", "")
    visit_change("export-csv")
    show_tab "Log"

    within(log) do
      assert_selector "button.change-log__call", count: 1
      button = call_button("cat > notes.txt")
      assert_equal "→ Bash: cat > notes.txt <<'EOF'\n          one\n          two\n          EOF", button.text.strip
      button.click
      assert_selector "##{button['aria-controls']} pre", visible: :all
      assert_equal "true", button["aria-expanded"]
    end
  end

  test "failed call: the result shows the error, and says in text that the call failed" do
    change = @project.project_changes.create!(name: "export-csv")
    implement = run_step(change, "implement", "[14:05:00] Starting session")
    print_call(implement, "toolu_read", "  → Read: missing.rb")
    send_result(implement, "toolu_read", "<tool_use_error>File does not exist.</tool_use_error>", error: true)
    visit_change("export-csv")
    show_tab "Log"

    within(log) do
      call_button("→ Read: missing.rb").click
      within(".change-log__result") do
        assert_selector "p", text: "Failed"
        assert_selector "pre", text: "<tool_use_error>File does not exist.</tool_use_error>"
      end
    end
  end

  test "result is text: markup in a result shows as its characters, and runs nothing; a cut result says so" do
    change = @project.project_changes.create!(name: "export-csv")
    implement = run_step(change, "implement", "[14:05:00] Starting session")
    print_call(implement, "toolu_cat", "  → Read: page.html")
    send_result(implement, "toolu_cat", "<script>window.injected = true</script><b>bold</b>" + ("x" * 100_000))
    visit_change("export-csv")
    show_tab "Log"

    within(log) do
      call_button("→ Read: page.html").click
      within(".change-log__result") do
        assert_selector "pre", text: "<script>window.injected = true</script><b>bold</b>"
        assert_no_selector "pre b"
        assert_text "The result was cut at 100,000 characters."
      end
    end
    assert_nil evaluate_script("window.injected")
  end

  # Tool result not available (spec web-client, "Tool result not available")

  test "command still running: the tab says the result has not arrived yet, and shows it within seconds of the worker sending it" do
    change = put_on(@project.project_changes.create!(name: "export-csv", phase: "proposed"), @fish)
    implement = run_step(change, "implement", "[14:05:00] Starting session", finish: false)
    print_call(implement, "toolu_test", "  → Bash: bin/rails test")
    visit_change("export-csv")
    show_tab "Log"

    within(log) do
      call_button("→ Bash: bin/rails test").click
      assert_selector ".change-log__result", text: "The result has not arrived yet."
    end
    send_result(implement, "toolu_test", "40 runs, 0 failures")

    using_wait_time(6) { within(log) { assert_selector ".change-log__result pre", text: "40 runs, 0 failures" } }
    within(log) { assert_no_text "The result has not arrived yet." }
  end

  test "result dropped: a call of a finished request with no result says that none was kept" do
    change = @project.project_changes.create!(name: "export-csv")
    implement = run_step(change, "implement", "[14:05:00] Starting session")
    print_call(implement, "toolu_big", "  → Bash: cat huge.log")
    implement.update_columns(results_cut: true)
    visit_change("export-csv")
    show_tab "Log"

    within(log) do
      call_button("→ Bash: cat huge.log").click
      assert_selector ".change-log__result", text: "No result was kept for this call."
    end
  end

  # Failed calls marked (spec web-client, "Failed calls marked")

  DANGER = "rgb(179, 38, 30)".freeze

  def color_of(element) = evaluate_script("getComputedStyle(arguments[0]).color", element)

  test "failed command in red: a failed call's line is red and says it failed before it is opened, and other calls are not" do
    change = @project.project_changes.create!(name: "export-csv")
    implement = run_step(change, "implement", "[14:05:00] Starting session")
    print_call(implement, "toolu_ls", "  → Bash: ls /no/such/directory")
    print_call(implement, "toolu_pwd", "  → Bash: pwd")
    send_result(implement, "toolu_ls", "ls: /no/such/directory: No such file or directory", error: true)
    send_result(implement, "toolu_pwd", "/home/fish")
    visit_change("export-csv")
    show_tab "Log"

    within(log) do
      failed = call_button("→ Bash: ls /no/such/directory")
      assert_equal "false", failed["aria-expanded"]
      assert_equal DANGER, color_of(failed)
      assert_selector "button.change-log__call .visually-hidden", text: "Failed", visible: :all, count: 1
      assert_equal "→ Bash: ls /no/such/directory Failed", evaluate_script("arguments[0].textContent", failed).strip
      assert_not_equal DANGER, color_of(call_button("→ Bash: pwd"))
    end
  end

  test "fails while shown: a call of a taken request turns red within seconds of its failed result arriving" do
    change = put_on(@project.project_changes.create!(name: "export-csv", phase: "proposed"), @fish)
    implement = run_step(change, "implement", "[14:05:00] Starting session", finish: false)
    print_call(implement, "toolu_test", "  → Bash: bin/rails test")
    visit_change("export-csv")
    show_tab "Log"
    within(log) { assert_not_equal DANGER, color_of(call_button("→ Bash: bin/rails test")) }

    send_result(implement, "toolu_test", "1 failure", error: true)

    using_wait_time(6) { within(log) { assert_selector "button.change-log__call--failed", text: "→ Bash: bin/rails test" } }
    within(log) { assert_equal DANGER, color_of(call_button("→ Bash: bin/rails test")) }
  end

  test "output from before tool results: its tool call lines are plain lines that open nothing" do
    change = @project.project_changes.create!(name: "export-csv")
    run_step(change, "explore", "[10:00:00] Starting session", "  → Bash: git status", "  → Read: app/models/change.rb")
    visit_change("export-csv")
    show_tab "Log"

    within(log) do
      assert_selector ".change-log__output", text: "→ Read: app/models/change.rb"
      assert_no_selector "button.change-log__call"
    end
  end

  # Workspace on the change page (add-runners-and-workspaces)

  def workspace_area = find("section[aria-labelledby='change-workspace']")

  test "workspace shown: the runner, the path with a copy control, the branch, the base branch, the commit and uncommitted changes" do
    change = @project.project_changes.create!(name: "export-csv", phase: "exploring")
    laptop = Runner.issue(user: @user, name: "laptop").tap(&:save!)
    workspace = Workspace.create!(change:, runner: laptop, path: "/home/bob/goalner/workspaces/GOAL/export-csv", branch: "export-csv", base_branch: "main")
    workspace.checkpoint!(head_commit: "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678", uncommitted: true)

    visit_change "export-csv"

    assert_text "Base branch main"
    within(workspace_area) do
      assert_selector "h2", text: "Workspace on laptop"
      assert_field "Path", with: "/home/bob/goalner/workspaces/GOAL/export-csv"
      assert_text "Branch export-csv"
      assert_text "Active"
      assert_text(/At a1b2c3d, with uncommitted changes, .+/)
      assert_no_text "a1b2c3d4"
      execute_script("navigator.clipboard.writeText = async (text) => { window.__copied = text }")
      click_button "Copy path"
    end
    assert_equal "/home/bob/goalner/workspaces/GOAL/export-csv", evaluate_script("window.__copied")
  end

  test "base branch before work starts: main without an edit action, and no workspace" do
    @project.project_changes.create!(name: "add-tags")

    visit_change "add-tags"

    assert_text "Base branch main"
    assert_no_selector "button", text: /base branch/i
    assert_no_selector "section[aria-labelledby='change-workspace']"
  end

  test "a kept workspace is marked as kept because of uncommitted changes" do
    change = @project.project_changes.create!(name: "fix-login")
    laptop = Runner.issue(user: @user, name: "laptop").tap(&:save!)
    Workspace.create!(change:, runner: laptop, path: "/w/fix-login", branch: "fix-login", base_branch: "main", state: "kept")
    change.archive!

    visit_change change.id

    within(workspace_area) { assert_text "Kept: it holds uncommitted changes" }
  end

  # Session on the change page and Note on a running session (show-session-id)

  # A change named name with a workspace on laptop, unless told otherwise.
  def change_with_workspace(name, workspace: true)
    @project.project_changes.create!(name:).tap do |change|
      Workspace.create!(change:, runner: laptop, path: "/w/#{name}", branch: name, base_branch: "main") if workspace
    end
  end

  # change with Fish on it in a stint with a session; the session.
  def session_on(change)
    put_on(change, @fish).give_session!
    change.reload.agent_session_id.tap { |session| assert session.present? }
  end

  test "session below the workspace: the resume command after the branch, state and checkpoint, copied whole, with no note while no request is taken" do
    session = session_on(change_with_workspace("export-csv"))

    visit_change "export-csv"

    area = workspace_area
    within(area) do
      assert_text "Session id"
      assert_selector "code", exact_text: "claude --resume #{session}"
      text = area.text
      assert_operator text.index("Branch export-csv"), :<, text.index("No checkpoint yet")
      assert_operator text.index("No checkpoint yet"), :<, text.index("Session id")
      assert_operator text.index("Session id"), :<, text.index("Path")
      assert_no_text "is running this session"
      execute_script("navigator.clipboard.writeText = async (text) => { window.__copied = text }")
      click_button "Copy command"
    end
    assert_equal "claude --resume #{session}", evaluate_script("window.__copied")
  end

  test "running session: while Fish has taken the change's request, the row says that Fish's worker is running it" do
    change = change_with_workspace("export-csv")
    ask(change, "explore")
    ChangeRequest.take!(project: @project, agent: @fish, runner: laptop)
    check_in(@fish)

    visit_change "export-csv"

    within(workspace_area) do
      assert_selector "code", exact_text: "claude --resume #{change.reload.agent_session_id}"
      assert_text "Fish's worker is running this session: resuming it now would split the conversation."
    end
  end

  test "no session row: without a workspace, after a release, and on an archived change" do
    session_on(change_with_workspace("add-tags", workspace: false))
    released = change_with_workspace("fix-login")
    session_on(released)
    released.release_agent!(by: @user)
    archived = change_with_workspace("old-work")
    session_on(archived)
    archived.archive!

    visit_change "add-tags"
    assert_no_text "claude --resume"
    assert_no_selector "section[aria-labelledby='change-workspace']"

    visit_change "fix-login"
    within(workspace_area) do
      assert_text "Branch fix-login"
      assert_no_text "Session id"
    end

    visit_change archived.id
    within(workspace_area) do
      assert_text "Branch old-work"
      assert_no_text "Session id"
    end
  end

  # Reset to idea (spec web-client, "Reset button on the change page" to
  # "Workspace being discarded on the change page"; full-restart-button
  # design.md, decision 10)

  # export-csv in Implementing with an imported proposal, a comment, a
  # workspace on laptop, a card added by hand, and an implement request that
  # Fish took and prints lines for.
  def change_at_work
    change = import(proposal: PROPOSAL)
    change.update_columns(idea: "CSV for weekly reports")
    Workspace.create!(change:, runner: laptop, path: "/w/export-csv", branch: "export-csv", base_branch: "main")
    change.comments.create!(author: @user, body: "Mind the header row")
    @project.tasks.create!(title: "Added by hand", creator: @user, change:, status: statuses(:goal_todo))
    ask(change, "implement")
    request = ChangeRequest.take!(project: @project, agent: @fish, runner: laptop)
    print_lines(request, "Starting session for the implement request")
    check_in(@fish)
    change.reload
  end

  def confirm_reset = within("dialog[open]") { click_button "Reset to idea" }

  test "reset offered: next to Archive only past Idea, and neither on an idea nor on an archived change" do
    import
    @project.project_changes.create!(name: "add-tags")
    archived = @project.project_changes.create!(name: "fix-login", phase: "proposed").tap(&:archive!)

    visit_change "export-csv"
    assert_selector ".change-header__actions button", text: "Reset to idea"
    assert_selector ".change-header__actions button", text: "Archive only"

    visit_change "add-tags"
    assert_button "Archive only"
    assert_no_button "Reset to idea"

    visit_change archived.id
    assert_text "This change was archived on"
    assert_no_button "Reset to idea"
  end

  test "the reset dialog says what is lost, and cancelling changes nothing" do
    change = change_at_work
    visit_change "export-csv"

    click_button "Reset to idea"
    within("dialog[open]") do
      assert_text "Reset to idea: “export-csv”"
      assert_text "only its name, its idea, its effort and the picked agent stay"
      assert_text "the thread, the history, the run logs and the OpenSpec files"
      assert_text "2 cards, with their subtasks and comments"
      assert_text "the branch export-csv on laptop with its commits, and its worktree with uncommitted files"
      assert_text "The work of Fish stops."
      assert_text "This cannot be undone."
      click_button "Cancel"
    end

    assert_no_open_dialog
    assert_equal [ "implementing", 1, 4 ], [ change.reload.phase, change.comments.count, change.tasks.count ]
  end

  test "the reset dialog of a change with no cards, workspace or agent at work names none" do
    @project.project_changes.create!(name: "fix-login", phase: "exploring")
    visit_change "fix-login"

    click_button "Reset to idea"

    within("dialog[open]") do
      assert_text "This cannot be undone."
      assert_no_text "card"
      assert_no_text "branch"
      assert_no_text "stops"
    end
  end

  test "reset confirmed: without reloading, the page shows only the idea, nothing of the files, the log or the draft is left, and the board has no cards" do
    change = change_at_work
    visit_change "export-csv"
    show_tab "Log"
    within(log) { assert_text "Starting session for the implement request" }
    show_tab "OpenSpec"
    within(files) do
      find("[role=tab]", text: "proposal.md").click
      assert_text "People want CSV."
    end
    execute_script("window.__samePage = true")

    click_button "Reset to idea"
    confirm_reset

    assert_text "“export-csv” was reset to its idea"
    assert_no_open_dialog
    within(steps) { assert_selector "[aria-current=step]", text: "Idea" }
    within(files) { assert_text "Nothing has been imported yet." }
    assert_no_text "People want CSV."
    assert_no_button "Reset to idea"
    assert_no_button "Cancel request"
    show_tab "Log"
    within(log) do
      assert_text "No agent has worked on this change"
      assert_no_text "Starting session"
    end
    show_tab "Thread"
    within(idea_section) do
      assert_text "CSV for weekly reports"
      assert_button "Edit idea"
    end
    within(thread) { assert_text "No comments yet" }
    within(request_area) { assert_button "Start exploring" }
    assert_equal [ "idea", 0, 0 ], [ change.reload.phase, change.tasks.count, change.comments.count ]

    click_link "Open board"
    assert_selector ".board, [aria-label]", text: "To Do"
    assert_no_text "Added by hand"
    assert_no_text "1. Export"
    assert evaluate_script("window.__samePage")
  end

  test "an unsaved idea in Exploring is gone after a reset: the saved one is shown and edited" do
    explored_by_fish
    visit_change "export-csv"
    click_button "Edit idea"
    find_field("Idea").set("Never saved")

    click_button "Reset to idea"
    confirm_reset

    assert_no_open_dialog
    assert_no_field "Idea"
    within(idea_section) { assert_text "CSV for weekly reports" }
    click_button "Edit idea"
    assert_field "Idea", with: "CSV for weekly reports"
  end

  test "reset fails: the error is shown, the dialog stays open, and the page is as it was" do
    change = @project.project_changes.create!(name: "fix-login", phase: "proposed")
    visit_change "fix-login"
    click_button "Reset to idea"
    assert_selector "dialog[open]", text: "This cannot be undone."
    change.reload.archive!

    confirm_reset

    assert_selector ".toast--error"
    assert_selector "dialog[open]", text: "Reset to idea: “fix-login”"
    assert_equal "proposed", change.reload.phase
  end

  test "another change while the reset dialog is open: its page shows no dialog, and nothing is reset" do
    changes = %w[add-labels fix-login].map { |name| @project.project_changes.create!(name:, phase: "proposed") }
    visit_after("add-labels", "fix-login")
    click_button "Reset to idea"
    assert_selector "dialog[open]", text: "Reset to idea: “fix-login”"

    go_back_to("add-labels")

    assert_no_open_dialog
    assert_equal %w[proposed proposed], changes.map { |change| change.reload.phase }
  end

  test "workspace being discarded: the page names the runner and offers no session, and shows no workspace soon after laptop has discarded it" do
    change = change_at_work
    change.reset!
    visit_change "export-csv"

    within(workspace_area) do
      assert_text "laptop still has to remove the old workspace: its worktree, and the branch export-csv. The next step starts after that."
      assert_text "A worker of laptop has to be running for it."
      assert_no_text "Session id"
      assert_no_text "Active"
    end
    execute_script("window.__samePage = true")

    change.workspace.discarded!

    assert_no_selector "section[aria-labelledby='change-workspace']", wait: 15
    assert evaluate_script("window.__samePage")
  end

  test "archived while its workspace is being discarded: neither a merge nor reopening is offered" do
    change = change_with_workspace("fix-login")
    change.move_to!("proposed", by: @user)
    change.reset!
    change.archive!(by: @user)

    visit_change change.id

    within(workspace_area) { assert_text "laptop still has to remove the old workspace" }
    assert_no_selector "section[aria-labelledby='change-merge']"
    assert_no_button "Reopen"
  end

  test "the reset dialog in Russian" do
    @user.update!(lang: "ru")
    change_at_work
    visit_change "export-csv", "Обсуждение"

    click_button "Сбросить до идеи"

    within("dialog[open]") do
      assert_text "2 карточки с подзадачами и комментариями"
      assert_text "ветка export-csv на раннере laptop"
      assert_text "Отменить это нельзя."
    end
  end

  # Merging (spec web-client, "Merge dialog" to "Merges in the thread";
  # merge-to-main-button design.md, decision 9; change-final-step-buttons
  # design.md, decisions 4 to 6; merge-conflict-agent-communications
  # design.md, decisions 2 to 4 and 8)

  MERGED = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678".freeze

  def laptop = @laptop ||= Runner.issue(user: @user, name: "laptop").tap(&:save!)

  # A change in Done, with its workspace on laptop unless told otherwise.
  def done_change(name = "export-csv", workspace: true)
    @project.project_changes.create!(name:, phase: "implementing").tap do |change|
      @project.tasks.create!(title: "Card of #{name}", creator: @user, change:, status: statuses(:goal_done))
      Workspace.create!(change:, runner: laptop, path: "/w/#{name}", branch: name, base_branch: "main") if workspace
    end
  end

  # The same with its specs archived, so that it can be merged.
  def ready_change(name = "export-csv", **options) = archive_specs(done_change(name, **options))

  def merge_area = find("section[aria-labelledby='change-merge']")

  def ask_merge(change, strategy: "squash", target_branch: "main") = ChangeMerge.ask!(change:, strategy:, target_branch:, by: @user)

  # The outcome of change's merge, as laptop's worker reports it.
  def finish_merge(**outcome) = ChangeMerge.take!(runner: laptop).finish!(**outcome)

  def choose_way(arrow, way)
    click_button arrow
    find(".menu__item", text: way, exact_text: true).click
  end

  def merges_of(change) = change.merges.order(:id).pluck(:strategy, :target_branch, :state)

  # Archive first; the merge button's menu

  test "archive first: Archive and sync specs has no arrow and asks for the archive request without a dialog, and no merge is offered" do
    change = done_change
    visit_change "export-csv"
    within(request_area) do
      assert_button "Archive and sync specs"
      assert_no_selector ".split-button"
    end
    assert_no_selector "section[aria-labelledby='change-merge']"

    click_button "Archive and sync specs"

    within(request_area) { assert_button "Cancel request" }
    assert_no_selector "dialog[open]"
    assert_equal [ [ "archive", "waiting" ] ], change.requests.pluck(:kind, :state)
    assert_empty change.merges
    assert_no_selector "section[aria-labelledby='change-merge']"
  end

  test "choose to rebase: the button says so, and nothing is asked for; after a reload it says Merge again" do
    change = ready_change
    visit_change change.id

    within(merge_area) do
      click_button "Ways to merge"
      assert_equal [ "Merge", "Rebase and merge" ], all(".menu__item").map(&:text)
      assert_selector ".menu__item[aria-current=true]", text: "Merge", exact_text: true
      find(".menu__item", text: "Rebase and merge").click
      assert_button "Rebase and merge"
      assert_no_button "Merge", exact: true
    end
    assert_no_selector "dialog[open]"
    assert_empty change.merges

    visit_change change.id
    within(merge_area) { assert_button "Merge", exact: true }
  end

  test "the merge button's menu by keyboard: the arrow and the choices have names and visible focus" do
    change = ready_change
    visit_change change.id
    focused = -> { evaluate_script("[document.activeElement.getAttribute('aria-label') ?? document.activeElement.textContent.trim(), document.activeElement.matches(':focus-visible')]") }

    within(merge_area) { find_button("Merge", exact: true).send_keys(:tab) }
    assert_equal [ "Ways to merge", true ], focused.call
    page.driver.browser.action.send_keys(:enter).perform
    assert_selector "button[aria-label='Ways to merge'][aria-expanded=true]"
    [ "Merge", "Rebase and merge" ].each do |way|
      page.driver.browser.action.send_keys(:tab).perform
      assert_equal [ way, true ], focused.call
    end
    page.driver.browser.action.send_keys(:enter).perform

    within(merge_area) { assert_button "Rebase and merge" }
    assert_equal "Ways to merge", focused.call.first
  end

  # Merge dialog; Squash checkbox

  test "the dialog of Merge names the branch, the runner and what happens, which follows the box" do
    change = ready_change
    visit_change change.id
    within(merge_area) { click_button "Merge", exact: true }

    within("dialog[open]") do
      assert_selector "h2", text: "Merge: “export-csv”"
      assert_text "All of export-csv goes onto the target branch as one commit, with no merge commit."
      assert_text "A worker on laptop does this in its clone of the repository. Nothing is pushed."
      assert_field "Target branch", with: "main"
      assert_checked_field "Squash into one commit"
      uncheck "Squash into one commit"
      assert_text "The branch export-csv is merged into the target branch with all its commits, and with a merge commit when the target has moved on."
      assert_no_text "one commit, with no merge commit"
      check "Squash into one commit"
      click_button "Merge"
    end

    assert_no_selector "dialog[open]"
    within(merge_area) { assert_selector "[role=status]", text: "Waiting for a worker on laptop to merge into main" }
    assert_equal [ [ "squash", "main", "waiting" ] ], merges_of(change)
    assert_nil change.reload.open_request
  end

  test "another branch, and an invalid one: the dialog stays open with the error at the field, and nothing is asked for" do
    change = ready_change
    visit_change change.id
    within(merge_area) { click_button "Merge", exact: true }

    within("dialog[open]") do
      fill_in "Target branch", with: "my branch"
      click_button "Merge"
      assert_text "Target branch is not a valid branch name"
      assert_selector "input[aria-invalid=true]"
    end
    assert_empty change.merges

    within("dialog[open]") do
      fill_in "Target branch", with: "release"
      click_button "Merge"
    end
    within(merge_area) { assert_text "Waiting for a worker on laptop to merge into release" }
    assert_equal [ [ "squash", "release", "waiting" ] ], merges_of(change)
  end

  test "a refusal that belongs to no field is shown in the dialog, which stays open" do
    change = ready_change
    visit_change change.id
    within(merge_area) { click_button "Merge", exact: true }
    ask_merge(change, target_branch: "release")

    within("dialog[open]") do
      click_button "Merge"
      assert_selector "[role=alert]", text: "This change already has a merge that has not ended"
    end
  end

  test "dialog cancelled: nothing is asked for, and an unchecked box is checked again" do
    change = ready_change
    visit_change change.id
    within(merge_area) { click_button "Merge", exact: true }
    within("dialog[open]") do
      uncheck "Squash into one commit"
      click_button "Cancel"
    end
    assert_no_selector "dialog[open]"

    within(merge_area) { click_button "Merge", exact: true }
    within("dialog[open]") { assert_checked_field "Squash into one commit" }
    assert_empty change.merges
    assert @user.reload.squash_merges
  end

  test "rebase squashed: the dialog has the box, says one commit, and asks for squash; the saved choice stays on" do
    change = ready_change
    visit_change change.id
    choose_way "Ways to merge", "Rebase and merge"
    within(merge_area) { click_button "Rebase and merge" }

    within("dialog[open]") do
      assert_selector "h2", text: "Rebase and merge: “export-csv”"
      assert_checked_field "Squash into one commit"
      assert_text "All of export-csv goes onto the target branch as one commit, with no merge commit."
      click_button "Rebase and merge"
    end

    within(merge_area) { assert_text "Waiting for a worker on laptop to merge into main" }
    assert_equal [ [ "squash", "main", "waiting" ] ], merges_of(change)
    assert @user.reload.squash_merges
  end

  test "one choice for both dialogs: unchecked in Rebase and merge and confirmed, it is unchecked for Merge of another change, and saved from there too" do
    first = ready_change
    second = ready_change("add-tags")
    visit_change first.id
    choose_way "Ways to merge", "Rebase and merge"
    within(merge_area) { click_button "Rebase and merge" }
    within("dialog[open]") do
      uncheck "Squash into one commit"
      assert_text "The commits of export-csv are put on top of the target branch, with no merge commit."
      click_button "Rebase and merge"
    end
    within(merge_area) { assert_text "Waiting for a worker on laptop to merge into main" }
    assert_equal [ [ "rebase", "main", "waiting" ] ], merges_of(first)
    assert_equal false, @user.reload.squash_merges

    visit_change second.id
    within(merge_area) { click_button "Merge", exact: true }
    within("dialog[open]") do
      assert_unchecked_field "Squash into one commit"
      check "Squash into one commit"
      click_button "Merge"
    end
    within(merge_area) { assert_text "Waiting for a worker on laptop to merge into main" }
    assert_equal [ [ "squash", "main", "waiting" ] ], merges_of(second)
    assert @user.reload.squash_merges
  end

  test "another change while the merge dialog is open: going back shows it with no dialog, and the button says Merge again" do
    tags = ready_change("add-tags")
    ready_change
    visit_change tags.id
    click_link "Changes", match: :first
    click_link "export-csv"
    choose_way "Ways to merge", "Rebase and merge"
    within(merge_area) { click_button "Rebase and merge" }
    assert_selector "dialog[open]"

    execute_script("history.go(-2)")

    assert_selector "h1", text: "add-tags"
    within(merge_area) { assert_button "Merge", exact: true }
    assert_no_selector "dialog[open]"
    assert_empty ChangeMerge.all
  end

  # Merge a change; State of a merge; Follow and cancel a merge

  test "no workspace: no merge is offered" do
    change = ready_change("fix-login", workspace: false)
    visit_change change.id

    within(request_area) { assert_text "Specs archived and synced" }
    assert_no_selector "section[aria-labelledby='change-merge']"
  end

  test "agent at work: no merge is offered, and it is without reloading once Fish has finished the request" do
    change = put_on(ready_change, @fish)
    change.requests.create!(kind: "reply", requested_by: @user)
    request = ChangeRequest.take!(project: @project, agent: @fish, runner: laptop)
    visit_change "export-csv"
    within(merge_area) do
      assert_text "The branch export-csv has not been merged from here"
      assert_no_merge_offered
    end

    request.finish!(by: @fish, outcome: "done", comment: "Fixed.")

    using_wait_time(15) { within(merge_area) { assert_button "Merge", exact: true } }
  end

  test "worked on after merging: Merge is offered again" do
    change = put_on(ready_change, @fish)
    ask_merge(change)
    finish_merge(outcome: "done", commit: MERGED)
    visit_change "export-csv"
    within(merge_area) { assert_no_merge_offered }

    within(thread) do
      fill_in "Comment", with: "Fix the typo."
      click_button "Post comment"
      assert_text "Fix the typo."
    end
    ChangeRequest.take!(project: @project, agent: @fish, runner: laptop).finish!(by: @fish, outcome: "done", comment: "Fixed.")

    using_wait_time(15) do
      within(merge_area) do
        assert_button "Merge", exact: true
        assert_selector "[role=status]", text: "Merged into main as a1b2c3d", exact_text: true
      end
    end
  end

  # Resolve conflicts from the change page

  # export-csv, whose squashed merge into main failed for reason, with Fish
  # on it.
  def failed_merge(reason: "conflict", files: [ "app/models/task.rb" ], strategy: "squash")
    put_on(ready_change, @fish).tap do |change|
      ask_merge(change, strategy:)
      finish_merge(outcome: "failed", reason:, files:)
    end
  end

  # Spec web-client, "Progress of a merge on the change page";
  # bug-with-conflicts-resolving design.md, decision 6.

  RESOLVING = "Resolving the conflicts with main, then merging".freeze

  # The merge area says text and nothing else about where the merge stands,
  # with the spinner or without it.
  def assert_merge_status(text, spinner:)
    within(merge_area) do
      assert_selector "[role=status]", text:, exact_text: true
      spinner ? assert_selector(".working-ring", visible: :all, count: 1) : assert_no_selector(".working-ring", visible: :all)
    end
  end

  # export-csv, whose conflict with main the member asked to resolve: the
  # change and the merge that follows.
  def resolving_change
    change = failed_merge
    [ change, change.reload.latest_merge.resolve!(by: @user, comment: "Please resolve the conflicts.") ]
  end

  def take_reply = ChangeRequest.take!(project: @project, agent: @fish, runner: laptop)

  # The page offers what it does for a failed merge that conflicts in file.
  def assert_conflict_shown(file)
    within(merge_area) do
      assert_text "export-csv conflicts with main."
      assert_selector "li", text: file
      assert_button "Resolve conflicts"
      assert_button "Merge", exact: true
    end
  end

  test "resolve conflicts: a comment names main and the file, Fish is asked to reply, the draft stays, and the merge continues without reloading until it is done" do
    change = failed_merge
    visit_change "export-csv"
    within(thread) { fill_in "Comment", with: "A draft" }

    within(merge_area) { click_button "Resolve conflicts" }

    within(thread) do
      assert_selector ".comment", text: "Merging this change into main (squashed into one commit) failed with a conflict."
      assert_selector ".comment li", text: "app/models/task.rb"
      assert_field "Comment", with: "A draft"
    end
    within(request_area) { assert_text "Queued for Fish" }
    assert_text "Asked an agent to resolve the conflicts. The merge continues after that."
    assert_merge_status(RESOLVING, spinner: false)
    within(merge_area) do
      assert_no_text "conflicts with main."
      assert_no_text "app/models/task.rb"
      assert_no_button "Resolve conflicts"
      assert_no_merge_offered
      assert_button "Cancel merge"
    end
    assert_equal [ [ "squash", "main", "failed" ], [ "squash", "main", "waiting" ] ], merges_of(change)
    assert_equal [ @user, "reply", "waiting" ], change.reload.open_request.then { |request| [ request.requested_by, request.kind, request.state ] }

    take_reply.finish!(by: @fish, outcome: "done", comment: "Kept both sides of task.rb.")
    merge = ChangeMerge.take!(runner: laptop)

    using_wait_time(15) do
      within(thread) { assert_text "Kept both sides of task.rb." }
      assert_merge_status("Merging into main", spinner: true)
      merge.finish!(outcome: "done", commit: MERGED)
      assert_merge_status("Merged into main as a1b2c3d", spinner: false)
    end
    within(merge_area) do
      assert_no_button "Resolve conflicts"
      assert_no_merge_offered
    end
    within(thread) { assert_field "Comment", with: "A draft" }
    assert_equal [ [ "squash", "main", "failed" ], [ "squash", "main", "done" ] ], merges_of(change)
  end

  test "agent resolving: a spinner and what follows, and Cancel merge leaves Fish at work" do
    _change, merge = resolving_change
    request = take_reply
    visit_change "export-csv"
    assert_merge_status(RESOLVING, spinner: true)

    within(merge_area) { click_button "Cancel merge" }

    assert_merge_status("Merging into main was cancelled", spinner: false)
    assert_equal [ "cancelled", "taken" ], [ merge.reload.state, request.reload.state ]
  end

  test "conflicts left: without reloading, the failure is back with the files that conflict now, and both buttons" do
    resolving_change
    request = take_reply
    visit_change "export-csv"
    assert_merge_status(RESOLVING, spinner: true)

    request.finish!(by: @fish, outcome: "done", comment: "Which side of README.md is right?")
    finish_merge(outcome: "failed", reason: "conflict", files: [ "README.md" ])

    using_wait_time(15) { assert_conflict_shown("README.md") }
    assert_merge_status("Merging into main failed. Nothing was changed.", spinner: false)
  end

  test "agent failed: without reloading, the merge is cancelled, and Merge is offered" do
    resolving_change
    request = take_reply
    visit_change "export-csv"
    assert_merge_status(RESOLVING, spinner: true)

    request.finish!(by: @fish, outcome: "failed", comment: "The tests fail.")

    using_wait_time(15) { assert_merge_status("Merging into main was cancelled", spinner: false) }
    within(merge_area) do
      assert_button "Merge", exact: true
      assert_no_button "Resolve conflicts"
    end
  end

  test "another merge that waits while a reply is asked for: it waits for a worker" do
    change = put_on(ready_change, @fish)
    ask_merge(change)
    visit_change "export-csv"

    within(thread) do
      fill_in "Comment", with: "How is it going?"
      click_button "Post comment"
      assert_selector ".comment", text: "How is it going?"
    end

    within(request_area) { assert_text "Queued for Fish" }
    assert_merge_status("Waiting for a worker on laptop to merge into main", spinner: false)
  end

  test "resolve conflicts in Russian, of a rebase: the comment names the way of merging, and the page says what goes on" do
    @user.update!(lang: "ru")
    change = failed_merge(strategy: "rebase")
    visit page_path("export-csv")

    within(merge_area) { click_button "Разрешить конфликты" }

    assert_selector ".comment", text: "Слияние этого изменения в main («Перебазировать и слить») не удалось из-за конфликта."
    assert_text "Агента попросили разрешить конфликты. После этого слияние продолжится."
    assert_merge_status("Разрешаем конфликты с main, затем сливаем", spinner: false)
    assert_equal "reply", change.reload.open_request.kind
    assert_equal [ [ "rebase", "main", "failed" ], [ "rebase", "main", "waiting" ] ], merges_of(change)

    take_reply
    visit page_path("export-csv")
    assert_merge_status("Разрешаем конфликты с main, затем сливаем", spinner: true)
  end

  test "own words instead: the comment is posted, Fish is asked to reply, no merge is asked for, and after the reply the failure and Resolve conflicts are there" do
    change = failed_merge
    visit_change "export-csv"

    within(thread) do
      fill_in "Comment", with: "Keep our version of the task model."
      click_button "Post comment"
      assert_selector ".comment", text: "Keep our version of the task model."
    end

    within(request_area) { assert_text "Queued for Fish" }
    assert_equal "reply", change.reload.open_request.kind
    within(merge_area) { assert_no_button "Resolve conflicts" }

    take_reply.finish!(by: @fish, outcome: "done", comment: "Choose Resolve conflicts to start.")

    using_wait_time(15) { assert_conflict_shown("app/models/task.rb") }
    assert_equal [ [ "squash", "main", "failed" ] ], merges_of(change)
  end

  test "another failure: Merge is offered, and no Resolve conflicts" do
    failed_merge(reason: "uncommitted", files: [])
    visit_change "export-csv"

    within(merge_area) do
      assert_button "Merge", exact: true
      assert_no_button "Resolve conflicts"
    end
  end

  # Reopen from the change page

  test "reopen a change archived with a conflict: it is open, with Merge, Resolve conflicts and the comment field, and the thread says who reopened it" do
    change = failed_merge
    change.archive!(by: @user)
    change.workspace.mark!("removed")
    visit_change change.id
    assert_text "This change was archived on"
    within(merge_area) do
      assert_text "export-csv conflicts with main."
      assert_no_merge_offered
      assert_no_button "Resolve conflicts"
    end

    click_button "Reopen"

    assert_button "Archive only"
    assert_current_path page_path("export-csv")
    assert_no_button "Reopen"
    within(merge_area) do
      assert_button "Merge", exact: true
      assert_button "Resolve conflicts"
    end
    within(request_area) { assert_select "Agent", selected: "Any free agent" }
    within(thread) do
      assert_field "Comment"
      assert_text "User One reopened the change"
    end
    within(workspace_area) { assert_text "Active" }
    click_link "Open board"
    assert_selector "[aria-current=page]", text: "export-csv"
  end

  test "an archived change that was merged, or never had a workspace: no Reopen" do
    merged = ready_change("add-tags")
    ask_merge(merged)
    finish_merge(outcome: "done", commit: MERGED)
    [ merged, done_change("fix-login", workspace: false) ].each do |change|
      change.archive!(by: @user)
      visit_change change.id
      assert_text "This change was archived on"
      assert_no_button "Reopen"
    end
  end

  test "reopen while another change has its name: an error message says so, and the archived change is still shown" do
    change = failed_merge
    change.archive!(by: @user)
    @project.project_changes.create!(name: "export-csv")
    visit_change change.id

    click_button "Reopen"

    assert_text "Another open change is named export-csv"
    assert_text "This change was archived on"
    assert_button "Reopen"
    assert change.reload.archived?
  end

  test "waiting for a worker, and cancel: the merge is cancelled, and Merge is offered again" do
    change = ready_change
    visit_change change.id
    within(merge_area) do
      assert_text "The branch export-csv has not been merged from here"
      click_button "Merge", exact: true
    end
    within("dialog[open]") { click_button "Merge" }

    within(merge_area) do
      assert_selector "[role=status]", text: "Waiting for a worker on laptop to merge into main"
      assert_no_button "Merge", exact: true
      click_button "Cancel merge"
      assert_selector "[role=status]", text: "Merging into main was cancelled"
      assert_button "Merge", exact: true
      assert_no_button "Cancel merge"
    end
    assert_equal [ [ "squash", "main", "cancelled" ] ], merges_of(change)
  end

  test "conflict: the page explains it and lists the file, what git said shows as text, and the merge can be tried again" do
    change = ready_change
    ask_merge(change)
    finish_merge(outcome: "failed", reason: "conflict", files: [ "app/models/task.rb" ], detail: "a1b2c3d <b>Change</b> the task")
    visit_change change.id

    within(merge_area) do
      assert_selector "[role=status]", text: "Merging into main failed. Nothing was changed."
      assert_text "export-csv conflicts with main."
      assert_selector "li", text: "app/models/task.rb"
      assert_selector "pre", text: "a1b2c3d <b>Change</b> the task"
      click_button "Merge", exact: true
    end
    within("dialog[open]") { click_button "Merge" }
    within(merge_area) { assert_text "Waiting for a worker" }
    assert_equal [ [ "squash", "main", "failed" ], [ "squash", "main", "waiting" ] ], merges_of(change)
  end

  test "every failure reason is explained in both languages" do
    change = ready_change
    texts = {
      "en" => { "conflict" => "export-csv conflicts with main", "target_missing" => "The clone on laptop has no branch main", "branch_missing" => "no longer has the branch export-csv",
        "uncommitted" => "Uncommitted work is in the way where main is checked out on laptop", "target_in_use" => "main is checked out in the workspace of another change",
        "error" => "Git on laptop could not merge" },
      "ru" => { "conflict" => "export-csv конфликтует с main", "target_missing" => "В клоне на раннере laptop нет ветки main", "branch_missing" => "больше нет ветки export-csv",
        "uncommitted" => "Мешают незакоммиченные изменения", "target_in_use" => "Ветка main открыта в рабочей копии другого изменения",
        "error" => "Git на раннере laptop не смог выполнить слияние" }
    }
    assert_equal ChangeMerge::FAILURE_REASONS.sort, texts["en"].keys.sort

    texts.each do |lang, by_reason|
      @user.update!(lang:)
      by_reason.each do |reason, text|
        change.merges.delete_all # After branch_missing, no other could be asked for.
        ask_merge(change)
        finish_merge(outcome: "failed", reason:)
        visit page_path(change.id)
        within(merge_area) { assert_text text }
      end
    end
  end

  # The merge area offers no other merge.
  def assert_no_merge_offered
    assert_no_button "Merge", exact: true
    assert_no_button "Ways to merge"
  end

  # Asks on the page to merge the change into main, and has the worker end it
  # with outcome.
  def merge_on_page(**outcome)
    within(merge_area) { click_button "Merge", exact: true }
    within("dialog[open]") { click_button "Merge" }
    within(merge_area) { assert_text "Waiting for a worker on laptop to merge into main" }
    finish_merge(**outcome)
  end

  test "merged: without reloading, the page shows the commit's first seven characters, and offers no other merge" do
    visit_change ready_change.id

    merge_on_page(outcome: "done", commit: MERGED)

    using_wait_time(15) do
      within(merge_area) do
        assert_selector "[role=status]", text: "Merged into main as a1b2c3d", exact_text: true
        assert_no_merge_offered
      end
    end
  end

  test "already merged by hand: the page says that main has everything, and offers no other merge" do
    visit_change ready_change.id

    merge_on_page(outcome: "done")

    using_wait_time(15) do
      within(merge_area) do
        assert_selector "[role=status]", text: "There was nothing to merge: main already has everything"
        assert_no_merge_offered
      end
    end
  end

  test "branch gone: the page says so, and offers no other merge" do
    change = ready_change
    ask_merge(change, target_branch: "release")
    finish_merge(outcome: "failed", reason: "branch_missing")
    visit_change change.id

    within(merge_area) do
      assert_text "The clone on laptop no longer has the branch export-csv."
      assert_no_merge_offered
    end
  end

  test "merged into another branch: the page says so, and the change can be merged into main" do
    change = ready_change
    ask_merge(change, target_branch: "release")
    finish_merge(outcome: "done", commit: MERGED)
    visit_change change.id
    within(merge_area) do
      assert_selector "[role=status]", text: "Merged into release as a1b2c3d", exact_text: true
      assert_button "Ways to merge"
    end

    merge_on_page(outcome: "done", commit: MERGED)

    assert_equal [ [ "squash", "release", "done" ], [ "squash", "main", "done" ] ], merges_of(change)
  end

  test "merged while the dialog is open: the dialog says so and stays open, and no merge is asked for" do
    change = ready_change
    visit_change change.id
    within(merge_area) { click_button "Merge", exact: true }
    ask_merge(change)
    finish_merge(outcome: "done", commit: MERGED)

    within("dialog[open]") do
      click_button "Merge"
      assert_selector "[role=alert]", text: "This change is already merged into main"
    end
    assert_equal [ [ "squash", "main", "done" ] ], merges_of(change)
  end

  test "from archiving to merged: archiving opens no dialog; without reloading, the page says the specs are archived and offers Merge, and later the merge into main with the commit" do
    change = put_on(done_change, @fish)
    visit_change "export-csv"
    click_button "Archive and sync specs"
    assert_no_selector "dialog[open]"
    within(request_area) { assert_button "Cancel request" }

    ChangeRequest.take!(project: @project, agent: @fish, runner: laptop).finish!(by: @fish, outcome: "done", comment: "Archived.")
    using_wait_time(15) do
      within(request_area) do
        assert_text "Specs archived and synced"
        assert_text "Fish is on this change"
        assert_no_button "Archive and sync specs"
      end
      within(merge_area) { assert_button "Merge", exact: true }
    end
    assert_equal "Done", steps.find("[aria-current=step]").text.lines.first.strip
    assert_button "Archive only"
    assert_field "Comment"
    assert_empty change.merges

    merge_on_page(outcome: "done", commit: MERGED)
    using_wait_time(15) { within(merge_area) { assert_text "Merged into main as a1b2c3d" } }
    assert_not change.reload.archived?
  end

  # Merges in the thread

  test "merges in the thread: asked for and done with the commit, nothing to merge, failed, and cancelled" do
    change = ready_change
    ask_merge(change, target_branch: "release")
    finish_merge(outcome: "done", commit: MERGED)
    ask_merge(change, target_branch: "release")
    finish_merge(outcome: "done")
    ask_merge(change, target_branch: "stable")
    finish_merge(outcome: "failed", reason: "target_missing")
    ask_merge(change).cancel!(by: users(:two))
    visit_change change.id

    lines = within(thread) do
      assert_text "User Two cancelled merging into main"
      all(".thread-event > span").map { |line| line.text.split(" · ").first }
    end
    assert_equal [
      "User One asked for archiving and syncing specs", "User One started archiving and syncing specs", "User One finished archiving and syncing specs",
      "User One asked to merge into release", "The branch was merged into release as a1b2c3d", "User One asked to merge into release", "There was nothing to merge into release",
      "User One asked to merge into stable", "Merging into stable, asked for by User One, failed", "User One asked to merge into main", "User Two cancelled merging into main"
    ], lines
  end
end
