# Spec Delta

## MODIFIED Requirements

### Requirement: Run a request
Each request SHALL be one run of `claude -p` in the workspace:
- its prompt SHALL hold the request as JSON. On the first run of a session it SHALL also hold the worker's instructions for requests (requirement "One request per run"). It SHALL end with any notes: that the previous run was interrupted, that the workspace's files or the session's context were lost, or that exploring was restarted;
- it SHALL continue the session of the agent's stint (spec `agent-workspaces`, "Session of a stint") with `--resume <session id>` when a transcript of that session exists under `~/.claude/projects/`, and otherwise create it with `--session-id <session id>`. When the stint had earlier runs and no transcript exists, the "context lost" note SHALL be added, but never for a request marked as a restart (spec `change-requests`, "Restart mark on a request") or for an implement request, which starts a new session by design (requirement "Implement in a new conversation");
- when it creates the session for a request marked as a restart, the "restarted" note SHALL be added. It SHALL say that a person edited the idea and exploring started over in a new conversation, that the change's thread and history before the restart concern the earlier idea, and that files of the abandoned attempt may still be in the workspace and should be kept only where they fit the new idea;
- it SHALL get, on every run, the MCP configuration `.claude/goalner-worker.mcp.json` and the settings `.claude/goalner-worker.settings.json` of the worker's own checkout with `--strict-mcp-config`, and the agent's model and instructions when they are set;
- its environment SHALL be the worker's, with `GOALNER_TOKEN` set to the run token, `GOALNER_URL` and `GOALNER_MCP_URL` to the runner's Goalner, `GOALNER_WORKER_HOME` to the worker's checkout, and `GOALNER_TEST_DB_SUFFIX` to `c` followed by the change's id.

The worker SHALL save each run's full output under `log/agents/<agent id>/<request id>.jsonl` in its checkout. It SHALL show in the terminal a line with the time for each of its own events, the run's text, the lines of each tool call (requirement "Tool call lines"), and the run's duration and cost at its end.

#### Scenario: First run of a stint
- **WHEN** Fish's worker runs the explore request of `export-csv`, and no transcript of the stint's session exists
- **THEN** `claude -p` is started in the workspace with `--session-id` and the stint's session id, and its prompt holds the worker's instructions and the request

#### Scenario: Later run of the stint
- **WHEN** Fish's worker runs the reply request of `export-csv`, and the transcript of the stint's session exists
- **THEN** `claude -p` is started with `--resume` and the same session id, and with the same MCP configuration and settings as the first run

#### Scenario: No runner secret in the run
- **WHEN** a run starts
- **THEN** its environment holds the run token as `GOALNER_TOKEN` and no runner secret

#### Scenario: Model
- **WHEN** Fish's model is `opus`
- **THEN** every run of Fish's worker is started with `--model opus`

#### Scenario: Restarted exploring
- **WHEN** Fish's worker runs the explore request of `export-csv` that a restart created, after earlier requests of `export-csv` ran in Fish's previous session
- **THEN** `claude -p` is started with `--session-id` and the new session id, and its prompt holds the worker's instructions, the request and the "restarted" note, and not the "context lost" note

#### Scenario: Restart during a run
- **WHEN** a member changes the idea of `export-csv` while Fish's run works on its explore request
- **THEN** within 5 seconds the worker stops the run and starts the restarted explore request in the new session

#### Scenario: Restarted request continued
- **WHEN** the worker was stopped during the first run of a restarted explore request, after its transcript was written, and starts again for Fish
- **THEN** the worker continues the session with `--resume` and the "interrupted" note, and without the "restarted" note

## ADDED Requirements

### Requirement: Implement in a new conversation
The first run of an implement request SHALL create the new session that its take gave (spec `agent-workspaces`, "Session of a stint"), so that it holds nothing of the conversation before. Its prompt SHALL begin with `/openspec-apply-change <change name>`, followed by the worker's instructions and the request. A run that continues the request SHALL resume that session, and its prompt SHALL NOT hold the command again.

#### Scenario: Implement after exploring
- **WHEN** Fish's worker ran the explore request of `export-csv`, and then runs its implement request
- **THEN** `claude -p` is started with `--session-id` and the new session id, its prompt begins with `/openspec-apply-change export-csv` and holds the worker's instructions and the request, and it holds no "context lost" note

#### Scenario: Agent's own instructions
- **WHEN** Fish has the instructions "Keep commits small.", and its worker runs the implement request of `export-csv`
- **THEN** the run gets those instructions in its system prompt, as every other run does

#### Scenario: Interrupted implementing
- **WHEN** the worker was stopped during the run of the implement request of `export-csv`, after its transcript was written, and starts again for Fish
- **THEN** the worker continues the implement request's session with `--resume` and the "interrupted" note, and the prompt does not hold `/openspec-apply-change`

#### Scenario: Other steps
- **WHEN** Fish's worker runs the explore, propose, reply or archive request of `export-csv`
- **THEN** its prompt does not begin with `/openspec-apply-change`

#### Scenario: Reply after implementing
- **WHEN** Fish's worker ran the implement request of `export-csv`, and then runs its reply request
- **THEN** `claude -p` is started with `--resume` and the session id of the implement request
