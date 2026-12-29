# Merges of a project's changes (spec change-merges, "Cancel a merge" and
# "Resolve the conflicts of a merge").
#
# cancellation: members cancel a merge that is waiting; one that is running
# or has ended stays as it is.
#
# resolution: members ask, with a comment, to resolve the conflicts of a
# change's latest merge, which failed with one. Answers with that merge asked
# for again, waiting for the agent (bug-with-conflicts-resolving design.md,
# decision 2).
#
# For members' sessions only (403 for API tokens), as asking for a merge is
# (Changes::MergesController), and not in the API document.
class Api::Projects::MergesController < Api::BaseController
  include ProjectScoped

  before_action :set_merge

  def cancellation
    @merge.cancel!(by: Current.user)
    render json: ChangeMergeSerializer.new(@merge)
  end

  def resolution
    merge = @merge.resolve!(by: Current.user, comment: params[:comment])
    render json: ChangeMergeSerializer.new(merge), status: :created
  end

  private
    def set_merge
      @merge = ChangeMerge.joins(:change).where(changes: { project_id: @project.id }).find(params[:id])
    end
end
