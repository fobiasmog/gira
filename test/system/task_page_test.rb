require "application_system_test_case"

# Spec web-client, "Screens" (task details), and comments.
class TaskPageTest < ApplicationSystemTestCase
  setup do
    @project = projects(:goal)
    @user = users(:one)
    @task = @project.tasks.create!(title: "Plan the release", creator: @user, status: statuses(:goal_todo))
    sign_in @user.email_address, "correct horse battery"
  end

  def visit_task(task = @task)
    visit "/app/projects/#{@project.id}/tasks/#{task.key}"
    assert_selector "h1", text: task.title
  end

  def choose(field, option)
    find("button[aria-label^='Change #{field}:']").click
    click_button option
  end

  def eventually(&condition)
    Timeout.timeout(5) { sleep 0.1 until condition.call }
  rescue Timeout::Error
    flunk "condition not met"
  end

  def temp_file(name, content)
    Rails.root.join("tmp", name).tap { |path| File.write(path, content) }.to_s
  end

  # How many requests with this method, for a path like this, the server
  # answered while the block ran: what the page sent, whatever it shows.
  def count_requests(method, path, &block)
    count = 0
    counter = ->(*, payload) { count += 1 if payload[:method] == method && payload[:path].match?(path) }
    ActiveSupport::Notifications.subscribed(counter, "process_action.action_controller", &block)
    count
  end

  test "edit the title, status, assignee, deadline and importance" do
    visit_task

    click_button "Edit title"
    find_field("Task title").set("Plan the big release").send_keys(:enter)
    assert_selector "h1", text: "Plan the big release"
    eventually { @task.reload.title == "Plan the big release" }

    choose "Status", "Work"
    eventually { @task.reload.status == statuses(:goal_work) }
    find("button[aria-label^='Change Status:']").click
    assert_button "Done"
    click_button "To Do"
    eventually { @task.reload.status == statuses(:goal_todo) }

    choose "Assignee", "User Two"
    assert_selector "button[aria-label='Change Assignee: User Two']"
    eventually { @task.reload.assignee == users(:two) }

    deadline = find_field("Deadline")
    expected = evaluate_script("new Date('2026-11-01T10:30').toISOString()")
    execute_script("arguments[0].value = '2026-11-01T10:30'; arguments[0].dispatchEvent(new Event('change', { bubbles: true }))", deadline)
    eventually { @task.reload.deadline == Time.iso8601(expected) }
    click_button "Remove deadline"
    eventually { @task.reload.deadline.nil? }

    click_button "Important"
    assert_selector "button[aria-pressed=true]", text: "Important"
    eventually { @task.reload.important }
  end

  # Spec changes, "Tasks in a change"; spec web-client, "Change of a task on its
  # page".
  test "edit the label and the change; there is no milestone" do
    change = @project.project_changes.create!(name: "export-csv")
    @project.project_changes.create!(name: "old-work").archive!
    @project.labels.create!(title: "Backend")
    visit_task
    assert_no_text "Milestone"

    choose "Label", "Backend"
    eventually { @task.reload.label&.title == "Backend" }
    find("button[aria-label^='Change Label:']").click
    fill_in "New label", with: "Frontend"
    find_field("New label").send_keys(:enter)
    eventually { @task.reload.label&.title == "Frontend" }
    choose "Label", "No label"
    eventually { @task.reload.label.nil? }

    find("button[aria-label='Change Change: No change']").click
    assert_no_button "old-work"
    click_button "export-csv"
    eventually { @task.reload.change == change }
    assert_selector "button[aria-label='Change Change: export-csv']"
  end

  test "a task in a change can go to another open change, but not out of every change" do
    login = @project.project_changes.create!(name: "fix-login")
    export = travel(1.minute) { @project.project_changes.create!(name: "export-csv") }
    @task.update!(change: login)
    visit_task

    find("button[aria-label='Change Change: fix-login']").click
    within(".menu:popover-open") do
      assert_equal [ "export-csv", "fix-login" ], all("button").map(&:text)
      click_button "export-csv"
    end
    eventually { @task.reload.change == export }
  end

  test "a card of tasks.md cannot leave its change, and the page says why" do
    change = Change::Import.new(project: @project, user: users(:one), name: "add-labels", artifacts: { "tasks" => "## 1. Model\n- [ ] 1.1 Table\n" }).run!.change
    visit_task(change.tasks.roots.first)

    assert_selector "button[aria-label='Change Change: add-labels'][disabled]"
    assert_text "This card is in its change's tasks.md, so it stays in that change."
  end

  test "add and complete subtasks" do
    visit_task

    fill_in "New subtask", with: "Write release notes"
    find_field("New subtask").send_keys(:enter)
    assert_link "Write release notes"
    subtask = @task.subtasks.reload.first
    assert_equal "Write release notes", subtask.title

    check "#{subtask.key} done"
    eventually { subtask.reload.status&.done? }

    click_link "Write release notes"
    assert_selector "h1", text: "Write release notes"
    assert_checked_field "Mark as complete"
  end

  # Spec web-client, "Subtask progress on the task page".
  test "partly done subtasks show their progress, which follows completion" do
    subtasks = 5.times.map do |i|
      @project.tasks.create!(title: "Step #{i + 1}", creator: @user, parent: @task, status: statuses(i < 3 ? :goal_done : :goal_todo))
    end
    visit_task

    within("section[aria-labelledby=task-subtasks]") do
      assert_text "3 of 5 done"
      assert_selector "[role=progressbar][aria-valuenow='3'][aria-valuemax='5']"

      check "#{subtasks[3].key} done"
      assert_text "4 of 5 done"
      assert_selector "[role=progressbar][aria-valuenow='4'][aria-valuemax='5']"
    end
    eventually { subtasks[3].reload.done? }
  end

  test "a task without subtasks shows no subtask progress" do
    visit_task

    within("section[aria-labelledby=task-subtasks]") do
      assert_field "New subtask"
      assert_no_selector "[role=progressbar]"
      assert_no_text "done"
    end
  end

  test "the comment heading counts the comments" do
    @task.comments.create!(author: users(:two), body: "First")
    @task.comments.create!(author: users(:two), body: "Second")
    visit_task

    within("#task-comments") { assert_selector ".badge", text: "2" }
  end

  test "post a comment with an attachment, edit it and delete it" do
    visit_task

    fill_in "Comment", with: "See the **plan** attached"
    attach_file "Attach files", temp_file("plan.txt", "step one\nstep two\n"), make_visible: true
    assert_text "plan.txt"
    click_button "Post comment"

    within(".comment") do
      assert_selector "strong", text: "plan"
      assert_link "plan.txt"
    end
    comment = @task.comments.reload.first
    assert_equal [ "plan.txt" ], comment.attachments.map { |a| a.filename.to_s }

    within(".comment") do
      click_button "Comment actions"
      click_button "Edit comment"
    end
    find(".comment textarea").set("Updated plan")
    within(".comment") { click_button "Save" }
    within(".comment") { assert_text "Updated plan" }
    eventually { comment.reload.body == "Updated plan" }

    within(".comment") do
      click_button "Comment actions"
      click_button "Delete comment"
    end
    within("dialog[open]") { click_button "Delete" }
    assert_text "No comments yet"
    eventually { comment.reload.deleted_at.present? }
  end

  test "attachments of a disallowed type are refused before uploading" do
    visit_task

    fill_in "Comment", with: "Here is a program"
    attach_file "Attach files", temp_file("setup.exe", "MZ"), make_visible: true

    assert_text "setup.exe is not an allowed file type."
    assert_button "Post comment", disabled: true
    click_button "Remove setup.exe"
    assert_button "Post comment", disabled: false
  end

  test "another member's comment cannot be edited" do
    @task.comments.create!(author: users(:two), body: "Their words")
    visit_task

    within(".comment") do
      assert_text "Their words"
      assert_no_button "Comment actions"
      assert_no_button "Edit comment", visible: :all
      assert_no_button "Delete comment", visible: :all
    end
  end

  # Spec web-client, "Keyboard shortcut to post a comment".

  def comment_field = find_field("Comment")

  test "Ctrl+Enter posts the comment with its attached file, and empties the field" do
    visit_task

    fill_in "Comment", with: "See the plan"
    attach_file "Attach files", temp_file("plan.txt", "step one\nstep two\n"), make_visible: true
    assert_text "plan.txt"
    comment_field.send_keys([ :control, :enter ])

    within(".comment") do
      assert_text "See the plan"
      assert_link "plan.txt"
    end
    assert_field "Comment", with: ""
    assert_no_selector ".file-chip"
    comment = @task.comments.sole
    assert_equal "See the plan", comment.body
    assert_equal [ "plan.txt" ], comment.attachments.map { |a| a.filename.to_s }
  end

  test "Ctrl+Enter pressed twice at once posts one comment" do
    visit_task

    fill_in "Comment", with: "Looks good"
    posts = count_requests("POST", %r{/comments\z}) do
      comment_field.send_keys([ :control, :enter ], [ :control, :enter ])
      assert_selector ".comment", text: "Looks good"
      assert_field "Comment", with: ""

      # A second post of the first comment would have left with the first:
      # it has been answered by the time this one is.
      fill_in "Comment", with: "One more thing"
      click_button "Post comment"
      assert_selector ".comment", count: 2
    end

    assert_equal 2, posts
    assert_equal [ "Looks good", "One more thing" ], @task.comments.order(:id).pluck(:body)
  end

  test "Ctrl+Enter in a comment field of spaces posts nothing" do
    visit_task

    posts = count_requests("POST", %r{/comments\z}) do
      fill_in "Comment", with: "   "
      comment_field.send_keys([ :control, :enter ])
      assert_field "Comment", with: "   "
      assert_button "Post comment", disabled: true

      # Had the spaces been sent, that request is answered before this one.
      fill_in "Comment", with: "Looks good"
      comment_field.send_keys([ :control, :enter ])
      assert_selector ".comment", text: "Looks good"
    end

    assert_equal 1, posts
    assert_equal [ "Looks good" ], @task.comments.pluck(:body)
  end

  test "Enter alone adds a line to the comment field, and posts nothing" do
    visit_task

    comment_field.send_keys("First", :enter, "Second")
    assert_field "Comment", with: "First\nSecond"
    assert_no_selector ".comment"

    # Had Enter posted "First", it would be a comment of its own. A browser
    # sends the line break of a form as CR LF.
    comment_field.send_keys([ :control, :enter ])
    assert_selector ".comment", count: 1
    assert_equal [ %w[First Second] ], @task.comments.pluck(:body).map { |body| body.lines(chomp: true) }
  end

  test "the hint of the comment field names the shortcut" do
    visit_task

    hint = find_by_id(comment_field["aria-describedby"])
    assert_includes hint.text, "Ctrl+Enter or Cmd+Enter posts the comment."
  end

  # Spec web-client, "Keyboard shortcut to save an edited comment".

  # Opens the edit form of the page's one comment; the form's text field.
  def edit_comment
    within(".comment") do
      click_button "Comment actions"
      click_button "Edit comment"
    end
    find(".comment textarea")
  end

  test "Ctrl+Enter in the edit form of a comment saves it, shows the new text and closes the form" do
    comment = @task.comments.create!(author: @user, body: "See the plan")
    visit_task

    edit_comment.set("Updated plan").send_keys([ :control, :enter ])

    within(".comment") do
      assert_selector ".comment__text", text: "Updated plan"
      assert_text "edited"
      assert_no_selector "textarea"
    end
    assert_equal "Updated plan", comment.reload.body
  end

  test "Ctrl+Enter in an edit form with its text cleared saves nothing, and the form stays open" do
    comment = @task.comments.create!(author: @user, body: "See the plan")
    visit_task

    saves = count_requests("PATCH", %r{/comments/\d+\z}) do
      field = edit_comment
      field.set("", clear: :backspace).send_keys([ :control, :enter ])
      within(".comment") do
        assert_field "Edit comment", with: ""
        click_button "Cancel"
        assert_selector ".comment__text", text: "See the plan"
        assert_no_text "edited"
      end

      # Had the cleared text been sent, that request is answered before this one.
      edit_comment.set("Updated plan").send_keys([ :control, :enter ])
      within(".comment") { assert_selector ".comment__text", text: "Updated plan" }
    end

    assert_equal 1, saves
    assert_equal "Updated plan", comment.reload.body
  end

  # Spec web-client, "Archiving a task".

  def archive_task
    click_button "Archive task"
    within("dialog[open]") do
      assert_text "It leaves the board, and can then no longer be opened or restored in the app."
      click_button "Archive task"
    end
  end

  test "archive a card added by mistake: its change's board is shown without it, and going back does not return to it" do
    labels = @project.project_changes.create!(name: "add-labels")
    travel(1.minute) { @project.project_changes.create!(name: "fix-login") }
    @task.update!(change: labels)
    @project.tasks.create!(title: "Stays", creator: @user, change: labels)
    visit "/app/projects/#{@project.id}/members"
    assert_selector "h1", text: "Team"
    visit_task
    archive_task

    assert_text "#{@task.key} was archived"
    assert_current_path "/app/projects/#{@project.id}/board/changes/add-labels"
    within(".board") do
      assert_text "Stays"
      assert_no_text "Plan the release"
    end
    assert @task.reload.archived?

    go_back
    assert_selector "h1", text: "Team"
  end

  test "archive a subtask added by mistake: the board of its card's change is shown, and the card no longer lists it" do
    @task.update!(change: @project.project_changes.create!(name: "add-labels"))
    subtask = @project.tasks.create!(title: "Book a venue", creator: @user, parent: @task)
    visit_task(subtask)
    archive_task

    assert_text "#{subtask.key} was archived"
    assert_current_path "/app/projects/#{@project.id}/board/changes/add-labels"
    click_link "Plan the release"
    assert_selector "h1", text: "Plan the release"
    assert_no_text "Book a venue"
  end

  test "a task of an archived change, opened from the changes screen, cannot be archived" do
    change = @project.project_changes.create!(name: "fix-login")
    @task.update!(change: change)
    change.archive!
    visit "/app/projects/#{@project.id}/changes"
    find("summary", text: "Archived changes (1)").click
    click_button "Show tasks of fix-login"
    click_link "Plan the release"

    assert_selector "h1", text: "Plan the release"
    assert_selector "button[aria-label='Change Change: fix-login']"
    assert_no_button "Archive task"
  end

  test "a task in no change cannot be archived" do
    visit_task

    assert_selector "button[aria-label='Change Change: No change']"
    assert_no_button "Archive task"
  end
end
