# Reopened changes (spec changes, "Reopen a change";
# merge-conflict-agent-communications design.md, decision 6): change_events
# gains reopen entries, which name no phase, paths or agent. Older code does
# not know them, so going back deletes them.
class AddReopenToChangeEvents < ActiveRecord::Migration[8.1]
  PHASES = "'idea', 'exploring', 'proposed', 'implementing'"
  KINDS = ->(plain) do
    <<~SQL.squish
      (kind = 'phase' AND phase IN (#{PHASES}) AND paths IS NULL AND agent_id IS NULL)
      OR (kind = 'import' AND phase IS NULL AND paths IS NOT NULL AND agent_id IS NULL)
      OR (kind = 'release' AND phase IS NULL AND paths IS NULL AND agent_id IS NOT NULL)
      OR (kind IN (#{plain}) AND phase IS NULL AND paths IS NULL AND agent_id IS NULL)
    SQL
  end

  def up
    replace_kinds "'block', 'restart', 'reopen'"
  end

  def down
    execute "DELETE FROM change_events WHERE kind = 'reopen'"
    replace_kinds "'block', 'restart'"
  end

  private
    def replace_kinds(plain)
      remove_check_constraint :change_events, name: "change_events_kind"
      add_check_constraint :change_events, KINDS.call(plain), name: "change_events_kind"
    end
end
