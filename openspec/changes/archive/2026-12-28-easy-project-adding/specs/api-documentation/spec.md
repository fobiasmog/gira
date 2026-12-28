## ADDED Requirements

### Requirement: Operations for personal tokens only
Each operation of the document open only to personal tokens sent straight to the API (spec `api-tokens`, "Endpoints for personal tokens only") SHALL be marked `x-mcp: false`, and its description SHALL say who may call it. No other operation SHALL be marked so. The verification command (requirement "The document matches the API") SHALL also exit with a non-zero status, naming the operation, when the mark and the action disagree.

#### Scenario: Personal-token operations
- **WHEN** a reader looks up creating a project, listing agents or adding an agent to a project
- **THEN** the document describes `createProject`, `listAgents` and `addAgentToProject`, each marked `x-mcp: false`, with its `personal_token_only` 403 response, and says that only a person's own API token sent straight to the API may call it

#### Scenario: Personal-token action without the mark
- **WHEN** a change opens an action to personal tokens only and documents it without `x-mcp: false`, and the verification command runs
- **THEN** the command exits with a non-zero status, naming the operation and the missing mark

#### Scenario: Mark on an operation open to every token
- **WHEN** `x-mcp: false` is added to `createTask`, and the verification command runs
- **THEN** the command exits with a non-zero status, naming `createTask`
