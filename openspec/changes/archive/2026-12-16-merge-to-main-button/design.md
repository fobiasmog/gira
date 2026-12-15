# Design

## Context

See proposal.md for why. What this design builds on:

- **Only the runner's machine has the branch.** Agents never push, and Goalner's server has no access to the repository. `workspaces` records the runner and the branch of each change, one row per change, and the row stays after the worktree is removed.
- **An archived change is closed to requests.** `ChangeRequest.ask!` refuses it, its agent is free, and `Change#archived_changes_are_read_only` refuses updates of its row.
- **Every end of a request goes through `ChangeRequest#close!`**: finishing, cancelling, releasing the agent, restarting exploring and "Archive only". A done archive request then calls `Change#archive!` in the same transaction.
- **The worker is a single thread.** `Worker#wait_for_requests` takes a request every 10 seconds while no run is in progress. After a run, `#after_run` may go straight on to another request, after `#leave`. Several workers of one runner run side by side on a machine, one per agent.
- **People work in the clone.** Here `main` is checked out in the registered clone, which is also the checkout the workers run from.

## Goals / Non-Goals

**Goals:**
- A merge either moves the target branch completely or changes nothing, also when the worker is killed at any point.
- The merge never needs a working copy of its own, and never touches one other than that of the target branch.
- Agents cannot reach merging through any token.

**Non-Goals:**
- Merging during a run. A merge waits for a worker that is between runs.
- Signing the commits a merge creates (see Risks).
- A general queue of jobs for runners.

## Decisions

### 1. Merges have a table of their own

`change_merges`: `change_id`, `change_request_id` (the archive request it waits for, or null), `strategy`, `target_branch`, `state`, `requested_by_id`, `cancelled_by_id`, `taken_at`, `finished_at`, `commit_sha`, `failure_reason`, `failure_files` (text array), `failure_detail`, and timestamps. Check constraints hold the strategies, the states and the reasons. A partial unique index on `change_id` where the state is `waiting` or `running` allows one open merge per change. `ChangeMerge` is the model, and `Change` has `merges` and `latest_merge`.

"Waiting for archiving" is no state of its own: it is a waiting merge whose change is not archived yet.

Alternatives considered:
- *A new request kind `merge`.* Requests belong to open changes, are taken by agents and run Claude. Every one of those rules would need an exception. Rejected.
- *Columns on `changes`.* The row of an archived change is read-only, and earlier attempts would be lost from the history. Rejected.

### 2. One endpoint asks, for open and archived changes

`POST /api/projects/:project_id/changes/:change_id/merges` with `target_branch`, `strategy` and, for an open change, `comment`. It calls `ChangeMerge.ask!(change:, strategy:, target_branch:, by:, comment:)`, which under the project's lock validates the merge, then for an open change calls `ChangeRequest.ask!(kind: "archive")`, and creates the merge with that request. All of it is one transaction, so a refusal of either leaves nothing. A comment for an archived change is refused, since its thread is closed. `POST /api/projects/:project_id/merges/:id/cancellation` cancels.

Both controllers leave out `allow_token_access`, so any token gets 403, as for reading a run's output. They are not in `docs/openapi.yaml`, so they are no MCP tools. Agents have no sessions, so this keeps them from merging without a rule of its own.

Alternatives considered:
- *A `merge` parameter on the documented `createRequest`.* Agents call that endpoint, so it would need a rule about who may send the parameter. Rejected.
- *The page asks for archiving, and for the merge once it sees the change archived.* The merge would be lost when the page is closed. Rejected.

### 3. `close!` cancels the merge that waits for it

`ChangeRequest#close!(state, by:)` cancels the request's waiting merge, as `by`, unless the state is `done`. This covers every way an archive request can end (see Context) in one place. `Change#archive!` needs no change: after a done request the merge simply becomes takeable.

### 4. The runner takes and finishes merges

Two runner endpoints beside the existing ones:
- `POST /api/runner/merges/claim` returns `{ merge: … }` or `{ merge: null }`. `ChangeMerge.take!(runner:)` picks the runner's running merge first, else its oldest waiting one whose change is archived, and marks it `running` under the row's lock. Cancelling takes the same lock, so a merge is either cancelled or run, never both.
- `POST /api/runner/merges/:id/finish` with `outcome`, and `commit`, or `reason`, `files` and `detail`.

