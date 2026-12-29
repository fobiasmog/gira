# A reset change's workspace is discarding until its runner has removed the
# worktree and the branch (spec agent-workspaces, "Discarding a workspace";
# full-restart-button design.md, decision 2). Reverting needs the
# discarding workspaces gone first (Migration Plan).
class AllowDiscardingWorkspaces < ActiveRecord::Migration[8.1]
  def up
    remove_check_constraint :workspaces, name: "workspaces_state"
    add_check_constraint :workspaces, "state IN ('active', 'kept', 'removed', 'discarding')", name: "workspaces_state"
  end

  def down
    remove_check_constraint :workspaces, name: "workspaces_state"
    add_check_constraint :workspaces, "state IN ('active', 'kept', 'removed')", name: "workspaces_state"
  end
end
