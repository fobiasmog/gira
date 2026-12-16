# Asks to merge a change's branch (spec change-merges, "Ask for a merge" and
# "Archive and merge"; merge-to-main-button design.md, decision 2): into
# target_branch, by strategy (squash, merge or rebase). For an open change,
# it asks for the archive request too, with an optional comment, and the
# merge waits for it.
#
# For members' sessions only (403 for API tokens): agents have none, so they
# cannot merge their own work. Not in the API document, and so no MCP tool.
class Api::Projects::Changes::MergesController < Api::BaseController
  include ProjectScoped

  def create
    change = @project.project_changes.find_by_ref!(params[:change_id])
    merge = ChangeMerge.ask!(change:, strategy: params[:strategy], target_branch: params[:target_branch], by: Current.user, comment: comment_param)
    render json: ChangeMergeSerializer.new(merge), status: :created
  end

  private
    # A text, or none.
    def comment_param
      comment = params[:comment]
      return comment if comment.nil? || comment.is_a?(String)

      raise ActiveRecord::RecordInvalid, ChangeMerge.new.tap { |merge| merge.errors.add(:comment, "must be a text") }
    end
end
