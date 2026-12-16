# Spec Delta

## MODIFIED Requirements

### Requirement: Board of a change
The system SHALL give the board of one open change of the project at a time, or of no change. The board of a change SHALL hold the root, non-archived tasks of that change. The board without a change, called the board of other tasks, SHALL hold the root, non-archived tasks that belong to no change. Both SHALL include done tasks, in the done column. An archived change, or a change of another project, SHALL have no board, and a request for one SHALL receive HTTP 404.

#### Scenario: Board of a change
- **WHEN** TEST has the open changes `add-labels`, holding tasks A and B, and `export-csv`, holding task C, task D belongs to no change, and a member opens the board of `add-labels`
- **THEN** the board shows A and B, and not C or D

#### Scenario: Board of other tasks
- **WHEN** a client requests the board of TEST without naming a change, and task D in "To Do" and task E in the done column belong to no change
- **THEN** the response holds D and E, and no task of any change

#### Scenario: Archived change
- **WHEN** a member requests the board of the archived change `add-labels`
- **THEN** the response is HTTP 404
