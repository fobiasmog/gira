# Spec Delta

## MODIFIED Requirements

### Requirement: Merge an archived change
The page of an archived change that has a workspace SHALL offer a "Merge" button while the change has no open merge and something is left to merge (spec `change-merges`, "Nothing left to merge"), with an arrow whose menu offers "Merge" and "Rebase and merge". It SHALL work as the archive button's menu and dialog do, and ask for a merge only.

#### Scenario: Merge later
- **WHEN** a member opens the page of `export-csv`, which was archived yesterday without a merge, chooses "Merge" and confirms
- **THEN** the page shows the merge into `main` as waiting

#### Scenario: Try again
- **WHEN** the latest merge of `export-csv` failed with a conflict, and a member opens its page
- **THEN** the page shows the failure and offers "Merge"

#### Scenario: No workspace
- **WHEN** a member opens the page of the archived change `fix-login`, which never had a workspace
- **THEN** no merge is offered

#### Scenario: Merged
- **WHEN** a member asks on the page of `export-csv` to merge it into its base branch `main`, and the worker merges it as `a1b2c3d…`
- **THEN** without reloading, the page says that it was merged into `main` as `a1b2c3d`, and offers neither "Merge" nor its arrow

#### Scenario: Already merged by hand
- **WHEN** a member chooses "Merge" for `export-csv`, which a person has already merged into `main` by hand, and the worker finds nothing to merge
- **THEN** the page says that there was nothing to merge, and offers neither "Merge" nor its arrow

#### Scenario: Branch gone
- **WHEN** the latest merge of `export-csv` failed because the clone no longer has its branch
- **THEN** the page says so, and offers neither "Merge" nor its arrow

#### Scenario: Merged into another branch
- **WHEN** the latest merge of `export-csv`, whose base branch is `main`, went into `release`
- **THEN** the page says that it was merged into `release`, and offers "Merge"
