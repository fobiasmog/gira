# Spec Delta

## MODIFIED Requirements

### Requirement: Removing workspaces
A runner SHALL be able to list its workspaces that are active or kept and whose changes are archived. It SHALL be able to mark such a workspace as removed, or as kept when the worktree could not be removed because it holds uncommitted changes. A removed workspace SHALL stay so while its change is archived. A kept workspace SHALL stay in the list until it is marked as removed. A workspace of an open change SHALL NOT be marked as removed or kept, which SHALL be refused with a validation error.

#### Scenario: To remove
- **WHEN** `export-csv` was archived with an active workspace on "laptop", and "laptop" lists its workspaces to remove
- **THEN** the list holds the workspace of `export-csv`

#### Scenario: Removed
- **WHEN** "laptop" marks that workspace as removed
- **THEN** opening `export-csv` shows the workspace as removed, and it is no longer listed for removal

#### Scenario: Kept
- **WHEN** "laptop" marks that workspace as kept
- **THEN** opening `export-csv` shows it as kept, and it is still listed for removal

#### Scenario: Open change
- **WHEN** "laptop" marks the workspace of the open change `add-tags` as removed
- **THEN** the request is rejected with a validation error, and the workspace stays active

## ADDED Requirements

### Requirement: Workspace of a reopened change
When a change is reopened (spec `changes`, "Reopen a change"), its workspace SHALL be active again, whether it was active, kept or removed, on the same runner and with the same path and branch.

#### Scenario: Removed before
- **WHEN** a member reopens `export-csv`, whose workspace on "laptop" was removed
- **THEN** opening `export-csv` shows its workspace as active on "laptop", and "laptop" no longer lists it for removal

#### Scenario: Next request
- **WHEN** a member comments on the reopened `export-csv`, and Heron, leased to "laptop", takes the reply request
- **THEN** the request names the workspace with its earlier path and branch, and the worker works there
