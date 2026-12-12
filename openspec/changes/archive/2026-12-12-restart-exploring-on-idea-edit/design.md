## Context

See proposal.md for why. The current state this design builds on:

- **The idea is locked by a model validation.** `Change#idea_fixed_once_exploring` refuses any idea change unless `phase_in_database == "idea"`. `Api::Projects::ChangesController#update` sets `idea`, `agent` and `phase` from one request and saves them under the project's lock. The MCP `updateChange` tool is this endpoint, described in `docs/openapi.yaml`, which today says "The idea can only be changed while the change is in Idea".
- **A stint is three columns on `changes`.** They are `agent_id`, `agent_taken_at` (on the change since) and `agent_session_id`. `ChangeRequest#taken_by!` starts a stint when the agent first comes onto the change. `Change#release_agent!` ends one by clearing all three. A block is `agent_blocked_at`.
- **History merges two sources.** `ChangeSerializer#history` combines `change_events` (kinds `phase`, `import`, `release`, `block`) with the asked, taken and finished times of requests. It sorts them by time, and at equal times request lines come before events.
- **The worker already stops a run for another request.** `Worker#watch_run` stops the run when the heartbeat take returns a request with another id, then runs that request. `Worker#run_request` uses the request's `change.session_id`. With no transcript, it creates the session and adds `context_lost` when `earlier_requests_in_stint?` counts more than one take by the agent since `agent.since`.
- **The lease returns the request in the same shape.** `AgentLeaseSerializer` serializes the agent's unfinished request with `ChangeRequestSerializer#as_json`, and the worker's `resume_taken_request` uses it.

## Goals / Non-Goals

**Goals:**
- One API call does the whole restart, so the web client, people's API tokens and people's MCP clients behave the same.
- The worker learns of a restart through the request it takes, with no new polling or endpoint.
- A restart can never hand the change to another agent, or the agent to another change, in between its steps.

**Non-Goals:**
- A dedicated restart endpoint or MCP tool.
- Telling the running Claude Code process anything: it is stopped, as after a cancel.

## Decisions

### 1. The restart happens inside the change's update

`PATCH /api/projects/:id/changes/:change` with an `idea` that differs from the stored one, on an open change in Exploring, by a person, restarts exploring. Nothing else about the endpoint changes. When the same call also moves the change to another phase or changes its agent, it is refused with a validation error on `idea` and changes nothing, so that one call never both restarts and moves the change. Sending the phase the change is already in, or the agent it already has, is no change and does not count.

The existing combined update in Idea stays as it is: an `idea` together with `phase: "exploring"` on a change in Idea saves the idea and then moves the change (the tests "the idea and the move out of Idea in one update" and "the idea and the phase in one request"). Whether an update restarts is decided by the phase stored before the call (`phase_in_database`), never by the phase it asks for.

Alternatives considered:
- *A separate `POST …/changes/:change/restart` with the new idea.* It makes the restart explicit in the API, but then `updateChange` with an idea in Exploring needs its own meaning: refused, or restarting anyway. Either way there are two ways to do one thing. Rejected.
- *Saving the idea and restarting in two calls from the client.* Between the calls, the agent can finish or take the old request. Rejected.

### 2. `Change#restart_exploring!(idea:, by:)`, under the project's lock

The controller already holds `@project.with_lock`. When the idea changes on a change whose `phase_in_database` is `exploring`, it calls `restart_exploring!` instead of `save!`. In one transaction, in this order:

1. Create a `ChangeEvent` of the new kind `restart`, with `by` as the actor. It is created first so that its `created_at` comes before the request lines below. The history then reads "edited the idea and restarted exploring", then "cancelled …", then "asked for exploring", as the `changes` scenario "Restart" requires.
2. Close the open request, if any, as `cancelled` by `by` (`close!`). The kind and state don't matter. This has to happen before step 5: the partial unique index `index_change_requests_open` allows one waiting or taken request per change.
3. When `agent_on?`, start a new stint: update `agent_session_id` to a new UUID, `agent_taken_at` to now, and `agent_blocked_at` to nil. `agent_id` stays.
4. Save the idea.
5. Create the explore request: `requests.create!(kind: "explore", requested_by: by, restart: true)`.

The phase stays `exploring`, because `taken_by!` only moves a change in Idea on an explore take.

`ChangeEvent::KINDS` gains `restart`, with no `phase`, `paths` or `agent`, as for `block`.

### 3. A new stint without a release

Keeping `agent_id` and resetting `agent_taken_at` together with the session id gives a fresh conversation without letting go of the agent:
- Take step 2, "the waiting request of the change the agent is on", gives the new explore request back to the same agent, and steps 3 and 4 never hand it to another agent.
- The worker's `earlier_requests_in_stint?` counts takes since the new `agent.since`, so the first take after a restart counts as the stint's first. `context_lost` is not added, even before decision 5's explicit guard.
- The change's agent "since" now reads as the time of the restart. That is what members see as the start of the current attempt.

Alternatives considered:
- *Changing only the session id.* The worker then adds `context_lost` ("your earlier conversation was lost, catch up"), which tells the agent to carry on with the abandoned work. Rejected.
- *Release, then pick the same agent again.* Take step 3 gives a free agent the oldest waiting request among the changes that picked it. That can be another, older change, so the agent may walk away. Rejected.

