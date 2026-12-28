# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: Merge an archived change`
- TO: `### Requirement: Merge a change`

## REMOVED Requirements

### Requirement: Change page after archiving
**Reason**: After archiving, the browser goes to the changes screen instead of showing the archived change.
**Migration**: See requirement "Changes screen after archiving". The archived change's page is reached from the list of archived changes.

## MODIFIED Requirements

### Requirement: Archiving a change
The "Archive only" action, on the change page, SHALL archive the change in Goalner (spec `changes`, "Archive a change") without asking any agent for a step. It SHALL ask for confirmation in a dialog, which SHALL say, while the specs of the change are not archived (spec `changes`, "Specs of a change archived"), that no agent is asked, so the OpenSpec change is not archived and its specs are not synced, and that "Archive and sync specs" on the change's page (requirement "Requests on the change page") asks an agent to do that. While something is left to merge of the change (spec `change-merges`, "Whether something is left to merge"), the dialog SHALL say that its branch has work that is not merged, and that its worktree is removed while the branch stays. When the change has root tasks that are not in the done column, the dialog SHALL also say how many there are, that agents may still be working on them, and that they stay with the archived change and leave the board. Archiving SHALL stay possible either way. Once a change is archived, the board SHALL no longer offer its tab, and SHALL show the default tab where it showed the change (requirement "Board change tabs").

#### Scenario: Unfinished cards
- **WHEN** a member chooses "Archive only" for `add-labels`, which has 3 cards that are not in the done column
- **THEN** the dialog warns that 3 cards are not done and will stay with the archived change, and the member can still archive it

#### Scenario: Everything done
- **WHEN** a member chooses "Archive only" for a change whose cards are all in the done column, whose specs are not archived and which has no workspace
- **THEN** the dialog asks for confirmation, says that the OpenSpec change is not archived and its specs are not synced, and shows no warning

#### Scenario: After archiving
- **WHEN** a member confirms archiving `add-labels` on its page while `export-csv` is open, and then opens the address of the board without a tab in it
- **THEN** the tab `add-labels` is gone and the board shows `export-csv`

#### Scenario: Last step
- **WHEN** a member chooses "Archive only" for `export-csv`, whose specs are archived and whose branch is merged into `main`
- **THEN** the dialog asks for confirmation, and says nothing about unsynced specs or an unmerged branch

#### Scenario: Not merged
- **WHEN** a member chooses "Archive only" for `export-csv`, whose specs are archived and whose latest merge failed with a conflict
- **THEN** the dialog says that its branch has work that is not merged, and the member can still archive it

### Requirement: Confirmations on the change page
A confirmation dialog on the change page (requirements "Archiving a change" and "Change page") SHALL open only when the member chooses the action it confirms. It SHALL close once the change is archived, and when the page goes on to show another change, and SHALL NOT open again by itself.

#### Scenario: Archived once confirmed
- **WHEN** a member chooses "Archive only" on the page of `fix-login` and confirms
- **THEN** the dialog closes, `fix-login` is archived, the changes screen is shown, and no dialog is open

#### Scenario: Archiving cancelled
- **WHEN** a member chooses "Archive only" on the page of `fix-login` and cancels the dialog
- **THEN** the dialog closes and does not open again, and `fix-login` stays open

#### Scenario: Another change while the archive dialog is open
- **WHEN** a member opens the page of `add-labels` and then that of `fix-login`, chooses "Archive only" there, and goes back in the browser's history to `add-labels` without answering
- **THEN** the page of `add-labels` is shown with no dialog open, and both changes stay open

#### Scenario: Another change while the restart confirmation is open
- **WHEN** a member opens the page of `add-labels` and then that of `export-csv`, which is in Exploring, saves an edited idea there, and goes back in the browser's history to `add-labels` without answering the confirmation
- **THEN** the page of `add-labels` is shown with no dialog open, and the ideas of both changes are unchanged

