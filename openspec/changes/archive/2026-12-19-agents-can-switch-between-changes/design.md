## Context

See proposal.md for why. What the code does today:

- **An agent's place on a change is kept on the change:**
  - `agent_id` is the agent, picked or on the change;
  - `agent_taken_at` is set while it is on the change (`Change.on_by(agent)`);
  - `agent_blocked_at` is set while its context is full;
  - `agent_session_id` is the session of its stint.

  The limit lives in a partial unique index and in code:
  - `index_changes_on_agent_id_on`, unique on `agent_id` where `agent_taken_at IS NOT NULL AND archived_at IS NULL`, makes the database refuse one agent on two open changes (add-change-requests design.md, decisions 2 and 5). It is also the backstop against one agent taking in two projects at once.
  - `ChangeRequest.take!` looks at `Change.kept.on_by(agent).first`, and gives picked and pool requests only to an agent on no change.
  - `AgentLease.lease!` and `AgentLeaseSerializer#change` look at that one change.
  - `Change.block_for_full_context!` blocks `on_by(agent).first` of the project.
  - `Api::Projects::AgentsController#index` indexes one change per agent as `working_on`.
- **`take!` runs under the project's lock.** The worker takes in one project after another, so two takes of one agent do not meet today. Nothing would stop them if they did.
- **`bin/goalner-worker` is already change-agnostic.** Each request it takes names its change, base branch, session and workspace. `attach` settles that change's workspace, and `run_request` resumes or creates that change's session. The heartbeat already stops a run and runs "another request" it is handed. Its after-run take (in the same project) goes on with whatever request that take returns.
- **`resume_taken_request` reads `lease["change"]["request"]`.** It runs that request even when its change is blocked. The run is then stopped by the next heartbeat.
- **Goalner does not know which projects a runner has clones of.** The worker keeps its clones by short name in `runners.yml`, and takes only in the lease's projects that have one (`lease!` in `worker.rb`). A short name is not unique across projects.
- **The project's agents list** (`GET /api/projects/:id/agents`) is not opened to tokens. Its only reader is the web client: `agentState` in `composables/changes.ts`, `agentOption` and `ProjectAgentsPage.vue`. `Current.projects` is the set of projects a request's token reaches.

## Goals / Non-Goals

**Goals:**
- Keep the rule "one request in progress per agent" in the server, so that every client gets it: the worker, and agents that take over MCP.
- Leave the worker's run loop as it is. Its only change is to name its clones when it leases.
- Two small migrations: one drops the index that keeps an agent on one open change, the other adds the clones of a lease.

**Non-Goals:**
- Fairness between the agents of a project beyond what takes already give.
- A way to see from the change page which of an agent's other changes are waiting. The Agents screen lists them.

## Decisions

1. **"Request in progress" is derived, not stored.** It is the request in state `taken` with `taken_by` the agent whose change is open and has no `agent_blocked_at`. A scope `ChangeRequest.in_progress_for(agent)` gives it, across projects.
   - Alternative: a column on agents pointing at the request. Rejected: it duplicates what the requests and changes already say, and every finish, cancel, release, block, restart and archive would have to keep it right.
   - Alternative: a partial unique index on `change_requests (taken_by_id) WHERE state = 'taken'`. Rejected: a blocked change's request stays taken next to the one in progress, and an index cannot look at the change's block.

2. **Takes of one agent are serialized by its `agents` row.** `take!` opens a transaction, runs `Agent.lock.find_by!(user_id: agent.id)` as `lease!` already does, and only then takes the project's lock. The order is always the agent first, then the project. No other path locks an agent row after a project, so this cannot deadlock. The two locks together keep the invariant: a take in OPS waits for a take in TEST of the same agent, then sees its request in progress.
   - Two agents never take the same request. A request belongs to one project, so every take that could return it holds that project's lock, and the second take sees it taken. This holds today, and the existing `test/integration/request_claim_race_test.rb` checks it. The unique index `index_change_requests_open` keeps one open request per change. Once an agent is on a change, no other agent's take returns its requests, so two agents never work on one change or its cards.
   - Each take locks one agent row and then one project. A transaction that holds a project's lock never waits for an agent row, so two agents taking in two projects at once cannot deadlock. Finish, cancel, release and restart run under the project's lock, and leases under the agent's, so none of them interleaves with a take.
   - A migration drops `index_changes_on_agent_id_on`. It would refuse an agent on a second open change. The plain index on `agent_id` and the `changes_agent` check constraint stay. With the unique index gone, this lock is what keeps an agent to one request in progress, so the race tests of task 1.3 check it through the API. No index can take its place: a blocked change's request stays taken next to the one in progress (decision 1).
   - Alternative: a PostgreSQL advisory lock on the agent's id. Rejected: it does the same as the row lock that `lease!` already uses, in a second way.

