## ADDED Requirements

### Requirement: Changes missing a clone
The project list and each project SHALL include the number of the project's open changes that are missing a clone (spec `change-requests`, "Agent without a clone"). The number SHALL be 0 when there are none.

#### Scenario: Project with a stuck change
- **WHEN** `sync-docs` of OPS is missing a clone, and a member of OPS lists their projects
- **THEN** OPS is listed with 1 change missing a clone, and every other project with 0

#### Scenario: Clone registered
- **WHEN** the runner then leases the agent of `sync-docs` again, naming a clone of OPS, and the member lists their projects
- **THEN** OPS is listed with 0 changes missing a clone
