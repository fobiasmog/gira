# Resets an open change past Idea to only its idea (spec change-reset;
# full-restart-button design.md, decisions 1 and 9): everything else it has
# is deleted for good. Session only: not opened to API tokens, and not in
# the API document, so the MCP server has no tool for it.
class Api::Projects::Changes::ResetsController < Api::BaseController
  include ProjectScoped

  def create
    change = @project.project_changes.find_by_ref!(params[:change_id])
    change.reset!
    render json: ChangeSerializer.new(change).detail
  end
end
