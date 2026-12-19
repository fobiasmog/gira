# The clones a runner names with a lease (spec agent-runners, "Clones of a
# lease"; agents-can-switch-between-changes design.md, decision 10 and
# Migration Plan).
#
# - agent_leases.cloned_project_ids holds the ids of the run token's
#   projects whose short name the runner named. NULL means it named none, as
#   an older worker does, so its clones are unknown. Existing leases keep
#   NULL.
# - Change.missing_clone and ChangeRequest.take! read it from the agent's
#   live lease.
class AddClonedProjectIdsToAgentLeases < ActiveRecord::Migration[8.1]
  def change
    add_column :agent_leases, :cloned_project_ids, :bigint, array: true
  end
end
