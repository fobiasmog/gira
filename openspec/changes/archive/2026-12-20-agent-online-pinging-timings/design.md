## Context

See proposal.md for why. Today:

- Every take is a check-in. `ChangeRequest.take!` writes `memberships.checked_in_at` under the agent's row lock and the project's row lock.
- `Agent.online?(checked_in_at)` compares that time with `config.x.agents.online_window`, which is `AGENT_ONLINE_SECONDS` and 180 by default. Only `Api::Projects::AgentsController#index` computes `online`. The pickers, the change page, the changes screen's spinner and the Agents screen all read it from that list.
- `GoalnerWorker::Timings` defaults `poll` to 10 s and `heartbeat` to 30 s. `watch_run` pumps the run once a second and takes every `heartbeat`. `retry_wait` also takes every `heartbeat`. `run_hook` pumps the attach and detach hooks once a second, but never takes.
- On Ctrl-C, or any other exit, the worker calls `DELETE /api/runners/leases/:id`, which runs `AgentLease#end!`. Nothing about the agent's online state changes.
- `ProjectAgentsPage.vue` loads the list once. The changes screen and the change page use `refresher()`, which runs every 10 s while the tab is visible.

## Goals / Non-Goals

**Goals:**
- Show an agent offline within about 15 s when its worker disappears, and at once when its worker stops cleanly.
- Never show a working agent as offline because of the shorter window. That includes while its attach hook runs.

**Non-Goals:**
- Pushing state to the browser (websockets). The 10 s refresh stays.
- Changing the lease window, the backoff while Goalner is down, or the 30 s and 10 s interrupt and terminate graces.
- Tracking agents that use tokens directly through an MCP client, outside a runner, beyond what the window already does.

## Decisions

### 1. New defaults, same knobs

The worker's `poll` and `heartbeat` both default to 5 s, and `AGENT_ONLINE_SECONDS` defaults to 15. The window is three check-in intervals, so one slow or lost take never flips the state.

- A 5 s window would flicker whenever one take is slow.
- A 10 s window leaves only one take of margin.
- One shared interval for both waiting and running keeps the rule simple: "an alive worker checks in every 5 s".

The variables keep their names and still override the defaults. The README says that `AGENT_ONLINE_SECONDS` has to stay well above both worker intervals.

### 2. `agents.stopped_at` for a clean stop

The new nullable datetime column `agents.stopped_at` records when a runner last released a live lease of the agent. `AgentLease` gets `release!`, which ends the lease and, only when the lease was live, sets the agent's `stopped_at` in the same transaction. `Api::Runners::LeasesController#destroy` calls `release!` in place of `end!`. Other ends do not set it: lapse, revoke, rotate, re-lease and deletion.

`Agent.online?(checked_in_at, stopped_at = nil)` is true when the check-in is younger than the window and either there is no `stopped_at` or the check-in came after it. The agents list passes each agent's `stopped_at`. `checked_in_at` is left alone, so the Agents screen still shows the real last check-in.

Alternatives considered:
- **Clear `checked_in_at` on release.** The screen would then say "never checked in", and the last check-in would be lost.
- **Backdate `checked_in_at` by the window.** The screen would show a time that never happened.
- **Derive the state from `agent_leases`.** This needs a new "how it ended" column and a lease query per agent in the list. It also says nothing for agents that never had a runner. One column on the agent is simpler.
- **Store it per membership.** A release stops the worker for every project at once, so a per-agent value says exactly that.

The name `stopped_at` keeps it apart from releasing an agent from a change (`releaseChangeAgent`).

Ordering: the worker is single-threaded, and it releases only after its last take has returned. So a release always comes after that take's check-in. The next take after a new lease checks in later than `stopped_at`, which brings the agent back online. Releasing a lease that has already ended returns 204 and sets nothing. This matches agent-runners ("Releasing a lease that has already ended SHALL succeed and change nothing"), and a stale release cannot knock out a newer lease.

