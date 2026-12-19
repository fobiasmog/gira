## ADDED Requirements

### Requirement: Missing clone on the changes screen
While open changes of the project are missing a clone (spec `change-requests`, "Agent without a clone"), the changes screen SHALL show a notice at its top. It SHALL name each such change, its agent and the runner, and show `bin/goalner-worker register --clone <short name>=<path>` with a copy control. It SHALL say to start the agent's worker again after registering, or to release or pick another agent. The notice SHALL follow the screen's reloads.

#### Scenario: Stuck change
- **WHEN** `sync-docs` of OPS has Fish on it, Fish runs on "laptop", whose lease named no clone of OPS, and a member opens the changes screen of OPS
- **THEN** the screen starts with a notice naming `sync-docs`, Fish and "laptop", with `bin/goalner-worker register --clone OPS=<path>` and a copy control

#### Scenario: Fixed meanwhile
- **WHEN** a member has the changes screen of OPS open with that notice, and Fish's worker is started again on "laptop" after a clone of OPS was registered
- **THEN** without reloading the page, the notice goes away

#### Scenario: Nothing missing
- **WHEN** no open change of TEST is missing a clone, and a member opens the changes screen of TEST
- **THEN** no notice is shown

### Requirement: Project marked for a missing clone
While the open project has changes missing a clone, the project switcher SHALL carry a "!" mark at the top-right corner of its icon, in the full sidebar and in the rail. Its menu SHALL carry the mark beside each project that has such changes. The mark SHALL have an accessible name saying that changes cannot run, and SHALL NOT rely on colour alone. While the page is visible, the client SHALL reload the user's projects at least every 60 seconds.

#### Scenario: Open project
- **WHEN** a member has OPS open, and `sync-docs` of OPS is missing a clone
- **THEN** the project switcher carries the "!" mark, and its accessible name says that changes of OPS cannot run

#### Scenario: Another project
- **WHEN** a member has TEST open, `sync-docs` of OPS is missing a clone, and the member opens the project switcher
- **THEN** the switcher itself carries no mark, and its menu marks OPS and not TEST

#### Scenario: Collapsed sidebar
- **WHEN** the sidebar is collapsed while OPS is open with a change missing a clone
- **THEN** the project's initial in the rail carries the "!" mark

#### Scenario: Mark goes away
- **WHEN** the change stops missing a clone while a member has OPS open
- **THEN** within 60 seconds, without reloading the page, the mark goes away

## MODIFIED Requirements

### Requirement: New change dialog
The "New change" action, on the board and on the changes screen, SHALL open a dialog that asks for the change's name, optionally its idea in a Markdown text field, and its agent (spec `change-requests`, "Agent of a change"). The agent field SHALL offer "Any free agent", which is the default, and each of the project's agents with its state: free, working on which change, or offline. As the member types the name, the dialog SHALL turn capital letters into lowercase and spaces into hyphens, and it SHALL show the allowed format. A validation error from the server SHALL be shown next to its field. After a change is created from the board, the board SHALL show that change.

#### Scenario: Typing a name
- **WHEN** a member types "Export CSV" into the name field
- **THEN** the field holds `export-csv`

#### Scenario: With an idea
- **WHEN** a member creates `export-csv` with the idea "People want a project's tasks as CSV."
- **THEN** the change's page shows that idea

#### Scenario: Pick an agent
- **WHEN** a member opens the dialog while Fish is working on `export-csv`, Heron is free and Owl is offline, and creates `add-tags` with Fish
- **THEN** the agent field listed Fish as working on `export-csv`, Heron as free and Owl as offline, and the page of `add-tags` says that Fish will take it

#### Scenario: Name taken
- **WHEN** a member submits the name `add-labels` while an open change has that name
- **THEN** the dialog stays open and shows the server's error next to the name field

#### Scenario: From the board
- **WHEN** a member creates the change `fix-login` from the board's "New change" action
- **THEN** the dialog closes and the board shows the tab `fix-login`

#### Scenario: Agent waiting for people
- **WHEN** a member opens the dialog while Fish is online and on `export-csv`, which waits for people, and has no request in progress
- **THEN** the agent field lists Fish as free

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
- **WHEN** Fish checked in a minute ago, is on `export-csv` and `add-tags`, and is working on `add-tags`, and Owl last checked in two hours ago
- **THEN** the list shows Fish as online and working on `add-tags`, with `export-csv` and `add-tags` as the changes it is on, and Owl as offline with its last check-in

#### Scenario: Waiting for people
- **WHEN** Fish checked in a minute ago, and is on `export-csv`, which waits for people, with no request in progress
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

