# Loads the project of a project-scoped API request through the current user's
# memberships, narrowed by the API token if any (design.md, Decision 7). A
# missing project, an archived project, a project the user does not belong to
# and one outside the token's reach are all the same 404.
module ProjectScoped
  extend ActiveSupport::Concern

  included do
    before_action :set_project
  end

  private
    def set_project
      @project = Current.projects.find(params[:project_id] || params[:id])
    end

    # Runs the block, which puts a task into the change with change_id, under
    # the project's lock, so that it never lands in a change that is being
    # reset. An agent is refused while that change is held for its old
    # workspace (Change#keep_agents_off!).
    def putting_into_change(change_id)
      return yield if change_id.blank?

      @project.with_lock do
        @project.project_changes.find_by(id: change_id)&.keep_agents_off!(Current.user)
        yield
      end
    end

    def require_owner!
      raise Api::BaseController::Forbidden unless @project.owned_by?(Current.user)
    end
end