### Requirement: Requests on the change page
On the page of an open change (requirement "Change page"), the client SHALL show:
- when the change has no open request (spec `change-requests`), a button beside the line of the request and agent, at the top of the page, that asks for the step that fits its phase: "Start exploring" in Idea, "Write the proposal" in Exploring, "Implement" in Proposed, "Continue implementing" in Implementing, and "Archive and sync specs" in Done, until the specs of the change are archived (spec `changes`, "Specs of a change archived"); in Done after that, the page SHALL say that the specs are archived and synced, and SHALL offer no step. Text in the comment field SHALL go with the request as its comment, which the button SHALL say while the field holds text, and the field SHALL then be emptied;
- the change's request and agent in one line, at the start of that block. While no agent is on the change, the line SHALL be the agent menu followed by "will take it": the menu offers "Any free agent" and the project's agents with their states (free, working on which change, or offline), and shows the picked agent, or "Any free agent" when none is picked. While an agent is on the change, the line SHALL say who is working on its taken request and since when; that the agent's context is full and the change is blocked, for a blocked change (spec `change-requests`, "Full context"); that its waiting request is queued for the agent, saying when the agent is offline, or which other change the agent is working on; or, with no open request, that the agent is on the change;
- a "Cancel request" action while there is an open request. When that request is a reply request that is waiting, the button for the phase's step SHALL be shown as well;
- a "Release" action, naming the agent, while an agent is on the change;
- beside the comment field, while a comment would create a reply request, a note that posting asks the change's agent, or an agent, to reply.

While the change has an open request and the page is visible, the client SHALL reload the change and its thread at least every 15 seconds, so that the request's state, the agent's comments and the phase are shown without reloading the page. In the thread, each request asked for, taken, finished or cancelled, each release and each block SHALL appear as a history line naming who did it and which step or which agent. The page of an archived change SHALL offer no request or agent actions.

#### Scenario: Start exploring
- **WHEN** a member opens the page of `export-csv`, which is in Idea with no agent and no open request, and chooses "Start exploring"
- **THEN** the page says that any free agent will take it, offers "Cancel request", and no longer offers "Start exploring"

#### Scenario: Button for the phase
- **WHEN** a member opens the page of `export-csv`, which is in Proposed with no open request
- **THEN** the page offers "Implement"

#### Scenario: Comment with the step
- **WHEN** a member types "Start with the API." into the comment field of `export-csv` and chooses "Implement"
- **THEN** the comment is shown in the thread, the field is empty, and the page shows the implement request as open

#### Scenario: Queued for a busy agent
- **WHEN** a member chooses "Start exploring" on `add-tags`, which has agent Fish picked while Fish is working on `export-csv`
- **THEN** the page says that Fish, working on `export-csv`, will take it, and offers "Cancel request"

#### Scenario: Queued while the agent works elsewhere
- **WHEN** Fish is on `export-csv` and on `add-tags`, is working on the implement request of `add-tags`, and a member's comment on `export-csv` created a reply request
- **THEN** the page of `export-csv` says that the reply request is queued for Fish, who is working on `add-tags`

#### Scenario: Taken request
- **WHEN** agent Fish took the implement request of `export-csv` at 14:05
- **THEN** the page says that Fish has been working on it since 14:05, and offers "Cancel request" and "Release Fish"

#### Scenario: Blocked
- **WHEN** Fish's context filled up while it was implementing `export-csv`, and a member opens the board and then the page of `export-csv`
- **THEN** the tab `export-csv` shows the waiting marker, and the page says that Fish's context is full and the change is blocked, and offers "Release Fish"

#### Scenario: Agent picks it up
- **WHEN** a member has the page of `export-csv` open with its explore request waiting, and Fish takes the request and later finishes it with questions
- **THEN** without reloading, the page shows that Fish is working on it, and later shows Fish's questions in the thread and no open request