### Requirement: Requests on the change page
On the page of an open change (requirement "Change page"), the client SHALL show:
- when the change has no open request (spec `change-requests`), a button beside the line of the request and agent, at the top of the page, that asks for the step that fits its phase: "Start exploring" in Idea, "Write the proposal" in Exploring, "Implement" in Proposed, "Continue implementing" in Implementing, and "Archive and sync specs" in Done. Text in the comment field SHALL go with the request as its comment, which the button SHALL say while the field holds text, and the field SHALL then be emptied;
- the change's request and agent in one line, at the start of that block. While no agent is on the change, the line SHALL be the agent menu followed by "will take it": the menu offers "Any free agent" and the project's agents with their states (free, working on which change, or offline), and shows the picked agent, or "Any free agent" when none is picked. While an agent is on the change, the line SHALL say who is working on its taken request and since when; that the agent's context is full and the change is blocked, for a blocked change (spec `change-requests`, "Full context"); that its waiting request is queued for the agent, saying when the agent is offline, or which other change the agent is working on; or, with no open request, that the agent is on the change;
- a "Cancel request" action while there is an open request. When that request is a reply request that is waiting, the button for the phase's step SHALL be shown as well;
- a "Release" action, naming the agent, while an agent is on the change;
- beside the comment field, while a comment would create a reply request, a note that posting asks the change's agent, or an agent, to reply.

While the change has an open request and the page is visible, the client SHALL reload the change and its thread at least every 15 seconds, so that the request's state, the agent's comments and the phase are shown without reloading the page. In the thread, each request asked for, taken, finished or cancelled, each release and each block SHALL appear as a history line naming who did it and which step or which agent. The page of an archived change SHALL offer no request or agent actions.

#### Scenario: Start exploring
- **WHEN** a member opens the page of `export-csv`, which is in Idea with no agent and no open request, and chooses "Start exploring"
- **THEN** the page says that any free agent will take it, offers "Cancel request", and no longer offers "Start exploring"

#### Scenario: Button for the phase
- **WHEN** a member opens the page of `export-csv`, which is in Proposed with no open request
- **THEN** the page offers "Implement"

#### Scenario: Comment with the step
- **WHEN** a member types "Start with the API." into the comment field of `export-csv` and chooses "Implement"
- **THEN** the comment is shown in the thread, the field is empty, and the page shows the implement request as open

#### Scenario: Queued for a busy agent
- **WHEN** a member chooses "Start exploring" on `add-tags`, which has agent Fish picked while Fish is working on `export-csv`
- **THEN** the page says that Fish, working on `export-csv`, will take it, and offers "Cancel request"

#### Scenario: Queued while the agent works elsewhere
- **WHEN** Fish is on `export-csv` and on `add-tags`, is working on the implement request of `add-tags`, and a member's comment on `export-csv` created a reply request
- **THEN** the page of `export-csv` says that the reply request is queued for Fish, who is working on `add-tags`

#### Scenario: Taken request
- **WHEN** agent Fish took the implement request of `export-csv` at 14:05
- **THEN** the page says that Fish has been working on it since 14:05, and offers "Cancel request" and "Release Fish"

#### Scenario: Blocked
- **WHEN** Fish's context filled up while it was implementing `export-csv`, and a member opens the board and then the page of `export-csv`
- **THEN** the tab `export-csv` shows the waiting marker, and the page says that Fish's context is full and the change is blocked, and offers "Release Fish"

#### Scenario: Agent picks it up
- **WHEN** a member has the page of `export-csv` open with its explore request waiting, and Fish takes the request and later finishes it with questions
- **THEN** without reloading, the page shows that Fish is working on it, and later shows Fish's questions in the thread and no open request

#### Scenario: Cancel
- **WHEN** a member chooses "Cancel request" while the explore request of `export-csv` is waiting
- **THEN** the page shows no open request and offers "Start exploring" again

#### Scenario: Pick another agent
- **WHEN** a member chooses Heron in the agent menu of `add-tags`, which has Fish picked
- **THEN** the page says that Heron will take it

#### Scenario: Release
- **WHEN** Fish is on `export-csv` and a member chooses "Release Fish"
- **THEN** the page shows no agent and offers the agent menu, and the thread shows a line saying that the member released Fish

#### Scenario: Reply note
- **WHEN** a member opens the page of `export-csv`, which is in Exploring with Fish on it and no open request
- **THEN** a note beside the comment field says that posting asks Fish to reply

#### Scenario: Request lines in the thread
- **WHEN** a member asked for an explore request on `export-csv` and Fish took it and finished it with questions
- **THEN** the thread shows the member asking for exploring, Fish taking it and finishing it, followed by Fish's questions

#### Scenario: Archived change
- **WHEN** a member opens the page of the archived change `fix-login`
- **THEN** no request button, "Cancel request", "Release" or agent menu is offered
