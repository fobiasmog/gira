## ADDED Requirements

### Requirement: Restart exploring
When a person changes the idea of an open change in Exploring (spec `changes`, "Idea of a change"), Goalner SHALL restart exploring in one step: it SHALL cancel the change's open request, of any kind and whether waiting or taken, as cancelled by that person, record the restart in the change's history, and create a waiting explore request asked for by that person. The change SHALL stay in Exploring.

#### Scenario: Restart during exploring
- **WHEN** agent Fish has taken the explore request of `export-csv`, and a member changes its idea
- **THEN** the explore request is cancelled by the member, `export-csv` has a waiting explore request asked for by the member, and `export-csv` is still in Exploring

#### Scenario: Restart while the proposal is written
- **WHEN** Fish has taken the propose request of `export-csv`, which is still in Exploring, and a member changes its idea
- **THEN** the propose request is cancelled by the member, and `export-csv` has a waiting explore request

#### Scenario: Waiting step replaced
- **WHEN** a member asked for a propose request on `export-csv`, which nobody has taken yet, and a member changes its idea
- **THEN** the propose request is cancelled, and `export-csv` has a waiting explore request

#### Scenario: After the agent's questions
- **WHEN** Fish finished the explore request of `export-csv` with questions, `export-csv` has no open request, and a member changes its idea
- **THEN** `export-csv` has a waiting explore request asked for by the member

#### Scenario: No agent on the change
- **WHEN** `export-csv` is in Exploring with no agent and no open request, and a member changes its idea, and then agent Heron, free, takes a request
- **THEN** Heron gets the explore request of `export-csv`

### Requirement: Agent kept across a restart
When an agent is on the change, a restart of exploring SHALL keep that agent on the change and begin a new stint for it, with a new session (spec `agent-workspaces`, "Session of a stint"). A restart SHALL end the change's block, if it has one (requirement "Full context"). The new explore request SHALL stay the agent's: no other agent's take SHALL return it.

#### Scenario: Same agent, new session
- **WHEN** Fish has taken the explore request of `export-csv` in a session, a member changes its idea, and Fish takes a request
- **THEN** Fish gets the new explore request of `export-csv`, which names a session other than the one before, and Fish is still on `export-csv`

#### Scenario: Kept for the agent
- **WHEN** Fish is on `export-csv`, a member changes its idea, and agent Heron, free, takes a request before Fish does
- **THEN** Heron gets no request, and the explore request of `export-csv` stays waiting for Fish

#### Scenario: Restart of a blocked change
- **WHEN** `export-csv` is in Exploring and blocked with its explore request taken by Fish, and a member changes its idea, and Fish takes a request
- **THEN** `export-csv` is no longer blocked, its earlier explore request is cancelled, and Fish gets the new explore request

### Requirement: Restart mark on a request
An explore request created by a restart of exploring SHALL be marked as a restart, and every other request SHALL NOT be. A taken request (requirement "Take a request") and the request named in a lease (spec `agent-runners`, "Lease an agent") SHALL include this mark.

#### Scenario: Marked on take
- **WHEN** a member changes the idea of `export-csv` while Fish's explore request on it is taken, and Fish takes a request
- **THEN** the returned explore request is marked as a restart

#### Scenario: Marked in a lease
- **WHEN** Fish took the explore request that a restart of `export-csv` created, and Fish's runner leases Fish again before the request is finished
- **THEN** the lease names that request, marked as a restart

#### Scenario: Asked for as usual
- **WHEN** a member asks for an explore request on `add-tags`, which is in Idea, and Fish takes it
- **THEN** the returned request is not marked as a restart

## MODIFIED Requirements

### Requirement: Full context
An agent SHALL be able to report that its context is full. When the agent is on an open change of the project, Goalner SHALL block the change, record the block in the change's history (spec `changes`, "Change history"), and answer that the agent is blocked; the change's taken request SHALL stay taken. Otherwise Goalner SHALL answer that the agent is not blocked and change nothing. A blocked change SHALL give its agent no request (requirement "Take a request") until a member releases the agent (requirement "Release an agent"), a person restarts exploring on it (requirement "Restart exploring"), or the change is archived. Only agents SHALL report a full context; a person's report SHALL be refused with HTTP 403.

#### Scenario: Full during a step
- **WHEN** Fish is on `export-csv` with its implement request taken, and Fish reports that its context is full
- **THEN** the answer says Fish is blocked, `export-csv` is blocked and waiting for people, its history lists the block, and its implement request is still taken by Fish

#### Scenario: Full while free
- **WHEN** Heron is on no change and reports that its context is full
- **THEN** the answer says Heron is not blocked, and nothing changes

#### Scenario: Release after a block
- **WHEN** `export-csv` is blocked with Fish on it, a member releases Fish and asks for an implement request, and agent Heron, free, takes a request
- **THEN** Heron gets the implement request and is on `export-csv`, which is no longer blocked

#### Scenario: Restart after a block
- **WHEN** `export-csv` is in Exploring and blocked with Fish on it, and a member changes its idea
- **THEN** `export-csv` is no longer blocked, and Fish's next take returns its new explore request
