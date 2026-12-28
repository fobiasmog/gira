# Spec Delta

## MODIFIED Requirements

### Requirement: Merge endpoints of runners
The endpoints by which a runner takes a merge and finishes it (spec `change-merges`, "Take a merge" and "Outcome of a merge") SHALL be runner endpoints too. Every rule of requirement "Runner authentication" SHALL apply to them. A runner SHALL need no lease of an agent to call them, since a merge needs no agent and its change may have none.

#### Scenario: Without a lease
- **WHEN** "laptop" holds no lease, and takes a merge with its secret
- **THEN** it gets the next merge of its workspaces' changes

#### Scenario: Session or agent token
- **WHEN** a client takes a merge with a member's session or an agent's token instead of a runner secret
- **THEN** the response is HTTP 401, and no merge is taken

#### Scenario: Revoked runner
- **WHEN** "laptop" was revoked, and takes a merge with its old secret
- **THEN** the response is HTTP 401
