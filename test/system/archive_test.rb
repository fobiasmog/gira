require "application_system_test_case"

# Spec web-client, "No screens for archived tasks".
class ArchiveTest < ApplicationSystemTestCase
  setup do
    @project = projects(:goal)
    change = @project.project_changes.create!(name: "add-labels")
    @task = @project.tasks.create!(title: "Old work", creator: users(:one), change: change)
    @task.archive!
    sign_in users(:one).email_address, "correct horse battery"
  end

  test "the address of an archived task shows the not-found screen" do
    visit "/app/projects/#{@project.id}/tasks/#{@task.key}"

    assert_selector "h1", text: "Page not found"
    assert_no_text "Old work"
  end

  test "the former addresses of the archive show the not-found screen" do
    [ "archive", "archive/#{@task.id}" ].each do |path|
      visit "/app/projects/#{@project.id}/#{path}"

      assert_selector "h1", text: "Page not found"
      assert_no_text "Old work"
    end
  end
end
