# The order of a project's ideas (spec changes, "Order of ideas";
# sorting-ideas-on-changes-page design.md, decision 1 and Migration Plan).
#
# changes.position is a change's place among its project's open ideas, from
# 0, and NULL for every other change. Ideas start newest first, as the
# changes screen showed them. No unique index: acts_as_list shifts rows one
# statement at a time.
class AddPositionToChanges < ActiveRecord::Migration[8.1]
  def change
    add_column :changes, :position, :integer
    add_index :changes, %i[project_id position]
    add_check_constraint :changes, "position IS NULL OR (phase = 'idea' AND archived_at IS NULL)", name: "changes_position"

    reversible do |direction|
      direction.up do
        execute <<~SQL.squish
          UPDATE changes SET position = ranked.place
          FROM (
            SELECT id, ROW_NUMBER() OVER (PARTITION BY project_id ORDER BY created_at DESC, id DESC) - 1 AS place
            FROM changes
            WHERE phase = 'idea' AND archived_at IS NULL
          ) AS ranked
          WHERE changes.id = ranked.id
        SQL
      end
    end
  end
end
