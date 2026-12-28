# Design

## Context

See proposal.md for the why. What shapes the approach:

- `ChangeRequest#finish!` archives the change when an archive request is done. `Change#archive!` clears the session, and `Workspace.to_remove` then lists the workspace for its runner. The worker removes workspaces at its start and after an archive request (`Worker#leave`).
- `ChangeMerge.ask!` refuses open changes, and `.take!` hands out merges of archived ones only. `ChangeMerge#nothing_left` has a twin in the client, `nothingLeftToMerge` in `composables/changes.ts`.
- A person's comment on an open change past Idea already creates a reply request, and a change's agent keeps its session until it is released.
- Agents reach `archiveChange` through MCP, and `ArchivalsController` lets any read-write token use it.
- Some merges from before archiving and merging were separate steps are linked to an archive request (`change_request`).

## Goals / Non-Goals

**Goals:** no new kind of request, no new phase, and one place that decides whether something is left to merge.

**Non-Goals:** resolving conflicts without an agent; protecting the target branch from anything but Goalner's own merges.

## Decisions

### 1. "Specs archived" is read from the requests

`Change#specs_archived?` is whether the change has an archive request in the state done. Nothing new is stored, and it is right for changes archived before this update: one archived by its agent reopens with its specs archived, and one closed with "Archive only" reopens with "Archive and sync specs" on offer. `finish!` only stops calling `archive!`; a person's comment posted during an archive request now gets its reply request like any other.

Alternatives: *a phase "Archived specs"* touches every place that lists phases, and Done is derived from the cards. *A column* repeats what the requests say.

### 2. Merges are for open changes and wait for the agent

`ask!` refuses an archived change (`archived`), one whose specs are not archived (`specs_not_archived`), and one with a taken request (`agent_at_work`). `take!` leaves out waiting merges whose change has a taken request, and those whose linked archive request is open. It no longer looks at `archived_at`, so a merge asked for just before archiving still runs; it needs only the branch.

A request may be taken while a merge runs. The merge works on the commit it read, and decision 3 offers "Merge" again for what came later.

### 3. The server alone says whether something is left to merge

`Change#left_to_merge?` is true with a workspace, unless the latest merge says nothing is left. A merge that is done says so only until a request of the change has `taken_at` after the merge's `taken_at`. `ask!`, `reopen!` and the serializer use it, and the client's `nothingLeftToMerge` goes away. Opening a change returns `specs_archived` and `left_to_merge`; the lists do not need them.

It can be true after a reply that changed no file. "Merge" then ends as "nothing to merge", which does no harm. The alternative, comparing the checkpoint's commit with the merge's, does not work for squashed merges and needs the worker to have reported in time.

### 4. "Resolve conflicts" posts a comment

The button posts a ready-made comment, in the member's language, through the existing comment endpoint. The reply request, the choice of agent, the workspace and the session then work as they do today, and the thread shows what was asked. It leaves the text in the comment field alone.

The steps are in `instructions.md`, under `reply`, so that a comment in people's own words works too. The agent reads the strategy, target and files from `merge` in `showChange`, then:
- `squash` or `merge`: `git merge <target>` on the change's branch;
- `rebase`: `git rebase <target>` on it, since the worker's rebase leaves out merge commits, and a resolution in one would be lost;
- resolves the files, runs `openspec validate --specs --strict` and the tests, commits, and says how each file was resolved;
- when it cannot tell which side is right, aborts and asks.

The general rule becomes "never merge into another branch". The target is a local branch of the same clone, so nothing is fetched.

Alternative: *a new kind of request, `resolve`.* It needs a migration, API and MCP changes, and its own texts, for what a comment already does. Rejected.

### 5. Agents cannot archive

`ArchivalsController` answers 403 with `people_only` when `Current.user.agent?`. People's own API tokens go on working, as in the spec `api-tokens`. The tool stays in the MCP list, with a description that says so. Step 8 of the import's description now tells the agent to leave archiving to people.

### 6. Reopening

`Change#reopen!`, under the project's lock: refuses unless `left_to_merge?` and the name is free among the open changes; clears `archived_at`, the agent, `agent_taken_at`, `agent_blocked_at` and the session; sets the workspace to active; and records an event of the new kind `reopen`. `archived_changes_are_read_only` lets only this through, as `@restarting` does for the idea. Endpoint: `POST …/changes/:change_id/reopening`, for sessions only and not in the API document, like merges.

