# Design

## Context

- `ChangeMerge.vue` and `canResolve` (`composables/changes.ts`) read only the change's latest merge. Nothing records what the agent did to the branch after it failed.
- An agent finishing a request as done does not mean that the conflicts are resolved: it also finishes as done with questions.
- `GoalnerWorker::Merge#run` prepares the new commit with `git merge-tree` and writes only unreferenced objects. A conflict is known before any branch moves, so trying a merge is a safe check.
- `change_merges.change_request_id` links a merge to a request. `ChangeMerge.startable` holds a linked merge while its request is open, and `ChangeRequest#close!` cancels it when the request ends other than done. It was made for archive requests, and nothing creates such links any more.
- "Resolve conflicts" posts a comment through the usual endpoint, and `Change#ask_reply_after` creates the reply request.

Decided by people in the thread: the check is made with git, and when there is no conflict and nothing blocks, the merge continues with the same strategy and target; a spinner shows that work is in progress. Only pressing "Resolve conflicts" starts resolving; comments do not.

## Goals / Non-Goals

**Goals:** the page always tells where resolving stands; no second press of "Merge"; no new state, table or worker step.

**Non-Goals:** retrying merges that failed for other reasons; agents asking for merges; resolving conflicts because of a comment.

## Decisions

### 1. The merge asked for again is the check

There is no separate dry run. A new merge with the target and strategy of the failed one waits for the agent's request, and the worker runs it as any other. No conflict: it is merged. A conflict: it fails with nothing changed, and its files are the ones that conflict now.

Alternative: *a dry run reported by the worker, then a merge.* It needs a column, a runner endpoint and a worker step, and the target can move between the two. The merge does both at once.

### 2. "Resolve conflicts" has an endpoint of its own

`POST /api/projects/:project_id/merges/:id/resolution`, next to `cancellation`, with the ready-made text as `comment`, which the client goes on writing in the member's language. Like the other merge endpoints it is for sessions only (403 for tokens) and not in the API document, so no MCP tool.

`ChangeMerge#resolve!(by:, comment:)`, under the project's lock and in one transaction, creates:
1. a reply request, asked for by the member;
2. the comment, as the member's (`ChangeRequest#new_comment`), after the request, as `ChangeRequest.ask!` does;
3. a waiting merge with the same target and strategy, `requested_by` the member and `change_request` the reply request.

It is refused with a validation error, creating nothing, when the merge is not the change's latest one or did not fail with `conflict`, when the change has an open request, when the comment is invalid, or when `ask!` would refuse a merge. Extract the checks of `ask!` so that both use them.

Alternative: *recognise the button's comment in `Change#ask_reply_after`.* Every comment then has to be told apart by a flag or its text. A separate action says what was pressed. `ask_reply_after` and the comments controller stay as they are.

### 3. A comment resolves nothing

If the agent resolved conflicts because of a comment, nothing would merge afterwards and the page would show the red box over a resolved branch: the bug this change is about. So the instructions tell the agent to resolve only when asked with the button. It knows by `showChange`: `merge` is waiting, and its `request_id` is the id of the request it is doing. For any other comment on a change with a conflict, it answers, writes no resolution to the branch, and says that "Resolve conflicts" starts resolving.

### 4. A comment posted while the agent works holds the merge back

`ChangeRequest#finish!` creates a reply request at once for a comment posted meanwhile, such as "Wait, keep our version". The merge must not run between the two. When the finished request has a waiting merge and such a reply is created, `finish!` moves the link to the new request in the same transaction. The button was pressed already, so this comment is part of resolving, and by decision 3 the agent sees the merge waiting for its new request. A runner's take sees either the open request or the new link, never a gap.

When the request finishes as failed, `close!` has already cancelled the merge, and there is nothing to move.

### 5. `request_id` in the merge's JSON

`ChangeMergeSerializer#as_json` adds `request_id`, the `change_request_id`, or `null`. It costs no query, so lists stay as they are. The client says a change is resolving when its latest merge is waiting, `request_id` is the id of the open request, and that request's kind is `reply`. An ordinary waiting merge on a change with a reply request has no `request_id` and keeps its text.

