## MODIFIED Requirements

### Requirement: Waiting for a request
While no run is in progress, the worker SHALL take a request (spec `change-requests`, "Take a request") with the run token in each of the agent's projects that has a clone, one round every 5 seconds, and SHALL start no Claude Code process. When Goalner cannot be reached or answers with a server error, the worker SHALL say so once, wait 10 seconds and double the wait up to 60 seconds, and say when Goalner answers again. When the run token receives HTTP 401, the worker SHALL lease the agent again, at most once in 10 minutes, and SHALL end with exit status 1 and the reason when it cannot.

#### Scenario: Nothing to do
- **WHEN** Fish's worker has taken no request for an hour
- **THEN** no Claude Code process has run, and Fish is listed as online

#### Scenario: Gone
- **WHEN** Fish's worker is waiting, and its machine loses its network
- **THEN** about 15 seconds later, with the default online window, Fish is listed as offline

#### Scenario: Goalner down
- **WHEN** Goalner stops answering for two minutes while Fish's worker waits
- **THEN** the worker says once that Goalner cannot be reached, keeps trying at most every 60 seconds, and says when it answers again

#### Scenario: Lease lapsed while asleep
- **WHEN** the machine sleeps for ten minutes, so Fish's lease lapses, and then wakes
- **THEN** the worker leases Fish again and carries on

### Requirement: Run a request
Each request SHALL be one run of `claude -p` in the workspace:
- its prompt SHALL hold the request as JSON. On the first run of a session it SHALL also hold the worker's instructions for requests (requirement "One request per run"). It SHALL end with any notes: that the previous run was interrupted, that the workspace's files or the session's context were lost, or that exploring was restarted;
- it SHALL continue the session of the agent's stint (spec `agent-workspaces`, "Session of a stint") with `--resume <session id>` when a transcript of that session exists under `~/.claude/projects/`, and otherwise create it with `--session-id <session id>`. When the stint had earlier runs and no transcript exists, the "context lost" note SHALL be added, but never for a request marked as a restart (spec `change-requests`, "Restart mark on a request");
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

### Requirement: Heartbeat and stopping a run
While a run is in progress, the worker SHALL take a request in the change's project every 5 seconds:
- when the take returns the same request, the run SHALL go on;
- when it returns no request, because the request was cancelled, the agent was released or the change is blocked, the worker SHALL stop the run;
- when it returns another request, the worker SHALL stop the run and then run that request.

When the take is answered with HTTP 401, because the lease ended, the worker SHALL lease the agent again as in requirement "Waiting for a request", stop the run, and continue the request in the same session with the new run token and the "interrupted" note. When the take fails in any other way, the run SHALL go on. To stop a run, the worker SHALL interrupt it, terminate its process group if it is still running 30 seconds later, and kill the process group 10 seconds after that.

#### Scenario: Cancelled
- **WHEN** a member cancels the implement request that Fish's run is working on
- **THEN** within 5 seconds the worker stops the run and waits for the next request

#### Scenario: Released
- **WHEN** a member releases Fish from `export-csv` during a run
- **THEN** within 5 seconds the worker stops the run, and the workspace of `export-csv` stays as it is

#### Scenario: Lease lapsed during a run
- **WHEN** Goalner could not be reached for six minutes during a run, so Fish's lease lapsed, and Goalner then answers the heartbeat with HTTP 401
- **THEN** the worker leases Fish again, stops the run, and resumes the same session with the new run token and the "interrupted" note

#### Scenario: Process ignores the interrupt
- **WHEN** a stopped run is still running 30 seconds after the interrupt
- **THEN** the worker terminates its process group, and kills it 10 seconds later if it is still running

### Requirement: Full context during a run
The settings of every run SHALL hold a `PreCompact` hook for automatic compaction that runs `bin/goalner-context-full` of the worker's checkout with the run token. When Goalner answers that the agent is blocked (spec `change-requests`, "Full context"), the hook SHALL stop the compaction, and the worker's next take SHALL no longer return the run's request. The worker SHALL then stop the run (requirement "Heartbeat and stopping a run"), and run the request that the take returned instead, if any.

#### Scenario: Context fills during a step
- **WHEN** a run's context fills up while Fish works on the implement request of `export-csv`, and Fish has no other request waiting
- **THEN** `export-csv` is blocked, the compaction does not run, the worker stops the run, and the implement request stays taken by Fish

#### Scenario: Another change waits
- **WHEN** a run's context fills up while Fish works on the implement request of `export-csv`, and `add-tags`, which Fish is on, has a waiting reply request
- **THEN** within 5 seconds the worker stops the run and runs the reply request of `add-tags` in its own workspace and session, and `export-csv` stays blocked

## ADDED Requirements

### Requirement: Check-ins during the attach hook
While the attach hook runs (requirement "Attach to a workspace"), the worker SHALL take a request in the change's project every 5 seconds. When the take returns no request or another request, the worker SHALL stop the hook as it stops a run (requirement "Heartbeat and stopping a run"), and then wait or run that request. When it is answered with HTTP 401, the worker SHALL lease the agent again and let the hook go on. When the take fails in any other way, the hook SHALL go on.

#### Scenario: Slow hook
- **WHEN** the attach hook of `export-csv` runs for two minutes before Fish's run of its implement request
- **THEN** Fish is listed as online all along, and as working on `export-csv`

#### Scenario: Cancelled during the hook
- **WHEN** a member cancels the implement request of `export-csv` while its attach hook runs
- **THEN** within 5 seconds the worker stops the hook, starts no Claude Code process for the request, and waits for the next request
