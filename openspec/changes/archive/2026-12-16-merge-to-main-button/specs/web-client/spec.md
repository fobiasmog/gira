# Spec Delta

## ADDED Requirements

### Requirement: Ways to archive a change
On the page of a change in Done that has a workspace, the button "Archive and sync specs" (requirement "Requests on the change page") SHALL have an arrow that opens a menu with "Archive and sync specs", "Archive and merge" and "Archive, rebase and merge", the current choice marked. Choosing one SHALL change the button's label and start nothing. The choice SHALL be "Archive and sync specs" whenever the page is opened. Without a workspace, the button SHALL have no arrow.

#### Scenario: Choose to merge
- **WHEN** a member opens the arrow's menu on the page of `export-csv`, which is in Done, and chooses "Archive and merge"
- **THEN** the button says "Archive and merge", and nothing has been asked for

#### Scenario: Archive as before
- **WHEN** a member opens the page of `export-csv`, which is in Done, and chooses the button without opening the menu
- **THEN** the archive request is asked for, without a dialog and without a merge

#### Scenario: Choice not kept
- **WHEN** a member chooses "Archive and merge" in the menu, and reloads the page
- **THEN** the button says "Archive and sync specs"

#### Scenario: Keyboard
- **WHEN** a member reaches the arrow with the keyboard, opens its menu and chooses "Archive, rebase and merge"
- **THEN** the button says "Archive, rebase and merge", and the arrow and each choice have had an accessible name and visible focus

### Requirement: Merge dialog
Every choice that merges SHALL open a dialog before anything is asked for. The dialog SHALL have a field for the target branch, filled with the change's base branch, and SHALL say what will happen, that it happens in the clone on the named runner, and that nothing is pushed. Text in the comment field SHALL go with an archive request asked for here. A refusal SHALL be shown in the dialog, which stays open. Cancelling SHALL ask for nothing.

#### Scenario: Archive and merge
- **WHEN** a member chooses "Archive and merge" for `export-csv` and confirms the dialog with the branch `main`
- **THEN** the page shows the archive request as open, and says that the branch will be merged into `main` after it

#### Scenario: Another branch
- **WHEN** a member replaces `main` with `release` in the dialog and confirms
- **THEN** the merge asked for has the target branch `release`

#### Scenario: Invalid branch
- **WHEN** a member enters `my branch` as the target branch and confirms
- **THEN** the dialog stays open with the error under the field, and nothing is asked for

#### Scenario: Cancelled
- **WHEN** a member cancels the dialog
- **THEN** neither an archive request nor a merge is asked for

### Requirement: Squash checkbox
The dialog for "Archive and merge" and "Merge" SHALL have a checkbox "Squash into one commit", set to the member's saved choice (spec `user-profile`, "Squash choice"). Checked, the merge SHALL be asked for with the strategy `squash`, and otherwise `merge`. Once the merge is asked for, the choice SHALL be saved in the member's account. The dialog for the choices that rebase SHALL have no such checkbox and SHALL leave the saved choice as it is.

#### Scenario: First time
- **WHEN** a member who has never merged opens the dialog of "Archive and merge"
- **THEN** "Squash into one commit" is checked

#### Scenario: Remembered
- **WHEN** a member unchecks it and confirms, and later opens the dialog for another change in another browser
- **THEN** it is unchecked

#### Scenario: Not confirmed
- **WHEN** a member unchecks it and cancels the dialog, and opens the dialog again
- **THEN** it is checked

#### Scenario: Rebase
- **WHEN** a member opens the dialog of "Archive, rebase and merge"
- **THEN** it has no squash checkbox

### Requirement: Merge an archived change
The page of an archived change that has a workspace SHALL offer a "Merge" button while the change has no open merge, with an arrow whose menu offers "Merge" and "Rebase and merge". It SHALL work as the archive button's menu and dialog do, and ask for a merge only.

#### Scenario: Merge later
- **WHEN** a member opens the page of `export-csv`, which was archived yesterday without a merge, chooses "Merge" and confirms
- **THEN** the page shows the merge into `main` as waiting

#### Scenario: Try again
- **WHEN** the latest merge of `export-csv` failed with a conflict, and a member opens its page
- **THEN** the page shows the failure and offers "Merge"

#### Scenario: No workspace
- **WHEN** a member opens the page of the archived change `fix-login`, which never had a workspace
- **THEN** no merge is offered

### Requirement: State of a merge on the change page
The change page SHALL show the change's latest merge with its target branch and its state in words: waiting for archiving, waiting for a worker on the named runner, running, done with the first seven characters of its commit or with nothing to merge, failed, or cancelled. A failure SHALL be explained in the member's language, with the files and git's text when there are any.

#### Scenario: Waiting for a worker
- **WHEN** no worker of "laptop" runs, and a member asks to merge the archived change `export-csv`
- **THEN** the page says that the merge waits for a worker on "laptop", and offers "Cancel merge"

#### Scenario: Conflict
- **WHEN** the merge of `export-csv` failed with a conflict in `app/models/task.rb`
- **THEN** the page says that the branch conflicts with `main`, that nothing was changed, and lists `app/models/task.rb`

### Requirement: Follow and cancel a merge on the change page
While a merge of the change is open and the page is visible, the change page SHALL reload the change at least every 15 seconds. A waiting merge SHALL have a "Cancel merge" action (spec `change-merges`, "Cancel a merge").

#### Scenario: From archiving to merged
- **WHEN** a member keeps the page of `export-csv` open after confirming "Archive and merge", Fish finishes archiving, and the worker merges
- **THEN** without reloading, the page shows the change as archived, and later that it was merged into `main`, with the commit

#### Scenario: Cancel
- **WHEN** a member chooses "Cancel merge"
- **THEN** the page shows the merge as cancelled and, on an archived change, offers "Merge" again

### Requirement: Merges in the thread
In the thread of the change page, each merge asked for, done, failed or cancelled SHALL appear as a history line at its time, naming the target branch, who asked for or cancelled it, and the commit of a merge that is done.

#### Scenario: Asked for and done
- **WHEN** a member asked to merge `export-csv` into `main`, and it was merged as `a1b2c3d…`
- **THEN** the thread shows a line saying that the member asked to merge into `main`, followed by a line saying that the branch was merged into `main` as `a1b2c3d`

### Requirement: Merges in the list of archived changes
On the changes screen, an archived change whose latest merge is open, done or failed SHALL say so with the target branch, in text and not only by colour.

#### Scenario: Failed merge noticed later
- **WHEN** a member confirmed "Archive and merge" for `export-csv` and left the page, the merge failed, and the member opens the list of archived changes
- **THEN** `export-csv` is listed as archived, with a text saying that merging into `main` failed

#### Scenario: Not merged
- **WHEN** no merge was ever asked for `fix-login`
- **THEN** it is listed as before, with no word about merging
