## MODIFIED Requirements

### Requirement: Changes screen
The changes screen SHALL show each open change, grouped by phase, as a collapsible section whose header shows its name as a link to the change's page (requirement "Change page"), its phase, a marker with an accessible name when it is waiting for people, its task counts and its actions, and whose body lists its tasks. Done tasks SHALL be marked as done in text, not only by colour. The screen SHALL offer a "New change" action, and no field to add a task: tasks are added to a change on its board.

#### Scenario: Add a task to a change
- **WHEN** a member expands `export-csv`, and later adds "Rate limiting" on the board of `export-csv`
- **THEN** the section offers no field to add a task, and then lists "Rate limiting" under `export-csv`

#### Scenario: Move a task to other tasks
- **WHEN** a member chooses "Other tasks" in the move menu of TEST-9, which is listed under `fix-login`
- **THEN** TEST-9 leaves `fix-login` and is shown on the board of other tasks with its column unchanged

#### Scenario: Card of tasks.md
- **WHEN** a member views the section of `add-labels`, whose cards were created by importing it
- **THEN** those cards offer no move menu, and a task added to `add-labels` by hand does offer one

#### Scenario: Archived change
- **WHEN** a member expands the archived change `fix-login` below the open changes
- **THEN** its tasks are listed, done ones marked as done

#### Scenario: Phase and waiting marker
- **WHEN** `export-csv` is in Proposed and is waiting for people
- **THEN** its section header shows Proposed and the waiting marker, and its name links to its page

## ADDED Requirements

### Requirement: Moving tasks on the changes screen
Each task in an open change's section on the changes screen SHALL offer a move menu listing the other open changes and "Other tasks", except a card whose mark is in its change's tasks text (spec `changes`, "Tasks in a change"), which SHALL offer no move menu.

#### Scenario: Move a task into another change
- **WHEN** a member chooses `export-csv` in the move menu of TEST-9, which is listed under `fix-login`
- **THEN** TEST-9 is listed under `export-csv` and no longer under `fix-login`, with its column unchanged

### Requirement: Archived changes on the changes screen
The changes screen SHALL list the archived changes collapsed below the open ones, most recently archived first, each name linking to the change's page, and expanding one SHALL list its tasks.

#### Scenario: Order of the archived changes
- **WHEN** `fix-login` was archived yesterday and `add-labels` today, and a member opens the list of archived changes
- **THEN** it lists `add-labels`, then `fix-login`, each name linking to its change's page and its tasks hidden until it is expanded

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
- **WHEN** a member archives `old-work`, the only change in Done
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
- **WHEN** a member closes the section of `fix-login` in Idea, collapses the Idea group, and opens it again
- **THEN** `fix-login`'s section is shown closed, and the other sections in Idea are shown open

#### Scenario: Groups start open
- **WHEN** a member collapses the Idea group and loads the changes screen again
- **THEN** every group is open
