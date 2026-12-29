# Spec Delta

## ADDED Requirements

### Requirement: Discard workspaces of reset changes
When it starts, and before each round of takes while it waits, the worker SHALL list its runner's workspaces to discard (spec `agent-workspaces`, "Discarding a workspace"). For each one it SHALL run the detach hook as for a finished workspace, remove the worktree with any uncommitted and untracked files, delete the local branch with its commits, and then confirm the discard. A failing detach hook SHALL be printed and SHALL NOT stop the discard. Branches on a remote SHALL stay.

#### Scenario: Reset change
- **WHEN** a member resets `export-csv`, whose worktree on "laptop" holds commits and an uncommitted file, and Fish's worker on "laptop" is waiting for requests
- **THEN** within seconds the detach hook has run, the worktree and the branch `export-csv` are gone, and the change has no workspace

#### Scenario: Explored again
- **WHEN** a member then asks for an explore request on `export-csv`, and Fish's worker takes it
- **THEN** a new worktree is created on a new branch `export-csv` cut from `main`, and Claude Code starts with a new session id and without the "context lost", "files lost" and "restarted" notes

#### Scenario: Worker was stopped
- **WHEN** `export-csv` is reset while no worker of "laptop" runs, and Fish's worker then starts there
- **THEN** the worker discards the workspace before it takes a request

#### Scenario: Detach hook fails
- **WHEN** `bin/goalner-detach` of the discarded workspace exits with status 1
- **THEN** the worker prints the end of its output, and removes the worktree and the branch all the same

#### Scenario: Files already gone
- **WHEN** the path of the workspace to discard no longer exists, and its branch does
- **THEN** the worker deletes the branch and confirms the discard

### Requirement: No discard under a running step
The worker SHALL NOT discard a workspace while a worker on the same machine is still working in it, its run or attach hook being stopped included. It SHALL try again in a later round.

#### Scenario: Reset during a run
- **WHEN** Fish's run works in the workspace of `export-csv`, a member resets `export-csv`, and Heron's worker of the same runner is waiting for requests
- **THEN** Fish's worker stops the run within 5 seconds of the reset as for a cancelled request, and the worktree is removed only after the run has ended

### Requirement: Discard that cannot be done
When the worktree or the branch cannot be removed, because the path holds something other than a worktree of the project's clone, the branch is checked out in another working copy, or git fails, the worker SHALL leave what it could not remove, SHALL NOT confirm the discard, and SHALL print the reason once for each worker start. It SHALL try again in later rounds, and SHALL go on taking requests of other changes.

#### Scenario: Branch checked out by a person
- **WHEN** a person has checked out the branch `export-csv` in the project's clone, and `export-csv` is reset
- **THEN** the branch and the person's working copy stay, the worker prints why, and the change stays held

#### Scenario: Branch free again
- **WHEN** that person then checks out `main` in the clone
- **THEN** the worker deletes the branch in a later round and confirms the discard
