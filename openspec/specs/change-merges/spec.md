# change-merges Specification

## Purpose

Lets people merge the branch of a change from Goalner, when they archive it or later, and see how the merge went. The merge is done by the runner whose machine has the branch, since the branch exists nowhere else.

## Requirements

### Requirement: Ask for a merge
A signed-in member SHALL be able to ask for a merge of an archived change of their project, giving a target branch and a strategy: `squash`, `merge` or `rebase`. Goalner SHALL record who asked and when, and the merge SHALL be waiting. A merge that is waiting or running is open, and a change SHALL have at most one open merge. Once a merge has ended, another SHALL be possible, unless nothing is left to merge. A request made with any token SHALL receive HTTP 403, so agents SHALL NOT merge.

#### Scenario: Ask
- **WHEN** a member asks to merge the archived change `export-csv` into `main` with the strategy `squash`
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
- the change has no workspace (spec `agent-workspaces`), so that no runner has its branch;
- the runner of its workspace is revoked;
- the target branch is empty, longer than 255 characters or no valid git branch name;
- the target branch is the change's own branch.

#### Scenario: No workspace
- **WHEN** a member asks for a merge of the archived change `fix-login`, which no runner ever worked on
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

### Requirement: Archive and merge
Asking for a merge of an open change SHALL ask for its archive request in the same step, under the rules of spec `change-requests`, "Ask for a step", with the optional comment that goes with it. When the archive request is refused, no merge SHALL be created. The merge SHALL wait until the archive request is done. When the archive request fails or is cancelled in any way, the merge SHALL be cancelled by whoever ended the request.

#### Scenario: Both asked for
- **WHEN** a member asks to merge the open change `export-csv` into `main`, with the comment "Ship it."
- **THEN** the comment is posted, `export-csv` has a waiting archive request and a waiting merge, and no runner is given the merge yet

#### Scenario: Archived
- **WHEN** agent Fish finishes that archive request as done
- **THEN** `export-csv` is archived, and the runner of its workspace can take the merge

#### Scenario: Archiving failed
- **WHEN** Fish finishes that archive request as failed
- **THEN** `export-csv` is open, and its merge is cancelled by Fish

#### Scenario: Request cancelled
- **WHEN** a member cancels that archive request
- **THEN** the merge is cancelled by that member

#### Scenario: Archive only meanwhile
- **WHEN** a member archives `export-csv` with "Archive only" while that archive request is open
- **THEN** `export-csv` is archived, and its archive request and its merge are cancelled by that member

#### Scenario: Another request is open
- **WHEN** Fish has taken the implement request of `export-csv`, and a member asks for a merge of `export-csv`
- **THEN** the response is HTTP 422 with a validation error, and neither an archive request nor a merge is created

### Requirement: Cancel a merge
Members SHALL be able to cancel a waiting merge from a signed-in session. Cancelling SHALL leave the change's archive request as it is. Cancelling a merge that is running or has ended SHALL leave it as it is.

#### Scenario: Cancel while waiting
- **WHEN** a member cancels the waiting merge of the archived change `export-csv`
- **THEN** the merge is cancelled by that member, and no runner is given it

#### Scenario: Archiving goes on
- **WHEN** `export-csv` has an archive request taken by Fish and a merge waiting for it, and a member cancels the merge
- **THEN** the merge is cancelled, and the archive request is still taken by Fish

#### Scenario: Already running
- **WHEN** a member cancels a merge that a runner has taken
- **THEN** the merge is still running

### Requirement: Take a merge
A runner (spec `agent-runners`) SHALL be able to take the next merge of the changes whose workspaces it recorded: the one it took and has not finished, otherwise the oldest waiting one whose change is archived. The merge SHALL then be running. The response SHALL name the merge's target branch and strategy, the change's branch, the change and its project, or SHALL say that there is none. A merge of a change whose workspace is on another runner SHALL never be returned.

#### Scenario: Take
- **WHEN** the workspace of the archived change `export-csv` was on "laptop", its merge is waiting, and "laptop" takes a merge
- **THEN** the response names the merge with its target `main`, its strategy, the branch `export-csv` and the project TEST, and the merge is running

#### Scenario: Other runner
- **WHEN** "desktop" takes a merge while only that merge is waiting
- **THEN** the response says that there is none, and the merge is still waiting

#### Scenario: Taken before a crash
- **WHEN** "laptop" took the merge of `export-csv` and never reported its outcome, and takes a merge again
- **THEN** it gets the merge of `export-csv` again

#### Scenario: Change not archived yet
- **WHEN** the merge of `export-csv` waits for its archive request, and "laptop" takes a merge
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
Change lists and opening a change (spec `changes`) SHALL include the change's latest merge, or `null` when none was ever asked for: its target branch, strategy and state (waiting, running, done, failed or cancelled), who asked for it and when, when it ended, its commit, and for a failed one the reason, the files and the text.

#### Scenario: Failed merge
- **WHEN** a member opens `export-csv`, whose latest merge into `main` failed with a conflict in `app/models/task.rb`
- **THEN** the response contains that merge as failed, with the target `main`, the reason `conflict` and that file

#### Scenario: Never merged
- **WHEN** a member opens `add-tags`, for which no merge was asked
- **THEN** its merge is `null`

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
