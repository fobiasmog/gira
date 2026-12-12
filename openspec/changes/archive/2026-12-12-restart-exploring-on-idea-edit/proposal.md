## Why

The idea of a change is fixed once exploring starts. A member who realises during exploring that the idea is wrong has no way to correct it and have the agent start over. The change page offers no way back: after "Cancel request" or "Release", the change is still in Exploring, its idea cannot be edited, and the only step on offer is "Write the proposal". Through the API, a member can move the change back to Idea, edit the idea and ask for exploring again, but each route has a problem. After a cancel, the agent continues the same conversation, which is full of reasoning about the old idea. After a release, the agent is free in the meantime and can take another change first.

## What Changes

- **People can edit the idea while the change is in Exploring.** Saving an edited idea in Exploring restarts exploring in every state the change can be in during Exploring:
  - an explore, reply or propose request that is waiting or taken;
  - no open request, because the agent finished with questions;
  - blocked, because the agent's context is full;
  - no agent on the change.
- **A restart is one step.** Under the project's lock it saves the idea and cancels the change's open request. When an agent is on the change, it ends the change's block, if any, and starts a new stint for that agent: the same agent, a new session. It then asks for an explore request in the member's name, marked as a restart. When no agent is on the change, the explore request goes to the picked agent or to the shared pool, as any request does.
- **The worker picks up the restart through what it already does.** Its heartbeat stops a run when Goalner hands the agent another request. The restarted request starts a new Claude Code session with a new "restarted" note. The note says that the idea was edited, that the thread before the restart is about the earlier idea, and that files of the abandoned attempt may be in the workspace. The "context lost" note is not added.
- **The history records the restart.** The thread shows a line saying that the member edited the idea and restarted exploring, followed by the cancelled request and the new explore request.
- **The change page offers the idea's edit action in Exploring.** Saving there first asks for confirmation, naming the agent whose work stops when a request is taken.
- Agents cannot edit the idea outside Idea, so an agent cannot restart its own exploring. Editing the idea in Proposed, Implementing or Done stays refused.

Not included:
- talking to a run while it runs (an Esc-style interrupt that steers the agent with a message in the same session). That is a separate change;
- restarting in Proposed or later phases. By then the workspace holds the proposal's commits, and starting over there needs its own design;
- undoing files or commits of the abandoned attempt: the workspace stays as it is;
- stopping a run faster: the run stops at the worker's next heartbeat, within 30 seconds, as it does after a cancel today;
- recording edits of the idea made in Idea.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `changes`: "Idea of a change" lets people edit the idea in Exploring, which restarts exploring, and keeps agents and later phases out. "Change history" records each restart.
- `change-requests`: a new requirement, "Restart exploring". "Full context" adds a restart to the ways a block ends.
- `agent-workspaces`: in "Session of a stint", a restart begins a new stint for the same agent, with a new session.
- `agent-worker`: in "Run a request", a restarted request gets the "restarted" note and never the "context lost" note.
- `web-client`: "Change page" adds the idea's edit action in Exploring, the confirmation before a restart, and the restart's line in the thread.

## Impact

- Database: a `restart` flag on `change_requests`, and a `restart` kind of change event.
- Models: `Change` (the idea's validation, and the restart itself), `ChangeRequest` (the restart flag) and `ChangeEvent` (the new kind).
- API: updating a change's idea in Exploring restarts exploring. The OpenAPI description of updating a change says so, and so does the MCP `updateChange` tool, whose description comes from it. Taken requests and leases carry the request's restart flag.
- Worker: the `restarted` note, and leaving out `context_lost` for a restarted request.
- Web client: the change page's idea editing, a confirmation dialog, the restart's line in the thread, and English and Russian texts.
