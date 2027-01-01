require "application_system_test_case"
require "support/drag_and_drop_helper"

# Spec web-client: "Board change tabs", "Board addresses without a board",
# "Board change summary", "Archiving a change", "Changes screen", "Moving tasks on the changes screen", "Archived
# changes on the changes screen", "Agent at work on the changes screen",
# "Changes screen kept up to date", "Changes grouped by phase", "Collapsible
# phase groups", "Compact change headers", "Showing a change's tasks on the
# changes screen", "New change dialog", "Drag ideas on the changes screen",
# "Failed idea moves are rolled back", "Keyboard moves of ideas" and
# "Context on the changes screen".
class ChangesTest < ApplicationSystemTestCase
  include DragAndDropHelper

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
    sign_in @user.email_address, "correct horse battery"
  end

  def create_change(name)
    @project.project_changes.create!(name: name)
  end

  def task(title, change: nil, status: :goal_todo)
    @project.tasks.create!(title: title, creator: @user, status: statuses(status), change: change)
  end

  def import(name, text)
    Change::Import.new(project: @project, user: @user, name: name, artifacts: { "tasks" => text }).run!.change
  end

  def board_path(suffix = "") = "/app/projects/#{@project.id}/board#{suffix}"

  def visit_board(suffix = "")
    visit board_path(suffix)
    assert_selector ".column h2", text: "To Do"
  end

  def selected_tab
    find("[role=tablist] [role=tab][aria-selected=true]")
  end

  def summary
    find("section[aria-label='Change']")
  end

  def change_section(name)
    find(".change", text: name) { |section| section.find(".change__name").text == name }
  end

  def show_tasks(name) = click_button("Show tasks of #{name}")

  def waiting_for_people(change)
    change.comments.create!(author: create_agent(@project, name: "Fish #{change.name}").user, body: "A question?")
  end

  # Board change tabs

  test "switch change: the tab is selected, the address names it, and the board shows its tasks" do
    labels = create_change("add-labels")
    export = travel(1.minute) { create_change("export-csv") }
    task("Labels task", change: labels)
    task("Export task", change: export)
    visit_board("/changes/add-labels")
    assert_text "Labels task"

    click_link "export-csv"

    assert_current_path board_path("/changes/export-csv")
    assert_selector "[role=tab][aria-selected=true]", text: "export-csv"
    assert_text "Export task"
    assert_no_text "Labels task"
    assert_selector "[role=tabpanel][aria-labelledby='#{selected_tab[:id]}']"
  end

  test "default tab: the newest open change; tabs list the open changes only, newest first, then New change" do
    create_change("add-labels")
    task("Loose task")
    travel(1.minute) { create_change("fix-login") }
    create_change("old-work").archive!
    visit_board

    assert_equal "fix-login", selected_tab.find(".ellipsis").text
    tabs = all("[role=tablist] [role=tab]").map { |tab| tab.find(".ellipsis").text }
    assert_equal [ "fix-login", "add-labels" ], tabs
    assert_button "New change"
    within(summary) { assert_link "fix-login" }
    assert_no_text "Loose task"
  end

  test "reload shows the same tab" do
    create_change("add-labels")
    export = travel(-1.minute) { create_change("export-csv") }
    task("Export task", change: export)
    visit_board("/changes/export-csv")

    page.driver.browser.navigate.refresh

    assert_selector ".column h2", text: "To Do"
    assert_equal "export-csv", selected_tab.find(".ellipsis").text
    assert_text "Export task"
  end

  test "an archived change in the address: the default tab with a message" do
    create_change("add-labels").archive!
    create_change("fix-login")
    visit_board("/changes/add-labels")

    assert_selector "[role=status]", text: "The change “add-labels” is archived or does not exist."
    assert_equal "fix-login", selected_tab.find(".ellipsis").text
  end

  test "the tabs work by keyboard as a tab list" do
    create_change("add-labels")
    travel(1.minute) { create_change("fix-login") }
    visit_board

    focused = -> { evaluate_script("document.activeElement.querySelector('.ellipsis').textContent") }
    selected_tab.send_keys(:arrow_right)
    assert_equal "add-labels", focused.call
    page.driver.browser.action.send_keys(:home).perform
    assert_equal "fix-login", focused.call
    page.driver.browser.action.send_keys(:end).perform
    assert_equal "add-labels", focused.call
    page.driver.browser.action.send_keys(:space).perform

    assert_current_path board_path("/changes/add-labels")
    assert_selector "[role=tab][aria-selected=true]", text: "add-labels"
    assert_equal [ "-1", "0" ], all("[role=tab]").map { |tab| tab[:tabindex] }.sort
  end

  test "phase and waiting marker: each change tab shows its phase, and the marker when it is waiting for people" do
    export = create_change("export-csv").tap { |change| change.update!(phase: "exploring") }
    travel(-1.minute) { create_change("add-labels") }.update!(phase: "implementing")
    waiting_for_people(export)
    visit_board

    export_tab = find("[role=tab]", text: "export-csv")
    labels_tab = find("[role=tab]", text: "add-labels")
    within(export_tab) do
      assert_selector ".phase-pill", text: "Exploring"
      assert_selector ".waiting-marker", text: "Waiting for you", visible: :all
    end
    within(labels_tab) do
      assert_selector ".phase-pill", text: "Implementing"
      assert_no_selector ".waiting-marker", visible: :all
    end
    assert_match(/Waiting for you/, export_tab[:textContent])
  end

  # Steps under way on the board tabs (more-verbose-working-status design.md,
  # decision 7)

  def tab_of(name) = find("[role=tab]", text: name)

  # The tab shows label where its phase goes, and the spinner named text, or none.
  def assert_tab(name, label, working: nil)
    within(tab_of(name)) do
      assert_selector ".phase-pill", exact_text: label
      if working
        assert_selector ".working-marker[title='#{working}']", count: 1
        assert_selector ".working-marker .visually-hidden", text: working, visible: :all
      else
        assert_no_selector ".working-marker", visible: :all
      end
    end
  end

  test "step under way: the tab of a change whose proposal is written reads Proposing with the spinner, and another tab its phase" do
    export = create_change("export-csv").tap { |change| change.update!(phase: "exploring") }
    travel(-1.minute) { create_change("add-labels") }.update!(phase: "implementing")
    take(export, "propose", fish)
    visit_board

    assert_tab "export-csv", "Proposing", working: "Fish is working: writing the proposal"
    assert_tab "add-labels", "Implementing"
  end

  test "agent at work: the tab shows Implementing and the spinner" do
    take(in_phase("add-labels", "proposed"), "implement", fish)
    visit_board

    assert_tab "add-labels", "Implementing", working: "Fish is working: implementing"
  end

  test "archiving: the tab of a change in Done reads Archiving with the spinner" do
    login = create_change("fix-login")
    task("Card", change: login, status: :goal_done)
    login.update!(phase: "implementing")
    take(login, "archive", fish)
    visit_board

    assert_tab "fix-login", "Archiving", working: "Fish is working: archiving and syncing specs"
  end

  test "request still waiting: the tab shows Exploring and no spinner" do
    export = create_change("export-csv").tap { |change| change.update!(phase: "exploring") }
    ChangeRequest.ask!(change: export, kind: "propose", by: @user)
    visit_board

    assert_tab "export-csv", "Exploring"
  end

  # Board tabs kept up to date (more-verbose-working-status design.md,
  # decisions 5 and 6)

  test "proposal written: within 10 seconds, without reloading, the tab shows Proposed and no spinner" do
    export = create_change("export-csv").tap { |change| change.update!(phase: "exploring") }
    request = take(export, "propose", fish)
    visit_board("/changes/export-csv")
    assert_tab "export-csv", "Proposing", working: "Fish is working: writing the proposal"
    mark_page

    import("export-csv", "## 1. Export\n\n- [ ] 1.1 Add the endpoint\n")
    request.finish!(by: fish, outcome: "done", comment: "The proposal is written.")

    after_refresh { assert_tab "export-csv", "Proposed" }
    assert_same_page
  end

  test "question asked: within 10 seconds, the tab of another change shows the waiting marker and no spinner" do
    export = create_change("export-csv")
    travel(-1.minute) { create_change("add-labels") }
    request = take(export, "explore", fish)
    visit_board("/changes/add-labels")
    assert_tab "export-csv", "Exploring", working: "Fish is working: exploring"

    request.finish!(by: fish, outcome: "done", comment: "Should archived tasks go into the file?")

    after_refresh { within(tab_of("export-csv")) { assert_selector ".waiting-marker" } }
    assert_tab "export-csv", "Exploring"
  end

  test "change created elsewhere: the row of tabs stays as it was, and shows the change once the board is loaded again" do
    labels = create_change("add-labels")
    visit_board("/changes/add-labels")
    assert_tab "add-labels", "Idea"

    travel(1.minute) { create_change("fix-login") }
    labels.update!(phase: "exploring")

    after_refresh { assert_tab "add-labels", "Exploring" }
    assert_equal [ "add-labels" ], all("[role=tab] .ellipsis").map(&:text)

    visit_board("/changes/add-labels")
    assert_equal [ "fix-login", "add-labels" ], all("[role=tab] .ellipsis").map(&:text)
  end

  test "add a task to a change's board: it belongs to that change" do
    labels = create_change("add-labels")
    visit_board("/changes/add-labels")

    within(".column", text: "To Do", match: :first) do
      click_button "Add task to To Do"
      find_field("Task title").send_keys("Fix flaky test", :enter)
      assert_text "Fix flaky test"
    end

    assert_equal labels, Task.find_by!(title: "Fix flaky test").change
    within(selected_tab) { assert_no_selector ".change-tabs__count" }
  end

  # Board addresses without a board

  def assert_changes_screen
    assert_current_path "/app/projects/#{@project.id}/changes"
    assert_selector "h1", text: "Changes"
  end

  test "no open change: the board's addresses show the changes screen, and going back skips them" do
    task("Loose task")
    visit "/app/projects/#{@project.id}/members"
    assert_selector "h1", text: "Team"

    [ "board", "list" ].each do |layout|
      visit "/app/projects/#{@project.id}/#{layout}"
      assert_changes_screen
      assert_text "There are no open changes."
      assert_no_text "Loose task"

      go_back
      assert_selector "h1", text: "Team"
      assert_current_path "/app/projects/#{@project.id}/members"
    end
  end

  test "an archived change in the address and no other open: the changes screen with a message" do
    create_change("add-labels").archive!
    visit board_path("/changes/add-labels")

    assert_text "The change “add-labels” is archived or does not exist."
    assert_changes_screen
  end

  test "the former addresses of the board of other tasks show the changes screen, also with an open change" do
    create_change("add-labels")
    task("Loose task")

    [ board_path("/other"), "/app/projects/#{@project.id}/list/other" ].each do |path|
      visit path
      assert_changes_screen
      assert_selector ".change__name", text: "add-labels"
    end
  end

  test "a board request that fails after the change's page: an error, with no redirect and no tasks in no change" do
    create_change("add-labels")
    task("Loose task")
    visit "/app/projects/#{@project.id}/changes/add-labels"
    assert_link "Open board"
    execute_script(<<~JS)
      const send = window.fetch
      window.fetch = (url, options) => String(url).includes("/board") ? Promise.reject(new TypeError("offline")) : send(url, options)
    JS
    click_link "Open board"

    assert_selector ".toast", text: /connection|network|offline/i
    assert_current_path board_path("/changes/add-labels")
    assert_no_selector ".column"
    assert_no_text "Loose task"
  end

  # Board change summary

  test "a change in progress: Open the change links to its page, with the cards done, and no phase or archive action" do
    labels = create_change("add-labels").tap { |change| change.update!(phase: "implementing") }
    3.times { |i| task("Open #{i}", change: labels, status: i.even? ? :goal_todo : :goal_work) }
    task("Finished", change: labels, status: :goal_done)
    task("Not in the change")
    visit_board("/changes/add-labels")

    within(summary) do
      assert_link "Open the change", href: "/app/projects/#{@project.id}/changes/add-labels"
      assert_no_selector ".phase-pill"
      assert_text "1 of 4 done"
      assert_selector "[role=progressbar][aria-valuenow='1'][aria-valuemax='4']"
      assert_selector ".progress-bar__fill[style*='25%']"
      assert_no_button "Archive only"
    end
    within(selected_tab) { assert_no_text "1/4" }
    assert_no_text "Not in the change"

    within(summary) { click_link "Open the change" }
    assert_current_path "/app/projects/#{@project.id}/changes/add-labels"
  end

  test "more tabs than fit: no scrollbar, a mouse wheel scrolls the row, and it fades into New change until its end" do
    12.times { |i| create_change("a-rather-long-change-name-#{i}") }
    visit_board

    assert_selector ".change-tabs__new.change-tabs__new--fade"
    assert_equal "none", evaluate_script("getComputedStyle(document.querySelector('[role=tablist]')).scrollbarWidth")

    execute_script("document.querySelector('[role=tablist]').dispatchEvent(new WheelEvent('wheel', { deltaY: 200, bubbles: true, cancelable: true }))")
    assert_operator evaluate_script("document.querySelector('[role=tablist]').scrollLeft"), :>, 0, "a mouse wheel scrolls the row sideways"

    execute_script("const row = document.querySelector('[role=tablist]'); row.scrollLeft = row.scrollWidth")
    assert_no_selector ".change-tabs__new--fade"
  end

  test "tabs that fit: no fade" do
    create_change("add-labels")
    visit_board

    assert_selector ".change-tabs__new"
    assert_no_selector ".change-tabs__new--fade"
  end

  test "the summary in Russian" do
    @user.update!(lang: "ru")
    create_change("add-labels")
    visit "/app/projects/#{@project.id}/board"

    within("section[aria-label='Изменение']") do
      assert_text "Готово 0 из 0"
      assert_link "Открыть изменение"
      assert_no_button "Только в архив"
    end
    assert_no_selector "[role=tab]", text: "Другие задачи"
  end

  # Archiving a change

  test "archiving with unfinished cards warns, and still archives; the board then shows the default tab" do
    import("add-labels", "## 1. Model\n- [x] 1.1 Table\n## 2. API\n- [ ] 2.1 Routes\n## 3. Docs\n- [ ] 3.1 README\n## 4. UI\n- [ ] 4.1 Dialog\n")
    travel(-1.minute) { create_change("export-csv") }
    visit "/app/projects/#{@project.id}/changes/add-labels"

    click_button "Archive only"
    within("dialog[open]") do
      assert_text "Archive only: “add-labels”"
      assert_text "3 cards are not done."
      assert_text "Agents may still be working on them. They stay with the archived change and leave the board."
      click_button "Archive only"
    end

    assert_text "“add-labels” was archived"
    assert @project.project_changes.find_by!(name: "add-labels").archived?
    visit_board
    assert_no_selector "[role=tab]", text: "add-labels"
    assert_selector "[role=tablist] [role=tab][aria-selected=true] .ellipsis", exact_text: "export-csv"
  end

  test "archiving a change whose cards are all done asks for confirmation without a warning" do
    done = create_change("add-labels")
    task("Finished", change: done, status: :goal_done)
    visit "/app/projects/#{@project.id}/changes/add-labels"

    click_button "Archive only"
    within("dialog[open]") do
      assert_text "“add-labels” leaves the board, and its tasks stay with it."
      assert_text "No agent is asked: the OpenSpec change is not archived and its specs are not synced."
      assert_no_text "not done"
      click_button "Archive only"
    end

    assert_text "“add-labels” was archived"
    assert done.reload.archived?
  end

  # New change dialog

  test "typing a name lowercases it and turns spaces into hyphens, and shows the format" do
    visit "/app/projects/#{@project.id}/changes"

    click_button "New change"
    within("dialog[open]") do
      find_field("Name").send_keys("Export CSV")
      assert_field "Name", with: "export-csv"
      assert_text "Lowercase letters and digits joined by single hyphens"
    end
  end

  test "a taken name: the dialog stays open with the server's error at the field" do
    create_change("add-labels")
    visit_board

    click_button "New change"
    within("dialog[open]") do
      fill_in "Name", with: "add-labels"
      click_button "Create change"
      assert_invalid_field "Name"
      assert_text "Name has already been taken"
    end
    assert_equal 1, @project.project_changes.count
  end

  # Spec web-client, "Effort in the new change dialog".
  def effort_slider = find_field("Effort", type: "range")

  test "new change with an effort: its page shows the slider at high, and the dialog opens at Auto again" do
    visit "/app/projects/#{@project.id}/changes"
    click_button "New change"
    within("dialog[open]") do
      assert_equal "Auto", effort_slider["aria-valuetext"]
      fill_in "Name", with: "add-tags"
      effort_slider.send_keys(:right, :right, :right)
      assert_text(/^high$/)
      click_button "Create change"
    end
    assert_no_selector "dialog[open]"
    assert_equal "high", @project.project_changes.find_by!(name: "add-tags").effort

    click_button "New change"
    within("dialog[open]") { assert_equal "Auto", effort_slider["aria-valuetext"] }

    visit "/app/projects/#{@project.id}/changes/add-tags"
    assert_field("Effort", type: "range") { |field| field["aria-valuetext"] == "high" }
  end

  test "new change from the board with an effort" do
    create_change("add-labels")
    visit_board

    click_button "New change"
    within("dialog[open]") do
      fill_in "Name", with: "add-tags"
      effort_slider.send_keys(:end)
      click_button "Create change"
    end

    assert_no_selector "dialog[open]"
    assert_equal "max", @project.project_changes.find_by!(name: "add-tags").effort
  end

  test "an effort the server refuses: the error is next to the slider, and the dialog stays open" do
    visit "/app/projects/#{@project.id}/changes"
    click_button "New change"
    execute_script(<<~JS)
      const send = window.fetch
      window.fetch = (url, options) => send(url, options?.method === "POST" ? { ...options, body: options.body.replace('"effort":null', '"effort":"extreme"') } : options)
    JS

    within("dialog[open]") do
      fill_in "Name", with: "add-tags"
      click_button "Create change"
      assert_invalid_field "Effort"
      assert_selector ".field", text: "Effort must be low, medium, high, xhigh or max, or null for Auto"
    end
    assert_empty @project.project_changes
  end

  test "pick an agent: the agents with their states, and the new change's page says Fish is picked" do
    fish = create_agent(@project, name: "Fish").user
    heron = create_agent(@project, name: "Heron").user
    owl = create_agent(@project, name: "Owl").user
    export = @project.project_changes.create!(name: "export-csv", phase: "proposed")
    ChangeRequest.ask!(change: export, kind: "implement", by: @user)
    ChangeRequest.take!(project: @project, agent: fish)
    @project.memberships.find_by!(user: heron).update!(checked_in_at: 1.minute.ago)
    @project.memberships.find_by!(user: owl).update!(checked_in_at: 2.hours.ago)
    visit_board

    click_button "New change"
    within("dialog[open]") do
      fill_in "Name", with: "add-tags"
      assert_selector "select option", count: 4
      assert_equal [ "Any free agent", "Fish — working on export-csv", "Heron — free", "Owl — offline" ], all("select option").map(&:text)
      select "Fish — working on export-csv", from: "Agent"
      click_button "Create change"
    end

    assert_no_selector "dialog[open]"
    assert_equal fish, @project.project_changes.find_by!(name: "add-tags").agent
    visit "/app/projects/#{@project.id}/changes/add-tags"
    assert_select "Agent", selected: "Fish — working on export-csv"
    assert_text "will take it"
  end

  test "agent waiting for people: Fish, online and on export-csv with no request in progress, is listed as free" do
    fish = create_agent(@project, name: "Fish").user
    @project.project_changes.create!(name: "export-csv", phase: "exploring").update!(agent: fish, agent_taken_at: Time.current)
    @project.memberships.find_by!(user: fish).update!(checked_in_at: 1.minute.ago)
    visit_board

    click_button "New change"
    within("dialog[open]") do
      assert_selector "select option", count: 2
      assert_equal [ "Any free agent", "Fish — free" ], all("select option").map(&:text)
    end
  end

  test "from the board: the dialog closes and the board shows the new change's tab" do
    create_change("add-labels")
    visit_board

    click_button "New change"
    within("dialog[open]") do
      fill_in "Name", with: "fix-login"
      click_button "Create change"
    end

    assert_no_selector "dialog[open]"
    assert_current_path board_path("/changes/fix-login")
    # The address changes first; the tab is selected once the board has loaded it.
    assert_selector "[role=tablist] [role=tab][aria-selected=true] .ellipsis", exact_text: "fix-login"
    assert_equal %w[fix-login add-labels], all("[role=tablist] [role=tab] .ellipsis").map(&:text).first(2)
  end

  # Changes screen

  test "add a task to a change: no field on the screen, and a task added on its board is listed under it" do
    export = in_phase("export-csv", "proposed")
    visit "/app/projects/#{@project.id}/changes"

    within(change_section("export-csv")) do
      assert_text "0 tasks in total"
      assert_no_field type: "text"
      assert_no_button "Create"
    end

    task("Rate limiting", change: export)
    visit "/app/projects/#{@project.id}/changes"
    within(change_section("export-csv")) do
      assert_text "1 task in total"
      show_tasks "export-csv"
      assert_text "Rate limiting"
      assert_no_field type: "text"
      assert_no_button "Create"
    end
  end

  test "no way out of every change: the move menu lists the other open changes only" do
    login = create_change("fix-login")
    create_change("export-csv")
    create_change("old-work").archive!
    task("TEST-9", change: login, status: :goal_work)
    visit "/app/projects/#{@project.id}/changes"

    show_tasks "fix-login"
    within(change_section("fix-login")) { click_button "Move GOAL-1" }
    within(".menu:popover-open") { assert_equal [ "export-csv" ], all("button").map(&:text) }
  end

  test "only one open change: its tasks offer no move menu" do
    task("TEST-9", change: create_change("fix-login"))
    create_change("old-work").archive!
    visit "/app/projects/#{@project.id}/changes"

    show_tasks "fix-login"
    within(change_section("fix-login")) do
      assert_text "TEST-9"
      assert_no_button "Move GOAL-1"
    end
  end

  test "move a task into another change: it is listed under that change and keeps its column" do
    login = create_change("fix-login")
    export = create_change("export-csv")
    task("TEST-9", change: login, status: :goal_work)
    visit "/app/projects/#{@project.id}/changes"

    show_tasks "fix-login"
    within(change_section("fix-login")) { click_button "Move GOAL-1" }
    within(".menu__heading + [role=group]") { click_button "export-csv" }

    assert_text "GOAL-1 moved to export-csv"
    within(change_section("fix-login")) { assert_no_text "TEST-9" }
    show_tasks "export-csv"
    within(change_section("export-csv")) { assert_text "TEST-9" }
    moved = Task.find_by!(title: "TEST-9")
    assert_equal [ export, statuses(:goal_work) ], [ moved.change, moved.status ]
  end

  test "cards of tasks.md offer no move menu, a task added by hand does" do
    labels = import("add-labels", "## 1. Model\n- [ ] 1.1 Table\n")
    create_change("export-csv")
    task("Added by hand", change: labels)
    visit "/app/projects/#{@project.id}/changes"

    show_tasks "add-labels"
    within(change_section("add-labels")) do
      card = labels.tasks.roots.find_by!(in_tasks_md: true)
      within(".row-list > li", text: card.title) do
        assert_no_button "Move #{card.key}"
        assert_text "tasks.md"
      end
      assert_button "Move GOAL-3"
    end
  end

  test "an archived change below the open ones lists its tasks on request, done ones marked as done" do
    labels = create_change("add-labels")
    task("Unfinished", change: labels, status: :goal_work)
    task("Finished", change: labels, status: :goal_done)
    labels.archive!
    visit "/app/projects/#{@project.id}/changes"

    assert_text "There are no open changes."
    find("summary", text: "Archived changes (1)").click
    within(".archived-change", text: "add-labels") do
      assert_text "1/2 tasks done"
      assert_link "add-labels", href: "/app/projects/#{@project.id}/changes/#{labels.id}"
      assert_no_text "Unfinished"
      show_tasks "add-labels"
      assert_text "Unfinished"
      within(".row-list > li", text: "Finished") { assert_text "Done" }
    end
  end

  test "archived changes: most recently archived first, each linking to its page, its tasks hidden until expanded" do
    login = create_change("fix-login")
    labels = create_change("add-labels")
    task("Login task", change: login)
    travel_to(1.day.ago) { login.archive! }
    labels.archive!
    visit "/app/projects/#{@project.id}/changes"

    find("summary", text: "Archived changes (2)").click

    assert_equal [ "add-labels", "fix-login" ], all(".archived-change .change__name").map(&:text)
    assert_link "add-labels", href: "/app/projects/#{@project.id}/changes/#{labels.id}"
    assert_link "fix-login", href: "/app/projects/#{@project.id}/changes/#{login.id}"
    assert_no_text "Login task"
    within(".archived-change", text: "fix-login") { show_tasks "fix-login" }
    assert_text "Login task"
  end

  # Showing a change's tasks on the changes screen

  test "merges of archived changes: one that failed before archiving, a done one and a waiting one say so, and one never merged says nothing" do
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    changes = %w[export-csv add-tags add-labels fix-login].to_h do |name|
      change = @project.project_changes.create!(name:)
      Workspace.create!(change:, runner: laptop, path: "/w/#{name}", branch: name, base_branch: "main")
      [ name, archive_specs(change) ]
    end
    ask = ->(name, target = "main") { ChangeMerge.ask!(change: changes[name], strategy: "squash", target_branch: target, by: users(:one)) }
    ask.("export-csv")
    ChangeMerge.take!(runner: laptop).finish!(outcome: "failed", reason: "conflict")
    ask.("add-tags", "release")
    ChangeMerge.take!(runner: laptop).finish!(outcome: "done", commit: "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678")
    ask.("add-labels")
    changes.each_value(&:archive!)

    visit "/app/projects/#{@project.id}/changes"
    find("summary", text: "Archived changes").click

    row = ->(name) { find(".archived-change", text: name) }
    assert_includes row.("export-csv").text, "merging into main failed"
    assert_includes row.("add-tags").text, "merged into release"
    assert_includes row.("add-labels").text, "waiting to be merged into main"
    assert_no_match(/merg/, row.("fix-login").text)
  end

  test "show and hide tasks: the list opens below its header, the button says which way it goes, and the other changes stay hidden" do
    task("Model", change: create_change("add-labels"))
    task("Login task", change: travel(1.minute) { create_change("fix-login") })
    visit "/app/projects/#{@project.id}/changes"

    within(change_section("add-labels")) do
      button = find_button("Show tasks of add-labels")
      assert_equal [ "Show tasks", "false" ], [ button.text, button["aria-expanded"] ]
      assert_no_text "Model"

      button.click
      assert_text "Model"
      button = find_button("Hide tasks of add-labels")
      assert_equal [ "Hide tasks", "true" ], [ button.text, button["aria-expanded"] ]
      assert_selector "[id='#{button["aria-controls"]}']", text: "Model"
    end
    assert_no_text "Login task"
    assert_button "Show tasks of fix-login"

    click_button "Hide tasks of add-labels"
    assert_no_text "Model"
    assert_button "Show tasks of add-labels"
  end

  test "tasks are hidden each time the screen loads" do
    task("Model", change: create_change("add-labels"))
    visit "/app/projects/#{@project.id}/changes"
    show_tasks "add-labels"
    assert_text "Model"

    refresh

    assert_button "Show tasks of add-labels"
    assert_no_text "Model"
  end

  test "a change without tasks: its count when open, only its date when archived, and nothing to show" do
    in_phase("export-csv", "proposed")
    in_phase("fix-login", "implementing")
    create_change("old-work").archive!
    visit "/app/projects/#{@project.id}/changes"
    find("summary", text: "Archived changes (1)").click

    within(change_section("export-csv")) { assert_text "0 tasks in total" }
    within(change_section("fix-login")) { assert_text "0 tasks in total" }
    within(".archived-change", text: "old-work") do
      assert_match(/\Aarchived [^·]+\z/, find("span.muted").text.strip)
      assert_no_text "task"
    end
    assert_no_button "Show tasks"
    assert_no_text "No tasks in this change yet."
  end

  test "the last task moved away: no list and no button are left" do
    task("Login task", change: in_phase("fix-login", "proposed"))
    create_change("export-csv")
    visit "/app/projects/#{@project.id}/changes"
    within(change_section("fix-login")) { assert_text "1 task in total" }
    show_tasks "fix-login"
    click_button "Move GOAL-1"
    within(".menu:popover-open") { click_button "export-csv" }

    assert_text "GOAL-1 moved to export-csv"
    within(change_section("fix-login")) do
      assert_text "0 tasks in total"
      assert_no_button "Hide tasks"
      assert_no_button "Show tasks"
      assert_no_text "Login task"
      assert_no_text "No tasks in this change yet."
    end
  end

  test "phase and waiting marker: the group's heading shows the phase, the header the marker and the name linking to the page" do
    export = create_change("export-csv").tap { |change| change.update!(phase: "proposed") }
    travel(-1.minute) { create_change("fix-login") }
    waiting_for_people(export)
    visit "/app/projects/#{@project.id}/changes"

    within(".phase-group", text: "Proposed") do
      within(change_section("export-csv").find(".change__header")) do
        assert_selector ".waiting-marker", visible: :all
        assert_link "export-csv", href: "/app/projects/#{@project.id}/changes/export-csv"
      end
    end
    within(".phase-group", text: "Idea") do
      within(change_section("fix-login").find(".change__header")) { assert_no_selector ".waiting-marker", visible: :all }
    end

    click_link "export-csv"
    assert_current_path "/app/projects/#{@project.id}/changes/export-csv"
  end

  # Agent at work on the changes screen

  # kind asked for on change, and taken by agent, whose last check-in was then
  # unless at says otherwise.
  def take(change, kind, agent, at: nil)
    ChangeRequest.ask!(change:, kind:, by: @user)
    ChangeRequest.take!(project: @project, agent:).tap do |request|
      assert_equal change, request.change
      @project.memberships.find_by!(user: agent).update!(checked_in_at: at) if at
    end
  end

  def fish = @fish ||= create_agent(@project, name: "Fish").user

  def in_header(name, &) = within(change_section(name).find(".change__header"), &)

  # The spinner, whose text is for assistive technology only.
  def assert_at_work(name, text)
    in_header(name) do
      assert_selector ".working-marker[title='#{text}']", count: 1
      assert_selector ".working-marker .visually-hidden", text:, visible: :all
    end
  end

  def assert_nobody_at_work(name)
    in_header(name) { assert_no_selector ".working-marker", visible: :all }
  end

  def ring_animation = evaluate_script("getComputedStyle(document.querySelector('.working-marker .working-ring')).animationName")

  test "agent implementing: the header shows the spinner with the agent and the step, and other changes show none" do
    export = in_phase("export-csv", "proposed")
    create_change("fix-login")
    take(export, "implement", fish)
    visit changes_path

    assert_at_work "export-csv", "Fish is working: implementing"
    assert_nobody_at_work "fix-login"
    assert_not_equal "none", ring_animation
    in_header("export-csv") { assert_link "export-csv", exact: true }
  end

  test "request still waiting: no spinner" do
    ChangeRequest.ask!(change: create_change("export-csv"), kind: "explore", by: @user)
    visit changes_path

    assert_nobody_at_work "export-csv"
  end

  test "agent on the change without a request: the waiting marker and no spinner" do
    export = create_change("export-csv")
    take(export, "explore", fish).finish!(by: fish, outcome: "done", comment: "Should archived tasks go into the file?")
    assert export.reload.agent_on?
    visit changes_path

    in_header("export-csv") { assert_selector ".waiting-marker" }
    assert_nobody_at_work "export-csv"
  end

  test "blocked change: the waiting marker and no spinner" do
    take(in_phase("export-csv", "proposed"), "implement", fish)
    assert Change.block_for_full_context!(project: @project, agent: fish)
    visit changes_path

    in_header("export-csv") { assert_selector ".waiting-marker" }
    assert_nobody_at_work "export-csv"
  end

  test "worker stopped: no spinner once the agent is offline, though its request is still taken" do
    request = take(in_phase("export-csv", "proposed"), "implement", fish, at: 10.minutes.ago)
    visit changes_path

    assert_nobody_at_work "export-csv"
    assert_equal "taken", request.reload.state
  end

  test "reduced motion: the marker is shown with its name and does not turn" do
    take(in_phase("export-csv", "proposed"), "implement", fish)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
    visit changes_path

    assert_at_work "export-csv", "Fish is working: implementing"
    assert_equal "none", ring_animation
  ensure
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
  end

  # Context on the changes screen (context-window-tracking design.md,
  # decision 7)

  def add_reading(request, tokens:, window: 1_000_000)
    seq = request.context_readings.count + 1
    request.add_output!(stream: "aaaaaaaa-1111-4111-8111-111111111111", lines: [],
      readings: [ { seq:, read_at: Time.current, provider: "anthropic", model: "claude-opus-5-5", effort: nil, tokens:, window: } ])
  end

  def context_meter(name) = in_header(name) { find("[data-testid=context-meter]") }

  test "two changes at work: the small meter with 28% where an agent is on the change, and none where none is" do
    add_reading(take(in_phase("export-csv", "proposed"), "implement", fish), tokens: 280_000)
    create_change("add-tags")
    visit changes_path

    meter = context_meter("export-csv")
    assert_equal [ "meter", "28%", "28%" ], [ meter[:role], meter["aria-valuetext"], meter.text.strip ]
    assert_includes meter[:class], "context-meter--compact"
    assert_match(/\Aanthropic · claude-opus-5-5 · effort: not reported · 280,000 of 1,000,000 tokens · /, meter[:title])
    in_header("add-tags") { assert_no_selector "[data-testid=context-meter]", visible: :all }
  end

  test "blocked: the small meter says full" do
    add_reading(take(in_phase("export-csv", "proposed"), "implement", fish), tokens: 900_000)
    Change.block_for_full_context!(project: @project, agent: fish)
    visit changes_path

    assert_equal "full", context_meter("export-csv").text.strip
  end

  # Changes screen kept up to date

  # Waits out a refresh, which comes every 10 seconds.
  def after_refresh(&) = using_wait_time(15, &)

  # Marks the page, so that a test can tell that it was never loaded again.
  def mark_page = execute_script("window.samePage = true")

  def assert_same_page = assert(evaluate_script("window.samePage === true"), "the page was loaded again")

  test "reading changes: the small meter shows the next reading after the screen's next refresh, without reloading" do
    request = take(in_phase("export-csv", "proposed"), "implement", fish)
    add_reading(request, tokens: 280_000)
    visit changes_path
    assert_equal "28%", context_meter("export-csv").text.strip
    mark_page

    add_reading(request, tokens: 350_000)

    after_refresh { in_header("export-csv") { assert_selector "[data-testid=context-meter]", text: "35%" } }
    assert_same_page
  end

  test "agent starts and finishes: the spinner comes, then gives way to the waiting marker" do
    export = create_change("export-csv")
    ChangeRequest.ask!(change: export, kind: "explore", by: @user)
    visit changes_path
    assert_nobody_at_work "export-csv"
    mark_page

    request = ChangeRequest.take!(project: @project, agent: fish)
    after_refresh { assert_at_work "export-csv", "Fish is working: exploring" }

    request.finish!(by: fish, outcome: "done", comment: "Should archived tasks go into the file?")
    after_refresh { in_header("export-csv") { assert_selector ".waiting-marker" } }
    assert_nobody_at_work "export-csv"
    assert_same_page
  end

  test "change moves to another group: listed there with the spinner, its tasks still shown and the others' still hidden" do
    export = in_phase("export-csv", "proposed")
    task("Export button", change: export)
    task("Login task", change: in_phase("fix-login", "implementing"))
    visit changes_path
    show_tasks "export-csv"
    assert_text "Export button"
    mark_page

    take(export, "implement", fish)

    after_refresh { assert_selector ".phase-group", text: /\AImplementing.*export-csv/m }
    assert_no_selector ".phase-group__toggle", text: "Proposed"
    assert_at_work "export-csv", "Fish is working: implementing"
    within(change_section("export-csv")) do
      assert_button "Hide tasks of export-csv"
      assert_text "Export button"
    end
    assert_button "Show tasks of fix-login"
    assert_no_text "Login task"
    assert_same_page
  end

  test "card finished: the shown list marks it as done" do
    card = task("Export button", change: in_phase("export-csv", "implementing"))
    task("Export endpoint", change: card.change)
    visit changes_path
    show_tasks "export-csv"
    within(change_section("export-csv")) do
      assert_selector ".row-list > li", text: "Export button"
      assert_no_selector ".change-task--done"
      assert_text "0/2 tasks done"
    end
    mark_page

    card.update!(status: statuses(:goal_done))

    within(change_section("export-csv")) do
      within(after_refresh { find(".change-task--done") }) do
        assert_text "Export button"
        assert_selector ".chip", text: "Done"
      end
      assert_selector ".row-list > li", count: 2
      assert_text "1/2 tasks done"
    end
    assert_same_page
  end

  test "Idea and Exploring: no task count, and Show tasks for the tasks added by hand" do
    task("Login task", change: create_change("fix-login"))
    task("Palette", change: in_phase("dark-mode", "exploring"))
    visit changes_path

    %w[fix-login dark-mode].each do |name|
      in_header(name) do
        assert_button "Show tasks"
        assert_equal "#{name} Show tasks", find(:xpath, ".").text.squish
      end
    end
    show_tasks "dark-mode"
    within(change_section("dark-mode")) { assert_text "Palette" }
  end

  test "last task finished: the change moves under Done and its count says so, without reloading" do
    card = task("Export button", change: in_phase("export-csv", "implementing"))
    task("Export endpoint", change: card.change, status: :goal_done)
    visit changes_path
    within(phase_group("Implementing")) do
      within(change_section("export-csv")) { assert_text "1/2 tasks done" }
    end
    mark_page

    card.update!(status: statuses(:goal_done))

    after_refresh do
      within(phase_group("Done")) do
        within(change_section("export-csv")) { assert_text "2 tasks done" }
      end
    end
    within(change_section("export-csv")) { assert_no_text "2/2" }
    assert_no_selector ".phase-group", text: "Implementing"
    assert_same_page
  end

  test "an archived change with every task done: its tasks as done, whatever its phase was" do
    old_work = in_phase("old-work", "exploring")
    2.times { |i| task("Finished #{i}", change: old_work, status: :goal_done) }
    old_work.archive!
    single = create_change("one-card")
    task("Only card", change: single, status: :goal_done)
    single.archive!
    visit changes_path
    find("summary", text: "Archived changes (2)").click

    within(".archived-change", text: "old-work") do
      assert_text "· 2 tasks done"
      assert_no_text "2/2"
      assert_button "Show tasks"
    end
    within(".archived-change", text: "one-card") { assert_text "· 1 task done" }
  end

  test "first tasks added by an import: the count follows, and Show tasks appears" do
    create_change("export-csv")
    visit changes_path
    within(change_section("export-csv")) { assert_no_text "in total" }
    assert_no_button "Show tasks"
    mark_page

    import("export-csv", "## 1. Model\n- [ ] 1.1 Table\n## 2. API\n- [ ] 2.1 Routes\n")

    after_refresh { assert_button "Show tasks of export-csv" }
    within(change_section("export-csv")) { assert_text "2 tasks in total" }
    show_tasks "export-csv"
    within(change_section("export-csv")) { assert_selector ".row-list > li", count: 2 }
    assert_same_page
  end

  test "archived by its agent, then by another member: it stays open until then, and leaves for the archived ones" do
    old_work = done_change("old-work")
    create_change("fix-login")
    request = take(old_work, "archive", fish)
    visit changes_path
    assert_at_work "old-work", "Fish is working: archiving and syncing specs"
    mark_page

    request.finish!(by: fish, outcome: "done", comment: "Archived.")
    after_refresh { assert_nobody_at_work "old-work" }
    assert_selector ".change", text: "old-work"

    old_work.archive!(by: users(:two))

    after_refresh { assert_selector ".archived summary", text: "Archived changes (1)" }
    assert_no_selector ".change", text: "old-work"
    find(".archived summary").click
    within(".archived") { assert_link "old-work" }
    assert_same_page
  end

  # Compact change headers

  # The vertical centre of each element, in pixels.
  def vertical_centres(*elements)
    elements.map { |element| element.evaluate_script("(({ top, bottom }) => Math.round((top + bottom) / 2))(this.getBoundingClientRect())") }
  end

  test "one line for each change: the name, the count and, at the end, Show tasks, without counts per column or a phase" do
    labels = in_phase("add-labels", "proposed")
    3.times { |i| task("Open #{i}", change: labels) }
    2.times { |i| task("In work #{i}", change: labels, status: :goal_work) }
    task("Finished", change: labels, status: :goal_done)
    create_change("export-csv")
    visit "/app/projects/#{@project.id}/changes"

    heights = %w[add-labels export-csv].map { |name| change_section(name).evaluate_script("this.offsetHeight") }
    assert_equal 1, heights.uniq.size, "changes with and without tasks are equally high"

    within(change_section("add-labels")) do
      assert_equal "add-labels 6 tasks in total Show tasks", find(".change__header").text.squish
      name, total, button = find(".change__name"), find("span", text: "6 tasks in total"), find_button("Show tasks")
      centres = vertical_centres(name, total, button)
      assert_operator centres.max - centres.min, :<=, 2, "the header takes more than one line: #{centres}"
      gap = evaluate_script("arguments[0].getBoundingClientRect().right - arguments[1].getBoundingClientRect().right", find(".change__header"), button)
      assert_in_delta 0, gap, 1, "Show tasks is at the end of the line"
    end
  end

  test "board and archive actions: a header offers neither, and its name leads to the page that does" do
    task("Model", change: create_change("add-labels"))
    visit "/app/projects/#{@project.id}/changes"
    assert_text "Archive a change from its page when its work is done."

    within(change_section("add-labels")) do
      assert_no_link "Board"
      assert_no_button "Archive only"
      assert_equal [ "add-labels" ], all("a").map(&:text)
      click_link "add-labels"
    end

    assert_current_path "/app/projects/#{@project.id}/changes/add-labels"
    assert_link "Open board", href: board_path("/changes/add-labels")
    assert_button "Archive only"
  end

  # Chrome keeps windows at least 500 pixels wide, so a phone's width is
  # emulated.
  test "phone width: a long name and the rest of the header wrap, and the screen does not scroll sideways" do
    long = "a-change-with-a-name-longer-than-a-phone-is-wide-#{"x" * 50}"
    task("Model", change: create_change(long))
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 375, height: 800, deviceScaleFactor: 1, mobile: true)
    visit "/app/projects/#{@project.id}/changes"

    within(change_section(long)) do
      name, button = vertical_centres(find(".change__name"), find_button("Show tasks"))
      assert_operator button, :>, name
    end
    show_tasks long
    assert_text "Model"
    inner, scroll, client = evaluate_script("[window.innerWidth, document.documentElement.scrollWidth, document.documentElement.clientWidth]")
    assert_equal 375, inner
    assert_operator scroll, :<=, client
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  # Changes grouped by phase

  def changes_path = "/app/projects/#{@project.id}/changes"

  def in_phase(name, phase)
    create_change(name).tap { |change| change.update!(phase: phase) }
  end

  # An implementing change whose cards are all done, which the list reports as Done.
  def done_change(name)
    in_phase(name, "implementing").tap { |change| task("Finished #{name}", change: change, status: :goal_done) }
  end

  # Each shown group: its phase, its count, and the names of its changes in order.
  def phase_groups
    all(".phase-group").map do |group|
      [ group.find(".phase-group__name").text, group.find(".phase-group__title .badge [aria-hidden]").text, group.all(".change__name").map(&:text) ]
    end
  end

  test "groups: Done, Implementing, Proposed, Exploring, Idea, each heading with its count, and none for a phase with no change" do
    create_change("fix-login")
    in_phase("export-csv", "implementing")
    in_phase("add-labels", "proposed")
    done_change("old-work")
    travel(1.minute) { create_change("dark-mode") }
    visit changes_path

    assert_equal [
      [ "Done", "1", [ "old-work" ] ], [ "Implementing", "1", [ "export-csv" ] ], [ "Proposed", "1", [ "add-labels" ] ],
      [ "Idea", "2", [ "dark-mode", "fix-login" ] ]
    ], phase_groups
    assert_equal [ "Done", "Implementing", "Proposed", "Idea" ], all("h2.phase-group__title .phase-group__name").map(&:text)
    within(".phase-group", text: "old-work") { assert_selector ".badge .visually-hidden", text: "1 change", visible: :all }
    within(".phase-group", text: "dark-mode") { assert_selector ".badge .visually-hidden", text: "2 changes", visible: :all }
    assert_selector "h3.change__title", text: "export-csv"
  end

  test "in a group, the changes waiting for people come first" do
    labels = in_phase("add-labels", "proposed")
    travel(1.minute) { in_phase("export-csv", "proposed") }
    waiting_for_people(labels)
    visit changes_path

    assert_equal [ [ "Proposed", "2", [ "add-labels", "export-csv" ] ] ], phase_groups
  end

  test "in a group, newest first" do
    create_change("fix-login")
    travel(1.minute) { create_change("dark-mode") }
    visit changes_path

    assert_equal [ [ "Idea", "2", [ "dark-mode", "fix-login" ] ] ], phase_groups
  end

  test "archiving a group's last change removes its heading and lists the change under the archived ones" do
    done_change("old-work")
    create_change("fix-login")
    visit changes_path
    assert_equal [ "Done", "Idea" ], phase_groups.map(&:first)

    click_link "old-work"
    click_button "Archive only"
    within("dialog[open]") { click_button "Archive only" }
    assert_text "“old-work” was archived"
    within(".side-nav") { click_link "Changes" }

    assert_selector ".phase-group", count: 1
    assert_equal [ [ "Idea", "1", [ "fix-login" ] ] ], phase_groups
    find("summary", text: "Archived changes (1)").click
    assert_selector ".archived-change", text: "old-work"
  end

  # Collapsible phase groups

  def group_toggle(phase) = find(".phase-group__toggle", text: phase)

  test "collapse a group and open it again: its sections hide, its heading and count stay, the other groups do not change" do
    create_change("fix-login")
    in_phase("export-csv", "implementing")
    visit changes_path
    assert_selector ".phase-group__toggle[aria-expanded=true]", count: 2
    assert_equal "phase-idea", group_toggle("Idea")["aria-controls"]

    group_toggle("Idea").click

    assert_selector ".phase-group__toggle[aria-expanded=false]", text: "Idea"
    assert_no_selector ".change__name", text: "fix-login"
    assert_equal [ [ "Implementing", "1", [ "export-csv" ] ], [ "Idea", "1", [] ] ], phase_groups

    group_toggle("Idea").click

    assert_selector ".phase-group__toggle[aria-expanded=true]", text: "Idea"
    assert_equal [ [ "Implementing", "1", [ "export-csv" ] ], [ "Idea", "1", [ "fix-login" ] ] ], phase_groups
  end

  test "a group that collapses and opens again shows the tasks that were shown, and hides the others" do
    task("Login task", change: create_change("fix-login"))
    task("Dark task", change: travel(1.minute) { create_change("dark-mode") })
    visit changes_path
    show_tasks "dark-mode"
    assert_text "Dark task"

    group_toggle("Idea").click
    assert_no_text "Dark task"
    group_toggle("Idea").click

    within(change_section("dark-mode")) do
      assert_button "Hide tasks of dark-mode"
      assert_text "Dark task"
    end
    within(change_section("fix-login")) do
      assert_button "Show tasks of fix-login"
      assert_no_text "Login task"
    end
  end

  test "every group starts open when the screen loads again" do
    create_change("fix-login")
    visit changes_path
    group_toggle("Idea").click
    assert_no_selector ".change__name", text: "fix-login"

    refresh

    assert_selector ".phase-group__toggle[aria-expanded=true]", text: "Idea"
    assert_selector ".change__name", text: "fix-login"
  end

  test "with an idea: the change's page shows it" do
    visit "/app/projects/#{@project.id}/changes"

    click_button "New change"
    within("dialog[open]") do
      fill_in "Name", with: "export-csv"
      fill_in "Idea", with: "People want a project's tasks as **CSV**."
      click_button "Create change"
    end

    assert_text "Change “export-csv” created"
    change_section("export-csv").click_link("export-csv")
    within("section[aria-labelledby='change-idea']") do
      assert_text "People want a project's tasks as CSV."
      assert_selector "strong", text: "CSV"
    end
    assert_equal "People want a project's tasks as **CSV**.", @project.project_changes.find_by!(name: "export-csv").idea
  end

  test "an idea too long: the dialog stays open with the error at the idea" do
    visit "/app/projects/#{@project.id}/changes"

    click_button "New change"
    within("dialog[open]") do
      fill_in "Name", with: "export-csv"
      find_field("Idea").execute_script("this.value = 'a'.repeat(100001); this.dispatchEvent(new Event('input'))")
      click_button "Create change"
      assert_invalid_field "Idea"
    end
    assert_equal 0, @project.project_changes.count
  end

  test "a new change from the changes screen" do
    visit "/app/projects/#{@project.id}/changes"

    click_button "New change"
    within("dialog[open]") do
      find_field("Name").send_keys("Fix Login")
      click_button "Create change"
    end

    assert_text "Change “fix-login” created"
    assert change_section("fix-login")
  end

  # Drag ideas on the changes screen (sorting-ideas-on-changes-page design.md,
  # decision 6)

  def changes_path = "/app/projects/#{@project.id}/changes"

  def phase_group(name)
    find(".phase-group") { |group| group.find(".phase-group__name").text == name }
  end

  def ideas_shown = phase_group("Idea").all("[data-drag-item=change] .change__name").map(&:text)

  def idea_item(name) = find("[data-drag-item=change]", text: name) { |item| item.find(".change__name").text == name }

  def idea_handle(name) = idea_item(name).find(".drag-handle", visible: :all)

  def idea_list = phase_group("Idea").find("ul.changes")

  # Ideas created oldest first, so each new one goes first: dark-mode,
  # fix-login, add-tags; and export-csv at work, in Proposed.
  def ideas_and_one_at_work
    %w[add-tags fix-login dark-mode].each { |name| create_change(name) }
    create_change("export-csv").move_to!("proposed", by: @user)
    visit changes_path
    assert_selector ".phase-group__name", text: "Idea"
  end

  test "drag an idea within the Idea group: it shows in its new place at once and stays there after a reload" do
    ideas_and_one_at_work
    assert_equal %w[dark-mode fix-login add-tags], ideas_shown

    drag_and_drop(idea_handle("add-tags"), idea_list, before: idea_item("fix-login"))

    assert_selector "[data-drag-item=change]:nth-child(2) .change__name", text: "add-tags"
    assert_equal %w[dark-mode add-tags fix-login], ideas_shown
    page.driver.browser.navigate.refresh
    assert_selector ".phase-group__name", text: "Idea"
    assert_equal %w[dark-mode add-tags fix-login], ideas_shown
    assert_equal %w[dark-mode add-tags fix-login], @project.project_changes.ideas.pluck(:name)
  end

  test "changes at work have no drag handle, and a drop on another group sends nothing" do
    ideas_and_one_at_work
    watch_requests("/placement")

    within(phase_group("Proposed")) do
      assert_text "export-csv"
      assert_no_selector ".drag-handle", visible: :all
      assert_no_selector "[data-drag-item]"
    end
    drag_and_drop(idea_handle("fix-login"), phase_group("Proposed").find("ul.changes"))

    assert_no_selector ".is-dragging"
    assert_equal %w[dark-mode fix-login add-tags], ideas_shown
    assert_equal 0, watched_requests
  end

  test "Escape during a drag leaves the idea where it was and sends nothing" do
    ideas_and_one_at_work
    watch_requests("/placement")

    drag_and_cancel(idea_handle("dark-mode"), idea_list)

    assert_no_selector ".drop-indicator"
    assert_equal %w[dark-mode fix-login add-tags], ideas_shown
    assert_equal 0, watched_requests
  end

  test "a failed save puts the idea back and says so" do
    ideas_and_one_at_work
    watch_requests("/placement", fail: true)

    drag_and_drop(idea_handle("add-tags"), idea_list, before: idea_item("dark-mode"))

    assert_text "The move could not be saved, so the item is back where it was."
    assert_equal %w[dark-mode fix-login add-tags], ideas_shown
    assert_equal 1, watched_requests
    assert_equal %w[dark-mode fix-login add-tags], @project.project_changes.ideas.pluck(:name)
  end

  # Keyboard moves of ideas (design.md, decision 7)

  def focus_name(name)
    find(".change__name", text: name) { |link| link.text == name }.tap { |link| execute_script("arguments[0].focus()", link) }
  end

  def focused_text = evaluate_script("document.activeElement.textContent.trim()")

  def announcement = find("[aria-live=polite][aria-atomic=true]", visible: :all).text(:all)

  test "Alt+Up moves an idea one place up: saved, focus kept, and the move announced" do
    ideas_and_one_at_work

    focus_name("add-tags").send_keys([ :alt, :arrow_up ])

    assert_selector "[data-drag-item=change]:nth-child(2) .change__name", text: "add-tags"
    assert_equal %w[dark-mode add-tags fix-login], ideas_shown
    assert_equal "add-tags", focused_text
    assert_equal "add-tags moved to place 2 in Idea", announcement
    assert_equal %w[dark-mode add-tags fix-login], @project.project_changes.ideas.pluck(:name)

    focus_name("dark-mode").send_keys([ :alt, :arrow_down ])
    assert_selector "[data-drag-item=change]:nth-child(2) .change__name", text: "dark-mode"
    assert_equal %w[add-tags dark-mode fix-login], ideas_shown
  end

  test "Alt+Up at the top of the Idea group, or on a change at work, moves nothing and sends nothing" do
    ideas_and_one_at_work
    watch_requests("/placement")

    focus_name("dark-mode").send_keys([ :alt, :arrow_up ])
    focus_name("add-tags").send_keys([ :alt, :arrow_down ])
    focus_name("export-csv").send_keys([ :alt, :arrow_up ])

    assert_equal %w[dark-mode fix-login add-tags], ideas_shown
    assert_equal 0, watched_requests
  end

  test "an idea's name is described by the keyboard hint; a change at work's is not" do
    ideas_and_one_at_work

    assert_equal "idea-hint", find(".change__name", text: "fix-login")["aria-describedby"]
    assert_nil find(".change__name", text: "export-csv")["aria-describedby"]
    assert_equal "Alt and the up and down arrows move this idea.", find("#idea-hint", visible: :all).text(:all)
  end

  # Missing clone on the changes screen (agents-can-switch-between-changes
  # design.md, decision 10)

  # OPS, whose change sync-docs has Fish on it, while Fish runs on laptop,
  # whose lease named a clone of GOAL but none of OPS; with Fish and laptop.
  def stuck_change
    ops = Project.create!(title: "Ops", short_name: "OPS", owner: @user)
    agent = create_agent(ops, name: "Fish")
    laptop = Runner.issue(user: @user, name: "laptop").tap(&:save!)
    ops.project_changes.create!(name: "sync-docs").update!(agent: agent.user, agent_taken_at: Time.current)
    AgentLease.lease!(agent:, runner: laptop, cloned_project_ids: [ @project.id ])
    [ ops, agent, laptop ]
  end

  # The notice, which the screen starts with, right after its header.
  def missing_clone_notice = find(".changes-page > .page__header + section", text: "Changes that cannot run")

  test "stuck change: the screen starts with a notice naming sync-docs, Fish and laptop, with the command that registers a clone of OPS" do
    ops, = stuck_change
    visit "/app/projects/#{ops.id}/changes"

    within(missing_clone_notice) do
      assert_selector "h2", text: "Changes that cannot run"
      assert_text "sync-docs: Fish runs on laptop, which has no clone of OPS."
      assert_link "sync-docs", href: "/app/projects/#{ops.id}/changes/sync-docs"
      assert_field "Register a clone of OPS", with: "bin/goalner-worker register --clone OPS=<path to the clone>"
      assert_text "Then start the agent's worker again, so that it names the new clone. Or release the agent, or pick another one, on the change's page."
      execute_script("navigator.clipboard.writeText = async (text) => { window.__copied = text }")
      click_button "Copy command"
    end
    assert_equal "bin/goalner-worker register --clone OPS=<path to the clone>", evaluate_script("window.__copied")
  end

  test "fixed meanwhile: once Fish's worker is started again on laptop with a clone of OPS, the notice goes away without reloading the page" do
    ops, agent, laptop = stuck_change
    visit "/app/projects/#{ops.id}/changes"
    assert missing_clone_notice
    mark_page

    AgentLease.lease!(agent:, runner: laptop, cloned_project_ids: [ @project.id, ops.id ])

    after_refresh { assert_no_text "Changes that cannot run" }
    assert_no_field "Register a clone of OPS"
    assert change_section("sync-docs")
    assert_same_page
  end

  test "nothing missing: no notice on GOAL's screen, with its agents on leases that named its clone or none, and a change of OPS missing one" do
    _, _, laptop = stuck_change
    heron = create_agent(@project, name: "Heron")
    create_change("export-csv").update!(agent: heron.user, agent_taken_at: Time.current)
    AgentLease.lease!(agent: heron, runner: laptop, cloned_project_ids: [ @project.id ])
    owl = create_agent(@project, name: "Owl")
    create_change("fix-login").update!(agent: owl.user)
    AgentLease.lease!(agent: owl, runner: laptop)
    visit changes_path

    assert change_section("export-csv")
    assert change_section("fix-login")
    assert_no_text "Changes that cannot run"
    assert_no_field "Register a clone of GOAL"
  end
end
