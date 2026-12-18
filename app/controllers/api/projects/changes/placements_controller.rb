# Moves an idea in the order of the project's ideas, just before or just
# after another idea (spec changes, "Move an idea in the order";
# sorting-ideas-on-changes-page design.md, decisions 2 and 3). Session only:
# not opened to API tokens, and not in the API document, so the MCP server
# has no tool for it.
class Api::Projects::Changes::PlacementsController < Api::BaseController
  include ProjectScoped

  def update
    change = @project.project_changes.find_by_ref!(params[:change_id])
    change.place!(before: params[:before], after: params[:after])
    render json: ChangeSerializer.new(change)
  end
end
