# Spec Delta

## MODIFIED Requirements

### Requirement: Archive a change
People SHALL be able to archive an open change, whatever the state of its tasks. Archiving SHALL cancel the change's open request (spec `change-requests`), recorded as cancelled by whoever archived it, and the change's agent SHALL then be free. An archived change SHALL keep its tasks, SHALL appear only in the list of archived changes, and SHALL have no board. No task SHALL be put into an archived change. Archiving a change that is already archived SHALL leave it as it is.

#### Scenario: Archive with unfinished cards
- **WHEN** a member archives `add-labels`, which has 1 card in the done column and 3 elsewhere
- **THEN** `add-labels` is archived and listed among the archived changes, its four cards still belong to it, and none of them is shown on any board

#### Scenario: Archive with an open request
- **WHEN** agent Fish is on `export-csv` and has taken its implement request, and a member archives `export-csv`
- **THEN** `export-csv` is archived, the implement request is cancelled by the member, and Fish is free

#### Scenario: Archive twice
- **WHEN** a client archives `add-labels`, which was archived yesterday
- **THEN** the request succeeds and its archive time is still yesterday's

### Requirement: Change history
Goalner SHALL record for each change every move to another phase (requirement "Phase of a change"), every import (spec `openspec-changes`), every request asked for, taken, finished and cancelled, every release of its agent, every block for a full context, every restart of exploring (spec `change-requests`), and every reopening (requirement "Reopen a change"), each with who made it and when; for an import, the paths of the files it brought, `tasks.md` included; for a request, its kind and, once finished, whether it was done or failed; and for a release, the agent released. Being reported in Done or leaving Done SHALL NOT be recorded, and moving a change to the phase it is in SHALL record nothing. Opening a change SHALL return its history, oldest first.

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

#### Scenario: Reopened
- **WHEN** a member reopens the archived change `export-csv`
- **THEN** its history lists the member reopening it

### Requirement: Merges in the change history
A change's history (requirement "Change history") SHALL also record every merge (spec `change-merges`) asked for, done, failed and cancelled, at its time, with its target branch and strategy, and with the commit of a merge that is done or the reason of one that failed. An entry SHALL name who asked for the merge or, for a cancelled one, who cancelled it.

#### Scenario: Merged
- **WHEN** a member asks to merge `export-csv` into `main`, and the merge is done with the commit `a1b2c3…`
- **THEN** the history lists the member asking for the merge into `main`, followed by the merge as done with that commit

#### Scenario: Cancelled with its archive request
- **WHEN** a merge of `export-csv` waits for its archive request, as merges asked for together with archiving before the two were separate steps do, and Fish finishes that request as failed
- **THEN** the history lists Fish failing the archive request and the merge as cancelled by Fish

## ADDED Requirements

### Requirement: Agents do not archive changes
An agent (spec `agents`) SHALL NOT archive a change: its attempt SHALL be refused with HTTP 403 and SHALL change nothing. A person SHALL be able to, also with an API token, whether or not the specs are archived or the branch is merged.

#### Scenario: Agent archives
- **WHEN** agent Fish archives `export-csv` with its token
- **THEN** the response is HTTP 403, and `export-csv` is still open

#### Scenario: Person with a token
- **WHEN** a member archives `export-csv` with their read-write API token
- **THEN** `export-csv` is archived

### Requirement: Specs of a change archived
The specs of a change SHALL count as archived once an archive request of it (spec `change-requests`) was finished as done, and from then on. Opening a change SHALL say whether they are. It SHALL NOT change the change's phase.

#### Scenario: Archived by its agent
- **WHEN** Fish finishes the archive request of `export-csv`, which is in Done, as done, and a member opens `export-csv`
- **THEN** the response says that its specs are archived, and that it is open and in Done

#### Scenario: Archive request failed
- **WHEN** Fish finishes the only archive request of `export-csv` as failed
- **THEN** opening `export-csv` says that its specs are not archived

### Requirement: Reopen a change
A signed-in member SHALL be able to reopen an archived change of which something is left to merge (spec `change-merges`, "Whether something is left to merge"). The change SHALL then be open, with its tasks, thread, merges and the phase it had, and with no agent. Reopening an open change SHALL leave it as it is. A request made with any token SHALL receive HTTP 403.

#### Scenario: After a conflict
- **WHEN** the latest merge of the archived change `export-csv` failed with a conflict, and a member reopens it
- **THEN** `export-csv` is open in Done with no agent, its specs are still archived, its thread takes comments, and a member can ask for a merge

#### Scenario: With a token
- **WHEN** agent Fish reopens `export-csv` with its token
- **THEN** the response is HTTP 403, and `export-csv` stays archived

### Requirement: Changes that cannot be reopened
Reopening SHALL be refused with a validation error, and SHALL change nothing, when nothing is left to merge of the change, or when an open change of the project has its name.

#### Scenario: Merged
- **WHEN** a member reopens the archived change `export-csv`, which was merged into its base branch
- **THEN** the response is HTTP 422 with a validation error, and `export-csv` stays archived

#### Scenario: Name taken
- **WHEN** a member reopens the archived change `export-csv` while another change named `export-csv` is open
- **THEN** the response is HTTP 422 with a validation error that names the open change, and nothing changes
