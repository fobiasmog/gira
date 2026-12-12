# Restarts of exploring (spec change-requests, "Restart exploring";
# restart-exploring-on-idea-edit design.md, decisions 2 and 4, and Migration
# Plan).
#
# - change_requests.restart marks the explore request a restart created.
#   Existing requests were asked for as usual.
# - change_events gains restart entries, which name no phase, paths or
#   agent. Older code does not know them, so going back deletes them.
class AddRestartToChangeRequests < ActiveRecord::Migration[8.1]
  PHASES = "'idea', 'exploring', 'proposed', 'implementing'"
  OLD_EVENT_KINDS = <<~SQL.squish
    (kind = 'phase' AND phase IN (#{PHASES}) AND paths IS NULL AND agent_id IS NULL)
    OR (kind = 'import' AND phase IS NULL AND paths IS NOT NULL AND agent_id IS NULL)
    OR (kind = 'release' AND phase IS NULL AND paths IS NULL AND agent_id IS NOT NULL)
    OR (kind = 'block' AND phase IS NULL AND paths IS NULL AND agent_id IS NULL)
  SQL
  EVENT_KINDS = <<~SQL.squish
    (kind = 'phase' AND phase IN (#{PHASES}) AND paths IS NULL AND agent_id IS NULL)
    OR (kind = 'import' AND phase IS NULL AND paths IS NOT NULL AND agent_id IS NULL)
    OR (kind = 'release' AND phase IS NULL AND paths IS NULL AND agent_id IS NOT NULL)
    OR (kind IN ('block', 'restart') AND phase IS NULL AND paths IS NULL AND agent_id IS NULL)
  SQL

  def up
    add_column :change_requests, :restart, :boolean, null: false, default: false
    remove_check_constraint :change_events, name: "change_events_kind"
    add_check_constraint :change_events, EVENT_KINDS, name: "change_events_kind"
  end

  def down
    execute "DELETE FROM change_events WHERE kind = 'restart'"
    remove_check_constraint :change_events, name: "change_events_kind"
    add_check_constraint :change_events, OLD_EVENT_KINDS, name: "change_events_kind"
    remove_column :change_requests, :restart
  end
end
