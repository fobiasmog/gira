# The output of a request of a change (spec run-logs, "Read output";
# add-change-run-log design.md, decision 6): its lines after the line
# ?after= names, or from its start, at most PAGE at a time, with more when
# others follow, and whether the output was cut, each line with the id of
# the tool call it shows, or nil (add-tool-results-to-run-log design.md,
# decision 7). For members' sessions only
# (403 for API tokens), for open and archived changes alike; a request of
# another change is a 404.
class Api::Projects::Changes::Requests::OutputsController < Api::BaseController
  include ProjectScoped

  PAGE = 1_000

  def show
    change = @project.project_changes.find_by_ref!(params[:change_id])
    request = change.requests.find(params[:request_id])
    lines = request.output_lines.where(id: first_id..).limit(PAGE + 1).pluck(:id, :text, :call_id)
    render json: { lines: lines.first(PAGE).map { |id, text, call_id| { id:, text:, call_id: } }, more: lines.size > PAGE, cut: request.output_cut }
  end

  private
    # The id of the first line to return: the one after ?after=, or 1.
    def first_id
      after = params[:after]
      return 1 if after.nil?
      raise ActiveRecord::RecordInvalid, ChangeRequest.new.tap { |request| request.errors.add(:after, "must be a line's id") } unless after.is_a?(String) && after.match?(/\A\d{1,18}\z/)

      after.to_i + 1
    end
end