3. **`take!(project:, agent:, runner:, reach:, clones:)` goes in this order** (spec `change-requests`, "Take a request" and "Own changes first"):
   1. If the agent has a request in progress: return it when it is in `project` and its change's workspace is not elsewhere, giving its change a session if it has none. Otherwise return nil.
   2. Find its own waiting requests: waiting requests of open changes that it is on, not blocked, whose workspace is not elsewhere, in projects of `reach`, oldest first. For a run token whose lease named its clones, leave out projects without a clone (decision 10). If the oldest of them in `project` exists, take it. If any exists in another project, return nil.
   3. Take the oldest waiting request of a change of `project` picked for it, then one of a change with no agent, as `queued` does now.

   `reach` is `Current.projects` from `RequestsController#claim`. Its default in the model is the agent's non-archived projects, so model tests need not pass it. A waiting request in a project the token does not reach never holds the agent back. The token could not take it anyway.
   - Alternative: let the worker order projects, for example a first pass with a new `own_only` parameter of `claimRequest`. Rejected: it adds a parameter to an MCP tool that agents are told never to call. It would also leave the order to each client, and an agent taking over MCP would starve its own changes.
   - Alternative: own-first within the project only. Rejected: after a step in TEST, the worker's after-run take stays in TEST. With pool work waiting there, a reply in OPS would wait until TEST's pool is empty.

4. **A full context blocks the change of the request in progress.** `Change.block_for_full_context!` finds `in_progress_for(agent)` in the project, under the project's lock, and blocks its change. Without one it answers not blocked. Release, restart and archive end a block as today. The block holds only that change, because steps 1 and 2 of decision 3 skip blocked changes already.
   - Today an agent on a change with no taken request that reports a full context blocks it. It no longer does. The report comes from the worker's `PreCompact` hook, which runs only during a run, and so only with a request in progress. Blocking a change that waits for people would only make a person release it for nothing.

5. **The lease looks at every change the agent is on.**
   - `lease!` refuses with `workspace_elsewhere` when any open change the agent is on has an active workspace on another runner. It names the runner of the first such change, by change id.
   - It gives a session to each of those changes that has none.
   - It keeps the clones the runner names (decision 10).
   - `AgentLeaseSerializer#change` becomes the change of the request in progress, in a project the run token reaches, with that request. Otherwise it is `null`.

   The JSON keeps its shape, so `resume_taken_request` reads it unchanged. A blocked change's request is no longer resumed: decision 1 leaves it out.
   - Alternative: a `changes` list in the lease. Rejected: the worker needs only the request to resume, and every change comes with its own request when it is taken.

6. **The agents list keeps `working_on`, with a new meaning, and gains `changes`.**
   - `working_on` is the change of the request in progress, in any project. It is `{ id, name, project_id }`, or all three `null` when the member does not share its project, as today.
   - `changes` is `[{ id, name }]`, the open changes of this project that the agent is on, by name.

   The client's `agentState` keeps its three states:
   - `busy` now means working on a request;
   - an online agent on changes that all wait for people is `free`, because it takes new work;
   - `ProjectAgentsPage.vue` adds a line with the changes it is on.
   - Alternative: rename `working_on` to `in_progress`. Rejected: the list has a single reader, the client changes in the same commit, and the old name reads right for the new meaning.

7. **The change page's queued line names the agent's other change.** `statusLine` gives `queued` a field `elsewhere`:
   - the name of the change in the agent's `working_on`, when that is another change;
   - `""` when that change is in a project the member does not share;
   - `null` when the agent works on nothing.

   `statusText` picks one of three messages:
   - `changePage.queuedWorking`: "Queued for {name}, working on {change}";
   - `changePage.queuedBusy`: "Queued for {name}, busy in another project";
   - the existing `queued` or `queuedOffline`. Offline wins, since an offline agent works on nothing.

   The pickers' texts change from "on {change}" to "working on {change}" (`agentBusy`, `agents.stateOn`). Every new and changed string goes into `en.ts` and `ru.ts`.

8. **The worker's run loop stays as it is.** Its only change is the clones it names when it leases (decision 10). Two places are checked by tests, not changed:
   - the heartbeat already handles "another request" after a block (spec `agent-worker`, "Full context during a run");
   - `run_request` already picks the session and workspace from each request (spec `agent-worker`, "Requests of several changes").

   Only the comment of `bin/goalner-context-full` changes: the agent has at most one request in progress, so at most one project blocks it.

9. **Docs.**
   - The descriptions of `claimRequest` and `reportContextFull` in `docs/openapi.yaml` say the new order and what a block holds. The MCP server shows them to agents.
   - The change schema documents `agent.missing_clone`, and the project schema `changes_missing_clone`.
   - The README's "Requests and the agent pool" loses "one change per agent" and says that an agent goes on to other changes while one waits for people. Where it describes `bin/goalner-worker register --clone`, it says that a missing clone shows on the Changes screen and the project's icon.

