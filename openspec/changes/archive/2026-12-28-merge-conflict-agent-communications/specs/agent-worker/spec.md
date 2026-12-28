# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: Merge archived changes`
- TO: `### Requirement: Merge the changes of a runner`

## MODIFIED Requirements

### Requirement: One request per run
The worker's instructions SHALL tell the agent to do the step that the request's kind asks for on its change (explore, propose, reply, implement or archive) in the workspace. They SHALL tell it to commit only on the change's branch and never to push, open pull requests or merge into another branch. They SHALL tell it to finish the request with `finishRequest` and one comment, and to end its turn after finishing. They SHALL also tell it never to take another request, and to stop without finishing when it is told that its context is full and its change is blocked. The worker SHALL never finish a request that its run finished.

#### Scenario: Finished by the run
- **WHEN** a run finishes the explore request of `export-csv` with its questions and ends
- **THEN** the request is done with the run's comment, and the worker posts nothing on `export-csv`

### Requirement: Remove finished workspaces
When it starts, and in each round while it waits for requests, the worker SHALL list its runner's workspaces to remove (spec `agent-workspaces`, "Removing workspaces"). For each one, it SHALL run the repository's detach hook, `bin/goalner-detach` in the workspace, when it exists and is executable. It SHALL then remove the worktree without forcing and mark the workspace as removed. When the worktree holds uncommitted changes, it SHALL leave it in place and mark the workspace as kept. When the path no longer exists, it SHALL mark the workspace as removed. The branch SHALL stay.

#### Scenario: Archived change
- **WHEN** a member archives `export-csv`, its worktree holds no uncommitted changes, and Fish's worker waits for requests on "laptop"
- **THEN** within 15 seconds the detach hook has run, the worktree is gone, the branch `export-csv` still exists, and the workspace is removed

#### Scenario: Uncommitted changes
- **WHEN** the worktree of the archived change `fix-login` holds an uncommitted file
- **THEN** the worktree stays in place, and the workspace of `fix-login` is kept

#### Scenario: Specs archived
- **WHEN** Fish finishes the archive request of `export-csv` as done
- **THEN** the worktree of `export-csv` stays in place, and its workspace is active

### Requirement: Merge the changes of a runner
When it starts, and in each round while it waits for requests, the worker SHALL take its runner's merges (spec `change-merges`, "Take a merge") one after another, carry each out in the project's clone, and report its outcome. It SHALL use git alone and start no Claude Code process. It SHALL push nothing and SHALL leave the change's own branch as it is. On one machine, one worker of a runner at a time SHALL merge; the others SHALL carry on without waiting for it.

#### Scenario: After archiving
- **WHEN** Fish has finished the archive request of `export-csv` as done, Fish's worker waits for requests, and a member asks to merge `export-csv` into `main`
- **THEN** the worker merges the branch `export-csv` into `main` in the TEST clone, the merge is done with the commit `main` is at, and the workspace of `export-csv` stays as it is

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

## ADDED Requirements

### Requirement: Workspaces that cannot be removed
A workspace that is kept, or whose detach hook failed, SHALL be tried again when a worker starts, and SHALL NOT be tried or reported in every round.

#### Scenario: Kept
- **WHEN** the workspace of the archived change `fix-login` was kept because of an uncommitted file, and Fish's worker waits for requests
- **THEN** the worker prints nothing more about it, and tries it again when it is next started

### Requirement: Workspaces in use are not removed
No worker SHALL remove a workspace while a worker on the same machine works in it, its attach hook included. It SHALL be removed in a later round. On one machine, one worker of a runner at a time SHALL remove workspaces.

#### Scenario: Archived during a run
- **WHEN** a member archives `export-csv` while Fish's run works in its workspace, and Heron's worker waits for requests on the same machine
- **THEN** the workspace stays until Fish's worker has stopped the run, and is then removed once

### Requirement: Resolving conflicts in a run
The worker's instructions SHALL tell the agent how to resolve the conflict of a failed merge when people ask for it in the thread. It SHALL bring the merge's target branch into the change's branch: by a merge for the strategies `squash` and `merge`, by rebasing the change's branch for `rebase`. It SHALL then commit and say in its comment how it resolved each file, or ask when it cannot tell which side is right. It SHALL leave the target branch as it is.

#### Scenario: Squash or merge
- **WHEN** the merge of `export-csv` into `main` by `squash` failed with a conflict in `app/models/task.rb`, a member asks Fish to resolve it, and Fish finishes the reply request as done
- **THEN** the branch `export-csv` holds a merge of `main` with the conflict resolved, `main` is unchanged, and Fish's comment says how `app/models/task.rb` was resolved

#### Scenario: Rebase
- **WHEN** the same merge was asked for with the strategy `rebase`
- **THEN** the commits of `export-csv` are on top of `main`, with no merge commit, and `main` is unchanged

#### Scenario: Merged afterwards
- **WHEN** a member then asks for the same merge again, and `main` has not moved since
- **THEN** the merge is done without a conflict
