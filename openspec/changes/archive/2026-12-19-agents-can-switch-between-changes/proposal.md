## Why

An agent stays on its change from its first request until the change is archived, and while it is on one change it takes nothing else. Most of that time the change is waiting for people: for answers to questions, for a review of the proposal, for the Archive button. The agent sits idle meanwhile, although other changes wait for an agent.

The agent should work like an event loop. A change that waits for people is like a thread blocked on I/O. The agent leaves it and works on another change, and comes back when a person's comment or a new step makes the first change ready again.

## What Changes

- **An agent can be on several open changes at once,** in one project or several. It still stays on each until that change is archived or a member releases it from it, and every request of the change still goes to it.
- **It works on one request at a time.** A request it has taken and not finished, on a change that is not blocked, is its *request in progress*. While it has one, its takes return only that request.
- **With no request in progress, a take returns the first of these:**
  1. a waiting request on a change it is already on, oldest first;
  2. a change picked for it;
  3. the shared pool.

  So a comment on its earlier change brings it back before it takes anything new. A waiting request on one of its changes in another project the token reaches also keeps it from picked and pool changes, so it never starves its own work.
- **There is no limit on how many changes an agent holds.** A free agent takes new work whenever none of its changes is ready, and the project's other free agents share the pool with it.
- **Switching happens only between steps.** A request that becomes ready on one change never stops a run on another. It waits until that run ends.
- **A full context blocks only its change.** Goalner blocks the change of the agent's request in progress. The agent goes on with its other changes and new ones, each in its own session. The heartbeat of `bin/goalner-worker` then gets the agent's next request, so the worker stops the blocked run and starts that request.
- **An agent stays on one machine.** A lease on another runner is refused while *any* change the agent is on has an active workspace elsewhere (`workspace_elsewhere`).
- **The lease names the agent's request in progress,** with its change, in place of "the change the agent is on". The worker resumes it as before.
- **Takes of one agent are serialized,** so two takes in different projects never both start a request for it.
- **What people see:**
  - the Agents screen lists every change each agent is on and says which one it works on now;
  - agent pickers say "free", "working on `<change>`" or "offline";
  - a change whose request waits for its agent while the agent works on another change says "Queued for Fish, working on `add-tags`".
- **A change whose agent's runner has no clone of its project is shown as an error.** When it leases an agent, `bin/goalner-worker` now names the projects it has clones of. While the agent of an open change, on it or picked, runs on a runner without a clone of that change's project, the change can never get a step:
  - the project's Changes screen shows a notice at its top naming the change, the agent and the runner, with the command that registers a clone;
  - the project's icon in the left panel, the project switcher, carries a "!" mark at its top-right corner, and the switcher's menu marks each such project;
  - change and project responses say so, so agents and other clients see it too.

  Such a change no longer holds its agent back from work in its other projects, since the worker could never take it.
- **The project's agents list in the API is BREAKING for the web client only:** `working_on` now means the change of the agent's request in progress, and a new `changes` field lists the open changes it is on in the project. The list is not opened to tokens, so the MCP server and agents are unaffected.

Assumed: the thread did not answer the questions about the limit, full context, runners and screens. This proposal follows the defaults offered there, and nobody objected before asking for it.

Not included:
- running two steps of one agent at the same time;
- a cap on the changes an agent holds, or any priority between its changes beyond the oldest waiting request first;
- handing an agent's waiting request to another free agent automatically. A member can still release the agent from that change;
- interrupting a long step when a more urgent request arrives.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `change-requests`:
  - "Agent of a change": an agent can be on many open changes.
  - "Take a request": request in progress, order of the steps, own work in other projects first, one take of an agent at a time.
  - "Full context": blocks the change of the request in progress, and holds only that change.
  - "Check-ins": the agents list names every change an agent is on and its request in progress.
  - new "Agent without a clone": when a change is missing a clone, and how change responses say so. "Own changes first" leaves such changes out.
- `agent-runners`:
  - "Lease an agent": names the request in progress and its change.
  - "One lease per agent": `workspace_elsewhere` looks at every change the agent is on.
  - new "Clones of a lease": a runner names the projects it has clones of when it leases an agent.
- `agent-worker`:
  - "Full context during a run": the next take may hand the worker another request, and the worker goes on with it.
  - new "Clones named in the lease": the worker names its clones.
- `projects`, new "Changes missing a clone": the project list counts them.
- `web-client`:
  - "New change dialog" and "Requests on the change page": agent states, and the queued line for an agent working elsewhere.
  - "Agents screen": every change an agent is on, and the one it works on now.
  - new "Missing clone on the changes screen" and "Project marked for a missing clone".

## Impact

- Server:
  - `app/models/change_request.rb` (`take!`, `block_for_full_context!` in `app/models/change.rb`);
  - `app/models/agent_lease.rb`, `app/serializers/agent_lease_serializer.rb`;
  - `app/controllers/api/projects/requests_controller.rb`, which passes the token's reach to `take!`;
  - `app/controllers/api/projects/agents_controller.rb`, `app/serializers/agent_serializer.rb`;
  - `app/controllers/api/runners/leases_controller.rb`, `app/serializers/change_serializer.rb`, `app/serializers/project_serializer.rb`.
- Worker: `lib/goalner_worker/worker.rb` names its clones in the lease request and changes nothing else. The lease keeps the shape the worker reads, and the heartbeat already runs "another request" it is handed. The comment of `bin/goalner-context-full` changes.
- Web client:
  - `app/frontend/api/types.ts`;
  - `agentState` and `statusLine` in `app/frontend/composables/changes.ts`;
  - `app/frontend/components/changes/requestTexts.ts`;
  - `app/frontend/pages/ProjectAgentsPage.vue`;
  - `app/frontend/pages/ChangesPage.vue`, `app/frontend/components/shell/SideNav.vue` and `app/frontend/stores/projects.ts`;
  - strings in `app/frontend/i18n/en.ts` and `ru.ts`.
- Docs:
  - the descriptions of `claimRequest` and `reportContextFull` in `docs/openapi.yaml`, which the MCP tools show to agents, and the new fields of changes and projects;
  - the README's "Requests and the agent pool".
- Two migrations:
  - one drops the partial unique index `index_changes_on_agent_id_on`, which kept an agent on at most one open change;
  - one adds the projects a lease's runner has clones of, `agent_leases.cloned_project_ids`.

  An agent's place on a change is already kept on the change (`agent_id`, `agent_taken_at`, `agent_blocked_at`, `agent_session_id`).
