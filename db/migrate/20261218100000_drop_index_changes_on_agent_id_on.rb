# An agent may be on several open changes (spec change-requests, "Agent of a
# change"; agents-can-switch-between-changes design.md, decision 2 and
# Migration Plan).
#
# - Drops the partial unique index on changes.agent_id for open changes an
#   agent is on, which refused an agent on a second one. The plain index on
#   agent_id and the changes_agent check constraint stay.
# - ChangeRequest.take! keeps an agent to one request in progress instead,
#   under its agents row lock. No index can: a blocked change's request
#   stays taken next to the one in progress.
# - Rolling back creates the index again, which fails while an agent is on
#   two open changes. Release agents until each is on at most one first.
class DropIndexChangesOnAgentIdOn < ActiveRecord::Migration[8.1]
  def change
    remove_index :changes, :agent_id, unique: true, where: "agent_taken_at IS NOT NULL AND archived_at IS NULL", name: "index_changes_on_agent_id_on"
  end
end
