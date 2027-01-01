# Spec Delta

## ADDED Requirements

### Requirement: Task count of an open change
On the changes screen, the header of an open change SHALL show no task count in Idea and Exploring, its number of tasks in Proposed, how many of its tasks are in the done column out of all in Implementing, and its number of tasks as done in Done. A change in Implementing with no tasks SHALL show its number of tasks as in Proposed. Whether "Show tasks" is offered SHALL NOT depend on the count being shown.

#### Scenario: Idea and Exploring
- **WHEN** `fix-login` is in Idea and `dark-mode` in Exploring, and each has a task added by hand
- **THEN** neither header shows a task count, and both offer "Show tasks"

#### Scenario: Proposed
- **WHEN** `add-labels` is in Proposed with 10 tasks
- **THEN** its header shows "10 tasks in total"

#### Scenario: Implementing
- **WHEN** `export-csv` is in Implementing with 10 tasks, 5 of them in the done column
- **THEN** its header shows "5/10 tasks done"

#### Scenario: Implementing without tasks
- **WHEN** `export-csv` is in Implementing and has no tasks
- **THEN** its header shows "0 tasks in total"

#### Scenario: Last task finished
- **WHEN** the header of `export-csv`, in Implementing, shows "1/2 tasks done", and Fish moves its other task to the done column
- **THEN** without reloading, `export-csv` is listed under "Done" and its header shows "2 tasks done"

### Requirement: Task count of an archived change
On the changes screen, an archived change SHALL show its number of tasks as done when all of them are in the done column, and otherwise how many of them are out of all, whatever its phase was. An archived change with no tasks SHALL show no task count.

#### Scenario: Every task done
- **WHEN** `old-work` was archived with 10 tasks, all in the done column
- **THEN** it shows "10 tasks done"

#### Scenario: Archived with unfinished tasks
- **WHEN** `old-work` was archived with 10 tasks, 5 of them in the done column
- **THEN** it shows "5/10 tasks done"

#### Scenario: Archived without tasks
- **WHEN** `old-work` was archived with no tasks
- **THEN** it shows the date it was archived and no task count

## MODIFIED Requirements

### Requirement: Changes screen
The changes screen SHALL show each open change, grouped by phase, as a section whose header shows its name as a link to the change's page (requirement "Change page"), a marker with an accessible name when it is waiting for people, and its task count, and whose body lists its tasks. Done tasks SHALL be marked as done in text, not only by colour. The screen SHALL offer a "New change" action, and no field to add a task: tasks are added to a change on its board.

#### Scenario: Add a task to a change
- **WHEN** a member views `export-csv`, which has no tasks, then adds "Rate limiting" on the board of `export-csv`, and shows the tasks of `export-csv` on the changes screen
- **THEN** the section offers no field to add a task, and "Rate limiting" is listed under `export-csv`

#### Scenario: Move a task to other tasks
- **WHEN** a member wants to take TEST-9, which is listed under `fix-login`, out of every change
- **THEN** its move menu lists the other open changes, and offers no "Other tasks"

#### Scenario: Card of tasks.md
- **WHEN** a member shows the tasks of `add-labels`, whose cards were created by importing it, while `export-csv` is open too
- **THEN** those cards offer no move menu, and a task added to `add-labels` by hand does offer one

#### Scenario: Archived change
- **WHEN** a member shows the tasks of the archived change `fix-login` below the open changes
- **THEN** its tasks are listed, done ones marked as done

#### Scenario: Phase and waiting marker
- **WHEN** `export-csv` is in Proposed and is waiting for people
- **THEN** it is listed under the heading "Proposed", its header shows the waiting marker, and its name links to its page

### Requirement: Compact change headers
On the changes screen, an open change's header SHALL be one line where the screen is wide enough for it, and SHALL wrap elsewhere. It SHALL NOT show the change's phase, which the heading of its group shows, or its number of tasks per column, and SHALL offer no link to the change's board and no archive action: both are on the change's page (requirement "Change page").

#### Scenario: One line for each change
- **WHEN** a member opens the changes screen on a wide screen, where `add-labels`, in Proposed, has 6 tasks in three columns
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
- **WHEN** `export-csv`, in Proposed, has no tasks
- **THEN** its header shows "0 tasks in total" and no "Show tasks"

#### Scenario: Last task moved away
- **WHEN** a member moves the only task of `fix-login`, which is in Proposed and whose tasks are shown, to `export-csv`
- **THEN** the header of `fix-login` shows "0 tasks in total" and no "Hide tasks", and no list is shown below it
