## MODIFIED Requirements

### Requirement: Agents screen
Each project SHALL have an Agents screen. It SHALL list the project's agents with their name, address, creator, number of live tokens, whether they are online or offline with their last check-in, the change each one is working on now and the changes of the project it is on (spec `change-requests`, "Check-ins"), and where each one runs: the runner, its owner and since when, or that it is not running (spec `agent-runners`, "Leases in the agent list"), and its deleted agents in a collapsed group. From it, a member SHALL be able to:
- create an agent from a name and, optionally, a model and instructions (spec `agents`, "Agent settings"), without a token or a password;
- add an agent they can see from another of their projects;
- edit an agent's name, model and instructions;
- remove an agent from the project, except from its last project;
- delete an agent, after confirming;
- restore a deleted agent;
- list an agent's tokens with issuer, access, channels, last four characters, creation time and last use;
- issue a token from a name, read-only or read-write access, its channels (API, MCP or both) and the current password;
- revoke a token, after confirming.

A new token's value SHALL be shown once, with a copy control and a warning that it will not be shown again. When the token includes MCP, the screen SHALL also show a ready-to-copy MCP client configuration with the MCP endpoint and the value, a note that a client configured with it in a working copy acts as that agent there, and a link to the MCP guide. When it includes the API, the screen SHALL link to the API documentation. After an agent is created, and on request for any active agent, the screen SHALL show the command that starts it, with a copy control: `bin/goalner-worker` and the agent's name, or its id when another agent of the project has the same name. A name that needs quoting in a shell SHALL be quoted. With it, the screen SHALL show the command that registers a clone of the project on a machine that has none yet: `bin/goalner-worker register --clone <short name>=<path>`, with a copy control.

#### Scenario: Create
- **WHEN** a member creates agent "Fish" with the model `opus`
- **THEN** Fish appears in the list as not running, no token is shown, and the screen shows how to register a clone of GOAL with `bin/goalner-worker register --clone GOAL=<path>` and how to start Fish with `bin/goalner-worker Fish`

#### Scenario: Create with MCP
- **WHEN** a member creates agent "Fish", then issues it an MCP-only token with their correct password
- **THEN** creating showed no token, and issuing shows the token's value once with a copy control, a warning and an MCP client configuration containing it

#### Scenario: Agent states
- **WHEN** Fish checked in 5 seconds ago, is on `export-csv` and `add-tags`, and is working on `add-tags`, and Owl last checked in two hours ago
- **THEN** the list shows Fish as online and working on `add-tags`, with `export-csv` and `add-tags` as the changes it is on, and Owl as offline with its last check-in

#### Scenario: Waiting for people
- **WHEN** Fish checked in 5 seconds ago, and is on `export-csv`, which waits for people, with no request in progress
- **THEN** the list shows Fish as online and free, with `export-csv` as the change it is on

#### Scenario: Start command
- **WHEN** a member chooses the start command of agent "Code Reviewer"
- **THEN** the screen shows `bin/goalner-worker 'Code Reviewer'` with a copy control

#### Scenario: Where an agent runs
- **WHEN** Fish has a live lease of Bob's runner "laptop", started at 14:05
- **THEN** the list shows that Fish runs on "laptop" of Bob since 14:05

#### Scenario: Wrong password
- **WHEN** a member submits the token form with a wrong current password
- **THEN** the error is shown under the password field and the other fields keep their values

#### Scenario: Only project
- **WHEN** a member opens the actions of an agent that belongs to no other non-archived project
- **THEN** removing it from the project is not offered, and deleting it is

#### Scenario: Restore
- **WHEN** a member restores a deleted agent from the deleted group
- **THEN** the agent moves to the list of agents, with no tokens

## ADDED Requirements

### Requirement: Agents screen refreshes itself
While the Agents screen is shown and its browser tab is visible, it SHALL reload the project's agents every 10 seconds, without a loading indicator. A reload SHALL NOT close an open dialog or form, or change what is typed in it. A reload that fails SHALL show no error and SHALL leave the list as it was.

#### Scenario: Worker stops
- **WHEN** a member has the Agents screen open, and Fish's worker is stopped with Ctrl-C
- **THEN** within 10 seconds the list shows Fish as offline, without a page reload

#### Scenario: Editing
- **WHEN** a member is typing Fish's instructions in the edit form while the list reloads
- **THEN** the form stays open with what they typed

#### Scenario: Hidden tab
- **WHEN** the browser tab with the Agents screen is hidden
- **THEN** the screen does not reload the agents until the tab is visible again
