# The requests of a change.
#
# - create: asks for a step of a change (spec change-requests, "Ask for a
#   step"; add-change-requests design.md, decision 6): explore, propose,
#   implement or archive, with an optional comment posted as the asker's,
#   which asks for no reply. A waiting reply request gives way to the new
#   request.
# - index: the change's requests that have output, newest first, with their
#   number of lines, whether their output was cut, and when its last line
#   arrived (spec run-logs, "Read output"; add-change-run-log design.md,
#   decision 6). For members' sessions only (403 for API tokens), for open
#   and archived changes alike. A request's lines: Requests::OutputsController.
class Api::Projects::Changes::RequestsController < Api::BaseController
  include ProjectScoped
  allow_token_access only: :create

  def create
    change = @project.project_changes.find_by_ref!(params[:change_id])
    request = ChangeRequest.ask!(change:, kind: params[:kind].to_s, by: Current.user, comment: comment_param)
    render json: ChangeRequestSerializer.new(request, change:, phase: change.phase_reported), status: :created
  end

  def index
    change = @project.project_changes.find_by_ref!(params[:change_id])
    requests = change.requests.with_output.order(created_at: :desc, id: :desc).to_a
    users = ChangeRequestSerializer.users_for(requests)
    phase = change.phase_reported
    render json: requests.map { |request| ChangeRequestSerializer.new(request, change:, phase:, users:).with_output }
  end

  private
    # A text, or none.
    def comment_param
      comment = params[:comment]
      return comment if comment.nil? || comment.is_a?(String)

      raise ActiveRecord::RecordInvalid, ChangeRequest.new.tap { |request| request.errors.add(:comment, "must be a text") }
    end
end
