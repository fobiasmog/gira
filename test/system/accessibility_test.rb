require "application_system_test_case"

# Spec web-client, "Accessibility baseline": every screen's controls have
# accessible names. Spec web-client, "Details of the context meter": every
# context meter has one too.
class AccessibilityTest < ApplicationSystemTestCase
  # Problems on the current page: controls without an accessible name, and
  # images without alt text. Includes controls inside closed menus and dialogs.
  PROBLEMS = <<~JS
    (() => {
      const describe = (el) => el.outerHTML.slice(0, 120)
      const named = (el) => (el.getAttribute("aria-label") || "").trim() ||
        (el.getAttribute("aria-labelledby") || "").split(/\\s+/).some((id) => document.getElementById(id)?.textContent.trim())
      const problems = []
      for (const el of document.querySelectorAll("#app button, #app a[href], #app [role=button]")) {
        if (!el.textContent.trim() && !named(el)) problems.push(`unnamed control: ${describe(el)}`)
      }
      for (const el of document.querySelectorAll("#app input:not([type=hidden]), #app select, #app textarea, #app [contenteditable=true]")) {
        if (!(el.labels && el.labels.length) && !named(el)) problems.push(`unlabelled field: ${describe(el)}`)
      }
      for (const el of document.querySelectorAll("#app img")) {
        if (!el.hasAttribute("alt")) problems.push(`image without alt: ${describe(el)}`)
      }
      for (const el of document.querySelectorAll("#app dialog")) {
        if (!named(el)) problems.push(`unnamed dialog: ${describe(el)}`)
      }
      for (const el of document.querySelectorAll("#app [role=meter]")) {
        if (!named(el) || !el.getAttribute("aria-valuetext")) problems.push(`unnamed meter: ${describe(el)}`)
      }
      return problems
    })()
  JS

  setup do
    @project = projects(:goal)
    @user = users(:one)
    label = @project.labels.create!(title: "Backend")
    change = @project.project_changes.create!(name: "add-labels", phase: "proposed")
    @task = @project.tasks.create!(title: "Accessible task", creator: @user, status: statuses(:goal_todo), label: label, change: change,
      assignee: users(:two), deadline: 2.days.from_now, important: true, description: "- [ ] item")
    @project.tasks.create!(title: "Subtask", creator: @user, parent: @task, status: statuses(:goal_todo))
    @task.comments.create!(author: @user, body: "A comment")
    @project.tasks.create!(title: "Other task", creator: @user)
    @project.tasks.create!(title: "Done in no change", creator: @user, status: statuses(:goal_done))
    @archived_change = @project.project_changes.create!(name: "export-csv", idea: "An archived idea")
    @archived_change.archive!
    Change::Import.new(project: @project, user: @user, name: "fix-login",
      artifacts: { "tasks" => "## 1. Form\n- [ ] 1.1 Field\n", "proposal" => "# Why\n", "specs" => { "login" => "## ADDED\n" } }).run!
    @project.project_changes.find_by!(name: "fix-login").comments.create!(author: @user, body: "A change comment")
    @project.invitations.create!(email: "pending@example.com", inviter: @user, token_digest: "x", expires_at: 1.day.from_now)
    Announcement.create!(body: "News for everyone")
    agent = create_agent(@project, name: "Accessible agent")
    issue_agent_token(agent, issuer: @user)
    fix_login = @project.project_changes.find_by!(name: "fix-login")
    ChangeRequest.ask!(change: fix_login, kind: "explore", by: @user)
    explore = ChangeRequest.take!(project: @project, agent: agent.user)
    explore.add_output!(stream: "aaaaaaaa-1111-4111-8111-111111111111",
      lines: [ { seq: 1, text: "[10:00:00] Starting session for the explore request 1 of fix-login, in a workspace with a long path " + "x" * 120 },
               { seq: 2, text: "  → Bash: bin/rails test #{(1..30).map { |index| "test/models/model_#{index}_test.rb" }.join(' ')}", call_id: "toolu_long" },
               { seq: 3, text: "          && echo done", call_id: "toolu_long" } ],
      results: [ { call_id: "toolu_long", text: "#{'F' * 400}\n#{(1..300).map { |index| "line #{index} of the test run" }.join("\n")}", error: true, cut: false } ],
      readings: [ { seq: 1, read_at: Time.current, provider: "anthropic", model: "claude-opus-5-5-with-a-long-model-name", effort: "high", tokens: 830_000, window: 1_000_000 } ])
    explore.finish!(by: agent.user, outcome: "done", comment: "Explored.")
    create_agent(@project, name: "Deleted agent").delete!
  end

  test "every screen names its controls, labels its fields and gives images alt text" do
    sign_in @user.email_address, "correct horse battery"
    base = "/app/projects/#{@project.id}"
    screens = {
      "/app" => "My tasks",
      "/app/projects" => "Projects",
      "/app/projects/new" => "New project",
      "#{base}/board/changes/add-labels" => "Accessible task",
      "#{base}/list/changes/add-labels" => "Accessible task",
      "#{base}/board/changes/export-csv" => "is archived or does not exist",
      "#{base}/changes" => "1 task in total",
      "#{base}/changes/fix-login" => "A change comment",
      "#{base}/changes/fix-login?tab=openspec" => "proposal.md",
      "#{base}/changes/fix-login?tab=log" => "Starting session for the explore request",
      "#{base}/changes/#{@archived_change.id}" => "An archived idea",
      "#{base}/changes/#{@archived_change.id}?tab=log" => "No agent has worked on this change",
      "#{base}/changes/no-such-change" => "is archived or does not exist",
      "#{base}/members" => "pending@example.com",
      "#{base}/agents" => "Accessible agent",
      "#{base}/settings" => "Project settings",
      "#{base}/tasks/#{@task.key}" => "A comment",
      "/app/settings/profile" => "Contacts",
      "/app/settings/security" => "Change password",
      "/app/settings/api-tokens" => "Bot",
      "/app/settings/connected-apps" => "You have not connected any apps.",
      "/app/nowhere" => "Page not found"
    }

    problems = screens.flat_map do |path, marker|
      visit path
      assert_text marker
      evaluate_script(PROBLEMS).map { |problem| "#{path}: #{problem}" }
    end
    visit "#{base}/changes/fix-login?tab=log"
    find("button.change-log__call", text: "→ Bash: bin/rails test").click
    assert_selector ".change-log__result pre", text: "line 300 of the test run"
    problems += evaluate_script(PROBLEMS).map { |problem| "Log tab with a result open: #{problem}" }
    visit "#{base}/changes"
    click_button "Show tasks of add-labels"
    assert_text "Accessible task"
    problems += evaluate_script(PROBLEMS).map { |problem| "Changes screen with tasks shown: #{problem}" }
    assert_selector "[role=meter]", count: 1
    visit "#{base}/changes/fix-login"
    assert_selector ".change-request [role=meter]", count: 1

    assert_empty problems
  end

  # Chrome keeps windows at least 500 pixels wide, so a phone's width is
  # emulated.
  test "the change page at phone width: no horizontal scroll on any of its tabs" do
    sign_in @user.email_address, "correct horse battery"
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 375, height: 800, deviceScaleFactor: 1, mobile: true)
    base = "/app/projects/#{@project.id}/changes/fix-login"

    { "" => "A change comment", "?tab=openspec" => "proposal.md", "?tab=log" => "Starting session for the explore request" }.each do |query, marker|
      visit base + query
      assert_text marker
      widths = evaluate_script("[window.innerWidth, document.documentElement.scrollWidth, document.documentElement.clientWidth]")
      assert_equal 375, widths.first
      assert_operator widths.second, :<=, widths.last, "#{query.presence || 'Thread'} scrolls sideways"
    end

    find("button.change-log__call", text: "→ Bash: bin/rails test").click
    assert_selector ".change-log__result pre", text: "line 300 of the test run"
    widths = evaluate_script("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
    assert_operator widths.first, :<=, widths.last, "the Log tab with a long command and a long result open scrolls sideways"
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  # Spec web-client, "Context meter on the change page" and "Context on the
  # changes screen": the meters fit a phone's width.
  test "the context meters at phone width: neither the change page nor the changes screen scrolls sideways" do
    sign_in @user.email_address, "correct horse battery"
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 375, height: 800, deviceScaleFactor: 1, mobile: true)
    base = "/app/projects/#{@project.id}"

    { "#{base}/changes/fix-login" => ".change-request [role=meter]", "#{base}/changes" => ".change__header [role=meter]" }.each do |path, meter|
      visit path
      assert_selector meter, text: "83%"
      widths = evaluate_script("[window.innerWidth, document.documentElement.scrollWidth, document.documentElement.clientWidth]")
      assert_equal 375, widths.first
      assert_operator widths.second, :<=, widths.last, "#{path} scrolls sideways with a context meter"
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  # Spec web-client, "Effort slider": the slider, the note and the restart
  # button name their controls, show focus, and fit a phone's width.
  test "the effort slider on the change page and in the dialog: named, with its level, and nothing scrolls sideways at phone width" do
    fix_login = @project.project_changes.find_by!(name: "fix-login")
    ChangeRequest.ask!(change: fix_login, kind: "implement", by: @user)
    ChangeRequest.take!(project: @project, agent: fix_login.reload.agent)
    fix_login.reload.update!(effort: "xhigh")
    sign_in @user.email_address, "correct horse battery"
    visit "/app/projects/#{@project.id}/changes/fix-login"

    assert_button "Restart step with this effort"
    assert_equal "xhigh", find_field("Effort", type: "range")["aria-valuetext"]
    assert_empty evaluate_script(PROBLEMS)
    assert_empty unfocusable_indicators(25), "the change page has focusable elements without a visible focus indicator"

    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 375, height: 800, deviceScaleFactor: 1, mobile: true)
    visit "/app/projects/#{@project.id}/changes/fix-login"
    assert_button "Restart step with this effort"
    fits = "[window.innerWidth, document.documentElement.scrollWidth - document.documentElement.clientWidth]"
    assert_equal [ 375, 0 ], evaluate_script(fits)

    visit "/app/projects/#{@project.id}/changes"
    click_button "New change"
    within("dialog[open]") { assert_equal "Auto", find_field("Effort", type: "range")["aria-valuetext"] }
    assert_empty evaluate_script(PROBLEMS)
    assert_equal [ 375, 0 ], evaluate_script(fits)
    assert_equal 0, evaluate_script("(({ scrollWidth, clientWidth }) => Math.max(0, scrollWidth - clientWidth))(document.querySelector('dialog[open]'))")
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  # Spec web-client, "Confirm a reset" and "Change page after a reset".
  test "resetting a change: the dialog and the held change's page name their controls, and the focus goes back, or to the change's name" do
    fix_login = @project.project_changes.find_by!(name: "fix-login")
    laptop = Runner.issue(user: @user, name: "laptop").tap(&:save!)
    Workspace.create!(change: fix_login, runner: laptop, path: "/w/fix-login", branch: "fix-login", base_branch: "main")
    sign_in @user.email_address, "correct horse battery"
    visit "/app/projects/#{@project.id}/changes/fix-login"

    click_button "Reset to idea"
    assert_selector "dialog[open]", text: "This cannot be undone."
    problems = evaluate_script(PROBLEMS).map { |problem| "Reset dialog: #{problem}" }
    find("dialog[open]").send_keys(:escape)
    assert_no_selector "dialog[open]"
    assert_equal "Reset to idea", evaluate_script("document.activeElement.textContent.trim()")

    click_button "Reset to idea"
    within("dialog[open]") { click_button "Reset to idea" }
    assert_text "laptop still has to remove the old workspace"
    assert_no_selector "dialog[open]", visible: :all
    assert_equal "fix-login", evaluate_script("document.activeElement.textContent.trim()")
    problems += evaluate_script(PROBLEMS).map { |problem| "Page of a held change: #{problem}" }
    assert_empty problems
    assert_empty unfocusable_indicators(20), "the page of a held change has focusable elements without a visible focus indicator"
  end

  # Spec web-client, "Missing clone on the changes screen" and "Project marked
  # for a missing clone".
  test "a change missing a clone: the notice and the marks name their controls, and each mark is a named “!” in an outlined badge" do
    agent = Agent.joins(:user).find_by!(users: { name: "Accessible agent" })
    AgentLease.lease!(agent:, runner: Runner.issue(user: @user, name: "laptop").tap(&:save!), cloned_project_ids: [])
    sign_in @user.email_address, "correct horse battery"
    visit "/app/projects/#{@project.id}/changes"

    assert_text "fix-login: Accessible agent runs on laptop, which has no clone of GOAL."
    problems = evaluate_script(PROBLEMS).map { |problem| "Changes screen with the notice: #{problem}" }
    assert_empty unfocusable_indicators(20), "the changes screen with the notice has focusable elements without a visible focus indicator"
    within(".side-nav") { click_button "Switch project: Goalner" }
    assert_selector ".menu:popover-open"
    problems += evaluate_script(PROBLEMS).map { |problem| "Project switcher with a mark: #{problem}" }
    assert_empty problems

    marks = all(%([role=img][aria-label="Changes of GOAL cannot run: its agent's runner has no clone of it"]), count: 2)
    marks.each do |mark|
      assert_equal "!", mark.text
      border = mark.evaluate_script("(({ borderStyle, borderWidth }) => [borderStyle, parseFloat(borderWidth)])(getComputedStyle(this))")
      assert_equal "solid", border.first
      assert_operator border.last, :>=, 1
    end
  end

  test "close the new change dialog with Escape: focus returns to the new change button" do
    sign_in @user.email_address, "correct horse battery"
    visit "/app/projects/#{@project.id}/changes"

    click_button "New change"
    assert_selector "dialog[open]", text: "Name"
    assert_empty evaluate_script(PROBLEMS)
    find_field("Name").send_keys(:escape)

    assert_no_selector "dialog[open]"
    assert_equal "New change", evaluate_script("document.activeElement.textContent.trim()")
  end

  test "the OAuth consent page names its controls and labels its fields" do
    client = oauth_applications(:claude_code)
    sign_in @user.email_address, "correct horse battery"
    visit "/oauth/authorize?" + { response_type: "code", client_id: client.uid, redirect_uri: "http://localhost:4000/callback",
      scope: "read write", state: "s", code_challenge: "x" * 43, code_challenge_method: "S256" }.to_query

    assert_selector "h1", text: "localhost wants to access your Goalner account"
    assert_empty evaluate_script(PROBLEMS.gsub("#app", "main"))
    assert_empty unfocusable_indicators(12), "the consent page has focusable elements without a visible focus indicator"
  end

  test "the narrow-screen menu dialog is named" do
    sign_in @user.email_address, "correct horse battery"
    page.driver.browser.manage.window.resize_to(600, 900)
    visit "/app"

    click_button "Menu"
    assert_selector "dialog[open][aria-labelledby]"
    assert_empty evaluate_script(PROBLEMS)
  ensure
    page.driver.browser.manage.window.resize_to(1400, 1000)
  end

  # Tabs through the page and returns the focused elements that show no focus
  # indicator (an outline on the element, or on the card, editor, comment
  # composer or new-task bar around it).
  def unfocusable_indicators(steps)
    find("body").click
    misses = []
    steps.times do
      page.driver.browser.action.send_keys(:tab).perform
      miss = evaluate_script(<<~JS)
        (() => {
          const el = document.activeElement
          if (!el || el === document.body) return null
          const shown = (node) => node && getComputedStyle(node).outlineStyle !== "none"
          return shown(el) || shown(el.closest(".card, .description-editor, .composer, .new-bar")) ? null : el.outerHTML.slice(0, 100)
        })()
      JS
      misses << miss if miss
    end
    misses.uniq
  end

  test "keyboard walkthrough: every element reached with Tab shows where focus is" do
    sign_in @user.email_address, "correct horse battery"
    base = "/app/projects/#{@project.id}"
    [ "#{base}/board", "#{base}/list", "#{base}/tasks/#{@task.key}", "#{base}/changes", "#{base}/members", "/app/settings/profile" ].each do |path|
      visit path
      assert_selector "h1"
      assert_empty unfocusable_indicators(40), "#{path} has focusable elements without a visible focus indicator"
    end
  end
end