### 6. Change page

- `mergeStatus` gets `resolving`, by the rule of decision 5. Text: "Resolving the conflicts with {target}, then merging"; Russian: "Разрешаем конфликты с {target}, затем сливаем".
- The spinner is the ring of `WorkingMarker.vue`, before the text in place of the link icon. It shows while an agent is at work on the request (`agentAtWork`, which leaves out waiting requests, offline agents and blocked changes, as elsewhere), and while the merge is running. `ChangePage.vue` passes the work at hand to `ChangeMerge.vue`. The text says what goes on, so the ring is decoration there, and it keeps the reduced-motion rule of `WorkingMarker.vue`.
- The red box and "Resolve conflicts" go away without further work: the latest merge is waiting and has no failure. "Cancel merge" shows since it is waiting.
- `resolveConflicts` in `ChangePage.vue` calls the new endpoint with `resolveComment(merge)` instead of `addComment`. The comment field still keeps its text.
- `mergeOpen` already keeps the page reloading until the merge ends.
- The toast becomes "Asked an agent to resolve the conflicts. The merge continues after that."

### 7. Instructions

Under `reply` in `instructions.md`:
- When: only if `merge` is waiting with the `request_id` of the agent's request (decision 3). Otherwise answer the comment and point to "Resolve conflicts".
- Step 1: that merge has the target and strategy, but its `failure` is `null`. The conflicting files are in the comment, and git names them. Answers to earlier questions are in the thread.
- Step 5: Goalner merges by itself once the request is finished as `done`. Finish as `failed` when the conflicts are resolved but the tests do not pass and the agent cannot fix them.
- With questions, abort the merge or rebase as today and finish as `done`: the merge then conflicts again, changes nothing, and the page offers "Resolve conflicts".
- The agent still never merges into the target.

## Risks / Trade-offs

- [After answering the agent's questions, a person has to press "Resolve conflicts" again] → Wanted: only the button starts resolving. The agent's reply says so.
- [An agent resolves conflicts after a comment all the same] → The red box stays; "Resolve conflicts" or "Merge" then merges.
- [The target moved so that the conflict is gone without the agent doing anything] → The merge goes through, as asked.
- [After a failed or cancelled request the merge reads as cancelled, and the red box is gone although the branch may still conflict] → "Merge" is on offer, and shows the conflict again. The thread says why the agent stopped.
- [One more merge line in the history for each try] → Wanted: it shows what happened.
- [A worker that was not restarted] → Its agent has the old instructions and tells people to press "Merge", but the merge continues all the same. It also still resolves conflicts when a comment asks for it.

## Migration Plan

Deploy, then restart the workers. No data changes. A change whose conflicts were resolved before the update still shows the red box; "Merge" clears it. To roll back, deploy the old version: linked merges that wait are handled by it as those of archive requests.

## Checked in the running app

Task 4.1, on 2026-12-30: the app in a browser and `bin/goalner-worker` on a temporary clone whose changes all edit the same line of `task.rb`. A scripted agent stood in for Claude Code. It resolved only when `merge` was waiting with its request's id, so how a live agent follows the new instructions was not tried.

- **Conflict, then resolved:** "Merge" failed with the red box and `task.rb`. After "Resolve conflicts" the page said "Resolving the conflicts with main, then merging", with the spinner once the agent had taken the request, and then "Merged into main as 5d5a3dc", without a reload or a second "Merge". The merges were failed, then done, and `main` had both sides.
- **Conflict left in place:** the agent aborted its merge and asked a question. The merge ran and failed again, the red box and "Resolve conflicts" came back, and `main` and the branch were at the commits they were at before.
- **A comment afterwards:** "Ours." got a reply that points to "Resolve conflicts". No merge was created, and `main` and the branch did not move.
- **"Resolve conflicts" again:** the agent resolved, and the branch was merged.

The merge itself took less than a second, so the page went from resolving straight to merged. The spinner while a merge runs is checked in `test/system/change_page_test.rb`.