Returning a running merge again is how a merge survives a killed worker. It is safe because merging twice does nothing the second time (decision 6), and because only one worker of a runner merges at a time (decision 7).

### 5. Git does the merge without a working copy

A new class, `GoalnerWorker::Merge`, in `lib/goalner_worker/merge.rb`, takes the clone, the change's name, its branch, the target branch, the strategy and the workspaces root, and returns an outcome. It works in two steps.

**Prepare the new commit.** Nothing but unreferenced objects is written:
- `squash`: `git merge-tree --write-tree <target> <branch>` gives the merged tree, and `git commit-tree` one commit on the target's head.
- `merge`: when the target is an ancestor of the branch, the new commit is the branch's head. Otherwise the same tree, committed with both parents.
- `rebase`: when the target is an ancestor of the branch, the branch's head. Otherwise, for each commit of `git rev-list --reverse --no-merges <target>..<branch>`, `git merge-tree --write-tree --merge-base=<its parent> <new head> <commit>`, then `git commit-tree` with the commit's author, author date and message. A commit that leaves the tree as it is, because the target already has it, is left out.

`merge-tree` exits with 1 on a conflict and names the files (`--name-only -z`). Conflicts are thus known before anything has moved, and there is nothing to undo.

**Move the target branch:**
- When a worktree has it checked out, `git merge --ff-only --no-autostash <new commit>` runs there. Git updates the files, keeps unrelated uncommitted changes, and refuses as a whole when it would overwrite any, or while another merge is unfinished.
- Otherwise `git fetch --no-write-fetch-head --no-prune . <new commit>:refs/heads/<target>`. Git moves the branch only forward, and refuses when it is checked out or being rebased in some worktree.

When the move is refused and the target's head is no longer the one prepared from, the merge is prepared again, up to three times. When the head is the same, the reason is `uncommitted`, with git's message.

Both steps were tried in a scratch repository with git 2.50.1, including the refusals: unrelated edits and staged files are kept, an untracked file in the way, an unfinished merge and a branch being rebased are refused, and nothing changes then.

Branch names are always passed as `refs/heads/<name>` and checked with `git show-ref --verify`, so that a name can never be read as an option or a revision expression. The server also validates the name's format.

Alternatives considered:
- *`git merge` and `git rebase` in the clone.* They need the target checked out, change files before a conflict is known, and leave a half-done state when the worker is killed. Rejected.
- *The same in a temporary worktree.* It isolates the files, but costs a checkout for each merge and leaves a worktree behind after a crash, and `main` still has to be moved where it is checked out. Rejected.

### 6. Merging again is harmless

Before it commits, `Merge` compares the result with the target: when the branch has no commit that the target lacks, or the merged tree is the target's tree (`squash` and `merge`), or no commit is left (`rebase`), the merge is done with no commit. A merge repeated after a crash therefore ends as "nothing to merge". The page then shows no commit although there was one. This is rare and needs no more machinery.

### 7. When and where the worker merges

`Worker#merge_archived_changes` takes and carries out merges until there is none. It runs at the start, after `remove_finished_workspaces`; at the top of each round of `wait_for_requests`; and in `leave` after an archive request, before the worker goes on to a request it was handed meanwhile.

It holds an flock on `merges.lock` in the runner's state directory (`LocalState`). When another worker holds it, it returns at once. The operating system frees the lock when a worker dies, so a running merge that is taken again never has a second worker on it.

Git runs in a process group of its own. Ctrl-C in the worker's terminal reaches every process of the terminal's group, and would otherwise stop git halfway through a working copy's files. The worker finishes and reports the merge it is at, then stops.

The worker prints a line for each merge and its outcome in its terminal. These lines belong to no request and are not sent (spec `agent-worker`, "Send the output to Goalner"), so the reason, files and detail in the outcome are all that Goalner gets. The worker hides secrets in the detail as it does in lines.

`target_in_use` is found by looking at where the target is checked out: a worktree below the runner's workspaces root is a change's workspace.

An idle worker makes one more request every 10 seconds, 6 a minute, against the runner's limit of 300 a minute.

### 8. The squash choice is a column on users

