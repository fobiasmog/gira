# A change (spec changes): one piece of work in a project, with its own tasks
# and its own board, named by its OpenSpec name and archived when it is done.
# A project holds many open changes at once, and none of them is "active".
#
# An import (spec openspec-changes) keeps on the change the marked tasks.md
# text it last returned, and who imported it when; all three stay nil until
# the first import (replace-sprints-with-changes design.md, decision 1). It
# also keeps the other OpenSpec files of the last import (ChangeFile).
#
# A change has an idea, fixed once exploring starts, a phase, a history of
# phase moves and imports (ChangeEvent), and a thread of comments
# (add-change-conversation design.md, decisions 1, 2, 4, 7 and 8). Done is
# never stored: it is reported while every card of a change in Implementing
# is in the done column (#phase_reported). In Exploring, a person may still
# edit the idea, which restarts exploring (#restart_exploring!).
#
# A change has requests for its steps (ChangeRequest), at most one of them
# open, and at most one agent, picked or on the change; a change is blocked
# while its agent's context is full (add-change-requests design.md,
# decisions 2, 7, 8, 10 and 13). An agent may be on any number of open
# changes, in any project, and has at most one request in progress among
# them (spec change-requests, "Agent of a change" and "Request in progress";
# agents-can-switch-between-changes design.md, decisions 1 and 2). Picking,
# releasing, blocking, archiving and reopening run under the project's lock.
#
# A change has a base branch, main for every change for now, and at most one
# workspace on one runner (Workspace). The agent on it has a session for its
# stint, a UUID that the worker continues the stint's conversation by; it
# ends with the stint (add-runners-and-workspaces design.md, decisions 3 and
# 8), and taking an implement request replaces it
# (implement-with-new-context design.md, decision 1).
#
# Once its specs are archived (#specs_archived?), people can have the branch
# of its workspace merged (ChangeMerge); at most one of its merges is open.
# Then a person archives it; while something is left to merge of an archived
# change (#left_to_merge?), a person can reopen it (#reopen!;
# merge-conflict-agent-communications design.md, decisions 1, 3 and 6).
#
# People can take an open change past Idea back to only its idea, which
# deletes everything else it has (#reset!). Until the runner of its workspace
# has discarded that, no step of the change starts, and agents cannot change
# it (#keep_agents_off!; full-restart-button design.md, decisions 1 to 4).
#
# A change has an effort (spec change-effort; model-effort design.md,
# decisions 1 and 3), nil for Auto, which its steps get when an agent takes
# them (ChangeRequest#taken_by!). Only people change it, and a reset keeps it.
#
# A project's open ideas have one order that people set (spec changes,
# "Order of ideas"; sorting-ideas-on-changes-page design.md, decision 1): a
# position from 0, and nil for every other change (#keep_order_of_ideas).
class Change < ApplicationRecord
  NAME_FORMAT = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  NAME_LIMIT = 100
  IDEA_LIMIT = 100_000
  # Stored phases, in order; Done follows them and is only ever reported.
  PHASES = %w[idea exploring proposed implementing].freeze
  DONE = "done"
  # Levels of effort, lowest first, as Claude Code names them; nil is Auto.
  EFFORTS = %w[low medium high xhigh max].freeze
  # A path or query value made only of digits names a change by id;
  # anything else names an open change by its name (spec changes, "Open a
  # change").
  ID_FORMAT = /\A\d+\z/
  # Every change's work starts from it for now; nobody chooses another.
  BASE_BRANCH = "main"

  belongs_to :project
  belongs_to :imported_by, class_name: "User", optional: true
  has_many :tasks, dependent: nil
  has_many :files, class_name: "ChangeFile", dependent: :delete_all
  has_many :events, -> { order(:created_at, :id) }, class_name: "ChangeEvent", dependent: :delete_all, inverse_of: :change
  has_many :comments, dependent: :destroy
  # Before the requests, which they name.
  has_many :merges, class_name: "ChangeMerge", dependent: :delete_all
  has_one :latest_merge, -> { order(id: :desc) }, class_name: "ChangeMerge", inverse_of: :change
  has_many :requests, class_name: "ChangeRequest", dependent: :delete_all
  has_one :open_request, -> { unfinished }, class_name: "ChangeRequest", inverse_of: :change
  has_one :workspace, dependent: :delete
  # The agent's user, picked or on the change.
  belongs_to :agent, class_name: "User", optional: true

  # Contiguous positions from 0 among the project's open ideas. No change
  # goes into the list by itself: #keep_order_of_ideas puts it there.
  acts_as_list scope: :project, top_of_list: 0, add_new_at: nil

  scope :kept, -> { where(archived_at: nil) }
  scope :archived, -> { where.not(archived_at: nil) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  # The project's open ideas, in the order people set.
  scope :ideas, -> { kept.where(phase: "idea").order(:position, :id) }
  # The changes an agent is on, open or archived.
  scope :on_by, ->(agent) { where(agent_id: agent.id).where.not(agent_taken_at: nil) }
  # Open changes missing a clone (spec change-requests, "Agent without a
  # clone"; agents-can-switch-between-changes design.md, decision 10): their
  # agent, picked or on them, has a live lease whose runner named its clones
  # and none of their project. One join on agent_leases, which holds at most
  # one unended lease of an agent; a lease that named no clones has NULL
  # ones and misses nothing.
  scope :missing_clone, -> {
    kept.joins("JOIN agent_leases ON agent_leases.agent_id = changes.agent_id").merge(AgentLease.live)
      .where.not(agent_leases: { cloned_project_ids: nil })
      .where.not("changes.project_id = ANY (agent_leases.cloned_project_ids)")
  }

  validates :name, presence: true, length: { maximum: NAME_LIMIT }, format: { with: NAME_FORMAT, allow_blank: true }
  # Archived changes give their name up (design.md, decision 1); the partial
  # unique index backs this up.
  validates :name, uniqueness: { scope: :project_id, conditions: -> { kept } }, unless: :archived?
  validates :idea, length: { maximum: IDEA_LIMIT }
  validates :phase, inclusion: { in: PHASES }
  validates :effort, inclusion: { in: EFFORTS }, allow_nil: true
  validate :idea_fixed_once_exploring, if: :will_save_change_to_idea?, on: :update
  validate :archived_changes_are_read_only, on: :update
  validate :agent_of_the_project, if: -> { agent_id && will_save_change_to_agent_id? }
  validate :agent_kept_while_on, if: :will_save_change_to_agent_id?, on: :update

  # No idea is an empty idea.
  normalizes :idea, with: ->(idea) { idea.presence }

  # Before acts_as_list's create and update callbacks, which shift the other
  # ideas down when this one takes position 0.
  before_save :keep_order_of_ideas

  # The files of its requests' tool results go with the change, once its
  # rows are gone for good (add-tool-results-to-run-log design.md, decision
  # 6). Besides this, only #reset! deletes requests.
  after_destroy_commit :remove_tool_results

  attribute :base_branch, default: BASE_BRANCH
  attr_readonly :base_branch

  def self.valid_name?(name)
    name.is_a?(String) && name.length <= NAME_LIMIT && NAME_FORMAT.match?(name)
  end

  # By id, or an open change by name.
  def self.find_by_ref!(ref)
    ref = ref.to_s
    ID_FORMAT.match?(ref) ? find(ref) : kept.find_by!(name: ref)
  end

  # Root, non-archived task counts per column id and in total, for many
  # changes in one query: change id => { by_status:, total: }.
  def self.task_counts_for(changes)
    rows = Task.kept.roots.where(change_id: changes.map(&:id)).group(:change_id, :status_id).count
    changes.to_h do |change|
      by_status = rows.filter_map { |(change_id, status_id), count| [ status_id, count ] if change_id == change.id }.to_h
      [ change.id, { by_status:, total: by_status.values.sum } ]
    end
  end

  # The runner whose lease misses a clone, by its name, for each of the
  # given changes that is missing a clone (missing_clone), by change id, in
  # one query.
  def self.missing_clone_runners(changes)
    ids = changes.select(&:agent_id).map(&:id)
    return {} if ids.empty?

    missing_clone.where(id: ids).joins("JOIN runners ON runners.id = agent_leases.runner_id").pluck(:id, "runners.name").to_h
  end

  # The ids of the given open changes that are waiting for people (spec
  # changes, "Waiting for people"), in one query: those that are blocked,
  # and those with no open request whose newest comment was written by an
  # agent.
  def self.waiting_for_people(changes)
    open = changes.reject(&:archived?)
    return Set.new if open.empty?

    newest = Comment.kept.where(change_id: open.map(&:id))
      .select("DISTINCT ON (comments.change_id) comments.change_id, comments.author_id")
      .order(:change_id, created_at: :desc, id: :desc)
    asked = Comment.unscoped.from(newest, :newest)
      .joins("JOIN agents ON agents.user_id = newest.author_id")
      .where("NOT EXISTS (SELECT 1 FROM change_requests WHERE change_requests.change_id = newest.change_id AND change_requests.state IN (?))", ChangeRequest::OPEN_STATES)
      .pluck("newest.change_id")
    open.select(&:blocked?).to_set(&:id) | asked
  end

  # Under the project's lock, picks agent, a user, or no agent for any free
  # agent, while no agent is on the change (spec change-requests, "Agent of
  # a change"). Picking asks for no step.
  def pick_agent!(agent)
    project.with_lock do
      update!(agent:)
    end
  end

  # The phase to report for a change in stored phase, given its task counts
  # and its project's done column: Done while it is in Implementing and has
  # cards, all of them in the done column.
  def self.reported_phase(phase, task_counts, done_status_id)
    total = task_counts[:total]
    done = task_counts[:by_status].fetch(done_status_id, 0)
    phase == "implementing" && total.positive? && done == total ? DONE : phase
  end

  def archived?
    archived_at.present?
  end

  # Whether it is in the order of ideas: open, and in the phase Idea.
  def open_idea?
    phase == "idea" && !archived?
  end

  # Under the project's lock, moves this open idea to just before, or just
  # after, another open idea of the project, given by id in exactly one of
  # before and after (spec changes, "Move an idea in the order";
  # sorting-ideas-on-changes-page design.md, decision 2). A refusal raises
  # RecordInvalid with the error on base, before or after, and changes
  # nothing.
  def place!(before: nil, after: nil)
    project.with_lock do
      reload
      errors.clear
      @before, @after = before, after
      errors.add(:base, :not_an_idea) unless open_idea?
      errors.add(:base, :before_or_after) if before.nil? == after.nil?
      raise ActiveRecord::RecordInvalid, self if errors.any?

      side, neighbour = before.nil? ? [ :after, after ] : [ :before, before ]
      others = project.project_changes.ideas.where.not(id:).ids
      index = others.index(self.class.id_from(neighbour))
      if index.nil?
        errors.add(side, :not_an_idea)
        raise ActiveRecord::RecordInvalid, self
      end

      insert_at!(side == :after ? index + 1 : index)
    end
  end

  # What #place! was given, which its errors on before and after read.
  attr_reader :before, :after

  # An id given as an integer or as digits, or nil for anything else.
  def self.id_from(value)
    return value if value.is_a?(Integer)

    value.to_i if value.is_a?(String) && ID_FORMAT.match?(value)
  end

  def phase_reported(task_counts: self.task_counts, done_status_id: project.done_status&.id)
    self.class.reported_phase(phase, task_counts, done_status_id)
  end

  def waiting_for_people?
    self.class.waiting_for_people([ self ]).include?(id)
  end

  # Whether its agent is on it rather than picked.
  def agent_on?
    agent_taken_at.present?
  end

  def blocked?
    agent_blocked_at.present?
  end

  # Moves the change to phase and records who did it, saving any other
  # attribute assigned with it. Moving to the phase it is in records
  # nothing; Done, or an unknown phase, is a validation error on phase.
  def move_to!(phase, by:)
    transaction do
      self.phase = phase
      moved = will_save_change_to_phase?
      save!
      events.create!(kind: "phase", actor: by, phase: self.phase) if moved
    end
  end

  # Under the project's lock, cancels the open request as by and archives
  # the change, which frees its agent (spec changes, "Archive a change";
  # decision 10). Archiving an archived change leaves it as it is, archive
  # time included.
  def archive!(by: nil)
    project.with_lock do
      reload
      next if archived?

      open_request&.close!("cancelled", by:)
      update!(archived_at: Time.current, agent_session_id: nil)
    end
  end

  # Whether an agent has archived the OpenSpec change and synced its specs
  # (spec changes, "Specs of a change archived"): an archive request of the
  # change was finished as done.
  def specs_archived?
    requests.exists?(kind: "archive", state: "done")
  end

  # Whether the branch of its workspace may hold work that is not merged
  # (spec change-merges, "Whether something is left to merge"). The branch of
  # a workspace that is being discarded is about to be deleted.
  def left_to_merge?
    workspace.present? && !workspace.discarding? && latest_merge&.nothing_left.nil?
  end

  # Under the project's lock, opens an archived change again as by (spec
  # changes, "Reopen a change"), so that its branch can be worked on and
  # merged: with the phase it had, no agent, and its workspace active on the
  # same runner, whose worker creates the worktree again when it is gone. A
  # change with nothing left to merge, or whose name an open change has
  # taken, is a validation error. An open change is left as it is.
  def reopen!(by:)
    project.with_lock do
      reload
      next unless archived?

      errors.clear
      errors.add(:base, :nothing_to_reopen) unless left_to_merge?
      errors.add(:base, :name_reopened, name:) if project.project_changes.kept.exists?(name:)
      raise ActiveRecord::RecordInvalid, self if errors.any?

      begin
        @reopening = true
        update!(archived_at: nil, agent: nil, agent_taken_at: nil, agent_blocked_at: nil, agent_session_id: nil)
      ensure
        @reopening = false
      end
      workspace.update!(state: "active")
      events.create!(kind: "reopen", actor: by)
    end
  end

  # Under the project's lock, gives the agent on the change a session for
  # its stint when it has none (spec agent-workspaces, "Session of a
  # stint"), as for a change it was on before sessions existed.
  def give_session!
    project.with_lock do
      reload
      update!(agent_session_id: SecureRandom.uuid) if agent_on? && !archived? && agent_session_id.nil?
    end
  end

  # Under the project's lock, releases the agent as by (spec change-requests,
  # "Release an agent"): cancels the taken request, ends the block, leaves
  # the change with no agent and records the release. A change with no agent
  # is left as it is.
  def release_agent!(by:)
    project.with_lock do
      reload
      keep_agents_off!(by)
      next if agent_id.nil?

      released = agent
      open_request.close!("cancelled", by:) if open_request&.state == "taken"
      update!(agent: nil, agent_taken_at: nil, agent_blocked_at: nil, agent_session_id: nil)
      events.create!(kind: "release", actor: by, agent: released)
    end
  end

  # Under the project's lock, restarts exploring as by, a person, with idea
  # (spec change-requests, "Restart exploring" and "Agent kept across a
  # restart"; restart-exploring-on-idea-edit design.md, decisions 2 and 3).
  # In one step, it records the restart, cancels the open request of any
  # kind and state, begins a new stint with a new session for the agent on
  # the change, which ends its block, saves the idea and asks for exploring
  # again, marked as a restart. The change stays in Exploring, and the
  # agent stays on it. The idea the change already has changes nothing; a
  # change that is not open and in Exploring, or an invalid idea, is a
  # validation error and changes nothing.
  def restart_exploring!(idea:, by:)
    project.with_lock do
      reload
      self.idea = idea
      next unless will_save_change_to_idea?

      # The event first, so that the history reads it before the cancelled
      # request and the new one.
      events.create!(kind: "restart", actor: by)
      open_request&.close!("cancelled", by:)
      assign_attributes(agent_session_id: SecureRandom.uuid, agent_taken_at: Time.current, agent_blocked_at: nil) if agent_on?
      begin
        @restarting = true
        save!
      ensure
        @restarting = false
      end
      requests.create!(kind: "explore", requested_by: by, restart: true)
    end
  end

  # Under the project's lock, takes this open change past Idea back to only
  # its idea (spec change-reset; full-restart-button design.md, decisions 1,
  # 2 and 8). In one step, it deletes its merges, requests with their
  # output, history, files, thread and every task, archived ones included,
  # and ends the stint of its agent, which stays picked. Its workspace is
  # left for its runner to discard. The change goes first among the ideas,
  # and keeps its id, name, idea, effort, base branch and creation time.
  # Nothing records the reset. A change in Idea or an archived one is a
  # validation error and changes nothing.
  def reset!
    project.with_lock do
      reload
      errors.clear
      errors.add(:base, :archived) if archived?
      errors.add(:base, :already_an_idea) if open_idea?
      raise ActiveRecord::RecordInvalid, self if errors.any?

      request_ids = requests.ids
      [ merges, requests, events, files ].each(&:delete_all)
      # One by one, for their attachments; subtasks before their cards.
      comments.destroy_all
      tasks.where.not(parent_id: nil).destroy_all
      tasks.destroy_all
      workspace.discard! if workspace&.active?
      update!(phase: "idea", tasks_text: nil, imported_by: nil, imported_at: nil,
        agent_taken_at: nil, agent_session_id: nil, agent_blocked_at: nil)
      # By request rather than the change's directory, so that a request
      # asked for since then keeps its file.
      self.class.current_transaction.after_commit { ToolResultFile.remove_requests(id, request_ids) }
      reload
    end
  end

  # Refuses user, when it is an agent, while the workspace of this reset
  # change is discarding, so that a run that is still being stopped leaves
  # nothing on it (spec change-reset, "Agents kept off a held change";
  # full-restart-button design.md, decision 4). Every path by which an agent
  # changes a change calls it under the project's lock. Uncached: a request
  # may have read the workspace before it had the lock.
  def keep_agents_off!(user)
    return unless user&.agent? && self.class.uncached { Workspace.discarding.exists?(change_id: id) }

    errors.add(:base, :discarding)
    raise ActiveRecord::RecordInvalid, self
  end

  # Under the project's lock, blocks the change of agent's request in
  # progress in project, because its context is full, and records the block
  # (spec change-requests, "Full context"; decision 13;
  # agents-can-switch-between-changes design.md, decision 4). The block holds
  # only that change. Returns whether the agent is blocked: also true, changing
  # nothing, when the request it took in project is on a change blocked
  # already, so that a second compaction of the same run is stopped too; false
  # when it took no request of project, even while it is on changes there.
  def self.block_for_full_context!(project:, agent:)
    project.with_lock do
      taken = ChangeRequest.taken.where(taken_by: agent).in_project(project).where(changes: { archived_at: nil })
      if (request = taken.where(changes: { agent_blocked_at: nil }).order(:taken_at, :id).first)
        request.change.update!(agent_blocked_at: Time.current)
        request.change.events.create!(kind: "block", actor: agent)
        next true
      end
      taken.exists?
    end
  end

  # A reply request for comment, a person's comment just posted on the
  # change, when the change is open, past Idea and has no open request
  # (spec change-requests, "Reply requests"; decision 7). Called under the
  # project's lock.
  def ask_reply_after(comment)
    return if comment.author.agent? || archived? || phase == "idea" || requests.unfinished.exists?

    requests.create!(kind: "reply", requested_by: comment.author)
  end

  def task_counts
    self.class.task_counts_for([ self ]).fetch(id)
  end

  # The marked text as last returned, with the checkbox of every item whose
  # subtask is done now checked (spec openspec-changes, "Read a change"), or
  # nil for a change never imported.
  def current_tasks_text
    return if tasks_text.nil?

    text = Change::TasksText.new(tasks_text)
    done = tasks.kept.where.not(parent_id: nil).done.pluck(:number).to_set
    text.render(checked: text.items.filter_map { |item| item.line if item.mark && done.include?(item.mark) })
  end

  private
    def remove_tool_results
      ToolResultFile.remove(id)
    end

    # A change that becomes an open idea, created as one or moved back to
    # Idea, goes first, and acts_as_list moves the other ideas down. One that
    # stops being an open idea, by a phase move or by archiving, leaves the
    # order in the same update, and the ideas below it move up. Every path
    # that does either holds the project's lock.
    def keep_order_of_ideas
      if open_idea?
        self.position = acts_as_list_top if position.nil?
      elsif (place = position_in_database)
        Change.where(project_id:).where("position > ?", place).update_all("position = position - 1")
        self.position = nil
      end
    end

    # Later corrections go into the thread, where an agent sees them as new
    # input (add-change-conversation design.md, decision 1). In Exploring,
    # only #restart_exploring! saves an edit, so that no other path changes
    # the idea without restarting (restart-exploring-on-idea-edit design.md,
    # decision 6).
    def idea_fixed_once_exploring
      editable = @restarting ? phase_in_database == "exploring" : phase_in_database == "idea"
      errors.add(:idea, :fixed) unless editable
    end

    # Archiving itself is the last update of a change, unless #reopen! opens
    # it again.
    def archived_changes_are_read_only
      errors.add(:base, :archived) if archived_at_in_database.present? && !@reopening
    end

    # An agent of the change's project that is not deleted.
    def agent_of_the_project
      agent_member = Agent.kept.where(user_id: agent_id).exists? && project.memberships.exists?(user_id: agent_id)
      errors.add(:agent, :not_an_agent) unless agent_member
    end

    # Once an agent is on the change, only releasing it (which clears
    # agent_taken_at with it) changes the agent.
    def agent_kept_while_on
      errors.add(:agent, :on_the_change) if agent_taken_at_in_database && agent_taken_at
    end
end
