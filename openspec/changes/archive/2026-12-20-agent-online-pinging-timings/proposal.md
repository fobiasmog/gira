## Why

An agent whose worker stops keeps showing as online for up to 3 minutes. Goalner counts it online for 3 minutes after its last check-in, and the worker checks in only every 10 seconds while it waits and every 30 during a run. Until then, people see it as free or as working. They pick it for new changes, and the changes screen keeps spinning on its change. Agents should check in every 5 seconds, so that their status follows them within seconds.

## What Changes

- **Check-ins every 5 seconds.** `bin/goalner-worker` takes a request every 5 seconds, both while it waits (was 10) and as its heartbeat during a run (was 30). Cancelling a request, releasing an agent, a full context or a restart therefore stops a run within about 5 seconds instead of 30.
- **Check-ins during the attach hook.** The worker also takes every 5 seconds while `bin/goalner-attach` runs. That hook runs before every run and can take far longer than the new window, such as while it installs gems or prepares databases. When the take no longer returns the request, the worker stops the hook as it would stop a run.
- **Online window of 15 seconds.** Goalner counts an agent online for 15 seconds after its last check-in (was 3 minutes), which is three missed check-ins. An agent that disappears, because it crashed, its machine slept or its network dropped, shows offline about 15 seconds later.
- **Offline at once on a clean stop.** When a runner releases an agent's lease, such as on Ctrl-C, the agent is offline in every project at once until its next check-in.
- **The Agents screen refreshes itself** every 10 seconds while it is visible, like the changes screen and the change page, so states change there without a reload.
- **Overrides stay.** `AGENT_ONLINE_SECONDS` on the server, and `GOALNER_WORKER_POLL_SECONDS` and `GOALNER_WORKER_HEARTBEAT_SECONDS` for the worker, still override the new defaults. The README notes all three, and warns that the online window must stay well above the worker's intervals.
- **The lease window stays 5 minutes** (`AGENT_LEASE_SECONDS`). It decides when another runner may take over an agent whose worker crashed, not what people see.

Not included: changing how often pages refresh (still 10 seconds), the lease window, or the worker's backoff while Goalner cannot be reached.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `change-requests`: the default online window becomes 15 seconds, and a released lease makes its agent offline at once until its next check-in.
- `agent-worker`: takes every 5 seconds while waiting and during runs, also while the attach hook runs, and the "within 30 seconds" scenarios become 5 seconds.
- `web-client`: the Agents screen refreshes itself, and its scenarios name check-ins that are seconds old.

## Impact

- **Server:** `config/application.rb` (default `AGENT_ONLINE_SECONDS` 180 → 15), `Agent.online?`, a new `agents.stopped_at` column set when a runner releases a live lease (`Api::Runners::LeasesController#destroy`), and the project's agent list (`Api::Projects::AgentsController#index`).
- **Worker:** `lib/goalner_worker/worker.rb` (default poll 10 → 5 and heartbeat 30 → 5, and check-ins during the attach hook).
- **Web client:** `ProjectAgentsPage.vue` refreshes itself through the existing `refresher`.
- **Docs:** README (worker and check-ins sections, with a note on the three variables), `docs/openapi.yaml` (the take's "online for 3 minutes"), and code comments that name the old numbers.
- **Load:** each running agent makes one take every 5 seconds in each project it has a clone of, instead of every 10 or 30 seconds. Each take briefly locks the agent's row and the project's row. This is small at the project's scale.
- **No API shape changes.** `online` and `checked_in_at` keep their meaning and fields.
