# Proposal

## Why

An agent runs every step of a change in one Claude Code session. When it starts implementing, its context already holds all of the exploring, the proposal and the replies. That costs tokens on every turn, brings the context limit closer, and lets abandoned ideas influence the work. What implementing needs is already written down in the proposal, specs, design, tasks and thread.

## What Changes

- Taking an **implement** request gives the agent's stint a new session, so implementing starts in an empty conversation. The agent stays on the change, in the same workspace.
- The first prompt of that session begins with `/openspec-apply-change <change>`, followed by the worker's instructions and the request. The agent's own instructions stay in the system prompt, as on every run.
- Asking for implementing again, such as after a failure, starts a new session again. An interrupted implement request still continues in its own session.
- Replies and archiving after implementing continue the implementing session. Exploring, proposing and replies before it share the earlier one, as now.
- The worker's instructions tell the agent that implementing starts without the earlier conversation, and that decisions must therefore be in the OpenSpec files or the thread.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `agent-workspaces`: the session of a stint changes when an implement request is taken.
- `agent-worker`: an implement request starts a new conversation with `/openspec-apply-change <change>`, without the "context lost" note.

## Impact

- Server: `ChangeRequest#taken_by!`. No migration.
- Worker: the prompt and notes in `lib/goalner_worker/worker.rb`, and `lib/goalner_worker/instructions.md`.
- API: the shape is unchanged. The descriptions of `session_id` in `docs/openapi.yaml` change, as it can now change within a stint.
- Change page: the "Session id" row shows the implementing session once implementing starts. The earlier session's id remains in the Log tab of the earlier requests.
- `README.md`: the worker's section on sessions.
