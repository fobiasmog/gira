# Design

## Context

See proposal.md for the motivation. What shapes the approach:

- The worker (`lib/goalner_worker/worker.rb`) starts each run in `#claude_command`, with `--model` when the agent has one. During a run, `#watch_run` takes the request again every 5 seconds (`POST .../requests/claim`), and goes on while the same request comes back.
- A lease that lapses during a run already stops the run and continues the request in the same session with the `interrupted` note (`:lease_lost` in `#work`).
- Checked with Claude Code 2.1.358: `claude -p --session-id S --effort low` followed by `claude -p --resume S --effort high` works. The `init` message names no effort (`null`) in both runs.
- Claude Code's documentation, read through a summary and not tested here, says that a level a model does not support falls back to the nearest lower one it does, and that the environment variable `CLAUDE_CODE_EFFORT_LEVEL` wins over `--effort`.

The people's decisions are in the change's thread: one effort per change, Auto by default, none on agents, a running step keeps its effort but can be restarted, people only, slider on the page and in the dialog, kept by a reset.

## Goals / Non-Goals

**Goals:**
- The server alone decides which effort a step has; the worker only follows it.
- Old workers keep working with a new server, and new workers with an old server.

**Non-Goals:**
- Showing which levels a model supports, or which effort Claude Code really used.
- Changing the context meter. It shows the effort a run *reports*, and Claude Code reports none, so its tooltip still says "effort: not reported".
- Recording effort changes or step restarts in the change's history. The worker's line about the restart is in the Log tab.

## Decisions

### 1. Two nullable columns, null for Auto

`changes.effort` is what people chose. `change_requests.effort` is what the step runs with. Both are strings, `null` for Auto, with a check constraint on `low`, `medium`, `high`, `xhigh` and `max`. `Change::EFFORTS` lists them in order.

`ChangeRequest#taken_by!` copies the change's effort to the request when an agent takes it. Taking a request in progress again does not go through `taken_by!`, so the step keeps its effort across retries, a lapsed lease and a restarted worker. A request taken before the migration has `null`, which is how it runs.

*Alternative:* only `changes.effort`, read at each run. Then a retry would change the effort of a running step unasked, and the page could not tell whether the running step differs.

### 2. The request's effort reaches the worker with every take

`ChangeRequestSerializer#as_json` gains `effort`, so it is in take responses, in the lease's request (`AgentLeaseSerializer`, which the worker merges in `#resume_taken_request`), and in the open request the page reads. `ChangeSerializer#as_json` gains the change's `effort`. In a waiting request `effort` is `null`.

### 3. Set through create and update, refused to agents

`createChange` and `updateChange` accept `effort`, a level or `null`. An unknown value is a 422 on `effort`. A value that is not a string or `null` has to give the same error, not a cast one.

An agent that would change the effort gets a 422 on `effort`, as its edit of the idea while exploring gets one on `idea`. Sending the effort the change already has is no change. A 403 `people_only` is for whole actions, and its message is about archiving. The check is in `ChangesController`, after the attributes are assigned: `Current.user.agent? && change.will_save_change_to_effort?`, for create too.

`Change#restart_exploring!` reloads the change, so an effort sent together with an idea that restarts exploring would be lost silently. Such an update is refused with `restart_alone`, as it is with another phase or agent. That message names the phase and the agent, so it has to name the effort too, in both languages. The page never sends both.

Archived changes already refuse every update (`archived_changes_are_read_only`). `Change#reset!` names the attributes it clears, so it keeps the effort without a change; a test guards it.

### 4. Restarting a step sets the request's effort

`POST /api/projects/:project_id/requests/:id/effort_restart`, a member route beside `cancellation`, calls `ChangeRequest#restart_with_effort!`. Under the project's lock, it refuses (422) a request that is not taken, or whose change is archived or blocked, and otherwise copies the change's effort to the request. When they are equal nothing changes, so a double click is harmless. It answers with the request. It is for sessions only: it is left out of `allow_token_access` and of the API document, as merging and resetting are.

The worker compares the effort in each take with the one its run started with, and a difference means restart. This needs no flag or counter to clear, and a person who moves back before the worker noticed causes no restart.

*Alternative:* cancelling the request and asking again. That loses the request's log and its place in the history, and an implement request would start a new conversation.

The name avoids `restart`, which on a request already means that exploring started over.

### 5. What the worker does

- `#claude_command` adds `--effort <level>` when `request["effort"]` is set.
- `#run_env` sets `CLAUDE_CODE_EFFORT_LEVEL` to `nil` when `request["effort"]` is set, which removes it from the run's environment (`Process.spawn`), so that the machine's variable does not win over the person's choice. With Auto, the environment stays as it is. `run_env` also serves hooks, so add this only for runs.
- `#watch_run`: when the same request comes back with another effort, print a line naming the new effort, stop the run and return `[ :effort ]`.
- `#work`, on `:effort`: take again with `take_until_answered`, since the agent may have finished the request while the run was stopping, which can take 40 seconds. No request: leave it. Another request: work on that one. The same: continue with the request *as just taken*, the new note `effort_changed`, and the count of unfinished runs at 0.
- `#after_run` and `#retry_wait` continue with the request as last taken, not the one they were given, or a new effort would be missed. When its effort differs from the ended run's, they go on at once rather than after the wait, with the `effort_changed` note.
- `NOTES[:effort_changed]` says that a person restarted the step with another effort level, that the previous run was interrupted for it, and to check the workspace and carry on, not start over.

A take during the attach hook needs nothing: the run then starts with the old effort, and its first take corrects it.

### 6. One slider component

`components/changes/EffortSlider.vue` wraps a native `<input type="range" min="0" max="5" step="1">`, so that keyboard, touch and assistive technology work by themselves. `aria-valuetext` gives the level's name, and the level is also shown as text. The levels and their order are in a plain `effort.ts` beside it, with unit tests. It follows the design tokens in both themes and passes `pnpm run policy`.

It shows the position while dragging, and emits the level on `change`, when the thumb is released. The page reloads the change every few seconds while a request is open, so a reload must not move the thumb during a drag. Arrow keys emit a change for each press: the page sends one update at a time and then the latest level, so that answers out of order cannot leave an older one. When saving fails, the thumb goes back to the saved level.

On the page, the slider is in the request panel, with the note and the restart button under it. An archived change has no such panel, so its effort is a text in the header's meta line. The level names stay as in Claude Code (`low` to `max`) in both languages; only "Auto" and the texts around them are translated.

There is no confirmation before a restart: the button names what it does, and the note beside it says that the run is interrupted and continued.

## Risks / Trade-offs

- [The chosen level may not be what the model uses: an unsupported level falls back, and an administrator's cap can lower it] → The README says so.
- [A restart cuts off what the agent is doing, such as a test run] → Same session and workspace, and a note that tells the agent to check and carry on.
- [Changing the effort in a conversation can miss the prompt cache, so the next response is slower and dearer] → The README says so. Nothing restarts by itself.
- [A worker that was not updated ignores the effort, so "Restart" appears to work but does not] → The README says to update and restart workers.

## Migration Plan

Deploy the server with its migration first, then update and restart the workers. To roll back, remove the two columns; workers that get no `effort` run as with Auto.
