## ADDED Requirements

### Requirement: Context readings from the run
After each model turn of a run's own conversation, the worker SHALL take a reading of the run's context (spec `context-usage`, "Context readings"): the turn's time and model, the provider, the effort the run reports, the tokens of the turn's input, cache writes and cache reads, and the model's window once known. Turns of subagents SHALL be left out. A turn reported in several messages SHALL give one reading.

#### Scenario: Turn of the run
- **WHEN** a run of Fish's worker gets a turn of `claude-opus-5-5` with 2 input tokens, 281 cache-creation tokens and 276,528 cache-read tokens
- **THEN** the worker takes a reading of 276,811 tokens for `claude-opus-5-5`, provider `anthropic`

#### Scenario: Subagent turn
- **WHEN** a subagent the run started gets a turn of 30,000 tokens
- **THEN** the worker takes no reading for it

#### Scenario: Turn in several messages
- **WHEN** a turn's text and two tool calls come as three messages of the same turn
- **THEN** the worker takes one reading for the turn

### Requirement: Window of a model
The worker SHALL learn a model's window from the end of a run, and SHALL give it to every later reading of that model while it keeps running. When the run's last reading had no window and the run's end names one, the worker SHALL send that reading again with the window and the time of the run's end.

#### Scenario: First run of a model
- **WHEN** the first run of Fish's worker takes readings of `claude-opus-5-5` with no window, and the run ends saying the model's window is 1,000,000
- **THEN** the worker sends the run's last reading again with the window 1,000,000

#### Scenario: Later run
- **WHEN** Fish's worker, which learned that window, runs the next request
- **THEN** every reading of `claude-opus-5-5` in that run has the window 1,000,000

### Requirement: Send context readings
Besides the lines and results that requirement "Send the output to Goalner" lists, the worker SHALL send its readings with the batches of the request it works on (spec `context-usage`, "Send context readings"), at most 100 per batch, without printing them. While Goalner cannot be reached, it SHALL keep up to 1,000 unsent readings, dropping the oldest beyond that and never dropping lines or results for them.

#### Scenario: Readings with the output
- **WHEN** Fish's worker runs the implement request of `export-csv`, and the run has five turns
- **THEN** the request in Goalner has five readings, and the terminal shows no reading

#### Scenario: Goalner unreachable for a while
- **WHEN** Goalner cannot be reached for a minute while Fish's worker runs a request
- **THEN** the readings of that minute reach the request once Goalner answers again
