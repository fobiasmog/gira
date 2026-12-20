## MODIFIED Requirements

### Requirement: Merge dialog
Both choices of the merge button (requirement "Merge an archived change") SHALL open a dialog before anything is asked for. The dialog SHALL have a field for the target branch, filled with the change's base branch, and SHALL say what will happen, by the choice and the squash checkbox (requirement "Squash checkbox"), that it happens in the clone on the named runner, and that nothing is pushed. A refusal SHALL be shown in the dialog, which stays open. Cancelling SHALL ask for nothing.

#### Scenario: Archive and merge
- **WHEN** a member chooses "Archive and sync specs" for `export-csv`, which is in Done, and once it is archived chooses "Merge" and confirms the dialog with the branch `main`
- **THEN** no dialog opened for archiving, and the page shows the merge into `main` as waiting

#### Scenario: Another branch
- **WHEN** a member replaces `main` with `release` in the dialog and confirms
- **THEN** the merge asked for has the target branch `release`

#### Scenario: Invalid branch
- **WHEN** a member enters `my branch` as the target branch and confirms
- **THEN** the dialog stays open with the error under the field, and nothing is asked for

#### Scenario: Cancelled
- **WHEN** a member cancels the dialog
- **THEN** no merge is asked for

### Requirement: Squash checkbox
The dialogs of "Merge" and of "Rebase and merge" SHALL each have a checkbox "Squash into one commit", set to the member's saved choice (spec `user-profile`, "Squash choice"). Checked, the merge SHALL be asked for with the strategy `squash`, from either dialog; unchecked, with `merge` or `rebase`, as chosen. Once the merge is asked for, the box's state SHALL be saved in the member's account, from either dialog. What the dialog says will happen SHALL follow the box.

#### Scenario: First time
- **WHEN** a member who has never merged opens the dialog of "Merge"
- **THEN** "Squash into one commit" is checked

#### Scenario: Remembered
- **WHEN** a member unchecks it and confirms, and later opens the dialog for another change in another browser
- **THEN** it is unchecked

#### Scenario: One choice for both dialogs
- **WHEN** a member unchecks it in the dialog of "Rebase and merge" and confirms, and then opens the dialog of "Merge" for another change
- **THEN** it is unchecked

#### Scenario: Not confirmed
- **WHEN** a member unchecks it and cancels the dialog, and opens the dialog again
- **THEN** it is checked

#### Scenario: Rebase
- **WHEN** a member opens the dialog of "Rebase and merge"
- **THEN** it has the checkbox "Squash into one commit", set as in the dialog of "Merge"

#### Scenario: Rebase squashed
- **WHEN** a member chooses "Rebase and merge" for `export-csv`, leaves the box checked and confirms
- **THEN** the dialog said that the change goes onto the target branch as one commit, and the merge asked for has the strategy `squash`

#### Scenario: Rebase not squashed
- **WHEN** a member chooses "Rebase and merge" for `export-csv`, unchecks the box and confirms
- **THEN** the dialog said that the commits of `export-csv` are put on top of the target branch with no merge commit, and the merge asked for has the strategy `rebase`

### Requirement: Merge an archived change
The page of an archived change that has a workspace SHALL offer a "Merge" button while the change has no open merge and something is left to merge (spec `change-merges`, "Nothing left to merge"). Its arrow SHALL open a menu with "Merge" and "Rebase and merge", the current one marked. Choosing one SHALL change the button's label and start nothing. The choice SHALL be "Merge" whenever the page is opened. An open change's page SHALL offer no merge.

#### Scenario: Archive first
- **WHEN** a member opens the page of `export-csv`, which is in Done
- **THEN** "Archive and sync specs" has no arrow, and no merge is offered

#### Scenario: Choose to rebase
- **WHEN** a member opens the arrow's menu on the page of the archived change `export-csv` and chooses "Rebase and merge"
- **THEN** the button says "Rebase and merge", and nothing has been asked for

#### Scenario: Choice not kept
- **WHEN** a member chooses "Rebase and merge" in the menu, and reloads the page
- **THEN** the button says "Merge"

#### Scenario: Keyboard
- **WHEN** a member reaches the arrow with the keyboard, opens its menu and chooses "Rebase and merge"
- **THEN** the button says "Rebase and merge", and the arrow and each choice have had an accessible name and visible focus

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

### Requirement: Follow and cancel a merge on the change page
While a merge of the change is open and the page is visible, the change page SHALL reload the change at least every 15 seconds. A waiting merge SHALL have a "Cancel merge" action (spec `change-merges`, "Cancel a merge").

#### Scenario: From archiving to merged
- **WHEN** a member keeps the page of `export-csv` open after choosing "Archive and sync specs", Fish finishes archiving, the member chooses "Merge" and confirms, and the worker merges
- **THEN** without reloading, the page shows the change as archived and offers "Merge", and later shows that it was merged into `main`, with the commit

#### Scenario: Cancel
- **WHEN** a member chooses "Cancel merge"
- **THEN** the page shows the merge as cancelled and, on an archived change, offers "Merge" again

### Requirement: Merges in the list of archived changes
On the changes screen, an archived change whose latest merge is open, done or failed SHALL say so with the target branch, in text and not only by colour.

#### Scenario: Failed merge noticed later
- **WHEN** a member confirmed "Merge" for the archived change `export-csv` and left the page, the merge failed, and the member opens the list of archived changes
- **THEN** `export-csv` is listed as archived, with a text saying that merging into `main` failed

#### Scenario: Not merged
- **WHEN** no merge was ever asked for `fix-login`
- **THEN** it is listed as before, with no word about merging

## REMOVED Requirements

### Requirement: Ways to archive a change
**Reason**: Archiving and merging are two steps. "Archive and sync specs" asks for the archive request only and has no arrow; merging is offered once the change is archived (requirement "Merge an archived change"), whose menu rules this requirement's were.
**Migration**: Choose "Archive and sync specs", and once the change is archived, choose "Merge" or "Rebase and merge" on its page.
