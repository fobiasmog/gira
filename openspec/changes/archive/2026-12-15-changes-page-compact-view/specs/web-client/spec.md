## MODIFIED Requirements

### Requirement: Board change summary
While a change's tab is shown, the board SHALL show above its columns an "Open the change" link to the change's page (requirement "Change page"), which names the change to assistive technology, and how many of the cards on the board are in the done column out of all cards on the board (as text and as a progress bar). It SHALL show no phase, which the change's tab shows (requirement "Board change tabs"), and offer no archive action: changes are archived from their page (requirement "Archiving a change"). The board of other tasks SHALL show no summary.

#### Scenario: Change in progress
- **WHEN** the board of `add-labels`, which is in Implementing, holds 4 cards of which 1 is in the done column
- **THEN** the summary shows "Open the change" linking to the page of `add-labels` and "1 of 4 done" with a progress bar at 25%, and shows no phase and no "Archive only" action

#### Scenario: Other tasks
- **WHEN** a member shows the "Other tasks" tab
- **THEN** no change summary is shown

### Requirement: Archiving a change
The "Archive only" action, on the change page, SHALL archive the change in Goalner (spec `changes`, "Archive a change") without asking any agent for a step. It SHALL ask for confirmation in a dialog, which SHALL say that no agent is asked, so the OpenSpec change is not archived and its specs are not synced, and that "Archive and sync specs" on the change's page (requirement "Requests on the change page") asks an agent to do that. When the change has root tasks that are not in the done column, the dialog SHALL also say how many there are, that agents may still be working on them, and that they stay with the archived change and leave the board. Archiving SHALL stay possible either way. Once a change is archived, the board SHALL no longer offer its tab, and SHALL show the default tab where it showed the change (requirement "Board change tabs").

#### Scenario: Unfinished cards
- **WHEN** a member chooses "Archive only" for `add-labels`, which has 3 cards that are not in the done column
- **THEN** the dialog warns that 3 cards are not done and will stay with the archived change, and the member can still archive it

#### Scenario: Everything done
- **WHEN** a member chooses "Archive only" for a change whose cards are all in the done column
- **THEN** the dialog asks for confirmation, says that the OpenSpec change is not archived and its specs are not synced, and shows no warning

#### Scenario: After archiving
- **WHEN** a member confirms archiving `add-labels` on its page, and then opens the board
- **THEN** the tab `add-labels` is gone and the board shows the default tab

### Requirement: Changes screen
The changes screen SHALL show each open change, grouped by phase, as a section whose header shows its name as a link to the change's page (requirement "Change page"), a marker with an accessible name when it is waiting for people, and its number of tasks, and whose body lists its tasks. Done tasks SHALL be marked as done in text, not only by colour. The screen SHALL offer a "New change" action, and no field to add a task: tasks are added to a change on its board.

#### Scenario: Add a task to a change
- **WHEN** a member views `export-csv`, which has no tasks, then adds "Rate limiting" on the board of `export-csv`, and shows the tasks of `export-csv` on the changes screen
- **THEN** the section offers no field to add a task, and "Rate limiting" is listed under `export-csv`

#### Scenario: Move a task to other tasks
- **WHEN** a member chooses "Other tasks" in the move menu of TEST-9, which is listed under `fix-login`
- **THEN** TEST-9 leaves `fix-login` and is shown on the board of other tasks with its column unchanged

#### Scenario: Card of tasks.md
- **WHEN** a member shows the tasks of `add-labels`, whose cards were created by importing it
- **THEN** those cards offer no move menu, and a task added to `add-labels` by hand does offer one

#### Scenario: Archived change
- **WHEN** a member shows the tasks of the archived change `fix-login` below the open changes
- **THEN** its tasks are listed, done ones marked as done

#### Scenario: Phase and waiting marker
- **WHEN** `export-csv` is in Proposed and is waiting for people
- **THEN** it is listed under the heading "Proposed", its header shows the waiting marker, and its name links to its page

### Requirement: Changes grouped by phase
The changes screen SHALL group the open changes by their phase as the change list reports it, in the order Done, Implementing, Proposed, Exploring, Idea. Each group SHALL have a heading with the phase's name and its number of changes, and a phase with no open change SHALL have no heading. In a group, the changes waiting for people SHALL come first, then the others, each part newest first. The order of the change list in the API and the MCP server SHALL stay newest first.

