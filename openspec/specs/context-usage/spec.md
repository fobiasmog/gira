# context-usage Specification

## Purpose

Keeps readings of how full an agent's context is while it works on a request, whatever LLM provider it runs on, so that members can see how close the agent is to a full context and how much context each step used.

## Requirements

### Requirement: Context readings
A context reading SHALL belong to a request and to the agent that took it, and SHALL hold: when it was taken; the provider, such as `anthropic`; the model; the effort, or none when the run reports none; the number of tokens in the context; and the context window in tokens, or none when it is not known. Provider, model and effort SHALL be stored as sent, so that readings of any provider are kept alike.

#### Scenario: Reading with a window
- **WHEN** Fish's worker sends a reading for the implement request of `export-csv` with provider `anthropic`, model `claude-opus-5-5`, no effort, 277,113 tokens and a window of 1,000,000
- **THEN** the request has that reading, by Fish, with those values and no effort

#### Scenario: Reading without a window
- **WHEN** Fish's worker sends a reading of 41,200 tokens with no window
- **THEN** the reading is kept with 41,200 tokens and no window

#### Scenario: Another provider
- **WHEN** a worker sends a reading with provider `openai`, model `gpt-6` and effort `high`
- **THEN** the reading is kept with those values, as one of Anthropic's would be

### Requirement: Send context readings
A runner SHALL be able to send readings for a request with the request's output batches (spec `run-logs`, "Send output"), under the same rule: only for a request taken by an agent the runner holds a live lease of, whatever the request's state, and HTTP 404 otherwise. Each reading SHALL be numbered by the worker. A reading Goalner already received SHALL NOT be added again. A batch MAY hold readings and no lines.

#### Scenario: Readings arrive
- **WHEN** Fish's worker sends a batch with two lines and three readings for the implement request of `export-csv`
- **THEN** the request has the two lines and the three readings

#### Scenario: Readings sent again
- **WHEN** Fish's worker sends a batch with readings, gets no answer, and sends the same batch again
- **THEN** the request has each of those readings once

#### Scenario: Another agent's request
- **WHEN** a runner that holds Fish's lease sends readings for a request taken by Heron
- **THEN** the runner gets HTTP 404, and Heron's request has no new readings

### Requirement: Malformed readings
A batch SHALL get HTTP 422 and add nothing, neither lines nor results nor readings, when it holds more than 100 readings, or a reading without a number, a time, a provider of 1 to 50 characters, a model of 1 to 200 characters, and a token count that is a whole number from 0; or with an effort that is not 1 to 50 characters, or a window that is not a positive whole number. Provider, model and effort SHALL hold no control characters.

#### Scenario: Negative tokens
- **WHEN** Fish's worker sends a batch with three lines and a reading of -5 tokens
- **THEN** the runner gets HTTP 422, and neither the lines nor the reading are added

#### Scenario: Too many readings
- **WHEN** Fish's worker sends a batch with 101 readings
- **THEN** the runner gets HTTP 422, and nothing is added

### Requirement: Readings kept
Goalner SHALL keep every reading of a request for as long as it keeps the request, up to 5,000 readings per request. Readings that arrive after a request holds 5,000 SHALL be dropped, and the batch SHALL still succeed.

#### Scenario: Long run
- **WHEN** the implement request of `export-csv` holds 4,990 readings, and the worker sends a batch with 20
- **THEN** the batch succeeds, and the request holds 5,000 readings

#### Scenario: Change archived
- **WHEN** `export-csv` is archived
- **THEN** the readings of its requests are still kept

### Requirement: Current context of a change
In the change list and in an opened change (spec `changes`), the agent of a change SHALL carry its current context: the latest reading of the requests it took on the change since its current stint began (spec `change-requests`, "Agent of a change"), or none. A change with no agent on it SHALL have no current context.

#### Scenario: Agent at work
- **WHEN** Fish is implementing `export-csv`, and its latest reading is 412,000 tokens of 1,000,000
- **THEN** the change's agent carries that reading in the change list and in the opened change

#### Scenario: Released
- **WHEN** a member releases Fish from `export-csv`
- **THEN** the change has no current context, and the readings of Fish's requests are still kept

#### Scenario: New stint
- **WHEN** a member edits the idea of `export-csv` and restarts exploring while Fish is on it, and the worker has not yet sent a reading for the new explore request
- **THEN** the change's agent carries no current context

### Requirement: Context at the end of a request
In an opened change, each history entry of a request that is done or failed SHALL carry the request's last reading, or none when the request has no readings.

#### Scenario: Finished request
- **WHEN** Fish finished the explore request of `export-csv`, whose last reading was 96,400 tokens of 1,000,000
- **THEN** the history entry for that finish carries the 96,400 tokens and the window

#### Scenario: Request from before readings
- **WHEN** a member opens a change whose explore request finished before workers sent readings
- **THEN** the history entry for that finish carries no context

### Requirement: Context in the API document
The current context and the context at the end of a request SHALL be described in the API document (spec `api-documentation`), each as a reading with its provider, model, effort, tokens, window and time, or `null`. The endpoint that receives readings SHALL stay a runner endpoint, out of the API document.

#### Scenario: Read over MCP
- **WHEN** an agent calls `showChange` on `export-csv` while Fish is implementing it
- **THEN** the result's agent holds the current context with its tokens and window
