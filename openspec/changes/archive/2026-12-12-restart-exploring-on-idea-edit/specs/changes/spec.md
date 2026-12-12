## MODIFIED Requirements

### Requirement: Idea of a change
A change SHALL have an idea: Markdown text of at most 100,000 characters, stored and returned exactly as written, or `null`. Members SHALL be able to give the idea when they create a change, and to set, change or clear it while the change is in the phase Idea (requirement "Phase of a change"). While the change is in the phase Exploring, people, as opposed to agents (spec `agents`), SHALL also be able to set, change or clear it, and doing so SHALL restart exploring (spec `change-requests`, "Restart exploring"). Giving a change the idea it already has SHALL change nothing. Changing the idea of a change in any other phase or of an archived change, an agent changing the idea of a change in Exploring, and changing the idea of a change in Exploring in the same update as a move to another phase or a change of its agent SHALL be refused with a validation error and SHALL change nothing. A change created by an import (spec `openspec-changes`) SHALL have no idea.

#### Scenario: Create with an idea
- **WHEN** a member creates the change `export-csv` with the idea "People want a project's tasks as CSV for weekly reports."
- **THEN** TEST holds the open change `export-csv`, in the phase Idea, with that idea

#### Scenario: Edit before exploring
- **WHEN** a member changes the idea of `export-csv`, which is in the phase Idea
- **THEN** opening `export-csv` returns the new idea

#### Scenario: Edit while exploring
- **WHEN** agent Fish moved `export-csv` to Exploring, and a member then changes its idea
- **THEN** opening `export-csv` returns the new idea, and exploring `export-csv` has restarted

#### Scenario: Same idea
- **WHEN** Fish has taken the explore request of `export-csv`, and a member sends the idea that `export-csv` already has
- **THEN** the idea is unchanged, the explore request stays taken by Fish, and nothing is added to the history of `export-csv`

#### Scenario: Fixed once exploring starts
- **WHEN** agent Fish moved `export-csv` to Exploring, and Fish then changes its idea
- **THEN** the response is HTTP 422 with a validation error on the idea, the idea is unchanged, and exploring has not restarted

#### Scenario: Idea and phase together
- **WHEN** a member changes the idea of `export-csv`, which is in Exploring, and moves it to Proposed in the same update
- **THEN** the response is HTTP 422 with a validation error, and the idea and the phase are unchanged

#### Scenario: Fixed once proposed
- **WHEN** `export-csv` is in Proposed, and a member changes its idea
- **THEN** the response is HTTP 422 with a validation error on the idea, and the idea is unchanged

#### Scenario: Idea too long
- **WHEN** a member creates a change with an idea of 100,001 characters
- **THEN** the response is HTTP 422 with a validation error on the idea, and nothing is created

### Requirement: Change history
Goalner SHALL record for each change every move to another phase (requirement "Phase of a change"), every import (spec `openspec-changes`), every request asked for, taken, finished and cancelled, every release of its agent, every block for a full context, and every restart of exploring (spec `change-requests`), each with who made it and when; for an import, the paths of the files it brought, `tasks.md` included; for a request, its kind and, once finished, whether it was done or failed; and for a release, the agent released. Being reported in Done or leaving Done SHALL NOT be recorded, and moving a change to the phase it is in SHALL record nothing. Opening a change SHALL return its history, oldest first.

#### Scenario: Phase moves
- **WHEN** agent Fish moves `export-csv` to Exploring and later a member moves it to Implementing
- **THEN** the history of `export-csv` lists Fish's move to Exploring followed by the member's move to Implementing, each with its time

#### Scenario: Import
- **WHEN** Fish imports `export-csv`, which is in Exploring, with a proposal, the spec `export` and a tasks text
- **THEN** the history lists the import by Fish with the files `proposal.md`, `specs/export/spec.md` and `tasks.md`, and Fish's move to Proposed

#### Scenario: Same phase
- **WHEN** a member moves `export-csv`, which is in Proposed, to Proposed
- **THEN** nothing is added to its history

#### Scenario: A request from start to end
- **WHEN** a member asks for an explore request on `export-csv`, Fish takes it and later finishes it as done
- **THEN** the history lists, in order, the member asking for exploring, Fish taking it, Fish's move to Exploring, and Fish finishing it as done

#### Scenario: Release
- **WHEN** Fish is on `export-csv`, and a member releases Fish
- **THEN** the history lists the member releasing Fish

#### Scenario: Block
- **WHEN** Fish is on `export-csv` and reports that its context is full
- **THEN** the history lists that Fish's context is full and the change is blocked

#### Scenario: Restart
- **WHEN** Fish has taken the explore request of `export-csv`, and a member changes its idea
- **THEN** the history lists, in order, the member's restart of exploring, the explore request cancelled by the member, and the member asking for exploring