10. **Missing clones are kept with the lease and computed, not stored per change.**
    - A migration adds `agent_leases.cloned_project_ids`, a `bigint[]`. `NULL` means the runner named no clones, as an older worker does.
    - The lease request takes an optional JSON body `{ "clones": ["TEST", "OPS"] }`. `LeasesController#create` keeps the ids of the run token's projects (`reachable_projects`) whose short name is named. When two projects share a short name, both count, as the worker itself takes in both.
    - The worker sends `@runner.clones.keys` in every lease request, at start and in `lease_again!`.
    - `Change.missing_clone` is the scope of open changes whose agent has a live lease with `cloned_project_ids IS NOT NULL` and without the change's `project_id`. It is one join on `agent_leases`, and works for picked agents and agents on the change alike.
    - `ChangeSerializer#agent` gains `missing_clone: { runner: <name> }` or `null`. The change list preloads the live leases of its agents, as `AgentSerializer.leases_for` does, so it adds one query.
    - `ProjectSerializer` gains `changes_missing_clone`, counted for the whole list in one grouped query.
    - `take!` gets `clones:` from the claim: the lease's `cloned_project_ids`, or `nil` for any other token or a lease that named none.
    - In the client:
      - a `MissingCloneNotice.vue` at the top of `ChangesPage.vue` reads the changes store, so it follows the 10-second refresh;
      - `SideNav.vue` marks the switcher and its menu from the projects store;
      - the projects store gets a `refresh` that the app shell runs with `refresher` every 60 seconds while the page is visible.
    - The mark is a "!" in a small badge with a visible outline, so it does not rely on colour. Its accessible name is a new string, "Changes of {project} cannot run: its agent's runner has no clone of it", in `en.ts` and `ru.ts`.
    - Alternative: let the worker report missing clones itself, by finishing such requests as failed. Rejected: the worker never takes in a project without a clone, so it never sees those requests. A picked change has no request to finish either.
    - Alternative: refuse takes and picks for such changes in Goalner. Rejected: a member may register the clone a minute later, and the change should then go on by itself.

11. **Tests.**
    - Model tests in `test/models/change_request_test.rb` and `change_test.rb` for each new and changed scenario of `change-requests`.
    - Race tests through the API in `test/integration/request_claim_race_test.rb`, with a thread and a database connection per take, as its "Two agents at once" test does. They cover one agent in two projects, two agents crossing two projects, and two agents on changes waiting for people.
    - `test/models/agent_lease_test.rb` and `test/controllers/api/runners/leases_controller_test.rb` for the lease.
    - `test/controllers/api/projects/requests_controller_test.rb` for the token's reach.
    - `test/controllers/api/projects/agents_controller_test.rb` for the list.
    - Worker tests in `test/worker/run_test.rb` with the stand-in Goalner, for switching changes and for a block with another request waiting.
    - Unit tests for `agentState` and `statusLine`, and system tests for the Agents screen and the change page.
    - Missing clones:
      - `agent_lease_test.rb` and `leases_controller_test.rb` for "Clones of a lease";
      - `change_request_test.rb` for "Agent without a clone" and "Project without a clone";
      - `test/controllers/api/projects/changes_controller_test.rb` and `test/controllers/api/projects_controller_test.rb` for the new fields;
      - `test/worker/start_test.rb` for the clones the stand-in Goalner receives;
      - system tests for the notice and the mark, and `test/system/accessibility_test.rb` with a change missing a clone.

## Risks / Trade-offs

- [One agent collects many changes while another agent sits idle] → The other free agents take from the pool as often as it does. A member can release the agent from a change to hand it on. A per-agent cap can come later without touching these rules.
- [Replies on an agent's changes wait behind a long implement step on another change] → Accepted. Switching only between steps is what keeps a run's session and workspace consistent. The change page says which change the agent works on, so people see why.
- [An agent is on, or picked for, a change of a project its runner has no clone of] → It happens when another client, for example an MCP session, took the change for the agent, or when a member picks an agent whose runner lacks the clone. The change can never get a step there. Decision 10 shows it as an error on the Changes screen and on the project's icon, and keeps it from holding the agent back elsewhere. Registering the clone and starting the worker again, or releasing the agent, fixes it.
- [A clone registered while the worker runs is not known until the worker leases again] → The notice says to start the worker again after registering. A lease that lapses and is taken again names the new clones too.
- [An older worker names no clones] → Its lease's clones are unknown, so nothing is shown as missing and takes behave as without this decision.
- [The lock on the agents row makes every take of an agent wait for its other takes] → Takes are short, and one worker takes in one project at a time, so in practice nothing waits.

## Migration Plan

Two schema migrations, with no data to move: one drops `index_changes_on_agent_id_on`, and one adds the nullable `agent_leases.cloned_project_ids`. Every existing agent is on at most one change, which the new rules read the same way. Deploy the server and the client together. Workers keep working without an update, and name their clones once updated. Rolling back means deploying the previous release and rolling back both migrations. The index cannot be created again while an agent is on two open changes. Release agents until each is on at most one open change before rolling back.