#### Scenario: Order of the groups
- **WHEN** the open changes are `fix-login` in Idea, `export-csv` in Implementing, `add-labels` in Proposed, and `old-work` in Implementing with all its cards done
- **THEN** the screen shows the headings "Done" with 1, "Implementing" with 1, "Proposed" with 1 and "Idea" with 1, in that order, each over its change, and no "Exploring" heading

#### Scenario: Waiting for people first
- **WHEN** `add-labels` and `export-csv` are in Proposed, `export-csv` is newer, and only `add-labels` is waiting for people
- **THEN** the Proposed group lists `add-labels` first, then `export-csv`

#### Scenario: Newest first in a group
- **WHEN** `fix-login` and the newer `dark-mode` are in Idea, and neither is waiting for people
- **THEN** the Idea group lists `dark-mode` first, then `fix-login`

#### Scenario: A group's last change archived
- **WHEN** a member archives `old-work`, the only change in Done, on its page, and then opens the changes screen
- **THEN** the Done heading is no longer shown, and `old-work` is listed under the archived changes

#### Scenario: The list elsewhere
- **WHEN** a client lists the open changes through the API or the MCP server
- **THEN** they come newest first, whatever their phase

### Requirement: Collapsible phase groups
Each phase group's heading on the changes screen SHALL be a button that collapses the group and opens it again, exposing whether the group is expanded to assistive technology. Every group SHALL start open each time the screen loads. Collapsing a group SHALL hide its changes' sections, and opening it again SHALL show each section open or closed as it was before.

#### Scenario: Collapse and open a group
- **WHEN** a member collapses the Idea group
- **THEN** the sections of the changes in Idea are hidden, its heading stays with its count, and the other groups are unchanged

#### Scenario: A closed section stays closed
- **WHEN** a member shows the tasks of `dark-mode` in Idea but not those of `fix-login`, collapses the Idea group, and opens it again
- **THEN** the tasks of `dark-mode` are shown, and those of `fix-login` are still hidden

#### Scenario: Groups start open
- **WHEN** a member collapses the Idea group and loads the changes screen again
- **THEN** every group is open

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
- **WHEN** Fish finishes the archive request of `old-work`, which archives the change
- **THEN** without reloading, `old-work` leaves the open changes and is listed under the archived changes

#### Scenario: Failed reload
- **WHEN** one reload fails because the server cannot be reached, and the next one succeeds
- **THEN** the screen keeps what it showed with no error message, and then shows what changed

## ADDED Requirements

### Requirement: Compact change headers
On the changes screen, an open change's header SHALL be one line where the screen is wide enough for it, and SHALL wrap elsewhere. It SHALL NOT show the change's phase, which the heading of its group shows, or its number of tasks per column, and SHALL offer no link to the change's board and no archive action: both are on the change's page (requirement "Change page").

#### Scenario: One line for each change
- **WHEN** a member opens the changes screen on a wide screen, where `add-labels` has 6 tasks in three columns
- **THEN** its name, "6 tasks in total" and, at the end of the line, "Show tasks" are on one line, with no counts per column and no phase label

#### Scenario: Board and archive actions
- **WHEN** a member wants to archive `add-labels` or open its board from the changes screen
- **THEN** its header offers neither, and its name leads to its page, which offers "Open board" and "Archive only"

#### Scenario: Phone width
- **WHEN** a member opens the changes screen on a phone, with a change whose name is longer than the screen is wide
- **THEN** the name and the rest of the header wrap, and the screen does not scroll sideways

### Requirement: Showing a change's tasks on the changes screen
Each change on the changes screen, open or archived, SHALL offer a "Show tasks" action when it has tasks. It SHALL list the change's tasks below its header and then read "Hide tasks". Its accessible name SHALL name the change, and it SHALL expose whether the tasks are shown to assistive technology. The tasks of every change SHALL be hidden each time the screen loads.

#### Scenario: Show and hide tasks
- **WHEN** a member chooses "Show tasks" of `add-labels`, and then "Hide tasks"
- **THEN** the tasks of `add-labels` are listed below its header, then hidden again, and the tasks of the other changes stay hidden

#### Scenario: Tasks hidden on load
- **WHEN** a member shows the tasks of `add-labels` and loads the changes screen again
- **THEN** no change's tasks are shown

#### Scenario: Change without tasks
- **WHEN** `export-csv` has no tasks
- **THEN** its header shows "0 tasks in total" and no "Show tasks"

#### Scenario: Last task moved away
- **WHEN** a member moves the only task of `fix-login`, whose tasks are shown, to the other tasks
- **THEN** the header of `fix-login` shows "0 tasks in total" and no "Hide tasks", and no list is shown below it
