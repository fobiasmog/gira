## MODIFIED Requirements

### Requirement: Send output
A runner (spec `agent-runners`) SHALL be able to add lines to the output of a request taken by an agent it holds a live lease of, whatever the request's state and whether or not its change is archived, so that the lines a worker prints after the request was finished, cancelled or handed on still reach it. Lines SHALL be sent in batches of at most 1,000, each line numbered by the worker, and marked with the id of the tool call it shows when it shows one (spec `agent-worker`, "Tool call lines"). A batch, or a line of it, that Goalner already received SHALL NOT be added again. Each line SHALL be at most 4,000 characters, and longer lines SHALL be cut to that length. A request that is not taken by an agent the runner holds a live lease of, or that does not exist, SHALL get HTTP 404. A batch that is not a list of numbered text lines, each marked with at most one call id, or holds more than 1,000 lines, SHALL get HTTP 422 and add nothing. This endpoint SHALL be a runner endpoint (spec `agent-runners`, "Runner authentication").

#### Scenario: Lines arrive
- **WHEN** Fish's worker, on a runner that holds Fish's lease, sends three lines for the implement request of `export-csv` that Fish took
- **THEN** the request's output ends with those three lines

#### Scenario: Lines of a tool call
- **WHEN** Fish's worker sends the four lines of a Bash call, each marked with the call's id
- **THEN** the request's output ends with those four lines, each with that call id

#### Scenario: Batch sent again
- **WHEN** Fish's worker sends a batch, gets no answer, and sends the same batch again
- **THEN** the request's output holds the batch's lines once

#### Scenario: After the request was finished
- **WHEN** Fish finished the explore request of `export-csv` during a run, and the worker then sends the line with the run's duration and cost
- **THEN** the line is added to the request's output

#### Scenario: Another agent's request
- **WHEN** a runner that holds Fish's lease sends lines for a request taken by Heron
- **THEN** the runner gets HTTP 404, and Heron's request's output is unchanged

#### Scenario: Lease ended
- **WHEN** Fish's lease ended, and the runner that held it sends lines for Fish's request
- **THEN** the runner gets HTTP 404

### Requirement: Read output
A member of a change's project SHALL be able to list the change's requests that have output, newest first, each with its step, its state, the agent who took it, when it was taken and finished, its number of lines, whether its output was cut, whether its tool results were cut (requirement "Tool results cap"), the ids of its tool calls whose result says they failed, and when its last line arrived. A member SHALL be able to read a request's output from its start, or only the lines after a given line, in order, at most 1,000 lines at a time, with a mark when more follow, each line with the id of the tool call it shows, if any. This SHALL hold for open and archived changes. Anyone who is not a member of the project SHALL get HTTP 404. Reading output SHALL need a session: it SHALL NOT be opened to API tokens (spec `api-tokens`, "Endpoints available to tokens") and SHALL NOT be part of the API document.

#### Scenario: New lines only
- **WHEN** a member has read the output of the implement request of `export-csv` up to its line 120, and the worker has since sent 5 lines
- **THEN** reading the lines after line 120 returns those 5 lines

#### Scenario: Lines with their call
- **WHEN** a member reads an output whose worker sent the lines of a Bash call marked with the call's id
- **THEN** those lines come with that call id, and the other lines with none

#### Scenario: Requests with output
- **WHEN** a member lists the requests with output of `export-csv`, whose explore and propose requests are done and whose implement request is taken
- **THEN** the list holds the implement, propose and explore requests in that order, each with its state, agent and number of lines

#### Scenario: Failed calls listed
- **WHEN** a member lists the requests with output of `export-csv`, whose implement request ran a Bash call that failed and one that did not
- **THEN** the implement request lists the id of the failed call, and not the other

#### Scenario: Not a member
- **WHEN** a user who is not a member of project TEST reads the output of a request of a change in TEST
- **THEN** the user gets HTTP 404

#### Scenario: API token
- **WHEN** a client reads the output of a request with an API token
- **THEN** the client gets HTTP 403, as for every endpoint not opened to tokens

## ADDED Requirements

### Requirement: Tool results of a request
A request SHALL have the results of its tool calls (spec `agent-worker`, "Send tool results"), each kept by its call's id with its text, whether the call failed and whether the result was cut. Goalner SHALL keep them as long as the request exists, after it ends and after its change is archived, and SHALL delete them when the request's change is deleted.

#### Scenario: Archived change
- **WHEN** `fix-login` was archived after Fish's worker sent the results of its runs' tool calls
- **THEN** those results are kept, and members can still read them

#### Scenario: Project deleted
- **WHEN** project TEST is deleted
- **THEN** the tool results of the requests of its changes are deleted with it

### Requirement: Send tool results
With a batch of output (requirement "Send output"), a runner SHALL be able to send results of the request's tool calls, at most 100 per batch, each with the call's id, its text, and whether the call failed and was cut. A result for a call that already has one SHALL NOT be added again. A result over 100,000 characters SHALL be cut to that length and marked as cut. A batch whose results are malformed, or more than 100, SHALL get HTTP 422 and add nothing.

#### Scenario: Result arrives
- **WHEN** Fish's worker sends, with a batch of lines, the result of a Bash call of the implement request of `export-csv`
- **THEN** that call's result is kept with the request, and the request's lines are added as for any batch

#### Scenario: Result sent again
- **WHEN** Fish's worker sends the result of a call, gets no answer, and sends the same batch again
- **THEN** the request holds that call's result once

#### Scenario: Malformed result
- **WHEN** a batch holds three lines and a result without a call id
- **THEN** the runner gets HTTP 422, and neither the lines nor the result are added

### Requirement: Tool results cap
Goalner SHALL keep at most 5,000,000 characters of tool results per request. A result that would go beyond that SHALL be dropped, the batch SHALL still succeed, and the request's tool results SHALL be marked as cut. The cap SHALL NOT count toward the output cap (requirement "Output cap"), nor that cap toward it.

#### Scenario: Runaway results
- **WHEN** the implement request of `export-csv` holds 4,990,000 characters of results, and the worker sends a batch with a result of 20,000 characters and five lines
- **THEN** the batch succeeds, the five lines are added, the result is dropped, and the request's tool results are marked as cut

### Requirement: Read a tool result
A member of a change's project SHALL be able to read the result of one tool call of a request of the change, by the call's id: its text, whether the call failed and whether it was cut. A call with no result SHALL get HTTP 404. Anyone who is not a member of the project SHALL get HTTP 404. Reading results SHALL need a session: it SHALL NOT be opened to API tokens and SHALL NOT be part of the API document.

#### Scenario: Read a result
- **WHEN** a member reads the result of the Bash call that ran `bin/rails test` in the implement request of `export-csv`
- **THEN** they get the command's output, and whether it failed and was cut

#### Scenario: No result yet
- **WHEN** a member reads the result of a call that is still running
- **THEN** they get HTTP 404

#### Scenario: Not a member
- **WHEN** a user who is not a member of project TEST reads a tool result of a request of a change in TEST
- **THEN** the user gets HTTP 404

#### Scenario: API token
- **WHEN** a client reads a tool result with an API token
- **THEN** the client gets HTTP 403, as for every endpoint not opened to tokens
