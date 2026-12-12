## MODIFIED Requirements

### Requirement: Session of a stint
When an agent comes onto a change (spec `change-requests`, "Agent of a change"), Goalner SHALL give that stint a new session id, a random version 4 UUID, before it returns the request. The session id SHALL stay the same for every request of the stint, and SHALL end with the stint, when the agent is released or the change is archived. A restart of exploring (spec `change-requests`, "Restart exploring") SHALL end the stint of the agent on the change and begin a new stint for the same agent, from the time of the restart, with a new session id. The next stint on the change SHALL get a new session id. An agent that is on a change without a session id SHALL get one on its next take or lease.

#### Scenario: First take
- **WHEN** Fish takes the explore request of `export-csv`, which has no agent
- **THEN** the returned request names a session id for Fish's stint on `export-csv`

#### Scenario: Later request of the stint
- **WHEN** Fish, still on `export-csv`, later takes its reply request
- **THEN** the returned request names the same session id

#### Scenario: New stint
- **WHEN** a member releases Fish from `export-csv`, and Heron takes its next request
- **THEN** the returned request names a session id other than Fish's

#### Scenario: Restart
- **WHEN** Fish is on `export-csv` since 14:05, a member changes its idea at 14:30, and Fish takes the new explore request
- **THEN** the returned request names a session id other than the one Fish had before, and Fish is on `export-csv` since 14:30
