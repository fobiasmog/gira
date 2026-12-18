## ADDED Requirements

### Requirement: Order of ideas
A project's ideas, its open changes in the phase Idea, SHALL have one order, shared by all its members and saved. A change that becomes an idea, created as one or moved back to Idea, SHALL come first. A change that moves out of Idea or is archived SHALL leave the order, and the others SHALL keep theirs. Each listed or opened change SHALL include its place, counted from 0, or `null` when it is not an open idea. The list of open changes SHALL stay newest first.

#### Scenario: New idea first
- **WHEN** TEST's ideas are `add-labels` at place 0 and `export-csv` at place 1, and a member creates `fix-login`
- **THEN** `fix-login` is at place 0, `add-labels` at place 1 and `export-csv` at place 2

#### Scenario: An idea leaves the order when work starts
- **WHEN** the ideas are `add-labels` at place 0, `export-csv` at place 1 and `fix-login` at place 2, and agent Fish takes the explore request of `export-csv`
- **THEN** `export-csv` is in Exploring with no place, `add-labels` is at place 0 and `fix-login` at place 1

#### Scenario: Imported change has no place
- **WHEN** agent Fish imports the OpenSpec change `dark-mode`, which TEST does not hold yet
- **THEN** TEST holds `dark-mode` in Proposed with no place, and every idea keeps its place

#### Scenario: Moved back to Idea
- **WHEN** `export-csv` is in Exploring, `add-labels` is the only idea, and a member moves `export-csv` to Idea
- **THEN** `export-csv` is at place 0 and `add-labels` at place 1

#### Scenario: Archived idea leaves the order
- **WHEN** `add-labels` is at place 0, `export-csv` at place 1 and `fix-login` at place 2, and a member archives `export-csv`
- **THEN** `add-labels` is at place 0 and `fix-login` at place 1, and `export-csv` is listed among the archived changes with no place

#### Scenario: The list stays newest first
- **WHEN** a member has moved the idea `add-labels` above the newer idea `export-csv`, and a client lists the open changes
- **THEN** the list is `export-csv` at place 1, then `add-labels` at place 0

### Requirement: Move an idea in the order
A member SHALL be able to move an idea of their project to just before, or just after, another idea of the project, naming exactly one of the two. The other ideas SHALL keep their order. Moving a change that is not an open idea, or naming a change that is not an open idea of the project, the moved change itself, both or neither, SHALL receive HTTP 422 and change nothing.

#### Scenario: Before another idea
- **WHEN** the ideas are `add-labels`, `export-csv`, `fix-login`, in that order, and a member moves `fix-login` before `export-csv`
- **THEN** the order is `add-labels`, `fix-login`, `export-csv`

#### Scenario: After another idea
- **WHEN** the ideas are `add-labels`, `export-csv`, `fix-login`, in that order, and a member moves `add-labels` after `export-csv`
- **THEN** the order is `export-csv`, `add-labels`, `fix-login`

#### Scenario: Refused move
- **WHEN** a member moves the idea `fix-login` before `old-work`, which is in Proposed, before `fix-login` itself, or both before `add-labels` and after `export-csv`
- **THEN** each request receives HTTP 422, and the order is unchanged

#### Scenario: Not an idea
- **WHEN** a member moves `old-work`, which is in Implementing, before the idea `add-labels`
- **THEN** the response is HTTP 422, and nothing changes

#### Scenario: Not a member
- **WHEN** a user who is not a member of TEST moves one of its ideas
- **THEN** the response is HTTP 404, and nothing changes

### Requirement: Moving an idea needs a session
Moving an idea in the order SHALL need a session: it SHALL NOT be opened to API tokens (spec `api-tokens`, "Endpoints available to tokens") and SHALL NOT be part of the API document, so the MCP server SHALL offer no tool for it.

#### Scenario: Token
- **WHEN** a client holding a read-write API token for TEST moves the idea `export-csv` before `add-labels`
- **THEN** the response is HTTP 403, and the order is unchanged

#### Scenario: MCP tools
- **WHEN** an agent lists the tools of the MCP server
- **THEN** no tool moves an idea in the order, and the change tools list each change with its place