### 4. The restart mark is a column on the request

`change_requests.restart`: boolean, not null, default false. It is set only by `restart_exploring!`. `ChangeRequestSerializer#as_json` includes `restart`, so takes (`#taken`), leases (`AgentLeaseSerializer`) and change responses all carry it without separate code. In `docs/openapi.yaml`, `RequestFields`, which both `Request` and `TakenRequest` include, gets the field, and `ChangeEvent.kind` gets `restart`.

Alternatives considered:
- *A new request kind `restart`.* Explore logic keys on the kind in many places: `taken_by!`'s phase move, `ASKABLE_KINDS`, the worker's instructions, labels and history lines on the change page. All of them would need a second name for the same step. Rejected.
- *Inferring the restart from history* (an explore request asked for right after a `restart` event). The worker would need another call and the rule would be fragile. Rejected.

### 5. The worker: one note, one guard

In `Worker::NOTES`, add `restarted`, worded as in the `agent-worker` delta ("Run a request"). In `run_request`, when no transcript exists, i.e. the session is being created:
- add `:restarted` if `request["restart"]`;
- add `:context_lost` only if `!request["restart"]` and `earlier_requests_in_stint?`.

When a transcript exists, the "restarted" note is already in the session's first prompt, so the worker doesn't repeat it. Nothing changes in the heartbeat: the restart's explore request has a new id, so `watch_run` stops the old run and `work` runs the new one. Lines printed after that go to the new request's output (spec `run-logs`).

### 6. Who may restart

The model doesn't know who saves it, so the controller decides. When `idea` is sent, differs from the stored idea, and the change is open and in Exploring, the controller:
- refuses with the existing `:fixed` error on `idea` when `Current.user.agent?`, which is today's answer to an agent;
- refuses with a validation error on `idea` when `phase` or `agent` would change in the same call;
- otherwise calls `change.restart_exploring!(idea:, by: Current.user)`.

`idea_fixed_once_exploring` keeps refusing an idea change outside Idea, except while `restart_exploring!` runs, which sets an instance flag the validation reads. A plain `save!` of an idea changed in Exploring is therefore still refused, so no other code path can edit the idea without restarting.

### 7. Change page

- `ideaEditable` becomes `isOpen && (phase === "idea" || phase === "exploring")`.
- In `saveIdea`, when the phase is Exploring and the draft differs from `change.idea` (after the same normalisation as the server: an empty draft is `null`), the page opens `ConfirmDialog` instead of saving. The dialog's message names `change.request.taken_by` when the request is taken ("Fish's work stops and exploring starts over"), and otherwise says only that exploring starts over. The confirm button saves the idea. Cancel closes the dialog and leaves `editingIdea` and the draft as they were.
- `ChangeEvent["kind"]` gains `"restart"`, with the `undo` icon in `EVENT_ICONS` and a thread line "{actor} edited the idea and restarted exploring", in English and Russian.
- The update response is the change's detail, so the page shows the waiting explore request and the new history at once. Polling continues as usual while the request is open.

## Risks / Trade-offs

- **[The abandoned run keeps working for up to 30 seconds.]** In that time it can commit, write files or call tools; only `finishRequest` is refused ("Cancelled meanwhile"). → The "restarted" note tells the new session that leftovers may exist. For explore, the usual case, the run writes nothing.
- **[A proposal being written is lost on an idea edit.]** This was chosen deliberately: the proposal was built on the old idea. → The confirmation names the agent whose work stops, and an unchanged idea never restarts.
- **[The new session still reads the old discussion.]** The thread keeps the old questions and answers. → The "restarted" note and the `restart` history line mark where the new idea begins. The worker's instructions already make the agent read the history.
- **[Run logs split.]** The output of the cancelled request ends with the stop, and the restart's output starts on the new request. → This is how cancelled requests already behave in the Log tab; nothing to do.
- **[An agent's own `updateChange` call in Exploring now fails differently from before.]** → It doesn't: it is refused with the same `:fixed` error as today.

## Migration Plan

One migration adds `change_requests.restart` (boolean, default false, not null). Existing requests read as not restarted, so no backfill is needed. It also adds `restart` to the kinds that the `change_events_kind` check constraint allows, with no phase, paths or agent, as for `block`. The down migration drops the column, deletes `change_events` of kind `restart`, which older code does not know, and restores the constraint without `restart`, which those events would break.

Deploy order doesn't matter:
- An older worker ignores `restart`. It starts the new session without the "restarted" note, and without `context_lost` too, because `agent.since` was reset (decision 3). The agent still reads the edited idea and the `restart` line in the history.
- A newer worker against an older Goalner never sees `restart` and behaves as today.

## End-to-end check

On 2026-12-12, a member ran Fish through `bin/goalner-worker` on a change of the TEST board: exploring started, the member edited the idea while the run worked and confirmed the restart. The member reported all of task 6.2's checks as passing:
- the terminal showed the run stopping and a new session starting with the "restarted" note, within 30 seconds;
- the Log tab showed the cancelled request and the restarted one separately;
- the thread showed the restart line.
