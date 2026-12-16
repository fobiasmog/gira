# Spec Delta

## ADDED Requirements

### Requirement: Check before merging
Before it merges by any strategy, the worker SHALL check whether the change's branch as a whole would change anything in the target branch. When it would not, the worker SHALL add no commit, SHALL leave the target branch where it is, and SHALL finish the merge as done without a commit. The check SHALL change no branch and no file. A conflict found by the check alone SHALL NOT fail a merge that its strategy can do without one.

#### Scenario: Squashed by hand before
- **WHEN** two commits of `export-csv` change the same line one after the other, a person has squashed the branch into `main` by hand, and the strategy is `rebase`
- **THEN** `main` is unchanged, and the merge is done without a commit

#### Scenario: Commits that cancel out
- **WHEN** the second of two commits of `export-csv` takes back what the first one did, whether or not `main` has moved on since
- **THEN** by every strategy, `main` is unchanged, and the merge is done without a commit

#### Scenario: First commit already there
- **WHEN** two commits of `export-csv` change the same line one after the other, `main` has only the first, picked by hand, and the strategy is `rebase`
- **THEN** `main` has one new commit, the second

#### Scenario: Conflict
- **WHEN** `export-csv` and `main` both changed the same line since the branch was cut
- **THEN** by every strategy, the merge fails with the reason `conflict`, no commit is added, the files in the clone are unchanged, and no merge or rebase is left unfinished there