#### Scenario: Cancel
- **WHEN** a member chooses "Cancel request" while the explore request of `export-csv` is waiting
- **THEN** the page shows no open request and offers "Start exploring" again

#### Scenario: Pick another agent
- **WHEN** a member chooses Heron in the agent menu of `add-tags`, which has Fish picked
- **THEN** the page says that Heron will take it

#### Scenario: Release
- **WHEN** Fish is on `export-csv` and a member chooses "Release Fish"
- **THEN** the page shows no agent and offers the agent menu, and the thread shows a line saying that the member released Fish

#### Scenario: Reply note
- **WHEN** a member opens the page of `export-csv`, which is in Exploring with Fish on it and no open request
- **THEN** a note beside the comment field says that posting asks Fish to reply

#### Scenario: Request lines in the thread
- **WHEN** a member asked for an explore request on `export-csv` and Fish took it and finished it with questions
- **THEN** the thread shows the member asking for exploring, Fish taking it and finishing it, followed by Fish's questions

#### Scenario: Archived change
- **WHEN** a member opens the page of the archived change `fix-login`
- **THEN** no request button, "Cancel request", "Release" or agent menu is offered

#### Scenario: Specs archived
- **WHEN** a member keeps the page of `export-csv` open after choosing "Archive and sync specs", and Fish finishes the request as done
- **THEN** without reloading, the page shows `export-csv` open in Done with Fish on it, says that its specs are archived and synced, and no longer offers "Archive and sync specs"

### Requirement: Changes screen kept up to date
While the changes screen is open and the page is visible, the client SHALL reload the open changes and the agents' states at least every 15 seconds and show what changed without reloading the page. It SHALL load a change's listed tasks again when its task counts changed. Sections and groups SHALL stay open or closed as they were. A reload that fails SHALL show no error and leave the screen as it is, and the next one SHALL try again.

#### Scenario: Agent starts and finishes
- **WHEN** a member has the changes screen open with the explore request of `export-csv` waiting, and Fish takes the request and later finishes it with questions
- **THEN** without reloading, the header of `export-csv` shows the spinner, and later the waiting marker and no spinner

#### Scenario: Change moves to another group
- **WHEN** a member shows the tasks of `export-csv` in Proposed, and Fish takes its implement request
- **THEN** without reloading, `export-csv` is listed in the Implementing group with the spinner, its tasks are still shown, and those of the other changes are still hidden

#### Scenario: Card finished
- **WHEN** the tasks of `export-csv` are shown, and Fish moves its card TEST-9 to the done column
- **THEN** without reloading, TEST-9 is marked as done in the list

#### Scenario: First tasks added
- **WHEN** `export-csv` has no tasks, and Fish imports its OpenSpec change with 2 cards
- **THEN** without reloading, its header shows "2 tasks in total" and "Show tasks"

#### Scenario: Archived by its agent
- **WHEN** Fish has finished the archive request of `old-work`, and another member then archives `old-work`
- **THEN** without reloading, `old-work` leaves the open changes and is listed under the archived changes

#### Scenario: Failed reload
- **WHEN** one reload fails because the server cannot be reached, and the next one succeeds
- **THEN** the screen keeps what it showed with no error message, and then shows what changed

### Requirement: Merge dialog
Both choices of the merge button (requirement "Merge a change") SHALL open a dialog before anything is asked for. The dialog SHALL have a field for the target branch, filled with the change's base branch, and SHALL say what will happen, by the choice and the squash checkbox (requirement "Squash checkbox"), that it happens in the clone on the named runner, and that nothing is pushed. A refusal SHALL be shown in the dialog, which stays open. Cancelling SHALL ask for nothing.

#### Scenario: Archive and merge
- **WHEN** a member chooses "Archive and sync specs" for `export-csv`, which is in Done, and once its specs are archived chooses "Merge" and confirms the dialog with the branch `main`
- **THEN** no dialog opened for archiving the specs, and the page shows the merge into `main` as waiting

