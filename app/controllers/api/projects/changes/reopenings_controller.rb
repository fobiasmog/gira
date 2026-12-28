# Reopens an archived change that still has something to merge (spec changes,
# "Reopen a change" and "Changes that cannot be reopened";
# merge-conflict-agent-communications design.md, decision 6). Reopening an
# open change changes nothing.
#
# For members' sessions only (403 for API tokens). Not in the API document,
# and so no MCP tool.
class Api::Projects::Changes::ReopeningsController < Api::BaseController
  include ProjectScoped

  def create
    change = @project.project_changes.find_by_ref!(params[:change_id])
    change.reopen!(by: Current.user)
    render json: ChangeSerializer.new(change).detail
  end
end
