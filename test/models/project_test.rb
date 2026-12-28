require "test_helper"

class ProjectTest < ActiveSupport::TestCase
  test "valid project: the creator is owner and only member, with the default columns" do
    project = Project.create!(title: "Goalner", short_name: "GOAL", owner: users(:one))

    assert_equal [ users(:one) ], project.members.to_a
    assert project.owned_by?(users(:one))
    assert_equal [ "To Do", "Work", "Done" ], project.statuses.map(&:title)
    assert_equal [ 0, 1, 2 ], project.statuses.map(&:position)
    assert_equal "Done", project.done_status.title
  end

  test "short name format" do
    %w[GOAL G1 ABCDEFGHIJ].each do |short_name|
      assert Project.new(title: "T", short_name: short_name, owner: users(:one)).valid?, short_name
    end
    %w[goal-1 goal G 1GOAL ABCDEFGHIJK GO-AL].each do |short_name|
      assert_not Project.new(title: "T", short_name: short_name, owner: users(:one)).valid?, short_name
    end
  end

  test "title length" do
    assert_not Project.new(title: "", short_name: "GOAL", owner: users(:one)).valid?
    assert_not Project.new(title: "a" * 101, short_name: "GOAL", owner: users(:one)).valid?
  end

  test "task numbers are taken atomically" do
    project = projects(:goal)

    assert_equal [ 1, 2 ], [ project.next_task_number!, project.next_task_number! ]
  end

  # API tokens (spec api-tokens, "Token lifetime and revocation";
  # easy-project-adding design.md, decision 1). Tokens name no project, so
  # leaving, removal and archiving delete none: the tokens stop reaching the
  # project through Current#projects (test/integration/api_token_access_test.rb).

  test "a member leaving or removed keeps their tokens, which stop reaching the project and reach it again after rejoining" do
    project = projects(:goal)

    assert_no_difference -> { ApiToken.count } do
      project.remove_member!(users(:two))
    end
    assert_equal %w[SIDE], projects_reached_by(api_tokens(:two_goal_read_write))

    project.memberships.create!(user: users(:two))
    assert_equal %w[GOAL SIDE], projects_reached_by(api_tokens(:two_goal_read_write))
  end

  test "archiving keeps every member's tokens, which stop reaching the project" do
    assert_no_difference -> { ApiToken.count } do
      projects(:goal).archive!
    end

    assert_equal %w[SIDE], projects_reached_by(api_tokens(:two_goal_read_write))
    assert_empty projects_reached_by(api_tokens(:one_goal_read_write))
  end

  private
    # The short names of the projects a request with api_token reaches.
    def projects_reached_by(api_token)
      Current.set(api_token: api_token) { Current.projects.pluck(:short_name).sort }
    end
end
