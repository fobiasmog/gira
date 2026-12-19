## ADDED Requirements

### Requirement: Clones of a lease
A runner SHALL be able to name, when it leases an agent, the short names of the projects it has clones of. Goalner SHALL keep with the lease those of the run token's projects whose short name was named. A lease made without naming clones SHALL have unknown clones. Naming clones SHALL NOT change anything else about leasing (requirement "Lease an agent").

#### Scenario: Clones named
- **WHEN** Bob's runner "laptop" leases Fish, whose run token reaches TEST and OPS, naming the clone TEST
- **THEN** the lease has a clone of TEST and none of OPS

#### Scenario: Clones not named
- **WHEN** "laptop" leases Fish without naming clones
- **THEN** the lease's clones are unknown

#### Scenario: Project out of reach
- **WHEN** "laptop" leases Fish, whose run token reaches TEST only, naming the clones TEST and SCH
- **THEN** the lease has a clone of TEST, and of no other project

## MODIFIED Requirements

### Requirement: Lease an agent
A runner SHALL be able to lease an agent that its owner can see (spec `agents`, "Who can see and handle an agent") and that is not deleted. Any other agent SHALL receive HTTP 404, as for an agent that does not exist. The response SHALL be HTTP 201 and SHALL contain:
- the lease's id and the value of its run token (requirement "Run tokens"), which SHALL NOT be retrievable afterwards;
- the agent's id, name, model and instructions (spec `agents`, "Agent settings");
- the projects the run token reaches, each with its id and short name;
- the change of the agent's request in progress (spec `change-requests`, "Request in progress"), in a project the run token reaches, with its project, id, name, phase and base branch (spec `changes`, "Base branch of a change"), the session of the agent's stint on it (spec `agent-workspaces`, "Session of a stint"), its workspace or `null`, and that request; or `null` when the agent has no request in progress there.

Leasing SHALL NOT change the agent, its changes or its requests, and SHALL NOT count as a check-in.

#### Scenario: Free agent
- **WHEN** Bob's runner leases agent Fish, which belongs to TEST and is on no change
- **THEN** the response is HTTP 201 with a lease, a run token, Fish's name and settings, TEST with its short name, and no change

#### Scenario: Agent in the middle of a step
- **WHEN** Fish is on `export-csv`, whose workspace is on Bob's runner, and has taken its implement request, and Bob's runner leases Fish
- **THEN** the response names `export-csv` with its phase, base branch, session, workspace and the implement request

#### Scenario: Several changes and a step in progress
- **WHEN** Fish is on `export-csv`, which waits for people, and on `add-tags`, whose implement request Fish has taken, and Bob's runner leases Fish
- **THEN** the response names `add-tags` with its session, workspace and the implement request, and does not name `export-csv`

#### Scenario: Changes waiting for people
- **WHEN** Fish is on `export-csv` and on `add-tags`, neither with a request taken by Fish, and Bob's runner leases Fish
- **THEN** the response names no change

#### Scenario: Blocked step
- **WHEN** `export-csv` is blocked with its implement request taken by Fish, and Bob's runner leases Fish
- **THEN** the response names no change

#### Scenario: Agent its owner cannot see
- **WHEN** Bob's runner leases agent Owl, which shares no non-archived project with Bob
- **THEN** the response is HTTP 404, and no lease is created

#### Scenario: Deleted agent
- **WHEN** Bob's runner leases agent Fish after Fish was deleted
- **THEN** the response is HTTP 404

### Requirement: One lease per agent
An agent SHALL have at most one live lease. Leasing an agent that has a live lease of another runner SHALL be refused with HTTP 409 and the code `agent_leased`, naming that runner and when its lease started, and SHALL change nothing. Leasing an agent that has a live lease of the same runner SHALL end that lease and create a new one. Leasing an agent that is on any open change whose workspace is active on another runner (spec `agent-workspaces`) SHALL be refused with HTTP 409 and the code `workspace_elsewhere`, naming that runner, and SHALL change nothing.

#### Scenario: Leased to another runner
- **WHEN** Fish has a live lease of Bob's runner "laptop", and Bob's runner "desktop" leases Fish
- **THEN** the response is HTTP 409 with the code `agent_leased`, naming "laptop" and when its lease started, and Fish keeps its lease of "laptop"

#### Scenario: Same runner again
- **WHEN** Fish has a live lease of "laptop", and "laptop" leases Fish again
- **THEN** the first lease has ended and its run token receives HTTP 401, and the new run token works

#### Scenario: Workspace on another runner
- **WHEN** Fish is on `export-csv`, whose workspace is active on "laptop", and Fish has no live lease, and "desktop" leases Fish
- **THEN** the response is HTTP 409 with the code `workspace_elsewhere`, naming "laptop", and no lease is created

#### Scenario: One of its changes elsewhere
- **WHEN** Fish has no live lease and is on `add-tags`, which has no workspace, and on `export-csv`, which waits for people with its workspace active on "laptop", and "desktop" leases Fish
- **THEN** the response is HTTP 409 with the code `workspace_elsewhere`, naming "laptop", and no lease is created