`users.squash_merges`, boolean, not null, default true, read and updated with the profile (`GET` and `PATCH /api/me`). The page sends it after the merge was asked for, and only when it differs from the saved one. When saving fails, the error is shown and the merge goes on.

Alternative considered: *browser storage, as for the thread order.* The thread's answer asked for the user's settings, which follow them to other browsers. Rejected.

### 9. Change page

- **`SplitButton.vue`** in `components/ui`: a button and an arrow that opens `AppMenu` with the choices, the current one marked. It is used by the archive button and by "Merge".
- **`MergeDialog.vue`** in `components/changes`: target branch, squash checkbox unless the choice rebases, the explanation, and the confirm button named after the choice. It shows a validation error on the target branch under the field.
- **`ChangeMerge.vue`** in `components/changes`: the panel with the latest merge's state, files and detail, "Cancel merge", and on an archived change the "Merge" button. It stands where the request block stands on an open change.
- `ChangePage.vue` refreshes while the change has an open request or an open merge. Today it stops as soon as the change is archived.
- The refs that say whether the dialogs are open are reset when the page moves to another change. `double-archive-dialog` introduces that for the existing dialogs, and the merge dialog joins them.
- The server's reasons are translated on the client, in English and Russian, as `changePage.mergeFailures.<reason>`.

`ChangeSerializer#as_json` gains `merge`, loaded for a whole list in one query. History entries gain `merge`, null for the other kinds, and the kind `merge`. These are in documented responses, so `docs/openapi.yaml` describes them, and `Profile` gets `squash_merges`.

## Risks / Trade-offs

- **[A merge changes files in the person's own clone, where a development server or the workers themselves may run.]** → This is what merging by hand in that clone does today. Uncommitted work is never overwritten. The README says so, and that running workers use new code only after a restart.
- **[The merged result is not tested.]** Two changes can merge cleanly and still break together. → Nothing is pushed, so people can test before they push. Running tests is left to a later change.
- **[No worker runs on the machine, so a merge waits without end.]** → The page names the runner it waits for and offers "Cancel merge".
- **[The machine is lost while a merge runs, so the merge stays running.]** → The branch is lost with the machine, so there is nothing left to merge.
- **[`git commit-tree` does not sign commits, even with `commit.gpgsign`.]** Signing could ask for a passphrase in a process nobody watches. → The README says so. A fast-forward keeps signed commits as they are.
- **[After a squash or a rebase, git does not see the branch as merged, so `git branch -d` refuses to delete it.]** → The branch is kept on purpose, and the page shows the commit it went into.
- **[Older git.]** Older versions have no `merge-tree --merge-base`. → `Merge` first asks the installed git whether it has the option, and otherwise fails with the reason `error` and a text that says so and names its version. This needs no minimum version to be known. It was tried with git 2.50.1.
- **[File paths and git's message go to Goalner.]** → Members of the project already see them in the run log. They are capped in number and length.

## Migration Plan

One migration creates `change_merges` and adds `users.squash_merges`. Nothing is backfilled: existing changes have no merge, and everyone starts with squash on. The down migration drops both.

Deploy Goalner first, then restart the workers from the new checkout. An older worker never takes merges, so they wait. A newer worker against an older Goalner gets 404 for its takes, which it treats as "no merge".

## End-to-end check

On 2026-12-16, the whole flow ran on this branch: the app served over HTTP, its page in Chrome, `bin/goalner-worker` started with a registered runner, and a scratch repository as the project's clone with `main` checked out. Claude Code was replaced by the tests' stand-in, which finishes the archive request; everything else was real. Git was 2.50.1. In the clone, `git log --graph` and `git status` agreed with the page each time:

- "Archive and merge" with squash, after a person had committed on `main`: one new commit on `main`, named after the change, listing its two commits and naming their co-author once.
- "Archive and merge" without squash: a merge commit with the change's two commits.
- "Archive, rebase and merge": the change's two commits on top of `main`, and no merge commit.
- A conflict in `task.rb`: the page named the file, and `main` and the clone were unchanged. After the conflict was resolved on the change's branch, "Merge" on the archived change merged it.
- An uncommitted edit of `README.md` that the change also edits: the page showed git's refusal, and the edit and `main` were unchanged.

By the worker's terminal, each merge asked for with archiving was done within a second of the removal of the change's workspace.
