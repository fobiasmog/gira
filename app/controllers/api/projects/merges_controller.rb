# Merges of a project's changes (spec change-merges, "Cancel a merge").
#
# cancellation: members cancel a merge that is waiting; one that is running
# or has ended stays as it is. For members' sessions only, as asking for a
# merge is (Changes::MergesController).
class Api::Projects::MergesController < Api::BaseController
  include ProjectScoped

  def cancellation
    merge = ChangeMerge.joins(:change).where(changes: { project_id: @project.id }).find(params[:id])
    merge.cancel!(by: Current.user)
    render json: ChangeMergeSerializer.new(merge)
  end
end
