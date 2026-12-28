## MODIFIED Requirements

### Requirement: Tools follow the API document
The server SHALL offer one tool for each operation of the API document (spec `api-documentation`) whose success response is JSON and that the document does not mark `x-mcp: false`, and no other tool. Each tool SHALL be named by the operation's id and described by its summary and description. Each tool SHALL take the operation's path, query and body parameters as named arguments, with the document's types and required fields.

#### Scenario: Create task tool
- **WHEN** a client lists tools
- **THEN** `createTask` is listed with the required arguments `project_id` and `title`, and with `description`, `status_id` and the other body fields of the operation as optional arguments

#### Scenario: File downloads
- **WHEN** a client lists tools
- **THEN** no tool downloads a file

#### Scenario: Operations for personal tokens only
- **WHEN** a client with a read-write personal token lists tools
- **THEN** neither `createProject`, `listAgents` nor `addAgentToProject` is listed, and a call naming one of them is refused as a call of an unknown tool and changes nothing

#### Scenario: Document changes
- **WHEN** an operation is added to or removed from the API document and the server is restarted
- **THEN** the tool list gains or loses the matching tool

### Requirement: Tool calls act as the token
Each tool call SHALL make exactly one API request, authenticated by the caller's personal token or by a connection token issued for the caller's connection (spec `api-tokens`). That request SHALL be subject to every rule of spec `api-tokens`: the token's reach, its access level, the endpoints open to tokens, the rate limit and attribution to the token's owner. The MCP server SHALL reach Goalner data only through the API.

#### Scenario: Attribution
- **WHEN** a client calls `createTask` with a read-write token for GOAL owned by Alice
- **THEN** a task is created in GOAL and its creator is Alice

#### Scenario: Read-only token writes
- **WHEN** a client calls `createTask` with a read-only token for GOAL
- **THEN** the result is a tool error with the code `insufficient_scope`, and no task is created

#### Scenario: Another project of the owner
- **WHEN** a client calls `listTasks` with Alice's personal token and the id of TEST, a project Alice also belongs to
- **THEN** TEST's tasks are returned

#### Scenario: Project of others
- **WHEN** a client calls `listTasks` with Alice's personal token and the id of OPS, a project Alice does not belong to
- **THEN** the result is a tool error with the code `not_found`

#### Scenario: Rate limit
- **WHEN** a client calls a tool with a token that has already made 300 requests within the last minute
- **THEN** the result is a tool error with the code `rate_limited`, and the call has no effect

#### Scenario: Connection across projects
- **WHEN** claude.ai, connected read-write by Alice, a member of GOAL and TEST, calls `createTask` for GOAL and then for TEST
- **THEN** both tasks are created, and Alice is the creator of each
