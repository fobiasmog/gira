# change-merges Specification Delta

## ADDED Requirements

### Requirement: Resolve the conflicts of a merge
A signed-in member SHALL be able to ask, with a comment, to resolve the conflicts of a change's latest merge when it failed with the reason `conflict`. Goalner SHALL then post the comment as the member's, create a reply request (spec `change-requests`) and ask for the merge again as the member, with the same target branch and strategy. Any other comment SHALL ask for no merge. A request made with any token SHALL receive HTTP 403.

#### Scenario: Conflicts resolved
- **WHEN** the merge of `export-csv` into `main` by `squash` failed with a conflict, a member asks to resolve it, and Fish resolves it and finishes the reply request as done
- **THEN** a merge into `main` by `squash`, asked for by the member, has waited for Fish, and "laptop" now gets it and merges `export-csv`

#### Scenario: Conflicts left
- **WHEN** Fish instead finishes the request as done with questions, leaving the branch as it was, and "laptop" does the merge
- **THEN** the merge fails with the reason `conflict` and the files that conflict, and `main` is unchanged

#### Scenario: Ordinary comment
- **WHEN** the latest merge of `export-csv` failed with a conflict, and a member comments "Keep our version of the task model."
- **THEN** a reply request is created, and no merge

#### Scenario: With a token
- **WHEN** a script asks with a member's API token to resolve the conflicts of the merge of `export-csv`
- **THEN** the response is HTTP 403, and no comment, request or merge is created

### Requirement: Conflicts that cannot be resolved
Asking to resolve the conflicts of a merge SHALL be refused with a validation error, and SHALL create neither a comment, a request nor a merge, when the merge is not the change's latest one or did not fail with the reason `conflict`, when the change has an open request, and when asking for a merge would be refused (requirement "Merges that cannot be done").

#### Scenario: Other failure
- **WHEN** the latest merge of `export-csv` failed with the reason `uncommitted`, and a member asks to resolve its conflicts
- **THEN** the response is HTTP 422 with a validation error, and nothing is created

#### Scenario: Asked twice
- **WHEN** two members ask to resolve the conflicts of the same merge, one after the other
- **THEN** the second gets HTTP 422 with a validation error, and `export-csv` has one reply request and one waiting merge

#### Scenario: Runner revoked
- **WHEN** the runner of the workspace of `export-csv` was revoked, and a member asks to resolve the conflicts of its latest merge
- **THEN** the response is HTTP 422 with a validation error, and nothing is created

### Requirement: Continued merges wait for their request
A merge asked for by resolving conflicts (requirement "Resolve the conflicts of a merge") SHALL be able to start once that request is done, and SHALL be cancelled when the request fails or is cancelled. When finishing the request creates another reply request, for a comment posted meanwhile, the merge SHALL wait for that one instead.

#### Scenario: Agent failed
- **WHEN** Fish finishes the reply request as failed
- **THEN** the merge that waited for it is cancelled, and `main` is unchanged

#### Scenario: Comment while the agent resolves
- **WHEN** Fish has taken the reply request, a member comments "Wait, keep our version of the task model.", and Fish finishes the request as done
- **THEN** a second reply request is waiting, no runner is given the merge, and the merge can start once the second request is done

#### Scenario: Merge cancelled meanwhile
- **WHEN** a member cancels the merge that waits for Fish's reply request
- **THEN** Fish's request stays taken, and nothing is merged once it is done

## MODIFIED Requirements

### Requirement: Cancel a merge
Members SHALL be able to cancel a waiting merge from a signed-in session. Cancelling SHALL leave the request it waits for as it is. Cancelling a merge that is running or has ended SHALL leave it as it is.

#### Scenario: Cancel while waiting
- **WHEN** a member cancels the waiting merge of `export-csv`
- **THEN** the merge is cancelled by that member, and no runner is given it

#### Scenario: Archiving goes on
- **WHEN** `export-csv` has an archive request taken by Fish and a merge waiting for it, as merges asked for together with archiving before the two were separate steps do, and a member cancels the merge
- **THEN** the merge is cancelled, and the archive request is still taken by Fish

#### Scenario: Already running
- **WHEN** a member cancels a merge that a runner has taken
- **THEN** the merge is still running

### Requirement: Merges wait for the agent
Asking for a merge SHALL be refused with a validation error while an agent has taken a request of the change and not finished it. A waiting merge SHALL NOT start while that is so, or while the request it waits for is open, whether the archive request it was asked for with or the reply request of requirement "Resolve the conflicts of a merge". Otherwise it SHALL start, also when its change was archived meanwhile.

#### Scenario: Agent at work
- **WHEN** Fish has taken a reply request of `export-csv`, whose specs are archived, and a member asks to merge `export-csv`
- **THEN** the response is HTTP 422 with a validation error, and no merge is created

#### Scenario: Agent took a request meanwhile
- **WHEN** the merge of `export-csv` is waiting, Fish takes a reply request of `export-csv`, and "laptop" takes a merge
- **THEN** the response says that there is none, and once Fish has finished the request, "laptop" gets the merge

#### Scenario: Archived meanwhile
- **WHEN** the merge of `export-csv` is waiting, a member archives `export-csv`, and "laptop" takes a merge
- **THEN** it gets the merge of `export-csv`

### Requirement: Merge in change responses
Change lists and opening a change (spec `changes`) SHALL include the change's latest merge, or `null` when none was ever asked for: its target branch, strategy and state (waiting, running, done, failed or cancelled), who asked for it and when, the request it waits for or waited for, or `null`, when it ended, its commit, and for a failed one the reason, the files and the text.

#### Scenario: Failed merge
- **WHEN** a member opens `export-csv`, whose latest merge into `main` failed with a conflict in `app/models/task.rb`
- **THEN** the response contains that merge as failed, with the target `main`, the reason `conflict` and that file

#### Scenario: Never merged
- **WHEN** a member opens `add-tags`, for which no merge was asked
- **THEN** its merge is `null`

#### Scenario: Waiting for the agent to resolve conflicts
- **WHEN** a member opens `export-csv`, whose latest merge waits for Fish's reply request
- **THEN** the response contains that merge as waiting, with the id of that request

#### Scenario: Asked for by itself
- **WHEN** a member opens `export-csv`, whose latest merge was asked for with "Merge"
- **THEN** the merge names no request