### 3. Check-ins during the attach hook

`bin/goalner-attach` runs before every run: `bundle check`, `pnpm install` when the lockfile changed, and `db:prepare`. It often takes longer than 15 s, and longer still on a change's first attach.

`run_hook` already pumps its child once a second. It takes the same optional beat as `watch_run`: every `heartbeat` seconds it takes a request in the change's project.
- **Same request:** the hook goes on.
- **No request, or another request:** the worker stops the hook with `stop_child`, and `attach` returns that outcome. `work` then handles it as it handles `[:none]` and `[:other, request]` from a run.
- **HTTP 401:** the worker leases again (`lease_again!`) and the hook goes on. The new lease names the same request, and the hook is safe to run again anyway.
- **Any other failure:** the hook goes on.

The detach hook (`goalner-detach`) runs with no request taken and while the worker waits, between take rounds. It gets no beat. A slow detach could still leave the agent offline for a while. That is an accepted risk, see below.

Alternative: a background thread that checks in during every blocking step. That would be a second thread making takes, which breaks the worker's single-threaded design. It would also race with the takes that hand out requests.

### 4. The Agents screen refreshes itself

`ProjectAgentsPage.vue` uses `refresher()` with the default 10 s, as the changes screen does. The refresh calls `agentsApi.inProject` directly, not through `ui.load`, so it shows no loading indicator or error toast. On success it replaces `agents.value`. On failure it keeps the list.

Open dialogs keep working: `acting` holds its own reference to the agent object, and the edit and token forms keep their own state, so replacing the list touches neither. The refresher starts on mount, restarts when `projectId` changes, and stops on unmount.

### 5. Specs: "within 30 seconds" becomes "within 5 seconds"

Every scenario that put a 30 s bound on the heartbeat now says 5 s. That covers cancel, release, restart and full context with another change waiting. The interrupt and terminate graces are unchanged. Scenarios that put "a minute ago" check-ins online now use "5 seconds ago".

### 6. Tests

- Model tests pin the 15 s default and `stopped_at`.
- Controller tests cover release and the agent list.
- Worker tests cover the new defaults and the hook beat. They use a hook that sleeps, with the harness's short intervals.
- System tests cover the Agents screen refresh.
- Existing system tests that put agents online with a check-in "1 minute ago", and take longer than 15 s, set the window to 10 minutes in `setup` and restore it in `teardown`. That is the way `test/models/agent_test.rb` already does it. Tests about the default window keep it.

## Risks / Trade-offs

- **Workers on an old checkout.** They still check in every 30 s during runs, so with a 15 s window their agents flicker offline mid-run. → Restart every worker from an updated `main` after deploying. Until then, set `AGENT_ONLINE_SECONDS=180` on the server. The README's upgrade note says so.
- **Blocking steps without check-ins.** Stopping a run that ignores its interrupt takes up to 40 s. The detach hook and long git operations take as long as they take. The agent can show offline during them. → `claude -p` exits on interrupt within seconds, and detach and git usually take seconds. Accepted. `AGENT_ONLINE_SECONDS` is the escape hatch.
- **Server load.** Takes go from 1 every 30 s to 1 every 5 s during runs, and from 1 every 10 s to 1 every 5 s while waiting, per agent and per project with a clone. Each take locks the agent's row and the project's row briefly. → This is small at the project's scale, about N/5 short transactions a second for N agents. A future change could separate check-ins from takes if it ever matters.
- **Slow networks.** A worker behind a link that stalls for more than 15 s shows offline briefly. → Raise `AGENT_ONLINE_SECONDS`, or the worker intervals, on that setup.

## Migration Plan

1. The migration adds `agents.stopped_at`, nullable with no default. It is safe to run before the code that uses it.
2. Deploy the server. The online window becomes 15 s unless `AGENT_ONLINE_SECONDS` is set.
3. Pull `main` into each worker's checkout and restart the workers.

Rollback: revert the code. The column can stay, since nothing else reads it.
