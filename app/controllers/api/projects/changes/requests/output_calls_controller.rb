# The result of one tool call of a request of a change (spec run-logs, "Read
# a tool result"; add-tool-results-to-run-log design.md, decision 7), by the
# call's id: { text, error, cut }. A call with no result, kept or readable,
# is a 404, as is a request of another change. For members' sessions only
# (403 for API tokens), for open and archived changes alike.
class Api::Projects::Changes::Requests::OutputCallsController < Api::BaseController
  include ProjectScoped

  def show
    change = @project.project_changes.find_by_ref!(params[:change_id])
    request = change.requests.find(params[:request_id])
    result = request.tool_results.find_by!(call_id: params[:id])
    text = result.text
    raise ActiveRecord::RecordNotFound if text.nil?

    render json: { text:, error: result.error, cut: result.cut }
  end
end
