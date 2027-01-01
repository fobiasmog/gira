# Spec Delta

## ADDED Requirements

### Requirement: Effort of a run
The worker SHALL start every run of a request that has an effort (spec `change-effort`, "Effort of a step") with that effort, which SHALL win over an effort set in the worker's environment. It SHALL start the runs of a request with Auto without naming an effort.

#### Scenario: High
- **WHEN** Fish's worker runs the explore request of `export-csv`, which has the effort `high`
- **THEN** the run is started with `--effort high`, whether it creates the session or continues it

#### Scenario: Auto
- **WHEN** the request has no effort
- **THEN** the run is started without `--effort`, and its environment is otherwise the same

#### Scenario: Effort in the environment
- **WHEN** the worker's environment holds `CLAUDE_CODE_EFFORT_LEVEL=low`, and the request has the effort `max`
- **THEN** the run is started with `--effort max`, and its environment does not hold `CLAUDE_CODE_EFFORT_LEVEL`

#### Scenario: Worker started again
- **WHEN** the worker stops while it works on a request with the effort `high`, and is started again
- **THEN** it continues the request with `--effort high`

### Requirement: Request with another effort during a run
A take during a run that returns the same request with another effort than the run was started with SHALL count as a take that returns another request (requirement "Heartbeat and stopping a run"): the worker SHALL stop the run. It SHALL then continue the request as in requirement "Continue a step with another effort".

#### Scenario: Restarted by a person
- **WHEN** a member restarts the implement request of `export-csv` with the effort `max` while Fish's run works on it with Auto
- **THEN** within 5 seconds the worker starts stopping the run

#### Scenario: Effort changed without a restart
- **WHEN** a member sets another effort on `export-csv` while Fish's run works on its request, and does not restart the step
- **THEN** the run goes on

### Requirement: Continue a step with another effort
After stopping a run because its request has another effort, the worker SHALL take a request again. When it gets the same request, it SHALL continue it at once in the same session and workspace, with the new effort and a note that a person restarted the step with another effort and that the agent should carry on rather than start over. This SHALL NOT count as a run that left the request unfinished.

#### Scenario: Same session
- **WHEN** the worker stopped Fish's run because the implement request of `export-csv` now has the effort `max`, and a take returns that request
- **THEN** the worker resumes the same session with `--effort max` and the note

#### Scenario: Finished while stopping
- **WHEN** Fish finishes the request while the worker is stopping its run for another effort
- **THEN** the worker does not run that request again

#### Scenario: Restarted between two runs
- **WHEN** a run ended without finishing its request, the worker is waiting a minute before continuing it, and a member restarts the step with another effort
- **THEN** the worker continues the request with the new effort without waiting out the minute
