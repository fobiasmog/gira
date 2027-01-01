# Proposal

## Why

People can choose an agent's model but not how much effort it spends: every run uses Claude Code's default effort. A hard change deserves more effort and a trivial one less, so people should be able to set it for each change with a slider, as in Claude Code.

## What Changes

- Each change has an **effort**: Auto (the default), low, medium, high, xhigh or max. It is used for all the steps of the change. Auto leaves the choice to Claude Code, as today.
- Project members set it with a slider on the change's page and in the "New change" dialog. An archived change shows it read-only. People can also set it through the API with their own token; agents cannot change it.
- A step gets the change's effort when an agent takes it, and keeps it. Moving the slider while a step runs applies from the next step, and the page says so.
- While a step runs with another effort than the change's, the page offers **"Restart step with this effort"**. The worker stops the run and continues the same request, in the same conversation and workspace, with the new effort. Nothing restarts unless a person chooses it.
- The worker passes the step's effort to each Claude Code run.
- Resetting a change keeps its effort, and the "Reset to idea" dialog says so.

Not included: a default effort on agents, a separate effort for each step, and a history of effort changes.

## Capabilities

### New Capabilities
- `change-effort`: the effort of a change, who can set it, the effort each step runs with, and restarting a running step with a new effort.

### Modified Capabilities
- `agent-worker`: runs get the step's effort, and a run is stopped and continued when its step was restarted with another effort.
- `web-client`: the effort slider on the change's page and in the "New change" dialog, and the restart button.

## Impact

- Database: a column on `changes` and one on `change_requests`.
- API: `effort` on changes and requests, and as a field of `createChange` and `updateChange`, so also in the MCP tools; a new session-only endpoint to restart a step. `docs/openapi.yaml` changes with it.
- Worker: `lib/goalner_worker/worker.rb`. Workers have to be updated and restarted to apply efforts; older ones ignore them.
- Frontend: `ChangePage.vue`, `NewChangeDialog.vue`, a new slider component, and English and Russian texts.
- Higher efforts cost more tokens. Changing the effort within a conversation can also make the next response slower and dearer, as the prompt cache may be missed.
- Tests, as decided in the thread: two tests that failed before this change depending on the date and the machine's time zone (`purge_mcp_connections_job_test.rb` and `dashboard_test.rb`) are fixed with it.
