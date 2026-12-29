require "application_system_test_case"
require Rails.root.join("lib/goalner_worker/api").to_s
require Rails.root.join("lib/goalner_worker/output_sender").to_s
require Rails.root.join("lib/goalner_worker/context_readers").to_s

# context-window-tracking, task 5.1, as far as it runs without a live agent:
# a recorded run of Claude Code (request 128, without its content) goes
# through the worker's reader and sender, over HTTP with the runner's
# secret, to Goalner, while a member watches the change page and the
# changes screen. Spec agent-worker, "Context readings from the run",
# "Window of a model" and "Send context readings"; spec context-usage; spec
# web-client, "Context meter on the change page", "Context on the changes
# screen" and "Context in the history lines".
class ContextEndToEndTest < ApplicationSystemTestCase
  RUN = Rails.root.join("test/fixtures/files/worker/claude_code_run.jsonl")

  setup do
    @online_window = Rails.configuration.x.agents.online_window
    Rails.configuration.x.agents.online_window = 5.minutes
    @project = projects(:goal)
    @user = users(:one)
    @fish = create_agent(@project, name: "Fish")
    @laptop = Runner.issue(user: @user, name: "laptop").tap(&:save!)
    AgentLease.lease!(agent: @fish, runner: @laptop)
    ChangeRequest.ask!(change: @project.project_changes.create!(name: "export-csv", phase: "proposed"), kind: "implement", by: @user)
    @request = ChangeRequest.take!(project: @project, agent: @fish.user)
    @project.memberships.find_by!(user: @fish.user).update!(checked_in_at: Time.current)
    @messages = RUN.each_line.map { |line| JSON.parse(line) }
  end

  teardown do
    @sender&.stop(5)
    Rails.configuration.x.agents.online_window = @online_window
  end

  # Hands messages to the reader as the worker does, and their readings to
  # the sender for the request.
  def replay(messages) = messages.each { |message| (reading = @reader.read(message)) && @sender.reading(@request.id, reading) }

  def page_meter = find(".change-request [data-testid=context-meter]")

  test "a recorded run: the meter appears after the first turn, grows, gets its window at the run's end, and the finished request's line shows it" do
    sign_in @user.email_address, "correct horse battery"
    visit "/app/projects/#{@project.id}/changes/export-csv"
    assert_selector "[role=status]", text: "Fish has been working on it since"
    assert_no_selector ".change-request [data-testid=context-meter]"
    server = Capybara.current_session.server
    @sender = GoalnerWorker::OutputSender.new(api: GoalnerWorker::Api.new(Capybara.app_host || "http://#{server.host}:#{server.port}"),
      secret: @laptop.secret, interval: 0.2).start
    @reader = GoalnerWorker::ContextReaders::ClaudeCode.new
    first_turn = @messages.index { |message| message["type"] == "assistant" }
    result = @messages.index { |message| message["type"] == "result" }

    replay(@messages[0..first_turn])
    using_wait_time(15) { assert_selector ".change-request [data-testid=context-meter]", text: "270k tokens" }
    replay(@messages[(first_turn + 1)...result])
    using_wait_time(15) { assert_selector ".change-request [data-testid=context-meter]", text: "277k tokens" }
    assert_nil page_meter[:role], "no window yet, so no bar"

    replay(@messages[result..])
    using_wait_time(15) { assert_selector ".change-request [role=meter][aria-valuetext='277k / 1M · 28%']" }
    assert_equal [ 8, 276_811, 1_000_000 ], [ @request.context_readings.count, @request.context_readings.order(:seq).last.tokens,
      @request.context_readings.order(:seq).last.window_tokens ]

    using_session(:changes_screen) do
      sign_in @user.email_address, "correct horse battery"
      visit "/app/projects/#{@project.id}/changes"
      assert_selector ".change__header [role=meter]", text: "28%"
    end

    @request.finish!(by: @fish.user, outcome: "done", comment: "Implemented.")
    using_wait_time(15) do
      assert_selector ".thread-event", text: "Fish (agent) finished implementing · 277k / 1M (28%)"
    end
  end
end
