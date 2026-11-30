# run-logs Specification

## Purpose
Keeps in Goalner the lines a worker prints in its terminal while it works on a request, so that members can follow an agent's work on the change page instead of on the runner's machine.

## Requirements

### Requirement: Output of a request
A request (spec `change-requests`) SHALL have an output: the lines the worker printed while it worked on the request (spec `agent-worker`, "Send the output to Goalner"), in the order the worker printed them. Each line SHALL be kept as text, as the worker sent it, with the time Goalner received it. The output of a request SHALL hold the lines of every run of the request and of every worker that worked on it, in the order Goalner received them. Goalner SHALL keep a request's output as long as the request exists, after the request ends and after its change is archived.

#### Scenario: Two runs of one request
- **WHEN** Fish's worker ran the implement request of `export-csv`, was stopped, and continued the request after it started again
- **THEN** the request's output holds the lines of the first run and then those of the second

#### Scenario: Archived change
- **WHEN** `fix-login` was archived after Fish's worker worked on its requests
- **THEN** the output of those requests is kept

### Requirement: Send output
A runner (spec `agent-runners`) SHALL be able to add lines to the output of a request taken by an agent it holds a live lease of, whatever the request's state and whether or not its change is archived, so that the lines a worker prints after the request was finished, cancelled or handed on still reach it. Lines SHALL be sent in batches of at most 1,000, each line numbered by the worker. A batch, or a line of it, that Goalner already received SHALL NOT be added again. Each line SHALL be at most 4,000 characters, and longer lines SHALL be cut to that length. A request that is not taken by an agent the runner holds a live lease of, or that does not exist, SHALL get HTTP 404. A batch that is not a list of numbered text lines, or holds more than 1,000 lines, SHALL get HTTP 422 and add nothing. This endpoint SHALL be a runner endpoint (spec `agent-runners`, "Runner authentication").

#### Scenario: Lines arrive
- **WHEN** Fish's worker, on a runner that holds Fish's lease, sends three lines for the implement request of `export-csv` that Fish took
- **THEN** the request's output ends with those three lines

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

### Requirement: Output cap
Goalner SHALL keep at most 20,000 lines of output per request. Lines that arrive after a request's output holds 20,000 lines SHALL be dropped, the batch SHALL still succeed, and the output SHALL be marked as cut.

#### Scenario: Runaway run
- **WHEN** the output of the implement request of `export-csv` holds 19,990 lines, and the worker sends a batch of 50 lines
- **THEN** the batch succeeds, the output holds 20,000 lines, and it is marked as cut

### Requirement: Read output
A member of a change's project SHALL be able to list the change's requests that have output, newest first, each with its step, its state, the agent who took it, when it was taken and finished, its number of lines, whether its output was cut, and when its last line arrived. A member SHALL be able to read a request's output from its start, or only the lines after a given line, in order, at most 1,000 lines at a time, with a mark when more follow. This SHALL hold for open and archived changes. Anyone who is not a member of the project SHALL get HTTP 404. Reading output SHALL need a session: it SHALL NOT be opened to API tokens (spec `api-tokens`, "Endpoints available to tokens") and SHALL NOT be part of the API document.

#### Scenario: New lines only
- **WHEN** a member has read the output of the implement request of `export-csv` up to its line 120, and the worker has since sent 5 lines
- **THEN** reading the lines after line 120 returns those 5 lines

#### Scenario: Requests with output
- **WHEN** a member lists the requests with output of `export-csv`, whose explore and propose requests are done and whose implement request is taken
- **THEN** the list holds the implement, propose and explore requests in that order, each with its state, agent and number of lines

#### Scenario: Not a member
- **WHEN** a user who is not a member of project TEST reads the output of a request of a change in TEST
- **THEN** the user gets HTTP 404

#### Scenario: API token
- **WHEN** a client reads the output of a request with an API token
- **THEN** the client gets HTTP 403, as for every endpoint not opened to tokens
