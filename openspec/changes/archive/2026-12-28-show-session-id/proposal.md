# Proposal

## Why

Goalner gives each stint of an agent on a change a Claude Code session id, and the worker uses it to start and resume the agent's conversation. Only the agent's worker ever sees the id: taken requests and leases name it, but change responses and the change page do not. To read or continue a conversation on the runner's machine, a person has to dig it out of the worker's terminal or logs. The change page already shows the workspace's branch and path, so it should show the session id next to them.

## What Changes

- Change lists and opening a change name the session id of the agent's stint under `agent`, as `session_id`. It is `null` while the agent is only picked, or is on the change without a session yet. Members, API tokens and MCP all get it, as they get the rest of the change.
- The workspace panel of the change page gets a row below its branch, state and checkpoint: "Session id" and `claude --resume <session id>`, with a copy control that copies that command. A change without a workspace shows no session row: no worker ran its session, so there is nothing to resume.
- While the agent has taken the change's request, a short note in that row says that resuming the session by hand while the worker runs it would split the conversation.
- Only the current stint's session is shown. When the agent is released or the change is archived, Goalner ends the session, as it does today, and the page shows none. Requests do not keep the session they ran in.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `agent-workspaces`: adds "Session in change responses", next to "Workspace in change responses": the change's agent names the session id of its stint.
- `web-client`: adds "Session on the change page": a row in the workspace panel with `claude --resume <session id>` and a copy control. Also adds "Note on a running session", shown in that row while a request is taken.

## Impact

- `app/serializers/change_serializer.rb`: `agent` gains `session_id`.
- `docs/openapi.yaml`: `ChangeAgent` gains `session_id`. MCP tool descriptions come from this document.
- `app/frontend/api/types.ts`, `app/frontend/composables/changes.ts`, `app/frontend/components/changes/ChangeWorkspace.vue`, `app/frontend/pages/ChangePage.vue`, and `app/frontend/i18n/en.ts` and `ru.ts`.
- Tests: `test/controllers/api/projects/changes_controller_test.rb`, `app/frontend/composables/changes.test.ts`, `test/system/change_page_test.rb`.
- `README.md`: the worker section says where to find the session id.
- No migration: `changes.agent_session_id` exists already.
