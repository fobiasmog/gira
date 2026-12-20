# Asks to merge an archived change's branch (spec change-merges, "Ask for a
# merge" and "Merges that cannot be done"; merge-to-main-button design.md,
# decision 2; change-final-step-buttons design.md, decision 1): into
# target_branch, by strategy (squash, merge or rebase). An open change is
# refused: archiving comes first.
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
