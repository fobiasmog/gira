require "application_system_test_case"

# Spec web-client, "Application shell and navigation" and "Language and
# formatting".
class AppShellTest < ApplicationSystemTestCase
  PASSWORD = "correct horse battery"

  test "reloading a deep task URL shows the same task" do
    task = projects(:goal).tasks.create!(title: "Write the spec", creator: users(:one), status: statuses(:goal_todo))
    sign_in users(:one).email_address, PASSWORD

    visit "/app/projects/#{projects(:goal).id}/tasks/#{task.key}"
    assert_selector "h1", text: "Write the spec"
    assert_text task.key

    page.driver.browser.navigate.refresh
    assert_selector "h1", text: "Write the spec"
  end

  test "navigating between screens does not reload the page" do
    sign_in users(:one).email_address, PASSWORD
    visit "/app"
    assert_link "Dashboard"
    execute_script("window.__sameDocument = true")

    within(".side-nav") { click_button "Choose a project" }
    within(".menu:popover-open") { click_link "Goalner" }
    within(".side-nav") { click_link "Changes" }
    assert_current_path "/app/projects/#{projects(:goal).id}/changes"
    assert evaluate_script("window.__sameDocument === true")
  end

  test "an unknown URL shows the not-found screen with a link to the project list" do
    sign_in users(:one).email_address, PASSWORD

    visit "/app/does-not-exist"
    assert_selector "h1", text: "Page not found"
    click_link "Go to the project list"
    assert_current_path "/app/projects"
  end

  test "a task in a project the user does not belong to shows the not-found screen" do
    task = projects(:side).tasks.create!(title: "Secret plans", creator: users(:two), status: statuses(:side_todo))
    sign_in users(:one).email_address, PASSWORD

    visit "/app/projects/#{projects(:side).id}/tasks/#{task.key}"
    assert_selector "h1", text: "Page not found"
    assert_no_text "Secret plans"
  end

  test "the shell renders in Russian for a Russian-language user" do
    users(:one).update!(lang: "ru")
    sign_in users(:one).email_address, PASSWORD

    visit "/app"
    assert_link "Главная"
    assert_button "Выберите проект"
    assert_equal "ru", evaluate_script("document.documentElement.lang")
  end

  test "on a narrow screen the navigation opens as a dialog" do
    sign_in users(:one).email_address, PASSWORD
    page.driver.browser.manage.window.resize_to(600, 900)
    visit "/app"

    assert_no_link "Dashboard"
    click_button "Menu"
    within("dialog[open]") { click_button "Choose a project" }
    within(".menu:popover-open") { click_link "Goalner" }
    assert_no_selector "dialog[open]"
    assert_current_path "/app/projects/#{projects(:goal).id}/changes"
  ensure
    page.driver.browser.manage.window.resize_to(1400, 1000)
  end

  # Spec web-client, "Project switcher".
  test "switch to another project from the project switcher" do
    other = Project.create!(title: "Mobile app", short_name: "MOB", owner: users(:one))
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{projects(:goal).id}/changes"

    within(".side-nav") { click_button "Switch project: Goalner" }
    within(".menu:popover-open") do
      assert_selector "a[aria-current=page]", text: "Goalner"
      assert_link "New project"
      click_link "Mobile app"
    end

    assert_current_path "/app/projects/#{other.id}/changes"
    assert_selector ".side-nav .switcher", text: "Mobile app"
    assert_selector ".side-nav .switcher", text: "MOB"
    assert_no_selector ".menu:popover-open"
  end

  test "the sidebar lists no projects below its sections: the switcher is the only list" do
    Project.create!(title: "Mobile app", short_name: "MOB", owner: users(:one))
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{projects(:goal).id}/changes"

    within(".side-nav") do
      assert_no_link "Mobile app"
      assert_no_link "New project"
      assert_no_selector "h2", text: "Projects"
    end
  end

  test "create a project from the project switcher" do
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{projects(:goal).id}/changes"

    within(".side-nav") { click_button "Switch project: Goalner" }
    within(".menu:popover-open") { click_link "New project" }

    assert_current_path "/app/projects/new"
    assert_selector "h1", text: "New project"
  end

  test "without an open project the switcher invites the user to choose one" do
    sign_in users(:one).email_address, PASSWORD
    visit "/app"

    within(".side-nav") do
      assert_button "Choose a project"
      assert_no_link "Changes"
      assert_no_link "Team"
    end
  end

  test "the project switcher works in the narrow-screen menu" do
    other = Project.create!(title: "Mobile app", short_name: "MOB", owner: users(:one))
    sign_in users(:one).email_address, PASSWORD
    page.driver.browser.manage.window.resize_to(600, 900)
    visit "/app"

    click_button "Menu"
    within("dialog[open]") do
      assert_no_link "Changes"
      click_button "Choose a project"
    end
    within(".menu:popover-open") { click_link "Mobile app" }

    assert_no_selector "dialog[open]"
    assert_current_path "/app/projects/#{other.id}/changes"
    click_button "Menu"
    within("dialog[open]") do
      assert_selector ".switcher", text: "Mobile app"
      assert_link "Changes"
    end
  ensure
    page.driver.browser.manage.window.resize_to(1400, 1000)
  end

  test "the header shows where the user is in the project" do
    task = projects(:goal).tasks.create!(title: "Write the spec", creator: users(:one), status: statuses(:goal_todo))
    sign_in users(:one).email_address, PASSWORD

    visit "/app/projects/#{projects(:goal).id}/tasks/#{task.key}"
    assert_selector "h1", text: "Write the spec"
    within("nav[aria-label=Breadcrumb]") do
      assert_text "Goalner / Changes / #{task.key}"
      assert_selector "[aria-current=page]", text: task.key
      click_link "Changes"
    end
    assert_current_path "/app/projects/#{projects(:goal).id}/changes"
    within("nav[aria-label=Breadcrumb]") { assert_text "Goalner / Changes" }

    visit "/app/projects/#{projects(:goal).id}/tasks/#{task.key}"
    within("nav[aria-label=Breadcrumb]") { click_link "Goalner" }
    assert_current_path "/app/projects/#{projects(:goal).id}/changes"

    visit "/app"
    assert_selector "h1", text: "My tasks"
    assert_no_selector "nav[aria-label=Breadcrumb]"
  end

  # Spec web-client, "Project sections".
  test "a board opened from its change's page is inside Changes" do
    projects(:goal).project_changes.create!(name: "add-labels")
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{projects(:goal).id}/changes/add-labels"
    click_link "Open board"

    assert_current_path "/app/projects/#{projects(:goal).id}/board/changes/add-labels"
    assert_selector ".side-nav a[aria-current=page]", text: "Changes"
    within("nav[aria-label=Breadcrumb]") { assert_text "Goalner / Changes" }
  end

  test "the user menu shows the first name, opens and signs out" do
    sign_in users(:one).email_address, PASSWORD
    visit "/app"

    within(".shell__header") do
      assert_selector ".user-button__name", exact_text: "User"
      click_button "User One"
    end
    within(".menu:popover-open") { click_button "Sign out" }

    assert_link "Sign in"
    visit "/app"
    assert_current_path new_session_path
  end

  # Spec web-client, "Collapsible sidebar".
  test "collapse the sidebar to icons and navigate from the rail" do
    projects(:goal).project_changes.create!(name: "add-labels")
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{projects(:goal).id}/board/changes/add-labels"
    assert_selector ".column h2", text: "To Do"
    main_width = find(".shell__main").evaluate_script("this.offsetWidth")

    click_button "Collapse menu"
    assert_sidebar_width 64
    assert_operator find(".shell__main").evaluate_script("this.offsetWidth"), :>, main_width
    within(".side-nav") do
      assert_equal 1, label_width("Changes")
      assert_link "Dashboard"
      click_link "Changes"
    end

    assert_current_path "/app/projects/#{projects(:goal).id}/changes"
    assert_selector ".side-nav a[aria-current=page][title=Changes]"
  end

  test "switch project from the collapsed sidebar" do
    other = Project.create!(title: "Mobile app", short_name: "MOB", owner: users(:one))
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{projects(:goal).id}/changes"

    click_button "Collapse menu"
    within(".side-nav") { click_button "Switch project: Goalner" }
    within(".menu:popover-open") { click_link "Mobile app" }

    assert_current_path "/app/projects/#{other.id}/changes"
    assert_selector ".side-nav .switcher[title='Mobile app']"
  end

  test "expanding the sidebar restores the labels and keeps focus on the toggle" do
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{projects(:goal).id}/changes"

    click_button "Collapse menu"
    assert_sidebar_width 64
    click_button "Expand menu"

    assert_sidebar_width 256
    within(".side-nav") do
      assert_operator label_width("Changes"), :>, 1
    end
    assert_equal "Collapse menu", evaluate_script("document.activeElement.textContent.trim()")
  end

  test "the collapsed sidebar is remembered after a reload" do
    sign_in users(:one).email_address, PASSWORD
    visit "/app"

    click_button "Collapse menu"
    assert_button "Expand menu"
    page.driver.browser.navigate.refresh

    assert_button "Expand menu"
    assert_sidebar_width 64
  end

  test "the narrow-screen menu is never collapsed" do
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{projects(:goal).id}/changes"
    click_button "Collapse menu"
    assert_button "Expand menu"

    page.driver.browser.manage.window.resize_to(600, 900)
    click_button "Menu"
    within("dialog[open]") do
      assert_operator label_width("Changes"), :>, 1
      assert_no_button "Collapse menu"
      assert_no_button "Expand menu"
    end
  ensure
    page.driver.browser.manage.window.resize_to(1400, 1000)
  end

  # Spec web-client, "Project marked for a missing clone"
  # (agents-can-switch-between-changes design.md, decision 10).

  # Ops, whose change sync-docs has Fish on it, while Fish runs on laptop,
  # whose lease named a clone of Goalner but none of Ops; with Fish and laptop.
  def stuck_ops
    ops = Project.create!(title: "Ops", short_name: "OPS", owner: users(:one))
    fish = create_agent(ops, name: "Fish")
    laptop = Runner.issue(user: users(:one), name: "laptop").tap(&:save!)
    ops.project_changes.create!(name: "sync-docs").update!(agent: fish.user, agent_taken_at: Time.current)
    AgentLease.lease!(agent: fish, runner: laptop, cloned_project_ids: [ projects(:goal).id ])
    [ ops, fish, laptop ]
  end

  def cannot_run(project) = "Changes of #{project} cannot run: its agent's runner has no clone of it"

  # The mark of a project whose changes cannot run.
  def mark(project) = %([role=img][aria-label="#{cannot_run(project)}"])

  test "open project: the switcher's icon carries the mark at its top-right corner, and the switcher's name says that changes of OPS cannot run" do
    ops, = stuck_ops
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{ops.id}/changes"

    within(".side-nav .switcher") do
      assert_selector mark("OPS"), text: "!", count: 1
      assert_at_top_right find(".switcher__initial", text: "O"), find(mark("OPS"))
    end
    assert_includes find(".side-nav .switcher").native.accessible_name, cannot_run("OPS")
  end

  test "another project: with Goalner open, the switcher carries no mark, and its menu marks Ops and not Goalner" do
    stuck_ops
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{projects(:goal).id}/changes"

    within(".side-nav") { click_button "Switch project: Goalner" }
    assert_no_selector ".side-nav .switcher [role=img]"
    within(".menu:popover-open") do
      within(find_link("Ops")) { assert_selector mark("OPS"), text: "!" }
      within(find_link("Goalner")) { assert_no_selector "[role=img]" }
    end
  end

  test "collapsed sidebar: the initial of Ops in the rail carries the mark at its top-right corner" do
    ops, = stuck_ops
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{ops.id}/changes"

    click_button "Collapse menu"
    assert_sidebar_width 64
    within(".side-nav .switcher[title=Ops]") do
      assert_selector mark("OPS"), text: "!"
      assert_at_top_right find(".switcher__initial", text: "O"), find(mark("OPS"))
      assert_operator rect(find(mark("OPS")))["right"], :<=, 64, "the rail cuts the mark off"
    end
  end

  test "mark goes away: within 60 seconds of Fish's worker naming a clone of OPS, without reloading the page" do
    ops, fish, laptop = stuck_ops
    sign_in users(:one).email_address, PASSWORD
    visit "/app/projects/#{ops.id}/members"
    assert_selector ".side-nav .switcher #{mark("OPS")}"
    execute_script("window.samePage = true")

    AgentLease.lease!(agent: fish, runner: laptop, cloned_project_ids: [ ops.id ])

    using_wait_time(65) { assert_no_selector ".side-nav .switcher [role=img]" }
    assert evaluate_script("window.samePage === true"), "the page was loaded again"
  end

  private
    # The element's box in the window.
    def rect(element) = element.evaluate_script("this.getBoundingClientRect().toJSON()")

    # mark overlaps the top-right corner of icon, sticking out of it.
    def assert_at_top_right(icon, mark)
      icon, mark = rect(icon), rect(mark)
      assert_operator mark["left"], :<, icon["right"]
      assert_operator mark["right"], :>, icon["right"]
      assert_operator mark["top"], :<, icon["top"]
      assert_operator mark["bottom"], :>, icon["top"]
    end

    # Waits out the width transition.
    def assert_sidebar_width(width)
      assert_selector(".shell__sidebar") { |aside| aside.evaluate_script("this.getBoundingClientRect().width") == width }
    end

    # The rendered width of a navigation link's label: 1px when it is there
    # for screen readers only.
    def label_width(link)
      find_link(link).find("span", visible: :all).evaluate_script("this.getBoundingClientRect().width")
    end
end
