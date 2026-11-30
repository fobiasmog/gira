## MODIFIED Requirements

### Requirement: Runner authentication
The runner endpoints SHALL be those of this spec, of spec `agent-workspaces` and of spec `run-logs` that a runner calls. They SHALL be authenticated only by a runner secret, sent in the header `Authorization: Bearer <secret>`. A runner endpoint SHALL answer a request without a valid runner secret, including one with a session or an API token, with HTTP 401 and the JSON error envelope. Every other endpoint SHALL treat a runner secret as an unknown token. A runner SHALL be able to read its own name and its owner's name. Each runner secret SHALL be able to make at most 300 requests per minute, and a runner SHALL be able to lease agents at most 60 times per hour; requests over a limit SHALL receive HTTP 429 and SHALL NOT be processed. Runner endpoints SHALL NOT be part of the API document (spec `api-documentation`), and so SHALL NOT be tools of the MCP server.

#### Scenario: Runner secret on a project endpoint
- **WHEN** a client sends a valid runner secret to read the projects list
- **THEN** the response is HTTP 401 with the code `invalid_token`

#### Scenario: Agent token on a runner endpoint
- **WHEN** a client leases an agent with a valid agent token instead of a runner secret
- **THEN** the response is HTTP 401, and no lease is created

#### Scenario: Read itself
- **WHEN** Bob's runner "laptop" reads itself
- **THEN** the response names the runner "laptop" and its owner Bob

#### Scenario: Session on the output endpoint
- **WHEN** a signed-in member sends lines for a request's output with their session instead of a runner secret
- **THEN** the response is HTTP 401, and the request's output is unchanged
