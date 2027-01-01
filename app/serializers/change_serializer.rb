# JSON for changes (spec changes): a change with its phase, whether it is
# waiting for people, its task counts, its open request and its agent in
# lists, and with its idea, history, file paths, cards and last OpenSpec
# import when it is opened (spec change-requests, "Open request and agent of
# a change"; add-change-requests design.md, decisions 4 and 6). Lists and
# the detail name its base branch, its workspace (spec agent-workspaces,
# "Workspace in change responses"), its latest merge (spec change-merges,
# "Merge in change responses") and the runner it is missing a clone on (spec
# change-requests, "Agent without a clone"). The agent names the session of
# its stint (spec agent-workspaces, "Session in change responses";
# show-session-id design.md, decision 1) and carries its current context, and
# the history's finished requests their last one (spec context-usage,
# "Current context of a change" and "Context at the end of a request").
class ChangeSerializer
  # Task counts, done columns, waiting, open requests, latest merges, missing
  # clones, current contexts and the users these and the agents name, for
  # all of them in a fixed number of queries.
  def self.list(changes)
    changes = changes.to_a
    counts = Change.task_counts_for(changes)
    done_columns = Status.where(project_id: changes.map(&:project_id).uniq, done: true).pluck(:project_id, :id).to_h
    waiting = Change.waiting_for_people(changes)
    requests = ChangeRequest.unfinished.where(change_id: changes.map(&:id)).index_by(&:change_id)
    merges = ChangeMergeSerializer.latest_for(changes)
    users = ChangeRequestSerializer.users_for(requests.values, extra_ids: changes.map(&:agent_id) + merges.values.map(&:requested_by_id))
    workspaces = WorkspaceSerializer.for_changes(changes)
    missing_clones = Change.missing_clone_runners(changes)
    contexts = ContextReading.current_for(changes)
    changes.map do |change|
      new(change, task_counts: counts.fetch(change.id), done_status_id: done_columns[change.project_id], waiting: waiting.include?(change.id),
        request: requests[change.id], users:, workspace: workspaces[change.id], merge: merges[change.id],
        missing_clone: missing_clones[change.id], context: contexts[change.id]).as_json
    end
  end

  # request: the open request, or nil for none, where the caller loaded it;
  # users: the users it, the agent and the merge name, by id; workspace and
  # merge: the change's workspace and latest merge, or nil for none, where
  # the caller loaded them; missing_clone: the name of the runner the change
  # is missing a clone on, or nil for none, where the caller loaded it;
  # context: the agent's current context reading, or nil for none, where
  # the caller loaded it.
  def initialize(change, task_counts: nil, done_status_id: nil, waiting: nil, request: :load, users: nil, workspace: :load, merge: :load,
    missing_clone: :load, context: :load)
    @change = change
    @task_counts = task_counts || change.task_counts
    @done_status_id = done_status_id || change.project.done_status&.id
    @waiting = waiting.nil? ? change.waiting_for_people? : waiting
    @request = request == :load ? change.requests.unfinished.first : request
    @merge = merge == :load ? change.latest_merge : merge
    @users = users || ChangeRequestSerializer.users_for([ @request ].compact, extra_ids: [ change.agent_id, @merge&.requested_by_id ])
    @workspace = workspace == :load ? change.workspace : workspace
    @missing_clone = missing_clone == :load ? Change.missing_clone_runners([ change ])[change.id] : missing_clone
    @context = context == :load ? ContextReading.current_for([ change ])[change.id] : context
  end

  # phase is the reported one, Done included (add-change-conversation
  # design.md, decision 2); position is the place among the project's open
  # ideas, or nil (spec changes, "Order of ideas"); effort is nil for Auto
  # (spec change-effort, "Effort of a change").
  def as_json(*)
    phase = Change.reported_phase(@change.phase, @task_counts, @done_status_id)
    { id: @change.id, name: @change.name, archived_at: @change.archived_at,
      phase:, position: @change.position, base_branch: @change.base_branch, effort: @change.effort, waiting_for_people: @waiting, task_counts: @task_counts,
      request: (ChangeRequestSerializer.new(@request, change: @change, phase:, users: @users) if @request),
      agent: agent, workspace: (WorkspaceSerializer.new(@workspace) if @workspace),
      merge: (ChangeMergeSerializer.new(@merge, users: @users) if @merge) }
  end

  # Opening a change, and the answer to an update or an import: its idea,
  # its history oldest first, the paths and lengths of its files but not
  # their text, its cards that are not archived, in column order, whether its
  # specs are archived and something is left to merge of it, and the
  # marked tasks text, which is nil, as are its importer and import time,
  # until the first import.
  def detail
    as_json.merge(
      idea: @change.idea,
      specs_archived: @change.specs_archived?,
      left_to_merge: @change.left_to_merge?,
      imported_by: (UserSerializer.new(@change.imported_by).card if @change.imported_by),
      imported_at: @change.imported_at,
      tasks_text: @change.current_tasks_text,
      history: history,
      files: @change.files.in_order.pluck(:path, Arel.sql("char_length(change_files.text)")).map { |path, length| { path:, length: } },
      cards: TaskSerializer.cards(@change.tasks.kept.roots.in_column_order)
    )
  end

  private
    # The user it names, picked or on the change, since when it is on it,
    # since when it is blocked, the session of its stint, nil while it is
    # only picked or has none yet, the runner of its live lease when the
    # change is missing a clone there (Change.missing_clone;
    # agents-can-switch-between-changes design.md, decision 10), and its
    # current context, or nil.
    def agent
      return unless @change.agent_id

      { user: UserSerializer.new(@users.fetch(@change.agent_id)).card, on: @change.agent_on?,
        since: @change.agent_taken_at, blocked_at: @change.agent_blocked_at, session_id: @change.agent_session_id,
        missing_clone: ({ runner: @missing_clone } if @missing_clone),
        context: @context&.as_api }
    end

    # Phase moves, imports, releases, blocks, restarts and reopenings, merged by time with up to
    # three entries for each request: asked, taken, and done, failed or
    # cancelled, done and failed with the request's last context reading;
    # and up to two for each merge: asked, and done, failed or cancelled. At
    # the same moment a request's entries come first, so a take precedes the
    # move it causes and a cancel the release.
    def history
      events = @change.events.includes(actor: [ :agent, { avatar_attachment: :blob } ], agent: [ :agent, { avatar_attachment: :blob } ]).map do |event|
        entry(event.kind, event.actor, event.created_at, phase: event.phase, paths: event.paths,
          agent: (UserSerializer.new(event.agent).card if event.agent))
      end
      requests = @change.requests.order(:id).to_a
      users = ChangeRequestSerializer.users_for(requests)
      contexts = ContextReading.last_per_request(requests.select { |request| ChangeRequest::OUTCOMES.include?(request.state) }.map(&:id))
      steps = requests.flat_map do |request|
        [ [ "asked", request.requested_by_id, request.created_at ],
          ([ "taken", request.taken_by_id, request.taken_at ] if request.taken_at),
          ([ request.state, request.finished_by_id, request.finished_at ] if request.finished_at) ].compact.map do |state, user_id, time|
          context = contexts[request.id]&.as_api if ChangeRequest::OUTCOMES.include?(state)
          entry("request", (users[user_id] if user_id), time, step: request.kind, state:, context:)
        end
      end

      [ steps, merge_entries, events ].each_with_index.flat_map { |entries, rank| entries.each_with_index.map { |item, index| [ item, rank, index ] } }
        .sort_by { |item, rank, index| [ item[:created_at], rank, index ] }.map(&:first)
    end

    # The entries of the change's merges (spec changes, "Merges in the change
    # history"). No user ends a merge that is done or failed, so those name
    # who asked for it.
    def merge_entries
      merges = @change.merges.order(:id).to_a
      return [] if merges.empty?

      users = ChangeRequestSerializer.users_for([], extra_ids: merges.flat_map { |merge| [ merge.requested_by_id, merge.cancelled_by_id ] })
      merges.flat_map do |merge|
        facts = { target_branch: merge.target_branch, strategy: merge.strategy }
        asked = entry("merge", users[merge.requested_by_id], merge.created_at, state: "asked", merge: { **facts, commit: nil, reason: nil })
        next [ asked ] unless merge.finished_at

        ended_by = merge.state == "cancelled" ? merge.cancelled_by_id : merge.requested_by_id
        [ asked, entry("merge", users[ended_by], merge.finished_at, state: merge.state,
          merge: { **facts, commit: merge.commit_sha, reason: merge.failure_reason }) ]
      end
    end

    def entry(kind, actor, created_at, phase: nil, paths: nil, agent: nil, step: nil, state: nil, merge: nil, context: nil)
      { kind:, actor: (UserSerializer.new(actor).card if actor), phase:, paths:, agent:, step:, state:, merge:, context:, created_at: }
    end
end
