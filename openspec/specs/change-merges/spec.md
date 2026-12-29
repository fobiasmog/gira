# change-merges Specification

## Purpose

Lets people merge the branch of a change from Goalner, once its specs are archived and before they archive the change, and see how the merge went. While the change is open, its agent can still resolve conflicts. The merge is done by the runner whose machine has the branch, since the branch exists nowhere else.

## Requirements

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

### Requirement: Outcome of a merge
The runner that took a merge SHALL finish it as done, with the commit the target branch is at or with none when there was nothing to merge, or as failed, with one reason: `conflict`, `target_missing`, `branch_missing`, `uncommitted`, `target_in_use` or `error`. With a failure it SHALL be able to give up to 100 file paths and a text of at most 2,000 characters. Finishing a merge that is not running SHALL be refused with a validation error. Another runner SHALL receive HTTP 404.

#### Scenario: Done
- **WHEN** "laptop" finishes the merge of `export-csv` as done with the commit `a1b2c3…`
- **THEN** the merge is done with that commit

#### Scenario: Conflict
- **WHEN** "laptop" finishes it as failed with the reason `conflict` and the file `app/models/task.rb`
- **THEN** the merge is failed with that reason and that file, and a member can ask for another merge

#### Scenario: Not running
- **WHEN** "laptop" finishes a merge that has already ended
- **THEN** the response is HTTP 422 with a validation error, and the merge is unchanged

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

### Requirement: Nothing left to merge
Nothing SHALL be left to merge of a change once its latest merge is done and went into the change's base branch, with a commit or with nothing to merge, or failed with the reason `branch_missing`, whatever its target branch. Asking for another merge of the change, into any branch, SHALL then be refused with a validation error that says why, and SHALL change nothing.

#### Scenario: Merged
- **WHEN** the merge of `export-csv` into its base branch `main` is done with the commit `a1b2c3…`, and a member asks to merge it into `main` again, from a page that was open before
- **THEN** the response is HTTP 422 with a validation error saying that the change is already merged into `main`, and no merge is created

#### Scenario: Already merged by hand
- **WHEN** the merge of `export-csv` into `main` is done without a commit, because there was nothing to merge, and a member asks for another
- **THEN** the response is HTTP 422 with a validation error, and no merge is created

#### Scenario: Branch gone
- **WHEN** the merge of `export-csv` into `release` failed with the reason `branch_missing`, and a member asks to merge it into `main`
- **THEN** the response is HTTP 422 with a validation error saying that the runner's clone no longer has the branch, and no merge is created

#### Scenario: Merged into another branch
- **WHEN** the merge of `export-csv`, whose base branch is `main`, into `release` is done, and a member asks to merge it into `main`
- **THEN** `export-csv` has a new waiting merge into `main`

#### Scenario: Undone in git
- **WHEN** the merge of `export-csv` into `main` is done, a person takes it back out of `main` in git, and a member asks for another
- **THEN** the response is HTTP 422 with a validation error, and no merge is created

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

### Requirement: Work after a merge
Once an agent has taken a request of the change since a runner took its latest merge, and that merge is done, something SHALL be left to merge again, whatever requirement "Nothing left to merge" says.

#### Scenario: Worked on since
- **WHEN** the merge of `export-csv` into `main` is done, Fish then takes a reply request and finishes it, and a member asks to merge `export-csv` into `main`
- **THEN** `export-csv` has a new waiting merge into `main`

### Requirement: Whether something is left to merge
Opening a change (spec `changes`) SHALL say whether something is left to merge of it: it has a workspace, and its latest merge left something (requirement "Nothing left to merge") or an agent has worked on it since (requirement "Work after a merge"). Nothing is left to merge while its workspace is discarding (spec `agent-workspaces`, "Discarding a workspace").

#### Scenario: Failed with a conflict
- **WHEN** a member opens `export-csv`, whose latest merge failed with a conflict
- **THEN** the response says that something is left to merge

#### Scenario: Merged
- **WHEN** a member opens `export-csv`, whose latest merge into its base branch is done, and no agent has worked on it since
- **THEN** the response says that nothing is left to merge

#### Scenario: No workspace
- **WHEN** a member opens `add-tags`, which never had a workspace
- **THEN** the response says that nothing is left to merge

#### Scenario: Archived while discarding
- **WHEN** a member resets `export-csv`, archives it while its workspace is discarding, and reopens it
- **THEN** reopening is refused with a validation error, since nothing is left to merge, and the workspace stays discarding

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
