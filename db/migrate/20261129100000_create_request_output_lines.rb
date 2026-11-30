# The output of each request (spec run-logs; add-change-run-log design.md,
# decisions 4 and 5): the lines a worker printed while it worked on the
# request, numbered per worker process (stream) and read back by id, which is
# the order Goalner received them. A request's lines go with it.
#
# On the request: how many lines it holds, whether lines were dropped at the
# cap, and when its last line arrived, so that listing the requests with
# output and checking the cap count no rows.
class CreateRequestOutputLines < ActiveRecord::Migration[8.1]
  def change
    create_table :request_output_lines do |t|
      t.references :change_request, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.uuid :stream, null: false
      t.integer :seq, null: false
      t.text :text, null: false
      t.datetime :created_at, null: false

      t.index %i[change_request_id stream seq], unique: true, name: "index_request_output_lines_unique"
      t.index %i[change_request_id id], name: "index_request_output_lines_reading"
      t.check_constraint "seq > 0", name: "request_output_lines_seq"
      t.check_constraint "char_length(text) <= 4000", name: "request_output_lines_text"
    end

    add_column :change_requests, :output_lines_count, :integer, null: false, default: 0
    add_column :change_requests, :output_cut, :boolean, null: false, default: false
    add_column :change_requests, :output_at, :datetime
  end
end
