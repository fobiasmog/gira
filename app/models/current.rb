# The credential of the current request: a session (from the cookie) or an API
# token (from the Authorization header), never both (design.md, decision 3).
# On the runner endpoints it is a runner instead, which is no user (spec
# agent-runners, "Runner authentication").
class Current < ActiveSupport::CurrentAttributes
  attribute :session, :api_token, :runner

  def user
    session&.user || api_token&.user
  end

  # The projects this request may reach: the user's non-archived projects,
  # as they are at this request. A personal token and a connection token
  # reach them all (spec api-tokens, "Token reach"; easy-project-adding
  # design.md, decision 1).
  #
  # An agent token's user is the agent. It reaches the agent's projects that
  # its issuer belongs to as well, as they are at this request, so a token
  # never reaches a project its issuer cannot (spec agents, "Agent token
  # reach"; add-agents design.md, decision 6).
  def projects
    projects = user.projects.kept
    return projects unless api_token&.agent?

    projects.where(id: api_token.issuer.projects.kept.select(:id))
  end
end
