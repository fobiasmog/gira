# The effort of a change (spec change-effort; model-effort design.md,
# decision 1): what people chose on changes, and what a step runs with on
# change_requests. NULL is Auto, which existing rows keep: their runs name no
# effort.
class AddEffortToChangesAndChangeRequests < ActiveRecord::Migration[8.1]
  LEVELS = "'low', 'medium', 'high', 'xhigh', 'max'"

  def change
    %i[ changes change_requests ].each do |table|
      add_column table, :effort, :string
      add_check_constraint table, "effort IN (#{LEVELS})", name: "#{table}_effort"
    end
  end
end
