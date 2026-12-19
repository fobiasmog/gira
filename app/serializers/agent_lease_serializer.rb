# JSON for a lease just made (spec agent-runners, "Lease an agent"): the
# lease and its run token's value, shown here only; the agent and its
# settings; the projects the run token reaches; and the open change the
# agent is on in one of them, with what the worker needs to continue it: its
# base branch, the session of the agent's stint, its workspace and the
# request the agent took and has not finished. With it, where the run's MCP
# client connects (MCP_RESOURCE_URL), which the worker cannot tell from
# Goalner's address.
class AgentLeaseSerializer
  # projects: those the run token reaches.
  def initialize(lease, agent:, projects:)
    @lease = lease
    @agent = agent
    @projects = projects
  end

  def as_json(*)
    { lease: { id: @lease.id, started_at: @lease.created_at, run_token: @lease.run_token_value },
      agent: { id: @agent.user_id, name: @agent.name, model: @agent.model, instructions: @agent.instructions },
      projects: @projects.map { |project| { id: project.id, short_name: project.short_name } },
      mcp_url: Oauth.resource,
      change: }
  end

  private
    # The change of the agent's request in progress, in a project the run
    # token reaches, with that request, or nil: the worker resumes it (spec
    # agent-runners, "Lease an agent"; agents-can-switch-between-changes
    # design.md, decision 5). A request on a blocked change is not in
    # progress, so it is not resumed.
    def change
      request = ChangeRequest.in_progress_for(@agent.user).where(changes: { project_id: @projects.map(&:id) }).order(:taken_at, :id).first
      return unless request

      change = Change.includes(:project, workspace: :runner).find(request.change_id)
      phase = change.phase_reported
      { project: { id: change.project.id, short_name: change.project.short_name }, id: change.id, name: change.name, phase:,
        base_branch: change.base_branch, session_id: change.agent_session_id,
        workspace: (WorkspaceSerializer.new(change.workspace) if change.workspace),
        request: ChangeRequestSerializer.new(request, change:, phase:).as_json }
    end
end