#### Scenario: Another branch
- **WHEN** a member replaces `main` with `release` in the dialog and confirms
- **THEN** the merge asked for has the target branch `release`

#### Scenario: Invalid branch
- **WHEN** a member enters `my branch` as the target branch and confirms
- **THEN** the dialog stays open with the error under the field, and nothing is asked for

#### Scenario: Cancelled
- **WHEN** a member cancels the dialog
- **THEN** no merge is asked for

### Requirement: Merge a change
The page of an open change whose specs are archived SHALL offer a "Merge" button while the change has no open merge or request and something is left to merge (spec `change-merges`). Its arrow SHALL open a menu with "Merge" and "Rebase and merge", the current one marked. Choosing one SHALL change the button's label and start nothing. The choice SHALL be "Merge" whenever the page is opened. An archived change's page SHALL offer no merge.

#### Scenario: Archive first
- **WHEN** a member opens the page of `export-csv`, which is in Done and whose specs are not archived
- **THEN** "Archive and sync specs" has no arrow, and no merge is offered

#### Scenario: Choose to rebase
- **WHEN** a member opens the arrow's menu on the page of `export-csv`, whose specs are archived, and chooses "Rebase and merge"
- **THEN** the button says "Rebase and merge", and nothing has been asked for

#### Scenario: Choice not kept
- **WHEN** a member chooses "Rebase and merge" in the menu, and reloads the page
- **THEN** the button says "Merge"

#### Scenario: Keyboard
- **WHEN** a member reaches the arrow with the keyboard, opens its menu and chooses "Rebase and merge"
- **THEN** the button says "Rebase and merge", and the arrow and each choice have had an accessible name and visible focus

#### Scenario: Merge later
- **WHEN** a member opens the page of `export-csv`, whose specs were archived yesterday, chooses "Merge" and confirms
- **THEN** the page shows the merge into `main` as waiting

#### Scenario: Try again
- **WHEN** the latest merge of `export-csv` failed with a conflict, and a member opens its page
- **THEN** the page shows the failure and offers "Merge"

#### Scenario: No workspace
- **WHEN** a member opens the page of the open change `fix-login`, which never had a workspace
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

#### Scenario: Agent at work
- **WHEN** Fish has taken a reply request of `export-csv`, whose specs are archived and which is not merged
- **THEN** the page offers no "Merge", and offers it without reloading once Fish has finished the request

#### Scenario: Worked on after merging
- **WHEN** `export-csv` was merged into `main`, and a member then asked Fish in the thread for a fix, which Fish committed
- **THEN** the page offers "Merge" again

### Requirement: State of a merge on the change page
The change page SHALL show the change's latest merge with its target branch and its state in words: waiting for a worker on the named runner, running, done with the first seven characters of its commit or with nothing to merge, failed, or cancelled. A failure SHALL be explained in the member's language, with the files and git's text when there are any.

#### Scenario: Waiting for a worker
- **WHEN** no worker of "laptop" runs, and a member asks to merge `export-csv`
- **THEN** the page says that the merge waits for a worker on "laptop", and offers "Cancel merge"

#### Scenario: Conflict
- **WHEN** the merge of `export-csv` failed with a conflict in `app/models/task.rb`
- **THEN** the page says that the branch conflicts with `main`, that nothing was changed, and lists `app/models/task.rb`

### Requirement: Follow and cancel a merge on the change page
While a merge of the change is open and the page is visible, the change page SHALL reload the change at least every 15 seconds. A waiting merge SHALL have a "Cancel merge" action (spec `change-merges`, "Cancel a merge").

#### Scenario: From archiving to merged
- **WHEN** a member keeps the page of `export-csv` open after choosing "Archive and sync specs", Fish finishes the request, the member chooses "Merge" and confirms, and the worker merges
- **THEN** without reloading, the page offers "Merge", and later shows that it was merged into `main`, with the commit

