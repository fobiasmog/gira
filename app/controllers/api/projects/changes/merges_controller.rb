# Asks to merge a change's branch (spec change-merges, "Ask for a
# merge" and "Merges that cannot be done"; merge-to-main-button design.md,
# decision 2; merge-conflict-agent-communications design.md, decision 2):
# into target_branch, by strategy (squash, merge or rebase). Archiving its
# specs comes first, and archiving the change last.
#
# For members' sessions only (403 for API tokens): agents have none, so they
# cannot merge their own work. Not in the API document, and so no MCP tool.
class Api::Projects::Changes::MergesController < Api::BaseController
  include ProjectScoped

  def create
    change = @project.project_changes.find_by_ref!(params[:change_id])
    merge = ChangeMerge.ask!(change:, strategy: params[:strategy], target_branch: params[:target_branch], by: Current.user)
    render json: ChangeMergeSerializer.new(merge), status: :created
  end
end
