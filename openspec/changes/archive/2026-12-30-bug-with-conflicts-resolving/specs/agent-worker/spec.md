# agent-worker Specification Delta

## ADDED Requirements

### Requirement: Outcome of resolving conflicts in a run
The worker's instructions SHALL tell the agent that Goalner merges by itself once it has resolved the conflicts and finished the request as done (spec `change-merges`, "Resolve the conflicts of a merge"). They SHALL tell it to finish the request as failed when its resolution does not pass the tests and it cannot fix that, and to leave the branch as it was before resolving when it asks.

#### Scenario: Questions
- **WHEN** Fish cannot tell which side of `app/models/task.rb` is right
- **THEN** Fish finishes the request as done with its questions, and the branch `export-csv` is at the commit it was at before, with no unfinished merge or rebase

#### Scenario: Tests fail
- **WHEN** Fish has resolved the conflict, and the tests fail in a way that Fish cannot fix
- **THEN** Fish finishes the request as failed, and `main` is unchanged

### Requirement: Conflicts resolved only when asked with the button
The worker's instructions SHALL tell the agent to resolve the conflicts of a merge only in the reply request that the change's waiting merge waits for (spec `change-merges`, "Resolve the conflicts of a merge"). For any other comment on a change whose latest merge failed with a conflict, they SHALL tell it to answer, to leave the conflicts as they are, and to say that "Resolve conflicts" on the change page starts resolving them.

#### Scenario: Questions answered
- **WHEN** Fish asked which side of `app/models/task.rb` is right, the merge failed with the conflict again, and a member answers "Ours." in the thread
- **THEN** Fish's reply says that "Resolve conflicts" starts resolving, and the branch `export-csv` still conflicts with `main`

#### Scenario: Button pressed after the answer
- **WHEN** the member then chooses "Resolve conflicts"
- **THEN** Fish resolves `app/models/task.rb` as the member answered

## MODIFIED Requirements

### Requirement: Resolving conflicts in a run
The worker's instructions SHALL tell the agent how to resolve the conflict of a failed merge when people ask for it with "Resolve conflicts". It SHALL bring the merge's target branch into the change's branch: by a merge for the strategies `squash` and `merge`, by rebasing the change's branch for `rebase`. It SHALL then commit and say in its comment how it resolved each file, or ask when it cannot tell which side is right. It SHALL leave the target branch as it is.

#### Scenario: Squash or merge
- **WHEN** the merge of `export-csv` into `main` by `squash` failed with a conflict in `app/models/task.rb`, a member chooses "Resolve conflicts", and Fish finishes the reply request as done, before the merge that follows has started
- **THEN** the branch `export-csv` holds a merge of `main` with the conflict resolved, `main` is unchanged, and Fish's comment says how `app/models/task.rb` was resolved

#### Scenario: Rebase
- **WHEN** the same merge was asked for with the strategy `rebase`
- **THEN** the commits of `export-csv` are on top of `main`, with no merge commit, and `main` is unchanged

#### Scenario: Merged afterwards
- **WHEN** the merge that follows is then done, and `main` has not moved since
- **THEN** it is done without a conflict
