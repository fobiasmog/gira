# Proposal

## Why

When an attempt at a change goes wrong, there is no way to start it again from its idea. Editing the idea in Exploring restarts the conversation but keeps the thread, the files and the worktree, and later phases have no restart at all. People need one button that takes a change back to only its idea.

## What Changes

- The page of an open change past Idea gets a **Reset to idea** button next to the archive action. A dialog lists what will be lost and asks for confirmation.
- A reset permanently deletes the change's thread, history, requests with their run logs, OpenSpec files, `tasks.md` text and merges, and all of its cards with their subtasks and comments, cards added by hand included. No record of the reset is kept.
- The change goes back to Idea, first in the order of ideas, with no request. It keeps its id, name, idea, base branch and creation time. Its agent stays picked but is no longer on the change.
- A run in progress is stopped. The next step starts a new Claude Code session, with nothing carried over, like `/clear`.
- The runner that holds the workspace removes the worktree, uncommitted files included, and deletes the local branch with its commits. Until then the workspace is shown as being discarded, no step of the change starts, and agents cannot change it.
- Revoking a runner lets go of the workspaces it still had to discard, so that a lost machine cannot hold a change forever.
- Only people can reset a change, from a signed-in session. API tokens and MCP get no way to do it.

## Capabilities

### New Capabilities

- `change-reset`: what a reset deletes and keeps, who may do it and when, and how the change is held until its old workspace is gone.

### Modified Capabilities

- `agent-workspaces`: a workspace can be in the state discarding, its runner lists and confirms discards, and a reset ends the session of the stint.
- `agent-worker`: the worker discards the workspaces of reset changes: worktree, uncommitted files and branch.
- `change-requests`: a reset, too, ends an agent's time on a change and leaves it picked.
- `web-client`: the reset button and its dialog, and the discarding workspace on the change page.

## Impact

- Database: the check constraint on `workspaces.state` allows `discarding`. No new table or column.
- Server: `Change`, `Workspace`, `ChangeRequest.take!`, `ChangeMerge`, `Runner`, a new session-only `POST /api/projects/{project_id}/changes/{id}/reset`, and the runner's workspace endpoints.
- `docs/openapi.yaml`: `Workspace.state` gains `discarding`.
- Worker: `lib/goalner_worker/` (`worker.rb`, `git.rb`, the local state). Workers must be updated and restarted to discard workspaces; with an older worker, a reset change stays held.
- Client: `ChangePage.vue`, `ChangeWorkspace.vue`, a new dialog, `en.ts` and `ru.ts`.
- Statistics no longer count the deleted cards.
