# Proposal

## Why

Agents commit each change on a branch of its own and never push or merge. After a change is archived, its branch stays in the clone on the runner's machine, and people merge it by hand in a terminal. Goalner knows the branch, the base branch and the machine, so people should be able to merge from the change's page, at the moment they archive it or later.

## What Changes

- **Merging from Goalner.** A member can merge the branch of a change into `main`, or into another existing branch they type. `bin/goalner-worker` on the machine that has the branch does it with plain git, in the local clone. It starts no Claude Code run and pushes nothing.
- **A choice on the archive button.** In Done, "Archive and sync specs" gets an arrow, like GitHub's merge button, with three choices:
  - "Archive and sync specs", as today;
  - "Archive and merge";
  - "Archive, rebase and merge".

  The merge starts once the agent has finished archiving. When archiving fails or is cancelled, the merge is cancelled.
- **Merging later.** The page of an archived change offers "Merge" and "Rebase and merge", to try again after a failure, or to merge a change that was archived without merging.
- **Squash, remembered.** The merge dialog has a "Squash into one commit" checkbox. The member's last choice is kept in their account, and it starts checked.
- **Nothing is half done.** On a conflict, or when the merge would overwrite uncommitted work, the target branch and its files stay as they were, and the page says why and names the files.
- **The state is visible.** The change's page, its history and the list of archived changes show the latest merge. A failed merge is therefore noticed even when nobody kept the page open.

Not included:
- pushing, pulling, or opening pull requests;
- resolving conflicts, by an agent or in the app;
- running tests on the merged result;
- deleting the change's branch after a merge;
- asking for merges with an API token or through MCP, so agents cannot merge their own work;
- a merge choice for "Archive only", which can be followed by a merge from the archived change's page;
- a way to choose another base branch for a change: its work still starts from `main`.

## Capabilities

### New Capabilities

- `change-merges`: merges of a change's branch: who can ask for one and when, how it follows archiving, how it is cancelled, how the runner takes it and reports its outcome, and how it is shown with the change.

### Modified Capabilities

- `agent-worker`: the worker carries out its runner's merges with git while no run is in progress.
- `agent-runners`: the endpoints by which a runner takes and finishes merges follow the rules of "Runner authentication".
- `changes`: a change's history also records its merges.
- `user-profile`: an account keeps the user's squash choice.
- `web-client`: the archive button's choices, the merge dialog, merging from an archived change's page, and the state of a merge on the page, in the thread and in the list of archived changes.

## Impact

- Database: a `change_merges` table and a `squash_merges` column on `users`.
- Models: a new `ChangeMerge`; ending an archive request without success cancels the merge that waits for it.
- API: session-only endpoints to ask for and cancel a merge, and two runner endpoints. The documented API gains fields only: a change's latest merge, merge entries in its history, and the profile's squash choice. No MCP tool is added.
- Worker: a new merge step in its waiting loop. It needs a git whose `merge-tree` takes `--merge-base` on the machine; with an older git, merges fail with a message and everything else works as before.
- Web client: the change page, a merge dialog, the archived list, and English and Russian texts.
- The same page is changed by `double-archive-dialog`, which should reach `main` before this change is implemented.
