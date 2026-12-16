# Merges of changes' branches (spec change-merges; merge-to-main-button
# design.md, decisions 1 and 8, and Migration Plan).
#
# - change_merges: one row per merge asked for. change_request_id is the
#   archive request a merge waits for, when it was asked for together with
#   archiving. A change has at most one open merge, waiting or running. A
#   commit belongs to a merge that is done, which has none when there was
#   nothing to merge, and a failure's reason, files and text to a failed one.
# - users.squash_merges: whether the user squashes a change when merging it,
#   on until they choose otherwise (spec user-profile, "Squash choice").
class CreateChangeMerges < ActiveRecord::Migration[8.1]
  def change
    create_table :change_merges do |t|
      t.references :change, null: false, foreign_key: true
      t.references :change_request, foreign_key: true
      t.string :strategy, null: false
      t.string :target_branch, null: false
      t.string :state, null: false, default: "waiting"
      t.references :requested_by, null: false, foreign_key: { to_table: :users }
      t.references :cancelled_by, foreign_key: { to_table: :users }
      t.datetime :taken_at
      t.datetime :finished_at
      t.string :commit_sha
      t.string :failure_reason
      t.text :failure_files, array: true, null: false, default: []
      t.text :failure_detail
      t.timestamps
    end
    add_index :change_merges, :change_id, unique: true, where: "state IN ('waiting', 'running')", name: "index_change_merges_open"
    add_check_constraint :change_merges, "strategy IN ('squash', 'merge', 'rebase')", name: "change_merges_strategy"
    add_check_constraint :change_merges, "state IN ('waiting', 'running', 'done', 'failed', 'cancelled')", name: "change_merges_state"
    add_check_constraint :change_merges,
      "failure_reason IN ('conflict', 'target_missing', 'branch_missing', 'uncommitted', 'target_in_use', 'error')", name: "change_merges_failure_reason"
    add_check_constraint :change_merges, "(failure_reason IS NOT NULL) = (state = 'failed') AND (commit_sha IS NULL OR state = 'done')",
      name: "change_merges_outcome"

    add_column :users, :squash_merges, :boolean, null: false, default: true
  end
end