The agent is cleared because its session ended with archiving, and it may be deleted or busy since. Any free agent on that runner takes the next request and reads the thread; one can also be picked. When the worktree is gone, the worker creates it again from the branch, as it does for any active workspace whose path is missing, with its "files lost" note.

### 7. Workspaces are removed in the waiting rounds

A person archives at any time, so `remove_finished_workspaces` runs at the start and in each waiting round, after the merges. `leave` no longer does either. Two things follow from running it so often, on several workers:

- **Not under a run.** `LocalState` gets one lock file per workspace path, held with `flock` from before attaching until the worker leaves the request. Removal takes the same lock without waiting and skips the workspace when it is held. The operating system frees it when a worker dies.
- **Once, by one worker.** Removal runs under a `workspaces.lock` per runner, as merging does under `merges.lock`. Workspaces listed as kept are tried only at the start, and one whose removal failed is remembered by the process and not tried again until it leaves the list.

### 8. Change page

- `nextStep` gives no step for a change in Done with its specs archived. The line of the request and agent then says that the specs are archived and synced.
- `ChangeMerge.vue` shows for an open change with archived specs, and for any change with a merge. "Resolve conflicts" is a secondary button beside "Merge".
- "Archive only" stays where it is, with its name. The dialog shows its parts by `specs_archived` and `left_to_merge`.
- After archiving, `router.replace` goes to the changes screen, so that Back does not lead to a page of an open change that is archived.
- "Reopen" is a button in the header of an archived change, and leads to the address with the change's name.

## Risks / Trade-offs

- [A worker that was not restarted] → It removes worktrees only at its next start, and its agent lacks the steps for conflicts. The README says to restart the workers.
- [Changes stay open, with their worktrees and test databases, until somebody archives them] → Wanted: that is what lets people talk to the agent. They are in the Done group and marked as waiting for people.
- [Conflicts resolved by merging, then "Rebase and merge" chosen] → The rebase leaves that merge commit out and conflicts again. "Resolve conflicts" then asks for a rebase.
- [Work after a squashed merge can conflict with the squashed commit] → It is resolved like any other conflict.
- [Rebasing rewrites the change's branch, which someone may have pushed by hand] → Accepted in the thread; Goalner never pushes.

## Migration Plan

1. Migrate: the check constraint `change_events_kind` also allows `reopen`, with no phase, paths or agent. No data changes.
2. Deploy, then restart the workers.

Archive requests open during the deploy leave their change open. To roll back, delete the `reopen` events before reversing the migration. Changes waiting in Done with archived specs can then be archived with "Archive only".

## End-to-end check

On 2026-12-28, the whole flow ran on this branch: the app served over HTTP, its page in Chrome, `bin/goalner-worker` with a registered runner and its usual 5-second rounds, and a scratch repository as the project's clone with `main` checked out. Claude Code was replaced by a stand-in that runs the git commands of `instructions.md`, so whether an agent resolves a conflict well was not tried; everything else was real. Git was 2.50.1. Three changes added a line at the same place of `task.rb`:

- **Specs archived.** After "Archive and sync specs", each change stayed open in Done, with its worktree, "Specs archived and synced" and "Merge".
- **Merge and archive.** `export-csv` was merged squashed as one commit on `main`. "Archive only" warned of nothing and led to the changes screen. The worktree was gone within 5 seconds, and the branch stayed.
- **Conflict.** Merging `add-tags` failed with a conflict in `task.rb`, and `main` was unchanged.
- **Resolve and merge again.** "Resolve conflicts" continued the same session in the same worktree. The branch then held a merge of `main`, `main` was still unchanged, and no merge was asked for. "Merge" then put both lines on `main`, and after "Archive only" the worktree was gone within 5 seconds.
- **Reopen.** "Rebase and merge" of `add-labels` failed with a conflict. "Archive only" said that the branch is not merged, and the worktree was removed. After "Reopen" and "Resolve conflicts", the worker created the worktree again and started a new session. The branch's commits were then on top of `main` with no merge commit, and "Rebase and merge" put both on `main`.
