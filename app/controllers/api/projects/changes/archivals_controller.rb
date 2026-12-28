# Archives a change, whatever the state of its tasks, which stay with it (spec
# changes, "Archive a change"), and cancels its open request as the archiver,
# under the project's lock, which frees its agent (add-change-requests
# design.md, decision 10). Archiving an archived change changes nothing.
#
# Only people archive, with a session or a token of their own: agents get 403
# people_only (spec changes, "Agents do not archive changes";
# merge-conflict-agent-communications design.md, decision 5).
class Api::Projects::Changes::ArchivalsController < Api::BaseController
  include ProjectScoped
  allow_token_access only: :create
  before_action :require_person

  def create
    change = @project.project_changes.find_by_ref!(params[:change_id])
    change.archive!(by: Current.user)
    render json: ChangeSerializer.new(change)
  end

  private
    def require_person
      render_error :forbidden, :people_only if Current.user.agent?
    end
end
