# Spec Delta

## ADDED Requirements

### Requirement: Reset button on the change page
The page of an open change past the phase Idea SHALL offer "Reset to idea" next to the action that archives the change. The pages of changes in Idea and of archived changes SHALL NOT offer it.

#### Scenario: Offered
- **WHEN** a member opens the page of `export-csv`, which is in Proposed
- **THEN** the page offers "Reset to idea" next to the archive action

#### Scenario: Not offered
- **WHEN** a member opens the page of `add-tags`, which is in Idea, or of the archived change `fix-login`
- **THEN** the page does not offer "Reset to idea"

### Requirement: Confirm a reset
"Reset to idea" SHALL ask for confirmation in a dialog before anything is sent. The dialog SHALL say that only the name, the idea and the picked agent stay, that the thread, history, run logs and OpenSpec files are deleted, how many cards are deleted, and that this cannot be undone. When the change has a workspace, it SHALL name the branch that is deleted with its commits and say that uncommitted files are deleted. When an agent has taken the request, it SHALL say that the agent's work stops.

#### Scenario: What is lost
- **WHEN** a member chooses "Reset to idea" for `export-csv`, which has 4 cards and a workspace, and whose implement request Fish has taken
- **THEN** the dialog says that 4 cards, the branch `export-csv` with its commits and uncommitted files are deleted, that Fish's work stops, and that this cannot be undone

#### Scenario: Cancelled
- **WHEN** the member cancels the dialog
- **THEN** the dialog closes, and nothing is sent or changed

#### Scenario: Reset fails
- **WHEN** the member confirms, and the server refuses or cannot be reached
- **THEN** the page shows the error, and the dialog stays open

#### Scenario: Another change while the dialog is open
- **WHEN** the dialog is open, and the member goes back in the browser's history to the page of `add-labels`
- **THEN** the page of `add-labels` is shown with no dialog open, and nothing is reset

### Requirement: Change page after a reset
Once a member has reset a change from its page, the page SHALL show it as a change in Idea without being reloaded: its idea with the edit action, an empty thread and Log tab, no files, and no text left of the files, output or unsaved idea shown before. The project's board and changes screen SHALL no longer show its deleted cards.

#### Scenario: After confirming
- **WHEN** a member confirms the reset of `export-csv` while its page shows `proposal.md`
- **THEN** the page shows `export-csv` in Idea with its idea and an empty thread, and shows neither `proposal.md` nor "Reset to idea"

#### Scenario: Board afterwards
- **WHEN** the member then opens the board of `export-csv`
- **THEN** the board shows no cards

### Requirement: Workspace being discarded on the change page
While the change's workspace is discarding (spec `agent-workspaces`, "Discarding a workspace"), the change page SHALL say that the named runner still has to remove the old worktree and branch, that no step starts until then, and that a worker of that runner has to be running. It SHALL look for the end of the discard at least every 15 seconds while the page is visible.

#### Scenario: Waiting for the runner
- **WHEN** a member opens the page of `export-csv`, whose workspace is discarding on "laptop"
- **THEN** the page says that "laptop" is removing the old workspace and that the next step starts after that, and offers no command to resume a session

#### Scenario: Gone
- **WHEN** "laptop" confirms the discard while the page is shown
- **THEN** within 15 seconds the page shows no workspace, without being reloaded
