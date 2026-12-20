# When a runner last released a live lease of the agent, such as when its
# worker stopped on Ctrl-C (spec change-requests, "Offline after a release";
# agent-online-pinging-timings design.md, decision 2 and Migration Plan).
# The agent is offline from then until its next check-in. NULL for agents
# never released, which existing agents keep.
class AddStoppedAtToAgents < ActiveRecord::Migration[8.1]
  def change
    add_column :agents, :stopped_at, :datetime
  end
end
