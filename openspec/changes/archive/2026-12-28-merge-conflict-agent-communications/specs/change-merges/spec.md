# Spec Delta

## MODIFIED Requirements

### Requirement: Ask for a merge
A signed-in member SHALL be able to ask for a merge of an open change of their project, giving a target branch and a strategy: `squash`, `merge` or `rebase`. Goalner SHALL record who asked and when, and the merge SHALL be waiting. A merge that is waiting or running is open, and a change SHALL have at most one open merge. Once a merge has ended, another SHALL be possible, unless nothing is left to merge. A request made with any token SHALL receive HTTP 403, so agents SHALL NOT merge.

#### Scenario: Ask
- **WHEN** a member asks to merge the open change `export-csv`, whose specs are archived, into `main` with the strategy `squash`
- **THEN** `export-csv` has a waiting merge into `main`, asked for by the member

#### Scenario: One open merge
- **WHEN** `export-csv` has a waiting merge into `main`, and a member asks to merge it into `release`
- **THEN** the response is HTTP 422 with a validation error, and the merge into `main` is still waiting

#### Scenario: Again after a failure
- **WHEN** the merge of `export-csv` into `main` failed with a conflict, and a member asks for it again
- **THEN** `export-csv` has a new waiting merge, and the failed one stays in its history

#### Scenario: With a token
- **WHEN** agent Fish asks for a merge of `export-csv` with its run token
- **THEN** the response is HTTP 403, and no merge is created

#### Scenario: Change of another project
- **WHEN** a person who is no member of TEST asks for a merge of a change of TEST
- **THEN** the response is HTTP 404, and no merge is created

### Requirement: Merges that cannot be done
Asking for a merge SHALL be refused with a validation error and SHALL change nothing when:
- the change is archived, with an error that says to reopen it first;
- its specs are not archived, with an error that says so;
- the change has no workspace (spec `agent-workspaces`), so that no runner has its branch;
- the runner of its workspace is revoked;
- the target branch is empty, longer than 255 characters or no valid git branch name;
- the target branch is the change's own branch.

#### Scenario: Open change
- **WHEN** a member asks to merge `export-csv`, which is in Done and whose specs are not archived, into `main`
- **THEN** the response is HTTP 422 with a validation error saying that its specs have to be archived first, and neither a merge nor an archive request is created

#### Scenario: Archived change
- **WHEN** a member asks to merge the archived change `export-csv` into `main`
- **THEN** the response is HTTP 422 with a validation error saying that the change has to be reopened first, and no merge is created

#### Scenario: No workspace
- **WHEN** a member asks for a merge of the open change `fix-login`, which no runner ever worked on
- **THEN** the response is HTTP 422 with a validation error, and no merge is created

#### Scenario: Invalid branch name
- **WHEN** a member asks to merge `export-csv` into `--force`
- **THEN** the response is HTTP 422 with a validation error on the target branch

#### Scenario: Own branch
- **WHEN** a member asks to merge `export-csv`, whose branch is `export-csv`, into `export-csv`
- **THEN** the response is HTTP 422 with a validation error on the target branch

#### Scenario: Revoked runner
- **WHEN** the runner "laptop", which has the workspace of `export-csv`, was revoked, and a member asks for a merge of `export-csv`
- **THEN** the response is HTTP 422 with a validation error, and no merge is created

### Requirement: Cancel a merge
Members SHALL be able to cancel a waiting merge from a signed-in session. Cancelling SHALL leave the change's archive request as it is. Cancelling a merge that is running or has ended SHALL leave it as it is.

#### Scenario: Cancel while waiting
- **WHEN** a member cancels the waiting merge of `export-csv`
- **THEN** the merge is cancelled by that member, and no runner is given it

#### Scenario: Archiving goes on
- **WHEN** `export-csv` has an archive request taken by Fish and a merge waiting for it, as merges asked for together with archiving before the two were separate steps do, and a member cancels the merge
- **THEN** the merge is cancelled, and the archive request is still taken by Fish

#### Scenario: Already running
- **WHEN** a member cancels a merge that a runner has taken
- **THEN** the merge is still running

### Requirement: Take a merge
A runner (spec `agent-runners`) SHALL be able to take the next merge of the changes whose workspaces it recorded: the one it took and has not finished, otherwise the oldest waiting one that can start. The merge SHALL then be running. The response SHALL name the merge's target branch and strategy, the change's branch, the change and its project, or SHALL say that there is none. A merge of a change whose workspace is on another runner SHALL never be returned.

#### Scenario: Take
- **WHEN** the workspace of `export-csv` is on "laptop", its merge is waiting, and "laptop" takes a merge
- **THEN** the response names the merge with its target `main`, its strategy, the branch `export-csv` and the project TEST, and the merge is running

#### Scenario: Other runner
- **WHEN** "desktop" takes a merge while only that merge is waiting
- **THEN** the response says that there is none, and the merge is still waiting

#### Scenario: Taken before a crash
- **WHEN** "laptop" took the merge of `export-csv` and never reported its outcome, and takes a merge again
- **THEN** it gets the merge of `export-csv` again

#### Scenario: Change not archived yet
- **WHEN** the merge of `export-csv` was asked for together with an archive request that is still open, and "laptop" takes a merge
- **THEN** the response says that there is none

## ADDED Requirements

### Requirement: Merges wait for the agent
Asking for a merge SHALL be refused with a validation error while an agent has taken a request of the change and not finished it. A waiting merge SHALL NOT start while that is so, or while the archive request it was asked for with is open. Otherwise it SHALL start, also when its change was archived meanwhile.

#### Scenario: Agent at work
- **WHEN** Fish has taken a reply request of `export-csv`, whose specs are archived, and a member asks to merge `export-csv`
- **THEN** the response is HTTP 422 with a validation error, and no merge is created

#### Scenario: Agent took a request meanwhile
- **WHEN** the merge of `export-csv` is waiting, Fish takes a reply request of `export-csv`, and "laptop" takes a merge
- **THEN** the response says that there is none, and once Fish has finished the request, "laptop" gets the merge

#### Scenario: Archived meanwhile
- **WHEN** the merge of `export-csv` is waiting, a member archives `export-csv`, and "laptop" takes a merge
- **THEN** it gets the merge of `export-csv`

### Requirement: Work after a merge
Once an agent has taken a request of the change since a runner took its latest merge, and that merge is done, something SHALL be left to merge again, whatever requirement "Nothing left to merge" says.

#### Scenario: Worked on since
- **WHEN** the merge of `export-csv` into `main` is done, Fish then takes a reply request and finishes it, and a member asks to merge `export-csv` into `main`
- **THEN** `export-csv` has a new waiting merge into `main`

### Requirement: Whether something is left to merge
Opening a change (spec `changes`) SHALL say whether something is left to merge of it: it has a workspace, and its latest merge left something (requirement "Nothing left to merge") or an agent has worked on it since (requirement "Work after a merge").

#### Scenario: Failed with a conflict
- **WHEN** a member opens `export-csv`, whose latest merge failed with a conflict
- **THEN** the response says that something is left to merge

#### Scenario: Merged
- **WHEN** a member opens `export-csv`, whose latest merge into its base branch is done, and no agent has worked on it since
- **THEN** the response says that nothing is left to merge

#### Scenario: No workspace
- **WHEN** a member opens `add-tags`, which never had a workspace
- **THEN** the response says that nothing is left to merge
