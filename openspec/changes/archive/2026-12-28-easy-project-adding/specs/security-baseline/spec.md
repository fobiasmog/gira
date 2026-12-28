## MODIFIED Requirements

### Requirement: Deny by default
Every endpoint other than the landing page, authentication flows, invitation landing, health check, and the OAuth metadata, registration, token and revocation endpoints (spec `mcp-authorization`) SHALL require a signed-in user, a valid API token where spec `api-tokens` allows one, or a valid runner secret on the runner endpoints (spec `agent-runners`, "Runner authentication"). The internal token exchange SHALL require the MCP server's service key instead. API requests with neither SHALL receive HTTP 401 with a JSON error, not a redirect. Every record lookup SHALL be scoped to records the current user, narrowed by the API token if any, may access, or, for a runner, to its own leases and workspaces and the agents its owner can see, and every record id supplied by a client SHALL be checked against that scope before use.

#### Scenario: Signed-out API call
- **WHEN** a request without a session or API token calls an API endpoint
- **THEN** the response is HTTP 401 with a JSON error body

#### Scenario: Foreign id in a payload
- **WHEN** a client submits an id of a record from a project the user does not belong to as any field of a request
- **THEN** the request is rejected and nothing is changed

#### Scenario: Foreign id with a token
- **WHEN** a client using a personal API token submits, in a request about GOAL, the id of a record from TEST, another project its owner belongs to, where the field takes a record of GOAL
- **THEN** the request is rejected and nothing is changed

#### Scenario: Token endpoint without a session
- **WHEN** an MCP client without a session or CSRF token exchanges a valid authorization code at the token endpoint
- **THEN** it receives its tokens

#### Scenario: Internal exchange without the service key
- **WHEN** a request to the internal token exchange carries a valid connection access token but no service key, even with a signed-in session
- **THEN** the response is HTTP 401 and no token is issued

#### Scenario: Runner reaching for another runner's workspace
- **WHEN** a runner reports a checkpoint for a workspace that another runner of the same owner recorded
- **THEN** the response is HTTP 404 and nothing changes
