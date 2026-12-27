## ADDED Requirements

### Requirement: Session in change responses
Change lists and opening a change (spec `changes`) SHALL name, in the change's agent (spec `change-requests`, "Open request and agent of a change"), the session id of the agent's stint on the change (requirement "Session of a stint"). The session id SHALL be `null` while the agent is only picked, or is on the change without a session yet. A change with no agent, archived ones included, names no session.

#### Scenario: Agent on the change
- **WHEN** Fish is on `export-csv` with the session id `0b7e…`, and a member or an API token opens `export-csv`
- **THEN** its agent is Fish, on the change, with the session id `0b7e…`

#### Scenario: Picked agent
- **WHEN** a member opens `add-tags`, which has Fish picked
- **THEN** its agent is Fish, not yet on the change, with the session id `null`

#### Scenario: After a release
- **WHEN** a member releases Fish from `export-csv`, and opens `export-csv` again
- **THEN** its agent is `null`, and no session id is named
