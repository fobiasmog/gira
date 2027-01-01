# change-effort Specification

## Purpose

Lets people choose how much effort agents spend on a change, from low to max or left to the model's default, and apply a new choice to a step that is already running.

## Requirements

### Requirement: Effort of a change
Each change SHALL have an effort: `low`, `medium`, `high`, `xhigh`, `max`, or none, which is called Auto and leaves the effort to the agent's tool. A new change SHALL have Auto unless another effort is given when it is created. Change lists and opening a change SHALL include the effort, `null` for Auto.

#### Scenario: Default
- **WHEN** a member creates `export-csv` without giving an effort
- **THEN** its effort is `null`

#### Scenario: Given at creation
- **WHEN** a member creates `add-tags` with the effort `high`
- **THEN** the response is HTTP 201, and `add-tags` has the effort `high`

#### Scenario: Created by an import
- **WHEN** an import creates the change `fix-login`
- **THEN** its effort is `null`

### Requirement: Change the effort
A person who is a member of the project SHALL be able to change the effort of an open change in any phase, with a session or their own read-write API token, whether or not a step is running. Any other value than the five levels and `null` SHALL be refused with HTTP 422 and a validation error on the effort. An archived change SHALL keep its effort.

#### Scenario: Set
- **WHEN** a member sets the effort of `export-csv`, which is in Proposed, to `xhigh`
- **THEN** `export-csv` has the effort `xhigh`, and its phase, agent and requests are unchanged

#### Scenario: Back to Auto
- **WHEN** a member sets the effort of `export-csv` to `null`
- **THEN** `export-csv` has Auto

#### Scenario: Unknown level
- **WHEN** a member sets the effort of `export-csv` to `extreme`
- **THEN** the response is HTTP 422 with a validation error on the effort, and the effort is unchanged

#### Scenario: Archived change
- **WHEN** a member sets the effort of the archived change `fix-login`
- **THEN** the response is HTTP 422, and the effort is unchanged

#### Scenario: Together with a restart of exploring
- **WHEN** a member sends a new idea and a new effort for `export-csv`, which is in Exploring, in one update
- **THEN** the response is HTTP 422 with a validation error on the idea, and the idea, the effort and the requests are unchanged

### Requirement: Agents do not change the effort
An agent (spec `agents`) SHALL NOT change the effort of a change, nor create a change with an effort other than Auto: its attempt SHALL be refused with HTTP 422 and a validation error on the effort, and SHALL change nothing. Sending the effort that the change already has SHALL be no change.

#### Scenario: Agent raises the effort
- **WHEN** agent Fish sets the effort of `export-csv` to `max` with its token
- **THEN** the response is HTTP 422 with a validation error on the effort, and the effort is unchanged

#### Scenario: Agent creates a change with an effort
- **WHEN** agent Fish creates the change `fix-login` with the effort `high`
- **THEN** the response is HTTP 422, and no change is created

#### Scenario: Same effort
- **WHEN** agent Fish moves `export-csv`, whose effort is `high`, to Exploring and sends the effort `high` along
- **THEN** `export-csv` is in Exploring with the effort `high`

### Requirement: Effort of a step
When an agent takes a waiting request (spec `change-requests`, "Take a request"), the request SHALL get the effort its change has then, and SHALL keep it until it ends or a person restarts the step with another (requirement "Restart a step with the change's effort"). Requests in responses SHALL include their effort, `null` for Auto and while the request waits.

#### Scenario: Taken
- **WHEN** Fish takes the explore request of `export-csv`, whose effort is `high`
- **THEN** the returned request has the effort `high`

#### Scenario: Changed during a step
- **WHEN** a member sets the effort of `export-csv` to `low` while Fish works on its explore request with the effort `high`, and Fish takes a request again
- **THEN** Fish gets the same request with the effort `high`

#### Scenario: Next step
- **WHEN** Fish then finishes that request, and takes the propose request of `export-csv`
- **THEN** the propose request has the effort `low`

### Requirement: Restart a step with the change's effort
A member SHALL be able to restart the taken request of an open change that is not blocked. The request SHALL then have the change's effort, and SHALL stay the same request, taken by the same agent, with the same session and workspace. When it already has that effort, nothing SHALL change. Any other request SHALL be refused with HTTP 422. API tokens SHALL be refused with HTTP 403.

#### Scenario: Restart
- **WHEN** Fish works on the implement request of `export-csv` with Auto, and a member sets the effort to `max` and restarts the step
- **THEN** the same request is still taken by Fish, in the same session, and has the effort `max`

#### Scenario: Same effort
- **WHEN** a member restarts a step whose effort is already that of its change
- **THEN** the response is HTTP 200 and nothing changes

#### Scenario: Waiting request
- **WHEN** a member restarts a request that no agent has taken
- **THEN** the response is HTTP 422, and the request is unchanged

#### Scenario: Blocked change
- **WHEN** a member restarts the taken request of `export-csv`, which is blocked because Fish's context is full
- **THEN** the response is HTTP 422, and the request is unchanged

#### Scenario: Agent's token
- **WHEN** agent Fish restarts its own request with its token
- **THEN** the response is HTTP 403, and the request is unchanged

### Requirement: Effort kept by a reset
Resetting a change (spec `change-reset`) SHALL keep its effort.

#### Scenario: Reset
- **WHEN** a member resets `export-csv`, whose effort is `high`
- **THEN** `export-csv` is in Idea with the effort `high`
