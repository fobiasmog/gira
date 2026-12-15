## MODIFIED Requirements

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
- **THEN** within 30 seconds the worker stops the run and starts the restarted explore request in the new session

#### Scenario: Restarted request continued
- **WHEN** the worker was stopped during the first run of a restarted explore request, after its transcript was written, and starts again for Fish
- **THEN** the worker continues the session with `--resume` and the "interrupted" note, and without the "restarted" note

### Requirement: Send the output to Goalner
The worker SHALL send to Goalner each line it prints in its terminal while it works on a request, as the output of that request (spec `run-logs`, "Send output"): its own events with their times, the output of the attach hook, the run's text, the lines of each tool call, each marked with the call it shows, and the run's duration and cost. The lines SHALL be sent exactly as printed. Besides them, the worker SHALL send only the results of tool calls (requirement "Send tool results"), which its terminal does not show. The worker works on a request from taking it, or resuming it after a start, until it leaves it: the request is finished, failed, cancelled or no longer the agent's, or the worker stops. When the worker moves from one request to another, the lines it prints after that SHALL go to the other request. Lines printed while the worker works on no request, such as leasing, waiting for requests and removing workspaces, SHALL only be printed.

The worker SHALL send waiting lines in batches, at most one batch every 2 seconds per request. Sending SHALL NOT hold up a run: while Goalner cannot be reached, the run goes on, and the worker SHALL keep up to 5,000 unsent lines and send them once Goalner answers, dropping the oldest beyond that. A batch Goalner refuses with HTTP 404 SHALL be dropped. When the worker stops, it SHALL try once to send the lines still waiting before it exits.

#### Scenario: Run in the app
- **WHEN** Fish's worker runs the implement request of `export-csv`, and the run reads `app/models/change.rb`
- **THEN** the request's output in Goalner holds the line saying that the session started, the line for the `Read` call with the file's path, marked with that call, and later the line with the run's duration and cost, as the terminal shows them

#### Scenario: Waiting is not sent
- **WHEN** Fish's worker leases Fish and waits for requests
- **THEN** the terminal shows the lease and "Waiting for requests", and no output is sent to Goalner

#### Scenario: Handed another request
- **WHEN** Goalner hands Fish the request of `add-tags` while Fish's worker runs the request of `export-csv`
- **THEN** the line saying that the run stops goes to the request of `export-csv`, and the lines of the next run go to the request of `add-tags`

#### Scenario: Goalner unreachable for a while
- **WHEN** Goalner cannot be reached for a minute while Fish's worker runs a request
- **THEN** the run goes on, and the lines it printed during that minute reach the request's output once Goalner answers again

## ADDED Requirements

### Requirement: Tool call lines
The worker SHALL show each tool call as `→ <tool>`, followed by what the call works on, never cut: the whole command of a Bash call, the path of a file the call reads or changes, the pattern of a search with the path it searches, and otherwise the call's main argument when it has one. A command of several lines SHALL be printed on as many lines, each later line indented to start under the command's first character.

#### Scenario: Long command
- **WHEN** a run of Fish's worker calls Bash with a command of 180 characters on one line
- **THEN** the terminal shows `→ Bash: ` followed by the whole command on one line

#### Scenario: Command of several lines
- **WHEN** a run calls Bash with a command of four lines that writes a file through a heredoc
- **THEN** the terminal shows four lines for the call: `→ Bash: ` with the command's first line, then its other three lines, each indented to start under the first line's first character

#### Scenario: Search
- **WHEN** a run calls Grep for the pattern `toast` in `app/frontend`
- **THEN** the terminal shows the call's line with the pattern `toast` and the path `app/frontend`

### Requirement: Send tool results
While it works on a request, the worker SHALL send Goalner the result of each tool call of the run, as the agent received it, with the call's id and a mark when the call failed (spec `run-logs`, "Send tool results"). The worker SHALL NOT print results in its terminal. A result longer than 100,000 characters SHALL be cut to its first 100,000 and marked as cut.

#### Scenario: Command output
- **WHEN** a run of Fish's worker calls Bash with `bin/rails test test/models/change_test.rb`, which prints 40 lines
- **THEN** Goalner gets those 40 lines as the result of that call, and the terminal shows only the call's line

#### Scenario: Failed call
- **WHEN** a run calls Read on a file that does not exist
- **THEN** Goalner gets the error the agent received as the call's result, marked as failed

#### Scenario: Long result
- **WHEN** a call returns 250,000 characters
- **THEN** Goalner gets the first 100,000 characters as the call's result, marked as cut

### Requirement: File changes as results
For a call that changes a file, the worker SHALL send the change in place of the call's result: for Edit, the text it replaced and the new text; for Write, the content it wrote. When the call failed, its result SHALL follow the change.

#### Scenario: Edit
- **WHEN** a run calls Edit on `app/models/change.rb`, replacing two lines with three
- **THEN** Goalner gets, as the call's result, the two replaced lines and the three new lines, each marked as replaced or new

#### Scenario: Failed edit
- **WHEN** an Edit call fails because the text to replace is not in the file
- **THEN** Goalner gets the replaced and new text followed by the error the agent received, marked as failed

### Requirement: Unsent tool results
The worker SHALL send results in the batches of their request's lines (requirement "Send the output to Goalner"). While Goalner cannot be reached, it SHALL keep up to 5,000,000 characters of unsent results apart from the unsent lines, and drop the oldest results beyond that. Results SHALL never cause lines to be dropped. When the worker stops, it SHALL try once to send the results still waiting.

#### Scenario: Goalner unreachable during long output
- **WHEN** Goalner cannot be reached while a run's calls return 6,000,000 characters of results and print 200 lines
- **THEN** once Goalner answers, it gets all 200 lines and the latest results, up to 5,000,000 characters, and not the oldest ones

### Requirement: Hidden secrets
The worker SHALL replace each run token it has held with `[run token]`, and its runner's secret with `[runner secret]`, wherever they appear in a line it prints or a result it sends. It SHALL NOT hide any other text.

#### Scenario: Environment printed
- **WHEN** a run calls Bash with `env`
- **THEN** the call's result in Goalner holds `GOALNER_TOKEN=[run token]`, and not the token

#### Scenario: Runner configuration read
- **WHEN** a run reads `~/.config/goalner/runners.yml`
- **THEN** the call's result in Goalner shows `[runner secret]` in place of the runner's secret

#### Scenario: Other secrets
- **WHEN** a run reads the workspace's `.env`, which holds `STRIPE_KEY=sk_test_123`
- **THEN** the call's result in Goalner holds `STRIPE_KEY=sk_test_123` unchanged
