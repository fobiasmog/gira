# Design

## Context

See proposal.md for why. The relevant code today:

- `Change` owns comments, events, files, merges, requests and one `Workspace` (`has_one`, unique index on `change_id`). Tasks are `dependent: nil`, and nothing deletes tasks today. Output lines and tool results go with their request by foreign key; the text of tool results is in `<root>/<change id>/<request id>.gz` (`ToolResultFile`).
- Everything that changes a change's request, agent or phase runs under the project's lock.
- Only the runner's worker can touch the worktree. It lists `GET /api/runner/workspaces?to_remove=true` when it starts and after an archive request, removes without forcing, and keeps the branch.
- `create` in `worker.rb` refuses a branch that exists without a worktree at the path, so a leftover branch would fail the next explore.
- A worker learns that its request is gone from its next take, up to 5 seconds later, and stopping a run can take 40 seconds more. The run can still call Goalner's tools in that time.
- One runner can have several workers on a machine, one per agent.

## Goals / Non-Goals

**Goals:**
- After a reset and the discard, a change cannot be told from a new one with the same idea, on the server or on the runner's disk.
- Nothing of a run that is still stopping lands on the reset change.
- A runner that never comes back cannot hold a change forever.

**Non-Goals:**
- Undo, or a backup of what was deleted.
- An audit entry of the reset. The requester asked for the history to be wiped.
- Deleting old Claude Code transcripts, the worker's local logs or branches pushed to a remote.
- Resetting archived changes, or merged work on `main`.

## Decisions

### 1. `Change#reset!` deletes in place

Under the project's lock, after `reload`, it refuses an archived change or one in Idea. It then deletes merges, requests, events and files, destroys comments, destroys tasks (subtasks first, archived ones included), and saves the change with `phase: "idea"`, no import fields, and `agent_taken_at`, `agent_session_id` and `agent_blocked_at` cleared. `agent_id` stays, which is a pick. `keep_order_of_ideas` puts it first. Comments and tasks are destroyed one by one so that attachments are purged. `Project#next_task_number!` is a counter, so numbers are not reused.

The files of tool results are removed after the commit, by the ids of the deleted requests rather than by the change's directory, so that a new request's file is never hit. `add_output!` locks its request row, so a late batch finds no row and writes nothing.

*Alternative:* delete the change and create a new one with the same name and idea. Rejected: the id in open pages and links would die, and the worktree and `GOALNER_TEST_DB_SUFFIX` are tied to the id.

### 2. A `discarding` state, not a detached workspace

Reset sets an active workspace to `discarding`, and the runner's confirmation deletes the row. The row stays on the change meanwhile, so `has_one`, the unique index and the serializers hold, and the page can say who it waits for. The thread's first comment suggested moving the workspace to a separate list; this needs less.

*Alternative:* allow several workspaces per change. Rejected: both would have the same path and branch, so the new one has to wait for the old one anyway.

### 3. Takes skip held changes

`ChangeRequest.take!` leaves out changes whose workspace is discarding for every runner, by widening the set it builds with `Workspace.held_elsewhere`. Asking for a step stays allowed: the request waits, as it does for an offline agent.

### 4. Agents cannot write to a held change

`Change` gets one guard, called with the acting user, that raises a validation error when the user is an agent and the workspace is discarding. Import, change comments, update, archive, releasing the agent, asking for a step, and creating or moving a task into the change call it under the project's lock. Without it, a first import by a run that is being stopped would move the reset change to Proposed. People are not affected.

### 5. Separate runner endpoints for discarding

`GET /api/runner/workspaces?to_discard=true` lists, and `DELETE /api/runner/workspaces/:id` confirms. An older worker never asks for `to_discard`, so it cannot half-discard a workspace by leaving the branch behind; the change just waits for an updated worker. An updated worker against an older server gets a 400 and goes on.

### 6. The worker's discard

Before each round of takes and at start, next to `merge_archived_changes`:

1. Take the change's workspace lock without waiting, or skip it this round. List again under the lock: another worker may have discarded the workspace meanwhile, and a new one may be at its path.
2. Find the clone from the runner's configuration, or from the worktree itself. Without either, report and leave it.
3. When the path is a worktree of the clone, run the detach hook, once for each worker start, print a failure and go on, then `git worktree remove --force --force`. When the path is anything else, stop and report. When it is missing, `git worktree prune`.
4. `git branch -D` when the branch exists.
5. Confirm with `DELETE`. A 404 counts as confirmed.

Each step can be repeated, so a worker killed halfway finishes on the next start. Reasons are printed once per workspace and worker start, not every 5 seconds.

The detach hook may fail because of the abandoned code itself, so here it must not block, unlike for archived changes.

### 7. A lock file per change on the machine

`LocalState` gets a non-blocking `flock` per Goalner address and change, held shared by `work` from before `attach` until the run and its checkpoint have ended. The discard takes the same lock exclusively. The server cannot tell when a run has really stopped, and the discarding worker may be another agent's.

### 8. Revoked runners

`reset!` deletes the workspace row at once when its runner is revoked, and revoking a runner deletes its discarding rows. Revoking is final and is the way out for a lost machine. If the same machine is registered again, its leftover branch gives the existing "branch already exists" failure, which says what to do.

### 9. Session only

`resource :reset, only: :create` under changes, without `allow_token_access` and not in `docs/openapi.yaml`, as for `placement`. It answers with `ChangeSerializer#detail`.

### 10. Client

`ResetChangeDialog.vue` follows `ArchiveChangeDialog.vue`, with a danger-styled confirm button. On success the page replaces the change and clears comments, file texts, source view, idea draft and log, then reloads the board store so that deleted cards leave it. `ChangeWorkspace.vue` shows the discarding text instead of checkpoint and session. The merge panel ignores a discarding workspace. The page reloads the change every 10 seconds while the workspace is discarding, as it does while a request is open.

## Risks / Trade-offs

- [Work is lost by a wrong click] → The dialog names the branch, the number of cards and the agent, and says that it cannot be undone. Commits can be found with `git fsck` until git collects them, which is not promised.
- [No trace of who reset a change] → Chosen by the requester.
- [The runner is offline] → The change stays held and the page names the runner. Starting any of its workers, or revoking it, releases it.
- [A run orphaned by a killed worker holds no lock, and may write to the path while it is discarded] → The next start of that agent's worker stops the run. Files it leaves at the path make the next attach fail with the existing message.
- [A reset between creating a worktree and recording it] → Recording gets 404, and the untouched worktree stays. The next attach finds and uses it, perhaps on a slightly older `main`.
- [A failed detach hook leaves test databases with the abandoned migrations] → The next attach uses the same names. The worker prints the failure, so that they can be dropped by hand.
- [Deleting long run logs holds the project's lock] → Output is capped per request, and the deletes go through indexed foreign keys.

## Migration Plan

1. Deploy the server with a migration that adds `discarding` to the check constraint `workspaces_state`.
2. Update the workers' checkouts and restart them. Until then, reset changes with a workspace stay held.
3. To roll back, first let workers finish the discards, or delete the `discarding` rows, then revert the constraint.
