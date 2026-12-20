## MODIFIED Requirements

### Requirement: Merges that cannot be done
Asking for a merge SHALL be refused with a validation error and SHALL change nothing when:
- the change is not archived, with an error that says to archive it first;
- the change has no workspace (spec `agent-workspaces`), so that no runner has its branch;
- the runner of its workspace is revoked;
- the target branch is empty, longer than 255 characters or no valid git branch name;
- the target branch is the change's own branch.

#### Scenario: Open change
- **WHEN** a member asks to merge `export-csv`, which is in Done and not archived, into `main`
- **THEN** the response is HTTP 422 with a validation error saying that the change has to be archived first, and neither a merge nor an archive request is created

#### Scenario: No workspace
- **WHEN** a member asks for a merge of the archived change `fix-login`, which no runner ever worked on
- **THEN** the response is HTTP 422 with a validation error, and no merge is created

#### Scenario: Invalid branch name
- **WHEN** a member asks to merge `export-csv` into `--force`
- **THEN** the response is HTTP 422 with a validation error on the target branch

#### Scenario: Own branch
- **WHEN** a member asks to merge `export-csv`, whose branch is `export-csv`, into `export-csv`
- **THEN** the response is HTTP 422 with a validation error on the target branch

#### Scenario: Revoked runner
- **WHEN** the runner "laptop", which has the workspace of `export-csv`, was revoked, and a member asks for a merge of `export-csv`
- **THEN** the response is HTTP 422 with a validation error, and no merge is created

## REMOVED Requirements

### Requirement: Archive and merge
**Reason**: Archiving and merging are two steps: the archive request first, then a merge of the archived change (requirement "Ask for a merge"). Asking for both at once is refused (requirement "Merges that cannot be done").
**Migration**: Ask for "Archive and sync specs", and once the change is archived, ask for its merge. Merges that were asked for together with an archive request before this change still wait for that request: they can be taken once the change is archived, and are cancelled by whoever ends the request in any other way, as before.