#### Scenario: Cancel
- **WHEN** a member chooses "Cancel merge"
- **THEN** the page shows the merge as cancelled and offers "Merge" again

### Requirement: Merges in the list of archived changes
On the changes screen, an archived change whose latest merge is open, done or failed SHALL say so with the target branch, in text and not only by colour.

#### Scenario: Failed merge noticed later
- **WHEN** a member archived `export-csv` after its merge into `main` had failed, and opens the list of archived changes
- **THEN** `export-csv` is listed as archived, with a text saying that merging into `main` failed

#### Scenario: Not merged
- **WHEN** no merge was ever asked for `fix-login`
- **THEN** it is listed as before, with no word about merging

## ADDED Requirements

### Requirement: Changes screen after archiving
Once a member has archived a change from its page, the client SHALL show the project's changes screen, with the change among the archived ones and a message that it was archived. Going back in the browser's history SHALL NOT show the change as open.

#### Scenario: Archived
- **WHEN** a member chooses "Archive only" on the page of `export-csv` and confirms
- **THEN** the changes screen is shown with a message that `export-csv` was archived, and `export-csv` is no longer among the open changes

#### Scenario: Opened by its id
- **WHEN** a member who opened the page of `fix-login` by its id archives it there, and then goes back in the browser's history
- **THEN** `fix-login` is shown as archived, with no "Archive only" action and no comment field, or the page before it is shown

#### Scenario: Refused
- **WHEN** archiving `export-csv` fails because the server cannot be reached
- **THEN** the dialog stays open with an error message, and the page of `export-csv` is still shown

### Requirement: Resolve conflicts from the change page
While the latest merge of an open change failed with a conflict and the change has no open request, its page SHALL offer "Resolve conflicts" beside "Merge". Choosing it SHALL post a comment as the member that asks to resolve the conflicts, and names the target branch, the way of merging and the conflicting files. That comment asks the change's agent for a reply (spec `change-requests`, "Reply requests").

#### Scenario: Ask the agent
- **WHEN** the squashed merge of `export-csv` into `main` failed with a conflict in `app/models/task.rb`, and a member chooses "Resolve conflicts"
- **THEN** the thread shows the member's comment naming `main` and `app/models/task.rb`, a reply request is open for the agent on `export-csv`, and the page offers neither "Resolve conflicts" nor "Merge"

#### Scenario: Resolved
- **WHEN** Fish finishes that request as done
- **THEN** without reloading, the thread shows Fish's comment, the page offers "Merge", and no merge was asked for

#### Scenario: Own words
- **WHEN** a member instead writes "Keep our version of the task model." in the thread
- **THEN** the comment is posted, and Fish is asked to reply

#### Scenario: Other failure
- **WHEN** the latest merge of `export-csv` failed because of uncommitted changes
- **THEN** the page offers "Merge" and no "Resolve conflicts"

### Requirement: Reopen from the change page
The page of an archived change of which something is left to merge SHALL offer "Reopen" (spec `changes`, "Reopen a change"). Choosing it SHALL show the page of the open change. A refusal SHALL be shown as an error message. In the thread, a reopening SHALL appear as a history line naming who did it.

#### Scenario: Archived with a conflict
- **WHEN** a member opens the page of the archived change `export-csv`, whose merge failed with a conflict, and chooses "Reopen"
- **THEN** the page shows `export-csv` as open, offers "Merge", "Resolve conflicts" and the comment field, and the thread says that the member reopened it

#### Scenario: Merged
- **WHEN** a member opens the page of the archived change `add-tags`, which was merged into its base branch
- **THEN** the page offers no "Reopen"

#### Scenario: Name taken
- **WHEN** a member chooses "Reopen" for the archived change `export-csv` while another change named `export-csv` is open
- **THEN** an error message says so, and the page still shows the archived change
