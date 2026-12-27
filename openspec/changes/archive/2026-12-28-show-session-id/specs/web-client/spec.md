## ADDED Requirements

### Requirement: Session on the change page
While the change has a workspace and its agent has a session (spec `agent-workspaces`, "Session in change responses"), the workspace panel (requirement "Workspace on the change page") SHALL show a row below its branch, state and checkpoint: "Session id" and the command `claude --resume <session id>`, with a copy control that copies that command. A change without a workspace, or whose agent has no session, SHALL show no session row.

#### Scenario: Session below the workspace
- **WHEN** a member opens the page of `export-csv`, whose workspace is active on "laptop" on the branch `export-csv`, and whose agent Fish is on it with the session id `0b7e…`
- **THEN** the workspace panel shows, below the branch, state and checkpoint, the row "Session id" with `claude --resume 0b7e…`, and copying puts `claude --resume 0b7e…` on the clipboard

#### Scenario: No workspace
- **WHEN** a member opens the page of `add-tags`, which has no workspace and whose agent Fish is on it with a session
- **THEN** the page shows no session row

#### Scenario: No session
- **WHEN** a member opens the page of `fix-login`, which has a workspace and whose agent was released, or which was archived
- **THEN** the workspace panel shows no session row

### Requirement: Note on a running session
While the change's agent has taken the change's request, the session row (requirement "Session on the change page") SHALL say that the agent's worker is running the session, and that resuming it by hand now would split the conversation.

#### Scenario: Request taken
- **WHEN** Fish has taken the implement request of `export-csv`, which has a workspace, and a member opens its page
- **THEN** the session row says that Fish's worker is running the session

#### Scenario: No request taken
- **WHEN** Fish is on `export-csv`, which has a workspace and no open request, and a member opens its page
- **THEN** the session row is shown without the note
