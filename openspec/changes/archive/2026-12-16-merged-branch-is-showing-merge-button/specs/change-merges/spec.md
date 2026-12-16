# Spec Delta

## ADDED Requirements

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

## MODIFIED Requirements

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
