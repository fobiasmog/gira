# Spec Delta

## ADDED Requirements

### Requirement: Merge archived changes
When it starts, and in each round while it waits for requests, the worker SHALL take its runner's merges (spec `change-merges`, "Take a merge") one after another, carry each out in the project's clone, and report its outcome. It SHALL use git alone and start no Claude Code process. It SHALL push nothing and SHALL leave the change's own branch as it is. On one machine, one worker of a runner at a time SHALL merge; the others SHALL carry on without waiting for it.

#### Scenario: After archiving
- **WHEN** Fish finishes the archive request of `export-csv` as done, and `export-csv` has a waiting merge into `main`
- **THEN** once the run has ended, Fish's worker merges the branch `export-csv` into `main` in the TEST clone before it works on another request, and the merge is done with the commit `main` is at

#### Scenario: Busy worker
- **WHEN** a merge is asked for while the only worker of "laptop" works on a request
- **THEN** the merge stays waiting, and the worker carries it out after it has finished with that request

#### Scenario: Two workers on one machine
- **WHEN** the workers of Fish and Heron both wait for requests on "laptop", and a merge is asked for
- **THEN** one of them carries it out, once

#### Scenario: Killed while merging
- **WHEN** the worker was killed after it moved `main` and before it reported the outcome, and a worker of "laptop" starts
- **THEN** it takes the merge again, finds nothing left to merge, adds no commit, and finishes the merge as done

#### Scenario: No clone
- **WHEN** the runner's configuration no longer has a clone for the merge's project
- **THEN** the merge fails with the reason `error` and a text that names the project

### Requirement: Merge strategies
The worker SHALL carry out a merge by its strategy:
- `squash` adds one commit with all that the change's branch adds;
- `merge` adds a merge commit, or only moves the target branch forward when it has no commits of its own since;
- `rebase` adds the branch's commits, with their authors and messages, leaving out merge commits and those the target already has.

When the target branch already has everything, the merge SHALL be done without a commit.

#### Scenario: Squash
- **WHEN** `export-csv` has five commits, `main` has moved on since, and the strategy is `squash`
- **THEN** `main` has one new commit, whose only parent is the earlier head of `main`

#### Scenario: Merge commit
- **WHEN** `main` has moved on since `export-csv` was cut from it, and the strategy is `merge`
- **THEN** `main` has a new merge commit with the earlier head of `main` and the head of `export-csv` as its parents

#### Scenario: Fast-forward
- **WHEN** `main` has no commit that `export-csv` lacks, and the strategy is `merge`
- **THEN** `main` is at the head of `export-csv`, with no merge commit

#### Scenario: Rebase
- **WHEN** `export-csv` has five commits, `main` has moved on since, and the strategy is `rebase`
- **THEN** `main` has five new commits with the authors and messages of the five, and the branch `export-csv` is where it was

#### Scenario: Nothing to merge
- **WHEN** everything in `export-csv` is already in `main`
- **THEN** `main` is unchanged, and the merge is done without a commit

### Requirement: Message of a squashed commit
A squashed commit SHALL have the message of the branch's commit when the branch has only one. Otherwise its message SHALL be the change's name, followed by the first line of each of the branch's commits, oldest first, and by each co-author they name, once. Its author SHALL be the git identity of the clone.

#### Scenario: Several commits
- **WHEN** `export-csv` has the commits "Add the export" and "Document the export", both with the same co-author, and is squashed
- **THEN** the new commit's message starts with the line `export-csv`, lists both first lines, and names the co-author once

#### Scenario: One commit
- **WHEN** the only commit of `fix-login` has the message "Fix the login redirect", and it is squashed
- **THEN** the new commit has that message

### Requirement: Target branch checked out
When the target branch is checked out in a working copy, the files there SHALL follow the merge, and uncommitted changes to files it does not touch SHALL be kept. When the merge would overwrite uncommitted changes or untracked files, or another git operation is unfinished there, it SHALL fail with the reason `uncommitted`. When that working copy is a change's workspace, it SHALL fail with the reason `target_in_use`.

#### Scenario: Main is checked out
- **WHEN** `main` is checked out in the TEST clone with an uncommitted edit of `README.md`, and the merge of `export-csv` does not touch `README.md`
- **THEN** the clone's files are those of the new `main`, and the edit of `README.md` is still there, uncommitted

#### Scenario: Uncommitted work in the way
- **WHEN** the clone, on `main`, holds an uncommitted edit of `app/models/task.rb`, which `export-csv` changes too
- **THEN** the merge fails with the reason `uncommitted` and git's message naming the file, and `main` and the edit are unchanged

#### Scenario: Another change's branch
- **WHEN** the target branch is `add-tags`, which is checked out in the workspace of the change `add-tags`
- **THEN** the merge fails with the reason `target_in_use`, and that workspace is unchanged

### Requirement: Failed merges change nothing
A failed merge SHALL leave every branch and every working copy as it was. When the changes conflict, the worker SHALL report the reason `conflict` with the files that conflict. When the target branch or the change's branch does not exist in the clone, it SHALL report `target_missing` or `branch_missing`. When the target branch moves while the worker merges, the worker SHALL start the merge over.

#### Scenario: Conflict
- **WHEN** `export-csv` and `main` both changed the same lines of `app/models/task.rb` since the branch was cut
- **THEN** the merge fails with the reason `conflict` and the file `app/models/task.rb`, and `main`, its files and `export-csv` are unchanged

#### Scenario: Conflict in the middle of a rebase
- **WHEN** the third of five commits of `export-csv` conflicts with `main`, and the strategy is `rebase`
- **THEN** the merge fails with the reason `conflict`, the files and the commit that conflicts, and `main` has none of the five commits

#### Scenario: Unknown target branch
- **WHEN** the target branch is `relase`, which does not exist in the clone
- **THEN** the merge fails with the reason `target_missing`, and no branch `relase` is created

#### Scenario: Someone commits meanwhile
- **WHEN** a person commits on `main` after the worker has prepared the merge and before it moves `main`
- **THEN** the worker prepares the merge again from the new `main`, and the person's commit is kept
