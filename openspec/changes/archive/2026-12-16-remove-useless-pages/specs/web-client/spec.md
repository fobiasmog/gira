# Spec Delta

## ADDED Requirements

### Requirement: Opening a project
Choosing a project in the project switcher, in the project list or on the dashboard, creating one, accepting an invitation to one, choosing its name in the breadcrumb, and opening `/app/projects/<id>` SHALL each show the project's changes screen.

#### Scenario: From the project list
- **WHEN** a member chooses "Mobile app" in the project list
- **THEN** the changes screen of "Mobile app" is shown

#### Scenario: From the dashboard
- **WHEN** a member with an open task in "Mobile app" chooses "Open project" for it on the dashboard
- **THEN** the changes screen of "Mobile app" is shown

#### Scenario: New project
- **WHEN** a user creates the project "Moonshot"
- **THEN** its changes screen is shown, with no changes and the "New change" action

#### Scenario: Accepted invitation
- **WHEN** a user accepts an invitation to "Mobile app"
- **THEN** the changes screen of "Mobile app" is shown

### Requirement: Project sections
While a project is open, the navigation SHALL list its sections: Changes, Team, Agents and, for its owner, Project settings. It SHALL offer no link to the board, to archived tasks or to feedback. Changes SHALL be marked as the active section, and named in the breadcrumb, on the changes screen, on a change's page, on a board and on a task's page.

#### Scenario: Sections of a project
- **WHEN** the owner of TEST opens its changes screen
- **THEN** the navigation lists Changes, Team, Agents and Project settings, and no Board, Archive or "Write to us"

#### Scenario: Board open
- **WHEN** a member opens the board of `add-labels` from its page
- **THEN** the navigation marks Changes as the active section

#### Scenario: Task open
- **WHEN** a member opens TEST-12
- **THEN** the breadcrumb shows the project's title, Changes and TEST-12, and choosing Changes shows the changes screen

### Requirement: Board addresses without a board
In a project without an open change, every address of its board, in either layout, SHALL show the changes screen. The former addresses of the board of other tasks SHALL show the changes screen in every project. When the address named a change, the client SHALL say that this change is archived or does not exist. Going back in the browser's history SHALL NOT return to such an address.

#### Scenario: No open change, list layout
- **WHEN** a member opens the address of the board in the list layout of a project without open changes
- **THEN** the changes screen is shown, and going back in the browser's history leads to the page before it

#### Scenario: Archived change, and no other open
- **WHEN** a member opens the address of the board of `add-labels`, which is archived, in a project without open changes
- **THEN** the changes screen is shown with a message that `add-labels` is archived or does not exist

#### Scenario: Former address of other tasks
- **WHEN** a member of TEST, where `add-labels` is open, opens the former address of the board of other tasks
- **THEN** the changes screen is shown

### Requirement: Change of a task on its page
The page of a root task SHALL show the task's change in a field that lists the project's open changes and the task's own, to move the task to another one. For a task that is in a change, the field SHALL offer no way to take it out of every change. A card whose mark is in its change's tasks text (spec `changes`, "Tasks in a change") SHALL have the field disabled, with the reason.

#### Scenario: Task in a change
- **WHEN** a member opens the change field of TEST-9, which was added to `fix-login` by hand, while `export-csv` is open too
- **THEN** it lists `fix-login` and `export-csv`, and no entry for no change

#### Scenario: Task in no change
- **WHEN** a member opens the page of TEST-5, which belongs to no change, and chooses `export-csv` in its change field
- **THEN** the field said "No change" before, and TEST-5 now belongs to `export-csv`

### Requirement: Archiving a task
The page of a task or subtask of an open change SHALL offer "Archive task". It SHALL ask for confirmation in a dialog, which SHALL say that the task leaves the board and can then no longer be opened or restored in the app. After archiving, the client SHALL show the board of the task's change and say that the task was archived. The page of a task in an archived change or in no change SHALL NOT offer it.

#### Scenario: Card added by mistake
- **WHEN** a member chooses "Archive task" on the page of TEST-12, a card of `add-labels`, and confirms
- **THEN** the board of `add-labels` is shown without TEST-12, with the message "TEST-12 was archived"

#### Scenario: Subtask added by mistake
- **WHEN** a member archives TEST-13, a subtask of the card TEST-12 of `add-labels`
- **THEN** the board of `add-labels` is shown, and TEST-12 no longer lists TEST-13

#### Scenario: Task of an archived change
- **WHEN** a member opens a task of the archived change `fix-login` from the changes screen
- **THEN** its page offers no "Archive task"

#### Scenario: Task in no change
- **WHEN** a member opens a task that belongs to no change
- **THEN** its page offers no "Archive task"

### Requirement: No screens for archived tasks
The client SHALL offer no list of archived tasks and no page for one. The address of an archived task, and the former addresses of the project archive and of an archived task in it, SHALL show the not-found screen.

#### Scenario: Link to an archived task
- **WHEN** a member follows the link in an assignment email to TEST-12, which was archived since
- **THEN** the not-found screen is shown

#### Scenario: Former archive address
- **WHEN** a member opens `/app/projects/7/archive`
- **THEN** the not-found screen is shown

