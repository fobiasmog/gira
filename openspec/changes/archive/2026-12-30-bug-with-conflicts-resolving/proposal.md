# Proposal

## Why

When a merge fails with a conflict and the agent resolves it, the change page looks exactly as before: the red box, the conflicting files and "Resolve conflicts" stay. The page shows the latest merge, and that one stays failed until somebody presses "Merge" again. People cannot see that the conflicts are resolved, and have to know that they must merge a second time.

## What Changes

- **The merge continues by itself.** "Resolve conflicts" asks the agent, and also asks for the failed merge again, with the same target and strategy. It waits until the agent has finished, and then runs.
- **The merge is the check.** Git decides whether the conflicts are gone, not the agent's word. If they are, the branch is merged and the page says so. If any are left, as when the agent only had questions, the merge fails again and changes nothing, and the page shows the red box with the files that conflict now.
- **Only the button does this.** A comment in the thread, also one that answers the agent's questions, gets a reply and neither resolves nor merges anything. The red box stays until somebody presses "Resolve conflicts", and the agent then reads the answers in the thread.
- **While that goes on, the page shows progress**: a spinner and "Resolving the conflicts with `main`, then merging" instead of the red box and "Resolve conflicts". "Cancel merge" stops the merge and leaves the agent working.
- **A blocked merge stops.** When the agent finishes as failed, or its request is cancelled, the waiting merge is cancelled.
- The agent still never merges into the target. Its instructions say that Goalner merges after it, so it finishes as failed when its resolution does not pass the tests, and leaves the branch as it was when it has questions.

Not included:
- Continuing merges that failed for other reasons, such as uncommitted work.
- Resolving conflicts through the API or MCP: only signed-in people ask for merges.
- A separate "conflicts are resolved" state. The page goes from resolving to merged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `change-merges`: asking to resolve the conflicts of a merge, which asks for that merge again, waiting for the agent; which request a merge waits for, in responses.
- `agent-worker`: the agent resolves conflicts only when "Resolve conflicts" asked for it, and what it is told about the merge that follows.
- `web-client`: "Resolve conflicts" continues the merge; progress of resolving and merging on the change page.

## Impact

- Server: `ChangeMerge`, `ChangeRequest#finish!`, `ChangeMergeSerializer`, and a new endpoint for sessions only. No migration: `change_merges.change_request_id` exists.
- Worker: only `lib/goalner_worker/instructions.md`. Workers have to be restarted to pick it up.
- Web client: `ChangeMerge.vue`, `ChangePage.vue`, `composables/changes.ts`, `requestTexts.ts`, `api/changes.ts`, `api/types.ts`, and the texts in both languages.
- API: a merge in change responses also has `request_id`.
- Docs: `README.md` and `docs/openapi.yaml`.
