# The results of each request's tool calls (spec run-logs, "Tool results of
# a request"; add-tool-results-to-run-log design.md, decision 6). The texts
# live in one append-only file per request on Goalner's disk, each result a
# gzip member of it; this table indexes them: where a call's result starts
# in the file (offset) and how many compressed bytes it takes (length), its
# characters (size), and whether the call failed (error) and the result was
# cut. A request holds one result per call, and its results go with it.
#
# On the output lines: the tool call a line shows, if any. On the request:
# the characters of results kept, and whether results were dropped at the
# cap, so that checking the cap counts no rows.
class CreateRequestToolResults < ActiveRecord::Migration[8.1]
  def change
    create_table :request_tool_results do |t|
      t.references :change_request, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.string :call_id, null: false, limit: 100
      t.bigint :offset, null: false
      t.integer :length, null: false
      t.integer :size, null: false
      t.boolean :error, null: false, default: false
      t.boolean :cut, null: false, default: false
      t.datetime :created_at, null: false

      t.index %i[change_request_id call_id], unique: true, name: "index_request_tool_results_unique"
      t.check_constraint "\"offset\" >= 0 AND length > 0 AND size >= 0", name: "request_tool_results_bytes"
    end

    add_column :request_output_lines, :call_id, :string, limit: 100
    add_column :change_requests, :results_size, :bigint, null: false, default: 0
    add_column :change_requests, :results_cut, :boolean, null: false, default: false
  end
end