## MODIFIED Requirements

### Requirement: Screens
The client SHALL provide screens for:
- a personal dashboard (own or a teammate's open tasks and upcoming deadlines);
- the project list and project creation;
- the board of a project's open changes, one change at a time, in the kanban layout, opened from a change's page; the list layout is reached only by its address, since the board offers no layout switch for now, and tasks are added from their column's own add action;
- task details;
- changes, and each change's page;
- members and invitations;
- agents;
- project settings (owner only);
- profile settings (name, language, contact links, avatar, password, API tokens, runners, connected apps);
- announcements.

#### Scenario: Board screen
- **WHEN** a member opens the board of a change from the change's page
- **THEN** the project's columns are shown in order with the change's tasks, each card showing key, title, label, assignee avatar, deadline and importance, and no switch to another layout is offered

#### Scenario: Owner-only settings
- **WHEN** a non-owner member opens the project
- **THEN** no project settings entry is offered

#### Scenario: Agents entry
- **WHEN** any member opens a project
- **THEN** the project's sections include Agents

#### Scenario: No sprints, backlog or milestones
- **WHEN** any member opens a project
- **THEN** the project's sections include Changes, and include no Backlog, Sprints or Milestones

#### Scenario: Runners entry
- **WHEN** a signed-in user opens their settings
- **THEN** the settings include Runners

### Requirement: Board change tabs
Above the board, in both layouts, the client SHALL show a tab for each open change of the project, newest first, then a "New change" action. It SHALL show no tab for the board of other tasks (spec `project-board`). Each change tab SHALL show the change's name, its phase, and a marker with an accessible name when the change is waiting for people (spec `changes`, "Waiting for people"); it SHALL show no count of cards, which the board summary shows (requirement "Board change summary"). The tabs SHALL be exposed to assistive technology as a tab list, with the shown tab marked as selected. Choosing a tab SHALL show that board, and a task added on it SHALL be created in that change. The shown tab SHALL be part of the page address, so that reloading or sharing the address shows the same tab. Without a tab in the address, the board SHALL show the newest open change. An address that names a change that is not open SHALL show that default tab together with a message that the change is archived or does not exist.

#### Scenario: Switch change
- **WHEN** a member viewing the board of `add-labels` chooses the tab `export-csv`
- **THEN** the board shows the tasks of `export-csv`, the tab `export-csv` is marked as selected, and the page address names `export-csv`

#### Scenario: Phase and waiting marker
- **WHEN** `export-csv` is in Exploring and is waiting for people, and `add-labels` is in Implementing and is not
- **THEN** the tab `export-csv` shows Exploring and the waiting marker, and the tab `add-labels` shows Implementing and no marker

#### Scenario: Default tab
- **WHEN** a member opens the address of the board of TEST, whose newest open change is `fix-login`, without a tab in it
- **THEN** the tab `fix-login` is shown

#### Scenario: No open change
- **WHEN** a member opens the address of the board of a project without open changes
- **THEN** no board is shown, but the changes screen (requirement "Board addresses without a board")

#### Scenario: Open changes only
- **WHEN** a member opens the board of `add-labels` in TEST, where `fix-login` is open too and some tasks belong to no change
- **THEN** the tab row holds only `fix-login`, `add-labels` and "New change"

#### Scenario: Reload
- **WHEN** a member reloads the page while the tab `export-csv` is shown
- **THEN** the board of `export-csv` is shown again

#### Scenario: Archived change in the address
- **WHEN** a member opens an address naming `add-labels` after `add-labels` was archived, while `fix-login` is open
- **THEN** the default tab is shown with a message that `add-labels` is archived or does not exist

#### Scenario: Add a task to a change's board
- **WHEN** a member adds "Fix flaky test" to the column "To Do" on the board of `add-labels`
- **THEN** the task belongs to `add-labels` and appears on its board

### Requirement: Board change summary
The board SHALL show above its columns an "Open the change" link to the change's page (requirement "Change page"), which names the change to assistive technology, and how many of the cards on the board are in the done column out of all cards on the board (as text and as a progress bar). It SHALL show no phase, which the change's tab shows (requirement "Board change tabs"), and offer no archive action: changes are archived from their page (requirement "Archiving a change").

#### Scenario: Change in progress
- **WHEN** the board of `add-labels`, which is in Implementing, holds 4 cards of which 1 is in the done column
- **THEN** the summary shows "Open the change" linking to the page of `add-labels` and "1 of 4 done" with a progress bar at 25%, and shows no phase and no "Archive only" action

#### Scenario: Other tasks
- **WHEN** the board of `add-labels` holds 4 cards, and 2 tasks of the project belong to no change
- **THEN** the summary counts the 4 cards of `add-labels` only

### Requirement: Archiving a change
The "Archive only" action, on the change page, SHALL archive the change in Goalner (spec `changes`, "Archive a change") without asking any agent for a step. It SHALL ask for confirmation in a dialog, which SHALL say that no agent is asked, so the OpenSpec change is not archived and its specs are not synced, and that "Archive and sync specs" on the change's page (requirement "Requests on the change page") asks an agent to do that. When the change has root tasks that are not in the done column, the dialog SHALL also say how many there are, that agents may still be working on them, and that they stay with the archived change and leave the board. Archiving SHALL stay possible either way. Once a change is archived, the board SHALL no longer offer its tab, and SHALL show the default tab where it showed the change (requirement "Board change tabs").

#### Scenario: Unfinished cards
- **WHEN** a member chooses "Archive only" for `add-labels`, which has 3 cards that are not in the done column
- **THEN** the dialog warns that 3 cards are not done and will stay with the archived change, and the member can still archive it

#### Scenario: Everything done
- **WHEN** a member chooses "Archive only" for a change whose cards are all in the done column
- **THEN** the dialog asks for confirmation, says that the OpenSpec change is not archived and its specs are not synced, and shows no warning

#### Scenario: After archiving
- **WHEN** a member confirms archiving `add-labels` on its page while `export-csv` is open, and then opens the address of the board without a tab in it
- **THEN** the tab `add-labels` is gone and the board shows `export-csv`

### Requirement: Project switcher
The navigation SHALL show the open project's title and short name as a control that opens a menu listing all of the user's projects, with the open one marked as current, followed by an entry for creating a new project. Choosing a project SHALL open it (requirement "Opening a project"). When no project is open, the control SHALL invite the user to choose a project, and project sections SHALL NOT be listed.

#### Scenario: Switch to another project
- **WHEN** a member viewing "Website relaunch" opens the project switcher and chooses "Mobile app"
- **THEN** the changes screen of "Mobile app" is shown and the switcher shows "Mobile app"

#### Scenario: Create a project from the switcher
- **WHEN** a user opens the project switcher and chooses the new-project entry
- **THEN** the project creation screen is shown

#### Scenario: No project open
- **WHEN** a user opens the dashboard without having opened a project in this page load
- **THEN** the switcher invites them to choose a project and no Changes or other project section links are shown

### Requirement: Collapsible sidebar
On wide screens, the sidebar SHALL offer a control that collapses it to a narrow rail of icons, and from the rail a control that expands it again. The rail SHALL keep the logo, the project switcher (as the open project's initial), Dashboard and the open project's sections. Each of these SHALL keep its accessible name and SHALL show its label as a tooltip. The rail SHALL still mark the active section. The sidebar SHALL list no projects of its own, expanded or not: the project switcher lists them (requirement "Project switcher"). The content area SHALL take the width the sidebar gives up. The choice SHALL be remembered in the browser across reloads. When browser storage is unavailable, the sidebar SHALL start expanded. The narrow-screen navigation SHALL always show the full sidebar and SHALL NOT offer the collapse control.

#### Scenario: Collapse the sidebar
- **WHEN** a member on a wide screen with a board of "Goalner" open activates "Collapse menu"
- **THEN** the sidebar narrows to icons, the section labels are no longer visible, the "Changes" link is still reachable by its name, and the board area is wider than before

#### Scenario: Navigate from the rail
- **WHEN** the sidebar is collapsed and the member activates the "Changes" icon
- **THEN** the changes screen opens and its icon is marked as the active section

#### Scenario: Switch project from the rail
- **WHEN** the sidebar is collapsed and the member activates the project switcher
- **THEN** the menu of the member's projects opens, and choosing one opens its changes screen

#### Scenario: Expand the sidebar
- **WHEN** the sidebar is collapsed and the member activates "Expand menu"
- **THEN** the full sidebar with labels is shown again, and keyboard focus stays on the toggle

#### Scenario: Choice remembered
- **WHEN** a member collapses the sidebar and reloads the page
- **THEN** the sidebar is still collapsed

#### Scenario: Narrow screen
- **WHEN** a member who collapsed the sidebar opens the menu on a narrow screen
- **THEN** the navigation shows full labels, with no collapse control

### Requirement: Changes screen
The changes screen SHALL show each open change, grouped by phase, as a section whose header shows its name as a link to the change's page (requirement "Change page"), a marker with an accessible name when it is waiting for people, and its number of tasks, and whose body lists its tasks. Done tasks SHALL be marked as done in text, not only by colour. The screen SHALL offer a "New change" action, and no field to add a task: tasks are added to a change on its board.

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

### Requirement: Moving tasks on the changes screen
Each task in an open change's section on the changes screen SHALL offer a move menu listing the other open changes, except a card whose mark is in its change's tasks text (spec `changes`, "Tasks in a change"), which SHALL offer no move menu. While no other change is open, no task SHALL offer it.

#### Scenario: Move a task into another change
- **WHEN** a member chooses `export-csv` in the move menu of TEST-9, which is listed under `fix-login`
- **THEN** TEST-9 is listed under `export-csv` and no longer under `fix-login`, with its column unchanged

#### Scenario: Only one open change
- **WHEN** `fix-login` is the only open change, and a member shows its tasks
- **THEN** TEST-9, which was added to it by hand, offers no move menu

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
- **WHEN** a member moves the only task of `fix-login`, whose tasks are shown, to `export-csv`
- **THEN** the header of `fix-login` shows "0 tasks in total" and no "Hide tasks", and no list is shown below it
