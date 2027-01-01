# Changes (spec changes): listing, creating, opening and updating them. A
# change in a path is named by its id or, when open, by its name
# (Change.find_by_ref!).
class Api::Projects::ChangesController < Api::BaseController
  include ProjectScoped
  allow_token_access only: %i[ index show create update ]

  VIEWS = %w[open archived].freeze

  # ?view=open (default): newest first; ?view=archived: most recently
  # archived first.
  def index
    changes = case params.fetch(:view, "open").presence_in(VIEWS)
    when "open" then @project.project_changes.kept.newest_first
    when "archived" then @project.project_changes.archived.order(archived_at: :desc, id: :desc)
    else raise ActiveRecord::RecordNotFound
    end

    render json: ChangeSerializer.list(changes)
  end

  def show
    render json: ChangeSerializer.new(@project.project_changes.find_by_ref!(params[:id])).detail
  end

  # Under the project's lock, as an import is, so that two requests for one
  # name get a validation error rather than the unique index's. The agent,
  # when given, is picked (spec change-requests, "Agent of a change"). Agents
  # cannot give an effort (spec change-effort, "Agents do not change the
  # effort").
  def create
    change = @project.with_lock do
      @project.project_changes.new(name: params[:name], idea: idea_param, agent_id: agent_param, effort: effort_param).tap do |change|
        keep_effort_from_agents!(change)
        change.save!
      end
    end
    render json: ChangeSerializer.new(change), status: :created
  end

  # The idea, the phase, the agent, the effort, or any of them
  # (add-change-conversation design.md, decision 3; add-change-requests
  # design.md, decision 6; model-effort design.md, decision 3). Under
  # the project's lock, so that a phase move, a pick and an import or a take
  # of the same change do not interleave.
  #
  # A person's edit of the idea of an open change in Exploring restarts
  # exploring, and comes alone: with a move to another phase, another agent
  # or another effort, it is refused on the idea (restart-exploring-on-idea-edit
  # design.md, decisions 1 and 6). An agent's edit there is refused as fixed,
  # by the model.
  def update
    change = @project.with_lock do
      @project.project_changes.find_by_ref!(params[:id]).tap do |change|
        change.keep_agents_off!(Current.user)
        change.idea = idea_param if params.key?(:idea)
        change.agent_id = agent_param if params.key?(:agent)
        change.effort = effort_param if params.key?(:effort)
        keep_effort_from_agents!(change)
        if restart?(change)
          restart!(change)
        else
          params.key?(:phase) ? change.move_to!(params[:phase], by: Current.user) : change.save!
        end
      end
    end
    render json: ChangeSerializer.new(change).detail
  end

  private
    # Whether the update is a person's edit of the idea of an open change
    # whose stored phase is Exploring.
    def restart?(change)
      change.will_save_change_to_idea? && change.phase_in_database == "exploring" && !change.archived? && !Current.user.agent?
    end

    # Restarts exploring with the idea sent, unless the update also moves the
    # change to another phase or changes its agent or effort. The phase it is
    # in, or the agent or effort it has, is no change.
    def restart!(change)
      moved = params.key?(:phase) && params[:phase] != change.phase_in_database
      if moved || change.will_save_change_to_agent_id? || change.will_save_change_to_effort?
        change.errors.add(:idea, :restart_alone)
        raise ActiveRecord::RecordInvalid, change
      end

      change.restart_exploring!(idea: change.idea, by: Current.user)
    end

    # Refuses an agent that would change the effort, so that it cannot raise
    # its own cost. The effort the change has already is no change.
    def keep_effort_from_agents!(change)
      return unless Current.user.agent? && change.will_save_change_to_effort?

      change.errors.add(:effort, :people_only)
      raise ActiveRecord::RecordInvalid, change
    end

    # A level, or null for Auto. The model refuses unknown texts; any other
    # value is refused here, before the column's type makes a text of it.
    def effort_param
      effort = params[:effort]
      return effort if effort.nil? || effort.is_a?(String)

      raise ActiveRecord::RecordInvalid, Change.new.tap { |change| change.errors.add(:effort, :inclusion) }
    end

    # An agent's user id, or null for any free agent.
    def agent_param
      agent = params[:agent]
      return agent if agent.nil? || agent.is_a?(Integer)
      return agent.to_i if agent.is_a?(String) && Change::ID_FORMAT.match?(agent)

      raise ActiveRecord::RecordInvalid, Change.new.tap { |change| change.errors.add(:agent, "must be an agent's user id, or null") }
    end

    # A text, or null for no idea.
    def idea_param
      idea = params[:idea]
      return idea if idea.nil? || idea.is_a?(String)

      raise ActiveRecord::RecordInvalid, Change.new.tap { |change| change.errors.add(:idea, "must be a text") }
    end
end
