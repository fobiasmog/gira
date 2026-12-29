# Readings of how full an agent's context was while it worked on a request
# (spec context-usage, "Context readings" and "Readings kept";
# context-window-tracking design.md, decision 5), one per model turn, as the
# worker sent them: when (read_at), the provider, model and effort as plain
# values of any provider, the tokens in the context, and the context window
# in tokens when it was known. stream is the worker process that sent it and
# seq its number there, so a batch sent again adds nothing. The agent is the
# request's taker. change_id repeats the request's change for per-change
# queries. Readings go with their request, and so with their change and
# project; archiving keeps them.
#
# The window is window_tokens: WINDOW is a reserved word in PostgreSQL.
class CreateContextReadings < ActiveRecord::Migration[8.1]
  def change
    create_table :context_readings do |t|
      t.references :change_request, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :change, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.uuid :stream, null: false
      t.integer :seq, null: false
      t.datetime :read_at, null: false
      t.string :provider, null: false, limit: 50
      t.string :model, null: false, limit: 200
      t.string :effort, limit: 50
      t.integer :tokens, null: false
      t.integer :window_tokens
      t.datetime :created_at, null: false

      t.index %i[change_request_id stream seq], unique: true, name: "index_context_readings_unique"
      t.index %i[change_request_id read_at id], name: "index_context_readings_latest"
      t.index %i[change_id read_at id], name: "index_context_readings_by_change"
      t.check_constraint "seq > 0", name: "context_readings_seq"
      t.check_constraint "tokens >= 0", name: "context_readings_tokens"
      t.check_constraint "window_tokens IS NULL OR window_tokens > 0", name: "context_readings_window"
    end
  end
end
