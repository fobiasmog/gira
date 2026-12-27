# Design

## Context

`changes.agent_session_id` holds the session of the agent's stint (spec `agent-workspaces`, "Session of a stint"). Goalner sets it on a take, a lease or a restart, and clears it on a release or an archive. Today only `ChangeRequestSerializer#taken` and `AgentLeaseSerializer` return it. `ChangeSerializer#agent` returns the agent's user, `on`, `since`, `blocked_at` and `missing_clone`, and the change page reads that same JSON. The page shows the workspace in `ChangeWorkspace.vue`, which is drawn only when `change.workspace` is present, and the request and agent line in the `change-request` section of `ChangePage.vue`, which is drawn only for open changes. Copy controls use `CopyField.vue`.

The thread settled the open points: copy `claude --resume <id>`, show it as a row under the workspace's facts, keep only the current stint, and let API tokens see the id.

## Goals / Non-Goals

**Goals:**
- Give people the id they need for `claude --resume <id>` on the runner's machine, from the change page and from the API.

**Non-Goals:**
- Keeping past sessions. Requests do not record the session they ran in, and an archived or released change shows none.
- Resuming or opening the session from Goalner.
- Showing the id on the changes screen or the board.

## Decisions

1. **`session_id` goes under `agent` in change responses.** The session belongs to the agent's stint, and `agent` already tells that stint's story (`on`, `since`, `blocked_at`). Lists and the detail both build it in `ChangeSerializer#agent`, so `listChanges`, `showChange`, MCP and the page all get it with no new query. It is `change.agent_session_id`, which is `null` while the agent is only picked. A field at the top level of the change, next to `workspace`, was the alternative. I rejected it because the id would outlive its meaning as soon as the agent changes. It is not a secret: resuming needs the runner's machine, and every reader of the change already sees the workspace's path. So API tokens get it too, unlike run logs.

2. **A row in `ChangeWorkspace.vue`, and nowhere else.** `ChangeWorkspace.vue` gets two optional props: `session`, the session id, and `runningBy`, the name of the agent whose worker runs it now. When `session` is set, the panel draws a row after its facts line and before the path: "Session id", the command in a `<code>`, and a "Copy command" button. The person asked for it right under the branch, state and checkpoint, and the panel is where the folder to run it in already is. Showing it in the request block when there is no workspace was the alternative. I dropped it: Goalner gives an agent a session id on every take, but only a worker turns it into a Claude Code conversation, and a worker always records a workspace first. Without a workspace, the id names no conversation, and a resume command would mislead. `ChangePage.vue` passes `change.agent?.session_id` and, when `sessionRunning(change)` is true, the agent's name. Archived changes have no session, so their panel shows no row.

3. **The copy control copies `claude --resume <id>`.** The person asked for that command. `cd <path> &&` is left out because the path has its own copy control right below, and the README says to run the command in the workspace. The button writes the command to the clipboard and toasts `common.copied`, as `CopyField` does. When the clipboard is refused, it selects the `<code>` text so the person can copy it, and toasts `common.copyFailed`.

4. **"Running" means the change's request is taken.** Only the agent on the change takes its request, and the worker runs the session for exactly that long. A pure helper `sessionRunning(change)` in `composables/changes.ts` returns `change.request?.state === "taken" && !!change.agent?.session_id`, and it gets a unit test. The page already reloads the change every 15 seconds while a request is open (spec `web-client`, "Requests on the change page"). So the note shows up and goes away without a reload, within that interval.

5. **The note names the agent.** It reads: "{name}'s worker is running this session: resuming it now would split the conversation." It sits at the end of the session row as muted small text, not in a warning colour. Resuming is something a person might want to do after a release, and the note is about timing.

## Risks / Trade-offs

- [The id goes away on release, which is exactly when a person may want to look at the old conversation] → This is the agreed "current stint only" scope. Storing the id on each request (Non-Goals) can come later without changing this API: `agent.session_id` stays what it is.
- [An agent on a change since before sessions existed shows no id until its next take or lease] → `Change#give_session!` already fills it in on the next take or lease. The page shows nothing until then.
- [The API document's `ChangeAgent` has `additionalProperties: false`, so a missing schema update would break the contract tests] → The task list updates `docs/openapi.yaml` together with the serializer.
