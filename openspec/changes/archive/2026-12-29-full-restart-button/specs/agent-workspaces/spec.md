# Spec Delta

## ADDED Requirements

### Requirement: Discarding a workspace
A reset (spec `change-reset`) SHALL put the change's active workspace in the state discarding, on the runner that holds it. A runner SHALL be able to list its discarding workspaces, apart from its workspaces to remove, and to confirm that one is discarded, after which the change SHALL have no workspace. Confirming a workspace in any other state SHALL be refused with a validation error. Another runner SHALL receive HTTP 404.

#### Scenario: Listed for its runner
- **WHEN** a member resets `export-csv`, whose workspace is active on "laptop"
- **THEN** "laptop" finds that workspace in its list of workspaces to discard and not in its list of workspaces to remove, and "desktop" finds it in neither

#### Scenario: Confirmed
- **WHEN** "laptop" confirms that the workspace of `export-csv` is discarded
- **THEN** opening `export-csv` shows the workspace `null`, and a runner can record a new workspace for it once an agent is on it

#### Scenario: Active workspace
- **WHEN** "laptop" confirms that the active workspace of `add-labels` is discarded
- **THEN** the request is rejected with a validation error, and the workspace stays active

#### Scenario: Archived meanwhile
- **WHEN** a member archives `export-csv` while its workspace is discarding
- **THEN** the workspace stays in the list of workspaces to discard of "laptop", and the change cannot be merged

### Requirement: Discarding on a revoked runner
A discarding workspace SHALL NOT outlive its runner's access. When a change is reset whose workspace is on a revoked runner, and when a runner with discarding workspaces is revoked (spec `agent-runners`), the change SHALL have no workspace from then on. The files on that machine stay as they are.

#### Scenario: Runner revoked earlier
- **WHEN** the owner of "laptop" revoked it, and a member resets `export-csv`, whose workspace is on "laptop"
- **THEN** `export-csv` has no workspace, and its next request can be taken through another runner

#### Scenario: Runner revoked while discarding
- **WHEN** the workspace of `export-csv` is discarding on "laptop", and the owner of "laptop" revokes it
- **THEN** `export-csv` has no workspace, and its waiting request can be taken through another runner

### Requirement: Session after a reset
A reset SHALL end the stint of the agent on the change, and its session id. The next stint on the change SHALL get a new session id, also when the same agent comes onto it.

#### Scenario: Same agent after a reset
- **WHEN** Fish was on `export-csv` with a session id, a member resets `export-csv` and asks for an explore request, and Fish takes it once the workspace is gone
- **THEN** the returned request names another session id, and it is not marked as a restart

## MODIFIED Requirements

### Requirement: Workspace in change responses
Change lists and opening a change (spec `changes`), taken requests (spec `change-requests`, "Take a request") and leases (spec `agent-runners`, "Lease an agent") SHALL include the change's workspace: the name of its runner, its path, branch and base branch, its state (active, kept, removed or discarding), and its latest checkpoint with its time, or `null` when no checkpoint was reported. A change that never had a workspace, or whose workspace was discarded, SHALL show `null`.

#### Scenario: Open a change with a workspace
- **WHEN** a member opens `export-csv`, whose workspace is active on "laptop"
- **THEN** the response names "laptop", the workspace's path, its branch `export-csv`, its base branch `main`, the state active and its latest checkpoint

#### Scenario: No workspace
- **WHEN** a member opens `add-tags`, which is in Idea
- **THEN** its workspace is `null`

#### Scenario: Discarding
- **WHEN** a member opens `export-csv`, which was reset and whose workspace "laptop" has not discarded yet
- **THEN** the response names "laptop", the workspace's path and branch, and the state discarding
