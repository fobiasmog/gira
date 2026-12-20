require "test_helper"
require Rails.root.join("lib/goalner_worker/worker").to_s

# How often the worker checks in (spec agent-worker, "Waiting for a request"
# and "Heartbeat and stopping a run"; agent-online-pinging-timings design.md,
# decision 1): every 5 seconds unless the environment says otherwise.
class GoalnerWorkerTimingsTest < ActiveSupport::TestCase
  test "it takes every 5 seconds while it waits and during a run by default" do
    timings = GoalnerWorker::Timings.from({})

    assert_equal [ 5.0, 5.0 ], [ timings.poll, timings.heartbeat ]
  end

  test "the environment still sets both" do
    timings = GoalnerWorker::Timings.from("GOALNER_WORKER_POLL_SECONDS" => "10", "GOALNER_WORKER_HEARTBEAT_SECONDS" => "30")

    assert_equal [ 10.0, 30.0 ], [ timings.poll, timings.heartbeat ]
  end
end
