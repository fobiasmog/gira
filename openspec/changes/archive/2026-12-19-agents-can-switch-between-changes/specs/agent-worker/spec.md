## ADDED Requirements

### Requirement: Requests of several changes
An agent can be on several changes (spec `change-requests`, "Agent of a change"). The worker SHALL run each request in the workspace of the request's own change and in the session of the agent's stint on that change, whatever change its earlier requests were on. Moving to another change SHALL add no note to the run.

#### Scenario: Back to the first change
- **WHEN** Fish's worker ran the explore request of `export-csv`, which Fish finished with questions, then ran the explore request of `add-tags`, and then takes the reply request of `export-csv`
- **THEN** `claude -p` is started in the workspace of `export-csv` with `--resume` and the session of Fish's stint on `export-csv`, and its prompt holds neither the "interrupted" note nor the "context lost" note

#### Scenario: A new change between two others
- **WHEN** Fish's worker finished a request of `export-csv`, and its next take returns the explore request of `rename-labels`, which had no agent
- **THEN** the worker creates the workspace of `rename-labels` and starts `claude -p` there with `--session-id` and the session of Fish's new stint

### Requirement: Clones named in the lease
Every time the worker leases its agent, at its start and after a lease ended, it SHALL name the short names of the projects that have a clone in its runner's configuration (spec `agent-runners`, "Clones of a lease"). A clone registered while the worker runs SHALL be named from its next lease on.

#### Scenario: Lease at start
- **WHEN** the runner "laptop" has clones of TEST and MNT in `runners.yml`, and a user starts `bin/goalner-worker Fish`
- **THEN** the lease request names the clones TEST and MNT

#### Scenario: Lease again
- **WHEN** Fish's lease lapsed while the machine slept, and the worker leases Fish again
- **THEN** the new lease request names the same clones

## MODIFIED Requirements

### Requirement: Full context during a run
The settings of every run SHALL hold a `PreCompact` hook for automatic compaction that runs `bin/goalner-context-full` of the worker's checkout with the run token. When Goalner answers that the agent is blocked (spec `change-requests`, "Full context"), the hook SHALL stop the compaction, and the worker's next take SHALL no longer return the run's request. The worker SHALL then stop the run (requirement "Heartbeat and stopping a run"), and run the request that the take returned instead, if any.

#### Scenario: Context fills during a step
- **WHEN** a run's context fills up while Fish works on the implement request of `export-csv`, and Fish has no other request waiting
- **THEN** `export-csv` is blocked, the compaction does not run, the worker stops the run, and the implement request stays taken by Fish

#### Scenario: Another change waits
- **WHEN** a run's context fills up while Fish works on the implement request of `export-csv`, and `add-tags`, which Fish is on, has a waiting reply request
- **THEN** within 30 seconds the worker stops the run and runs the reply request of `add-tags` in its own workspace and session, and `export-csv` stays blocked
