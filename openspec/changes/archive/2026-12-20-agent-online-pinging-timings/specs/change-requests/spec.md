## MODIFIED Requirements

### Requirement: Check-ins
Every take (requirement "Take a request") SHALL record its time as the agent's last check-in in that project, whether it returns a request or not. An agent SHALL be online in a project while its last check-in there is younger than the online window, and offline otherwise, including when it has never checked in. The online window SHALL be 15 seconds unless the server is configured with another number of seconds. The project's list of agents (spec `agents`) SHALL include, for each agent, its last check-in, whether it is online, the open changes of the project that it is on, and the change of its request in progress (requirement "Request in progress"), if any. That change SHALL be named only when the member belongs to its project.

#### Scenario: Online
- **WHEN** Fish took a request of TEST 5 seconds ago and got none, and a member lists TEST's agents
- **THEN** Fish is listed as online, with that check-in time, no change and no request in progress

#### Scenario: Offline
- **WHEN** Owl's last take in TEST was two hours ago, and a member lists TEST's agents
- **THEN** Owl is listed as offline, with that check-in time

#### Scenario: Default window
- **WHEN** Fish's last take in TEST was 20 seconds ago, with the default online window, and a member lists TEST's agents
- **THEN** Fish is listed as offline, with that check-in time

#### Scenario: Configured window
- **WHEN** the server is configured with an online window of 10 minutes, Fish's last take in TEST was 5 minutes ago, and a member lists TEST's agents
- **THEN** Fish is listed as online

#### Scenario: On a change
- **WHEN** Fish is on `export-csv`, and a member lists TEST's agents
- **THEN** Fish is listed with `export-csv` as the change it is on

#### Scenario: On changes
- **WHEN** Fish is on `export-csv` and on `add-tags`, has taken the implement request of `add-tags`, and a member lists TEST's agents
- **THEN** Fish is listed with `export-csv` and `add-tags` as the changes it is on, and with `add-tags` as the change of its request in progress

#### Scenario: Working in a project the member does not share
- **WHEN** Fish is on `export-csv` of TEST and has taken a request of `sync-docs` in OPS, and Carol, a member of TEST and not of OPS, lists TEST's agents
- **THEN** Fish is listed with `export-csv` as the change it is on, and with a request in progress on a change that is not named

## ADDED Requirements

### Requirement: Offline after a release
When a runner releases an agent's live lease (spec `agent-runners`, "Renewing and ending a lease"), the agent SHALL be offline in every project from then until its next check-in there, and its last check-in SHALL stay as it was. Releasing a lease that has already ended, and every other end of a lease, SHALL NOT change whether the agent is online.

#### Scenario: Ctrl-C
- **WHEN** Fish took a request of TEST 2 seconds ago, then a user presses Ctrl-C in Fish's worker, which releases its lease, and a member lists TEST's agents
- **THEN** Fish is listed as offline, with that check-in time

#### Scenario: Started again
- **WHEN** Fish's runner released its lease, and Fish's worker then starts again, leases Fish and takes a request of TEST
- **THEN** Fish is listed in TEST as online

#### Scenario: Every project
- **WHEN** Fish is a member of TEST and OPS, checked in to both 2 seconds ago, and its runner releases its lease
- **THEN** Fish is listed as offline in TEST and in OPS

#### Scenario: Lease already ended
- **WHEN** Fish's lease of the runner "laptop" ended when "laptop" leased Fish again, Fish took a request of TEST with the new lease, and "laptop" then releases the ended lease
- **THEN** Fish is listed in TEST as online
