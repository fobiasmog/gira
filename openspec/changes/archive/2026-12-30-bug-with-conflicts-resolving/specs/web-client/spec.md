# web-client Specification Delta

## ADDED Requirements

### Requirement: Progress of a merge on the change page
While the latest merge waits for the open reply request it was asked for with (spec `change-merges`, "Resolve the conflicts of a merge"), the change page SHALL say, in place of the merge's state, that the conflicts with the target branch are being resolved and that the merge follows. It SHALL show a spinner beside the merge while an agent is at work on that request (requirement "Agent at work on the changes screen"), and while the merge is running.

#### Scenario: Agent resolving
- **WHEN** a member chose "Resolve conflicts" for the merge of `export-csv` into `main`, and Fish, who is online, has taken the reply request
- **THEN** the page shows a spinner and says that the conflicts with `main` are being resolved and that the merge follows, and offers "Cancel merge"

#### Scenario: Nobody at work yet
- **WHEN** the reply request is still waiting for Fish
- **THEN** the page says the same, without a spinner

#### Scenario: Merging
- **WHEN** Fish has finished the request as done, and a worker has taken the merge
- **THEN** without reloading, the page says that the branch is being merged into `main`, with a spinner

#### Scenario: Merge cancelled while resolving
- **WHEN** a member chooses "Cancel merge" while Fish resolves the conflicts
- **THEN** the page says that merging into `main` was cancelled, and Fish's request is still taken

#### Scenario: Other merge that waits
- **WHEN** a merge asked for with "Merge" waits for a worker, and a member's comment creates a reply request
- **THEN** the page says that the merge waits for a worker, and not that conflicts are being resolved

## MODIFIED Requirements

### Requirement: Resolve conflicts from the change page
While the latest merge of an open change failed with a conflict and the change has no open request, its page SHALL offer "Resolve conflicts" beside "Merge". Choosing it SHALL post a comment as the member that asks to resolve the conflicts, and names the target branch, the way of merging and the conflicting files. It SHALL also ask the change's agent for a reply and continue the merge (spec `change-merges`, "Resolve the conflicts of a merge").

#### Scenario: Ask the agent
- **WHEN** the squashed merge of `export-csv` into `main` failed with a conflict in `app/models/task.rb`, and a member chooses "Resolve conflicts"
- **THEN** the thread shows the member's comment naming `main` and `app/models/task.rb`, a reply request is open for the agent on `export-csv`, and the page shows no failure and offers neither "Resolve conflicts" nor "Merge"

#### Scenario: Resolved
- **WHEN** Fish resolves the conflict and finishes that request as done, and the worker merges
- **THEN** without reloading, the thread shows Fish's comment, and the page says that `export-csv` was merged into `main`, with the commit, and offers neither "Resolve conflicts" nor "Merge"

#### Scenario: Own words
- **WHEN** a member instead writes "Keep our version of the task model." in the thread
- **THEN** the comment is posted, Fish is asked to reply, no merge is asked for, and once Fish has replied the page shows the failure as before and offers "Resolve conflicts"

#### Scenario: Other failure
- **WHEN** the latest merge of `export-csv` failed because of uncommitted changes
- **THEN** the page offers "Merge" and no "Resolve conflicts"

#### Scenario: Conflicts left
- **WHEN** Fish instead finishes the request as done with a question, and the worker finds that the branch still conflicts
- **THEN** without reloading, the page shows the failure with the files that conflict, and offers "Resolve conflicts" and "Merge"

#### Scenario: Agent failed
- **WHEN** Fish finishes the request as failed
- **THEN** without reloading, the page says that merging into `main` was cancelled, and offers "Merge"
