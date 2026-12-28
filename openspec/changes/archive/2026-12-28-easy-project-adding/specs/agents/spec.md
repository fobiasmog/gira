## ADDED Requirements

### Requirement: Agents through a personal token
As an exception to requirement "Who can see and handle an agent", a user SHALL be able to list the agents they can see, each with the projects they share with it, and add one of them to a project (requirement "Agents in projects") with a personal token sent straight to the API (spec `api-tokens`, "Endpoints for personal tokens only"). Every other way of handling an agent SHALL stay closed to tokens.

#### Scenario: Personal token lists and adds agents
- **WHEN** Bob, a member of GOAL and MNT, lists the agents he can see with his read-write personal token, and adds Fish of GOAL to MNT
- **THEN** Fish is listed with GOAL, and becomes a member of MNT

#### Scenario: Other handling stays closed
- **WHEN** Bob's read-write personal token edits Fish's name, removes Fish from MNT or deletes Fish
- **THEN** each request receives HTTP 403 and nothing changes

#### Scenario: Agent cannot add agents
- **WHEN** agent Fish, with a read-write token, adds agent Owl to a project
- **THEN** the response is HTTP 403 with the code `personal_token_only` and Owl does not join
