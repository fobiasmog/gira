# web-client Specification

## Purpose

Defines the signed-in single-page application: which screens exist and how they are reached, how it talks to the API and handles errors, how it renders user content safely under a strict Content Security Policy, and which browsers and dependencies it relies on.

## Requirements

### Requirement: Application shell and navigation
The client SHALL be served under `/app` to signed-in users and SHALL support deep links: reloading or opening any client URL SHALL show the same screen. Navigation between screens SHALL not reload the page. Unknown client URLs SHALL show a not-found screen with a link to the project list.

#### Scenario: Reload a task URL
- **WHEN** a signed-in user reloads `/app/projects/7/tasks/GOAL-12`
- **THEN** the task screen for GOAL-12 is shown

#### Scenario: Unknown URL
- **WHEN** a signed-in user opens `/app/does-not-exist`
- **THEN** a not-found screen is shown with a link to the project list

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

### Requirement: Language and formatting
The client SHALL display all interface text in the signed-in user's language (`en` or `ru`), and SHALL format dates, relative days (yesterday/today/tomorrow) and counted nouns according to that language's rules.

#### Scenario: Russian relative day
- **WHEN** a Russian-language user views a task due tomorrow
- **THEN** the deadline reads «завтра»

#### Scenario: Russian plural
- **WHEN** a Russian-language user views a column with 3 tasks
- **THEN** the count reads «3 задачи»

### Requirement: API communication and errors
Every state-changing request SHALL carry the CSRF token from the page. When the API answers 401, the client SHALL send the user to sign-in and return them to the same URL afterwards. Validation errors (422) SHALL be shown next to the related fields. Rate-limit (429) and unexpected (5xx or network) errors SHALL be shown as a short, generic message; the client SHALL NOT display raw error payloads.

#### Scenario: Session expired
- **WHEN** a user's session expires and they save a task
- **THEN** they are taken to sign-in and, after signing in, return to the task URL

#### Scenario: Validation error
- **WHEN** the API rejects a project with an invalid short name
- **THEN** the message is shown under the short-name field and the form keeps the user's input

### Requirement: Safe rendering of user content
User-supplied text (titles, names, labels, comments, descriptions, announcements, file names) SHALL be rendered as text, except Markdown content rendered through the Markdown renderer defined in `markdown-content`. No other part of the client SHALL inject HTML strings into the page.

#### Scenario: Script in a task title
- **WHEN** a task title is `<img src=x onerror=alert(1)>`
- **THEN** the title is displayed literally as text and no script runs

### Requirement: Strict CSP compatibility
The client SHALL run without Content Security Policy violations under the production policy defined in `security-baseline`: no inline scripts, no `<style>` elements injected at runtime, no `eval` or `new Function`, and no requests to third-party origins other than the error-tracking ingest host. Fonts and icons SHALL be served from the application's origin.

#### Scenario: No violations during use
- **WHEN** a user signs in, opens a board, edits a description and posts a comment in a production build
- **THEN** the browser reports no CSP violations

### Requirement: Privacy-preserving error reporting
In production the client SHALL report unexpected errors to the configured error tracker without component props, store contents, request or response bodies, session replays, or user data beyond the internal user id.

#### Scenario: Error in a component
- **WHEN** a component throws while showing a task
- **THEN** the error report contains the stack trace and the user id, and no task title, description, comment or email

### Requirement: Accessibility baseline
All interactive controls SHALL be operable by keyboard with a visible focus indicator; icon-only buttons SHALL have accessible names; dialogs SHALL be modal (focus contained, background inert) and close with Escape, returning focus to the control that opened them.

#### Scenario: Close a dialog with Escape
- **WHEN** a keyboard user opens the "new change" dialog and presses Escape
- **THEN** the dialog closes and focus returns to the "new change" button

### Requirement: Supported browsers
The client SHALL fully work in the latest two major versions of Chrome, Edge, Firefox and Safari (desktop and iOS) and in Chrome for Android. Features newer than that baseline SHALL only enhance behaviour and SHALL NOT be required for any task to be completed.

#### Scenario: Missing progressive feature
- **WHEN** a supported browser lacks view transitions
- **THEN** board moves still work, only without the animation

### Requirement: Dependency policy
The client's directly declared runtime dependencies SHALL be exactly `vue`, `vue-router`, `pinia`, `@sentry/vue`, `@tiptap/*` packages and `swagger-ui-dist`, and its development dependencies exactly `vite`, `@vitejs/plugin-vue`, `typescript` and `vue-tsc`, at exact versions with a committed lockfile. Packages SHALL be installed without running install scripts. Client code SHALL NOT import packages that are not declared directly. Only the API documentation page's entry point SHALL import `swagger-ui-dist`. CI SHALL fail when any of these rules is broken.

#### Scenario: Unapproved dependency added
- **WHEN** a change adds `axios` to `package.json`
- **THEN** the CI dependency-policy check fails and names the package

#### Scenario: Importing a transitive package
- **WHEN** client code imports `marked`, which is only present as a transitive dependency
- **THEN** the CI check fails

#### Scenario: Documentation viewer imported by the application
- **WHEN** a module of the single-page application imports `swagger-ui-dist`
- **THEN** the CI check fails and names the importing file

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

### Requirement: Subtask progress on the task page
The task page SHALL show, for a task that has subtasks, how many of them are done out of the total, as text and as a progress bar. A task without subtasks SHALL show no progress bar.

#### Scenario: Partly done subtasks
- **WHEN** a member opens a task with 5 subtasks of which 3 are complete
- **THEN** the subtasks section shows "3 of 5 done" and a progress bar at 60%

#### Scenario: Completing a subtask updates progress
- **WHEN** the member marks a fourth subtask complete
- **THEN** the section shows "4 of 5 done" without a page reload

### Requirement: Stable label and project colours
Every label and every project SHALL be shown with a colour that depends only on its identity, so that it is the same on every screen, for every member and across sessions. A colour SHALL never be the only way to identify a label or project: its title SHALL always be shown next to it.

#### Scenario: Same label everywhere
- **WHEN** a task with the label "Design" is shown as a board card, as a row on the changes screen and on its task page
- **THEN** the label chip has the same colours in all three places

#### Scenario: Same colour for every member
- **WHEN** two members of a project open its board on different devices
- **THEN** each label and the project marker are shown in the same colours for both

### Requirement: Colour contrast
Text SHALL have a contrast ratio of at least 4.5:1 against its background, or at least 3:1 for large text (24px, or 18.66px bold, and larger). Focus indicators, the boundaries needed to identify a control, and markers that carry meaning on their own (overdue deadline, importance, done) SHALL have a contrast ratio of at least 3:1 against adjacent colours.

#### Scenario: Primary button label
- **WHEN** a primary button such as "New task" is shown
- **THEN** its label has a contrast ratio of at least 4.5:1 against the button colour

#### Scenario: Navigation text
- **WHEN** the navigation shows an inactive link and a section heading on the sidebar background
- **THEN** both have a contrast ratio of at least 4.5:1 against it

#### Scenario: Overdue deadline
- **WHEN** a card shows a deadline that has passed
- **THEN** the deadline text has a contrast ratio of at least 4.5:1 against its highlight, and the highlight is not the only sign of being overdue because the relative day ("yesterday", a past date) is shown as text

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

### Requirement: New change dialog
The "New change" action, on the board and on the changes screen, SHALL open a dialog that asks for the change's name, optionally its idea in a Markdown text field, and its agent (spec `change-requests`, "Agent of a change"). The agent field SHALL offer "Any free agent", which is the default, and each of the project's agents with its state: free, working on which change, or offline. As the member types the name, the dialog SHALL turn capital letters into lowercase and spaces into hyphens, and it SHALL show the allowed format. A validation error from the server SHALL be shown next to its field. After a change is created from the board, the board SHALL show that change.

#### Scenario: Typing a name
- **WHEN** a member types "Export CSV" into the name field
- **THEN** the field holds `export-csv`

#### Scenario: With an idea
- **WHEN** a member creates `export-csv` with the idea "People want a project's tasks as CSV."
- **THEN** the change's page shows that idea

#### Scenario: Pick an agent
- **WHEN** a member opens the dialog while Fish is working on `export-csv`, Heron is free and Owl is offline, and creates `add-tags` with Fish
- **THEN** the agent field listed Fish as working on `export-csv`, Heron as free and Owl as offline, and the page of `add-tags` says that Fish will take it

#### Scenario: Name taken
- **WHEN** a member submits the name `add-labels` while an open change has that name
- **THEN** the dialog stays open and shows the server's error next to the name field

#### Scenario: From the board
- **WHEN** a member creates the change `fix-login` from the board's "New change" action
- **THEN** the dialog closes and the board shows the tab `fix-login`

#### Scenario: Agent waiting for people
- **WHEN** a member opens the dialog while Fish is online and on `export-csv`, which waits for people, and has no request in progress
- **THEN** the agent field lists Fish as free

### Requirement: API tokens screen
The settings SHALL include an API tokens screen that lists the user's tokens and creates one from a name, read-only or read-write access, an expiry of 7, 30, 90 or 365 days, and the current password, saying that a token reaches all the user's projects. A new token's value SHALL be shown once, with a copy control and a warning that it will not be shown again. Revoking SHALL ask for confirmation. The screen SHALL link to the API documentation.

#### Scenario: Create and copy
- **WHEN** a user creates a token on the API tokens screen with their correct password
- **THEN** the token's value is shown with a copy control and a warning that it will not be shown again, and the token appears in the list

#### Scenario: No project
- **WHEN** a user member of GOAL and TEST opens the API tokens screen
- **THEN** the creation form has no project field, the list shows no project for any token, and the screen says that a token reaches all of the user's projects

#### Scenario: Value not shown again
- **WHEN** a user leaves the API tokens screen after creating a token and comes back
- **THEN** the list shows the token without its value

#### Scenario: Wrong password
- **WHEN** a user submits the creation form with a wrong current password
- **THEN** the error is shown under the password field and the other fields keep their values

#### Scenario: Revoke
- **WHEN** a user chooses to revoke a token and confirms
- **THEN** the token disappears from the list

#### Scenario: Password change warning
- **WHEN** a user opens the password change form
- **THEN** it states that changing the password revokes all API tokens and disconnects all connected apps

#### Scenario: Link to the API documentation
- **WHEN** a user follows the API documentation link on the API tokens screen
- **THEN** the API documentation page opens

### Requirement: Connected apps screen
The settings SHALL include a Connected apps screen that lists the user's MCP connections. Each connection SHALL show the client's name, its redirect host, the access level, when it was connected and when it was last active. Disconnecting SHALL ask for confirmation. With no connections, the screen SHALL explain how to connect an MCP client and link to the README's MCP section.

#### Scenario: List connections
- **WHEN** a user with a read-write claude.ai connection opens the Connected apps screen
- **THEN** the connection is listed with its client name, the host `claude.ai`, read-write access, and its connection and last-active times

#### Scenario: Disconnect
- **WHEN** a user chooses to disconnect a connection and confirms
- **THEN** the connection disappears from the list

#### Scenario: No connections
- **WHEN** a user without connections opens the Connected apps screen
- **THEN** the screen explains how to connect an MCP client instead of showing an empty list

### Requirement: Agents screen
Each project SHALL have an Agents screen. It SHALL list the project's agents with their name, address, creator, number of live tokens, whether they are online or offline with their last check-in, the change each one is working on now and the changes of the project it is on (spec `change-requests`, "Check-ins"), and where each one runs: the runner, its owner and since when, or that it is not running (spec `agent-runners`, "Leases in the agent list"), and its deleted agents in a collapsed group. From it, a member SHALL be able to:
- create an agent from a name and, optionally, a model and instructions (spec `agents`, "Agent settings"), without a token or a password;
- add an agent they can see from another of their projects;
- edit an agent's name, model and instructions;
- remove an agent from the project, except from its last project;
- delete an agent, after confirming;
- restore a deleted agent;
- list an agent's tokens with issuer, access, channels, last four characters, creation time and last use;
- issue a token from a name, read-only or read-write access, its channels (API, MCP or both) and the current password;
- revoke a token, after confirming.

A new token's value SHALL be shown once, with a copy control and a warning that it will not be shown again. When the token includes MCP, the screen SHALL also show a ready-to-copy MCP client configuration with the MCP endpoint and the value, a note that a client configured with it in a working copy acts as that agent there, and a link to the MCP guide. When it includes the API, the screen SHALL link to the API documentation. After an agent is created, and on request for any active agent, the screen SHALL show the command that starts it, with a copy control: `bin/goalner-worker` and the agent's name, or its id when another agent of the project has the same name. A name that needs quoting in a shell SHALL be quoted. With it, the screen SHALL show the command that registers a clone of the project on a machine that has none yet: `bin/goalner-worker register --clone <short name>=<path>`, with a copy control.

#### Scenario: Create
- **WHEN** a member creates agent "Fish" with the model `opus`
- **THEN** Fish appears in the list as not running, no token is shown, and the screen shows how to register a clone of GOAL with `bin/goalner-worker register --clone GOAL=<path>` and how to start Fish with `bin/goalner-worker Fish`

#### Scenario: Create with MCP
- **WHEN** a member creates agent "Fish", then issues it an MCP-only token with their correct password
- **THEN** creating showed no token, and issuing shows the token's value once with a copy control, a warning and an MCP client configuration containing it

#### Scenario: Agent states
- **WHEN** Fish checked in 5 seconds ago, is on `export-csv` and `add-tags`, and is working on `add-tags`, and Owl last checked in two hours ago
- **THEN** the list shows Fish as online and working on `add-tags`, with `export-csv` and `add-tags` as the changes it is on, and Owl as offline with its last check-in

#### Scenario: Waiting for people
- **WHEN** Fish checked in 5 seconds ago, and is on `export-csv`, which waits for people, with no request in progress
- **THEN** the list shows Fish as online and free, with `export-csv` as the change it is on

#### Scenario: Start command
- **WHEN** a member chooses the start command of agent "Code Reviewer"
- **THEN** the screen shows `bin/goalner-worker 'Code Reviewer'` with a copy control

#### Scenario: Where an agent runs
- **WHEN** Fish has a live lease of Bob's runner "laptop", started at 14:05
- **THEN** the list shows that Fish runs on "laptop" of Bob since 14:05

#### Scenario: Wrong password
- **WHEN** a member submits the token form with a wrong current password
- **THEN** the error is shown under the password field and the other fields keep their values

#### Scenario: Only project
- **WHEN** a member opens the actions of an agent that belongs to no other non-archived project
- **THEN** removing it from the project is not offered, and deleting it is

#### Scenario: Restore
- **WHEN** a member restores a deleted agent from the deleted group
- **THEN** the agent moves to the list of agents, with no tokens

### Requirement: Agent marker
Wherever the client shows a user, an agent SHALL carry a visible marker with an accessible name, and a deleted agent SHALL additionally be marked as deleted. This covers avatars on cards and on the task page, assignee and member pickers, comments, the member list, teammates and the dashboard's choice of teammate. The marker SHALL NOT rely on colour alone. Assignee pickers SHALL NOT offer deleted agents.

#### Scenario: Card
- **WHEN** a task assigned to agent Fish is on the board
- **THEN** its assignee avatar carries the agent marker

#### Scenario: Comment by a deleted agent
- **WHEN** a task shows a comment written by an agent that has since been deleted
- **THEN** the author is shown with the agent marker and marked as deleted

#### Scenario: Assignee picker
- **WHEN** a member opens the assignee picker of a task in a project with agent Fish and deleted agent Owl
- **THEN** Fish is offered with the agent marker, and Owl is not offered

### Requirement: Change page
Each change SHALL have a page, reached from the "Open the change" link of the board summary and from its name on the changes screen. The page address SHALL name the change by its name when it is open and by its id when it is archived, so that reloading or sharing the address shows the same change. The page SHALL show:
- the change's name; its steps in order (requirement "Steps on the change page"); its card counts with a link to its board; and, for an open change, the "Archive only" action (requirement "Archiving a change");
- below them, and below the change's request and workspace (requirements "Requests on the change page" and "Workspace on the change page"), one panel the width of the page with three tabs: Thread, OpenSpec and Log.

The Thread tab SHALL show:
- the change's idea, formatted, with an edit action while the change is in Idea or Exploring;
- its thread, in the order the member chose, oldest first unless they chose newest first (requirement "Thread order"): each comment with its author, marked as an agent where it is one (requirement "Agent marker"), and each entry of its history as a line among the comments at its time, naming who moved the change to which phase, who imported which files, or who edited the idea and restarted exploring; and, for an open change, a field to add a comment.

While the change is in Exploring, saving an edited idea SHALL first ask the member to confirm that exploring starts over (spec `change-requests`, "Restart exploring"). While an agent has taken the change's request, the confirmation SHALL name the agent and say that its work stops. Cancelling the confirmation SHALL keep the edited text in the field and change nothing. Saving an idea that is unchanged SHALL ask for no confirmation.

The OpenSpec tab SHALL show the change's files: a tab for each file and one for `tasks.md` with the change's marked text, each shown formatted, with a switch that shows the file's text exactly as imported; and who imported the change last, and when.

The Log tab SHALL show the output of the change's requests (requirement "Log tab").

The page SHALL open on the Thread tab. The page address SHALL name the tab shown, other than Thread, so that reloading or sharing the address shows the same tab, and choosing a tab SHALL change the address without adding to the browser's history. As in any tab list, the arrow keys SHALL move between the tabs. Text typed into the comment field SHALL be kept while another tab is shown, so that the button for the next step (requirement "Requests on the change page") sends it from any tab.

The page SHALL offer no menu to choose a phase: a change's phase moves with the steps its agent takes (spec `change-requests`) and through the API. An archived change's page SHALL offer no idea editing, no comment field and no "Archive only" action. An address that names no change of the project SHALL show a message that the change is archived or does not exist.

#### Scenario: Review a proposal
- **WHEN** a member opens the page of `export-csv`, which is in Proposed and whose last import brought a proposal, a design, the spec `export` and a tasks text, and chooses the OpenSpec tab
- **THEN** the page marks Idea and Exploring as passed and Proposed as current, offers the tabs `proposal.md`, `design.md`, `specs/export/spec.md` and `tasks.md`, and shows the proposal formatted

#### Scenario: Thread first
- **WHEN** a member opens the page of `export-csv` from the changes screen
- **THEN** the Thread tab is shown, with the idea and the thread across the width of the page

#### Scenario: Tab in the address
- **WHEN** a member shows the OpenSpec tab of `export-csv` and reloads the page
- **THEN** the OpenSpec tab is shown again

#### Scenario: Comment kept across tabs
- **WHEN** a member types "Start with the API." into the comment field of `export-csv`, which is in Proposed, shows the OpenSpec tab, and chooses "Implement"
- **THEN** the comment goes with the implement request, and the comment field is empty when the Thread tab is shown again

#### Scenario: Answer in the thread
- **WHEN** agent Fish's question is the newest comment on `export-csv`, and a member who reads its thread oldest first replies "No archived tasks." on its page
- **THEN** the reply is shown last in the thread, and `export-csv` is no longer marked as waiting for people

#### Scenario: History in the thread
- **WHEN** Fish moved `export-csv` to Exploring and then asked a question on it, and a member reads its thread oldest first
- **THEN** the thread shows a line saying that Fish moved the change to Exploring, above Fish's question

#### Scenario: Source of a file
- **WHEN** a member shows `design.md` of `export-csv`, which holds a table, and switches to its source
- **THEN** the text of `design.md` is shown exactly as imported, the table's lines included

#### Scenario: Phase menu
- **WHEN** a member opens the page of `export-csv`, which is open and in Proposed
- **THEN** the page marks Proposed as current, and offers no menu to choose a phase

#### Scenario: Edit the idea while exploring
- **WHEN** Fish is working on the explore request of `export-csv`, and a member edits its idea, saves it and confirms
- **THEN** the page shows the new idea, a thread line saying that the member edited the idea and restarted exploring, and the explore request as waiting for Fish

#### Scenario: Confirmation names the agent
- **WHEN** Fish is working on the explore request of `export-csv`, and a member edits its idea and saves it
- **THEN** the page asks the member to confirm, saying that Fish's work stops and exploring starts over

#### Scenario: Restart not confirmed
- **WHEN** a member edits the idea of `export-csv`, which is in Exploring, saves it, and cancels the confirmation
- **THEN** the edited text is still in the field, and the idea, the request and the thread of `export-csv` are unchanged

#### Scenario: Idea fixed
- **WHEN** a member opens the page of `export-csv` while it is in Proposed
- **THEN** its idea is shown without an edit action

#### Scenario: Archived change
- **WHEN** a member opens the page of the archived change `fix-login`
- **THEN** its idea, thread, files and log are shown, with no idea editing, comment field or "Archive only" action

#### Scenario: Unknown change
- **WHEN** a member opens a page address naming the change `no-such-change`
- **THEN** the page says that the change is archived or does not exist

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

### Requirement: Runners screen
The settings SHALL include a Runners screen that lists the user's runners (spec `agent-runners`, "List, rotate and revoke runners"), each with its name, the last four characters of its secret, when it was created, its last contact and the agents it runs now. It SHALL create a runner from a name and the current password. A new runner's secret SHALL be shown once, with a copy control, a warning that it will not be shown again, and the ready-to-copy command `bin/goalner-worker register --url <this Goalner> --token <secret>`. Rotating a runner's secret SHALL ask for the current password, saying which agents it stops, and SHALL then show the new secret as for a new runner. Revoking a runner SHALL ask for confirmation, saying which agents it stops.

#### Scenario: Create and copy
- **WHEN** a user creates the runner "laptop" with their correct password
- **THEN** the secret is shown once with a copy control, a warning and the register command containing it, and "laptop" appears in the list

#### Scenario: Wrong password
- **WHEN** a user submits the runner form with a wrong current password
- **THEN** the error is shown under the password field and the name keeps its value

#### Scenario: Rotate a running runner's secret
- **WHEN** a user chooses to rotate the secret of "laptop", which runs Fish, and enters their correct password
- **THEN** the dialog said that Fish will stop, and the new secret is shown once with a copy control, a warning and the register command containing it

#### Scenario: Revoke a running runner
- **WHEN** a user chooses to revoke "laptop", which runs Fish
- **THEN** the confirmation says that Fish will stop, and after confirming "laptop" disappears from the list

### Requirement: Workspace on the change page
The change page (requirement "Change page") SHALL show the change's base branch (spec `changes`, "Base branch of a change"). When the change has a workspace (spec `agent-workspaces`), the page SHALL show its runner, its path with a copy control, its branch, its state, and its latest checkpoint: the commit's first seven characters, whether changes are uncommitted, and when it was reported. A kept workspace SHALL be marked as kept because of uncommitted changes.

#### Scenario: Workspace shown
- **WHEN** a member opens the page of `export-csv`, whose workspace is active on "laptop" at commit `a1b2c3d…` with uncommitted changes
- **THEN** the page shows "laptop", the workspace's path with a copy control, the branch `export-csv`, the base branch `main`, the commit `a1b2c3d`, and that changes are uncommitted

#### Scenario: Base branch before work starts
- **WHEN** a member opens the page of `add-tags`, which is in Idea and has no workspace
- **THEN** the page shows the base branch `main` without an edit action, and no workspace

### Requirement: Log tab
The Log tab of the change page (requirement "Change page") SHALL list the change's requests that have output (spec `run-logs`), newest first. Each request SHALL be named by its step, with the agent who took it, when it was taken and finished, and its state. The newest request's output SHALL be shown, and each other request's output SHALL be shown when it is opened. Output SHALL be shown as the worker printed it: in a fixed-width font, line by line, keeping its spaces, as text and never as formatting or markup. Output that Goalner cut (spec `run-logs`, "Output cap") SHALL say that it was cut and that the rest is in the worker's terminal and its log files. A change with no output SHALL show that no agent has worked on it through a worker yet.

While the change has a taken request, the Log tab's name SHALL be marked as live, in text and not only by colour. While the Log tab is shown, the page is visible and a request is taken, the client SHALL ask for the lines added after those it shows at least every 3 seconds and add them at the end. While the reader is at the end of an output, the output SHALL follow new lines. When the reader has scrolled up, new lines SHALL NOT move what they read, and the tab SHALL offer a way back to the end.

#### Scenario: Watch a run
- **WHEN** Fish is working on the implement request of `export-csv`, and a member shows its Log tab
- **THEN** the tab is marked as live, the implement request's output is shown, and the lines Fish's worker prints appear at its end within seconds, without reloading the page

#### Scenario: Earlier requests
- **WHEN** a member shows the Log tab of `export-csv`, whose explore and propose requests are done
- **THEN** the propose request's output is shown, and the explore request is listed below it and its output is shown when it is opened

#### Scenario: Reading back
- **WHEN** a member scrolls up in the output of a running request while new lines arrive
- **THEN** the lines they read stay in place, and the tab offers a way back to the end

#### Scenario: Output is text
- **WHEN** the run's text holds `<b>bold</b>` and a Markdown table
- **THEN** the Log tab shows them as the characters the worker printed

#### Scenario: No output yet
- **WHEN** a member shows the Log tab of `add-tags`, which is in Idea
- **THEN** the tab says that no agent has worked on it through a worker yet, and is not marked as live

### Requirement: Toast notifications
The client SHALL show short messages about the outcome of an action as toasts in the bottom-right corner of the window, above any open dialog, with the newest at the bottom. In every supported browser, each toast SHALL be only as tall as its message, and the rest of the window SHALL stay visible and clickable. A toast SHALL close after five seconds or with its close button, and SHALL be announced through a polite live region.

#### Scenario: Toast in Safari
- **WHEN** a member saves something in the latest Safari and the client shows "Changes saved"
- **THEN** the toast appears in the bottom-right corner, only as tall as its message, and the rest of the window is unchanged

#### Scenario: Several toasts
- **WHEN** two actions in a row each show a toast
- **THEN** both toasts are stacked upward from the bottom-right corner, the newest at the bottom, and each is only as tall as its own message

#### Scenario: Page behind the toasts
- **WHEN** a toast is shown
- **THEN** a control above the toast, in the same corner of the window, can still be clicked

#### Scenario: Closing a toast
- **WHEN** a member clicks a toast's close button, or five seconds pass
- **THEN** the toast disappears and the other toasts keep their place at the bottom edge

### Requirement: Thread order
The Thread tab of the change page SHALL offer a switch between "Oldest first" and "Newest first" that marks the order shown in text and not only by colour. Oldest first SHALL show the idea, the thread from its oldest entry to its newest, and then the comment field. Newest first SHALL show the idea, the comment field, and then the thread from its newest entry to its oldest, history lines included. The order SHALL change only what the page shows, not how the API lists comments.

#### Scenario: Newest first
- **WHEN** Fish moved `export-csv` to Exploring and then asked a question on it, a member replied, and a member chooses "Newest first" on its page
- **THEN** "Newest first" is marked as chosen, and the page shows the idea, the comment field, the member's reply, Fish's question, and the line saying that Fish moved the change to Exploring, in that order

#### Scenario: Back to oldest first
- **WHEN** a member reading the thread of `export-csv` newest first chooses "Oldest first"
- **THEN** the page shows the idea, the line saying that Fish moved the change to Exploring, Fish's question, the member's reply, and the comment field, in that order

#### Scenario: Reply with newest first
- **WHEN** a member reading the thread of `export-csv` newest first replies "No archived tasks."
- **THEN** the comment field is still above the thread, and the reply is shown as the thread's first comment, above Fish's question

#### Scenario: Archived change newest first
- **WHEN** a member reading threads newest first opens the page of the archived change `fix-login`
- **THEN** its thread is shown from its newest entry to its oldest, right below the idea, with no comment field

#### Scenario: Agents read oldest first
- **WHEN** a member has chosen "Newest first", and agent Fish lists the comments of `export-csv`
- **THEN** the comments are listed oldest first

### Requirement: Remembered thread order
The client SHALL remember the member's choice of thread order in the browser across reloads, as one choice for the pages of every change. Without a remembered choice, or when browser storage is unavailable, the thread SHALL be shown oldest first.

#### Scenario: First visit
- **WHEN** a member who has never chosen an order opens the page of `export-csv`
- **THEN** "Oldest first" is marked as chosen, and the comment field is below the thread

#### Scenario: Choice remembered
- **WHEN** a member chooses "Newest first" on the page of `export-csv`, reloads it, and then opens the page of `add-tags`
- **THEN** both threads are shown newest first, with "Newest first" marked as chosen

#### Scenario: Storage unavailable
- **WHEN** browser storage is unavailable, and a member opens the page of `export-csv` and chooses "Newest first"
- **THEN** the thread is first shown oldest first, then newest first, and it is shown oldest first again after a reload

### Requirement: Jump to newest
While the thread is oldest first and has entries, the Thread tab SHALL offer "Jump to newest" next to the order switch. It SHALL scroll the page to the thread's newest entry and move keyboard focus to that entry, and SHALL NOT move focus to the comment field. While the thread is newest first, or has no entries, it SHALL NOT be offered.

#### Scenario: Jump to the newest comment
- **WHEN** a member opens the page of `export-csv`, whose thread is shown oldest first and is longer than the window, and chooses "Jump to newest"
- **THEN** the newest comment is in view and has keyboard focus, and the comment field below it is in view and does not have focus

#### Scenario: Newest first
- **WHEN** a member reads the thread of `export-csv` newest first
- **THEN** "Jump to newest" is not offered

#### Scenario: Empty thread
- **WHEN** a member opens the page of `add-tags`, which has no comments and no history lines
- **THEN** "Jump to newest" is not offered

### Requirement: Moving tasks on the changes screen
Each task in an open change's section on the changes screen SHALL offer a move menu listing the other open changes, except a card whose mark is in its change's tasks text (spec `changes`, "Tasks in a change"), which SHALL offer no move menu. While no other change is open, no task SHALL offer it.

#### Scenario: Move a task into another change
- **WHEN** a member chooses `export-csv` in the move menu of TEST-9, which is listed under `fix-login`
- **THEN** TEST-9 is listed under `export-csv` and no longer under `fix-login`, with its column unchanged

#### Scenario: Only one open change
- **WHEN** `fix-login` is the only open change, and a member shows its tasks
- **THEN** TEST-9, which was added to it by hand, offers no move menu

### Requirement: Archived changes on the changes screen
The changes screen SHALL list the archived changes collapsed below the open ones, most recently archived first, each name linking to the change's page, and expanding one SHALL list its tasks.

#### Scenario: Order of the archived changes
- **WHEN** `fix-login` was archived yesterday and `add-labels` today, and a member opens the list of archived changes
- **THEN** it lists `add-labels`, then `fix-login`, each name linking to its change's page and its tasks hidden until it is expanded

### Requirement: Changes grouped by phase
The changes screen SHALL group the open changes by their phase as the change list reports it, in the order Done, Implementing, Proposed, Exploring, Idea. Each group SHALL have a heading with the phase's name and its number of changes, and a phase with no open change SHALL have no heading. The Idea group SHALL follow the order of ideas. Other groups SHALL put changes waiting for people first, then the rest, each part newest first. The API and the MCP server SHALL list changes newest first.

#### Scenario: Order of the groups
- **WHEN** the open changes are `fix-login` in Idea, `export-csv` in Implementing, `add-labels` in Proposed, and `old-work` in Implementing with all its cards done
- **THEN** the screen shows the headings "Done" with 1, "Implementing" with 1, "Proposed" with 1 and "Idea" with 1, in that order, each over its change, and no "Exploring" heading

#### Scenario: Waiting for people first
- **WHEN** `add-labels` and `export-csv` are in Proposed, `export-csv` is newer, and only `add-labels` is waiting for people
- **THEN** the Proposed group lists `add-labels` first, then `export-csv`

#### Scenario: Newest first in a group
- **WHEN** `fix-login` and the newer `dark-mode` are in Exploring, and neither is waiting for people
- **THEN** the Exploring group lists `dark-mode` first, then `fix-login`

#### Scenario: Ideas in their order
- **WHEN** `fix-login` and the newer `dark-mode` are in Idea, and a member has moved `fix-login` above `dark-mode`
- **THEN** the Idea group lists `fix-login` first, then `dark-mode`

#### Scenario: New idea on top
- **WHEN** `fix-login` is in Idea, and a member creates `dark-mode`
- **THEN** the Idea group lists `dark-mode` first, then `fix-login`

#### Scenario: A group's last change archived
- **WHEN** a member archives `old-work`, the only change in Done, on its page, and then opens the changes screen
- **THEN** the Done heading is no longer shown, and `old-work` is listed under the archived changes

#### Scenario: The list elsewhere
- **WHEN** a client lists the open changes through the API or the MCP server
- **THEN** they come newest first, whatever their phase or their place in the order of ideas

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

### Requirement: Tool calls in the Log tab
In the Log tab (requirement "Log tab"), the lines of a tool call (spec `run-logs`, "Read output") SHALL form one control that opens and closes the call's result below them (spec `run-logs`, "Read a tool result"), by pointer and by keyboard, and says whether it is open. A result SHALL be shown as text, in a fixed-width font, and SHALL say in text when the call failed or the result was cut. Lines with no call SHALL stay plain lines.

#### Scenario: Open a command's output
- **WHEN** a member clicks the line `→ Bash: bin/rails test` in the output of the implement request of `export-csv`
- **THEN** the test run's output is shown below the line, and clicking the line again hides it

#### Scenario: Keyboard
- **WHEN** a member moves to a tool call's line with the keyboard and presses Enter
- **THEN** the call's result opens, and the line says that it is open

#### Scenario: Call of several lines
- **WHEN** the output holds a Bash call printed on four lines
- **THEN** the four lines form one control, and clicking any of them opens the call's result

#### Scenario: Failed call
- **WHEN** a member opens a Read call of a file that did not exist
- **THEN** the result shows the error, and says in text that the call failed

#### Scenario: Result is text
- **WHEN** a member opens a call whose result holds `<script>alert(1)</script>`
- **THEN** the Log tab shows those characters, and runs nothing

#### Scenario: Output from before tool results
- **WHEN** a member reads the output of a request whose worker sent no call ids
- **THEN** its tool call lines are plain lines that open nothing

### Requirement: Tool result not available
When an opened call has no result, the Log tab SHALL say that the result has not arrived yet while the request is taken, and that no result was kept for the call otherwise. While such a call is open and its request is taken, the tab SHALL ask for the result again whenever it asks for new lines, and show it once it arrives.

#### Scenario: Command still running
- **WHEN** a member opens the call of a test run that is still running
- **THEN** the tab says that the result has not arrived yet, and shows the output within seconds of the worker sending it

#### Scenario: Result dropped
- **WHEN** a member opens a call of a finished request whose result was dropped at the cap
- **THEN** the tab says that no result was kept for this call

### Requirement: Failed calls marked
In the Log tab, the lines of a tool call whose result says it failed (spec `run-logs`, "Read output") SHALL be shown in red, and SHALL say in text that the call failed, before the call is opened. A call that fails while its lines are shown SHALL be marked when the tab next asks for new lines.

#### Scenario: Failed command in red
- **WHEN** the output holds the Bash call `ls /no/such/directory`, which failed
- **THEN** the call's line is shown in red, and says in text that the call failed, without opening it

#### Scenario: Fails while shown
- **WHEN** a member watches the output of a taken request, and a Bash call shown there fails
- **THEN** within seconds of the worker sending its result, the call's line is shown in red

### Requirement: Agent at work on the changes screen
On the changes screen, an open change's header SHALL show a spinner next to the change's name while an agent works on it: the agent has taken its open request, of any kind, the change is not blocked, and the agent is online (spec `change-requests`, "Check-ins"). The spinner SHALL have an accessible name, also its tooltip, that names the agent and the step. It SHALL not turn when the viewer's system asks for reduced motion.

#### Scenario: Agent implementing
- **WHEN** Fish, who is online, has taken the implement request of `export-csv`, and a member opens the changes screen
- **THEN** the header of `export-csv` shows the spinner, named "Fish is working: implementing", and the other changes show none

#### Scenario: Request still waiting
- **WHEN** the explore request of `export-csv` is waiting for an agent
- **THEN** its header shows no spinner

#### Scenario: Agent on the change without a request
- **WHEN** Fish finished the explore request of `export-csv` with questions and is still on the change
- **THEN** its header shows the waiting marker and no spinner

#### Scenario: Blocked change
- **WHEN** Fish's context filled up while it was implementing `export-csv`
- **THEN** its header shows the waiting marker and no spinner

#### Scenario: Worker stopped
- **WHEN** Fish has taken the implement request of `export-csv`, and its last check-in was 10 minutes ago
- **THEN** its header shows no spinner

#### Scenario: Reduced motion
- **WHEN** a member whose system asks for reduced motion opens the changes screen while Fish is implementing `export-csv`
- **THEN** the header of `export-csv` shows the marker with the same name, and it does not turn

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

### Requirement: Merges in the thread
In the thread of the change page, each merge asked for, done, failed or cancelled SHALL appear as a history line at its time, naming the target branch, who asked for or cancelled it, and the commit of a merge that is done.

#### Scenario: Asked for and done
- **WHEN** a member asked to merge `export-csv` into `main`, and it was merged as `a1b2c3d…`
- **THEN** the thread shows a line saying that the member asked to merge into `main`, followed by a line saying that the branch was merged into `main` as `a1b2c3d`

### Requirement: Merges in the list of archived changes
On the changes screen, an archived change whose latest merge is open, done or failed SHALL say so with the target branch, in text and not only by colour.

#### Scenario: Failed merge noticed later
- **WHEN** a member archived `export-csv` after its merge into `main` had failed, and opens the list of archived changes
- **THEN** `export-csv` is listed as archived, with a text saying that merging into `main` failed

#### Scenario: Not merged
- **WHEN** no merge was ever asked for `fix-login`
- **THEN** it is listed as before, with no word about merging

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

### Requirement: Drag ideas on the changes screen
On the changes screen a member SHALL be able to drag an idea by its drag handle to another place in the Idea group. While dragging, the screen SHALL show where the idea will land. On drop the idea SHALL show in that place at once and the move SHALL be saved. Changes in other groups SHALL have no drag handle. Escape, a drop outside the Idea group and a drop that did not start from an idea's handle SHALL change nothing.

#### Scenario: Drag within the Idea group
- **WHEN** the Idea group lists `dark-mode`, `fix-login` and `add-tags`, and a member drags `add-tags` by its handle and drops it between `dark-mode` and `fix-login`
- **THEN** the Idea group lists `dark-mode`, `add-tags`, `fix-login`, and does so after reloading the page and for every member of the project

#### Scenario: Changes at work
- **WHEN** a member looks at the Exploring, Proposed, Implementing and Done groups
- **THEN** none of their changes has a drag handle, and none can be dragged

#### Scenario: Drop on another group
- **WHEN** a member drags `fix-login` from the Idea group and drops it on the Proposed group
- **THEN** `fix-login` stays where it was in Idea, and no request is sent

#### Scenario: Escape during a drag
- **WHEN** a member presses Escape while dragging `fix-login`
- **THEN** `fix-login` stays where it was, and no request is sent

#### Scenario: Dragging outside the handle
- **WHEN** a member presses on the name of `fix-login` and moves the pointer
- **THEN** no drag starts, and the name still leads to the change's page

#### Scenario: Moved by another member
- **WHEN** a member has the changes screen open, and another member moves `fix-login` above `dark-mode` in Idea
- **THEN** without reloading, the first member's screen lists `fix-login` above `dark-mode`

### Requirement: Failed idea moves are rolled back
If the server refuses a move made on the changes screen, or the request fails, the client SHALL put the idea back where it was and show an error message.

#### Scenario: Network failure
- **WHEN** a member drops `add-tags` above `dark-mode` while offline
- **THEN** `add-tags` goes back to where it was, and an error message is shown

### Requirement: Keyboard moves of ideas
When the name of an idea has keyboard focus on the changes screen, Alt+Up and Alt+Down SHALL move it one place up or down in the Idea group, saved like a drag. At the top or bottom of the group, and on changes in other groups, the keys SHALL do nothing. Focus SHALL stay on the idea's name, and the move SHALL be announced to screen readers with its name and its new place.

#### Scenario: Move up by keyboard
- **WHEN** a member focuses the name of `add-tags`, third in the Idea group, and presses Alt+Up
- **THEN** `add-tags` is second in Idea, its name keeps keyboard focus, and the screen reader announces "add-tags moved to place 2 in Idea"

#### Scenario: Top of the group
- **WHEN** a member focuses the name of `dark-mode`, first in the Idea group, and presses Alt+Up
- **THEN** nothing moves, and no request is sent

#### Scenario: Change at work
- **WHEN** a member focuses the name of `export-csv` in the Proposed group and presses Alt+Up
- **THEN** nothing moves, and no request is sent

### Requirement: Missing clone on the changes screen
While open changes of the project are missing a clone (spec `change-requests`, "Agent without a clone"), the changes screen SHALL show a notice at its top. It SHALL name each such change, its agent and the runner, and show `bin/goalner-worker register --clone <short name>=<path>` with a copy control. It SHALL say to start the agent's worker again after registering, or to release or pick another agent. The notice SHALL follow the screen's reloads.

#### Scenario: Stuck change
- **WHEN** `sync-docs` of OPS has Fish on it, Fish runs on "laptop", whose lease named no clone of OPS, and a member opens the changes screen of OPS
- **THEN** the screen starts with a notice naming `sync-docs`, Fish and "laptop", with `bin/goalner-worker register --clone OPS=<path>` and a copy control

#### Scenario: Fixed meanwhile
- **WHEN** a member has the changes screen of OPS open with that notice, and Fish's worker is started again on "laptop" after a clone of OPS was registered
- **THEN** without reloading the page, the notice goes away

#### Scenario: Nothing missing
- **WHEN** no open change of TEST is missing a clone, and a member opens the changes screen of TEST
- **THEN** no notice is shown

### Requirement: Project marked for a missing clone
While the open project has changes missing a clone, the project switcher SHALL carry a "!" mark at the top-right corner of its icon, in the full sidebar and in the rail. Its menu SHALL carry the mark beside each project that has such changes. The mark SHALL have an accessible name saying that changes cannot run, and SHALL NOT rely on colour alone. While the page is visible, the client SHALL reload the user's projects at least every 60 seconds.

#### Scenario: Open project
- **WHEN** a member has OPS open, and `sync-docs` of OPS is missing a clone
- **THEN** the project switcher carries the "!" mark, and its accessible name says that changes of OPS cannot run

#### Scenario: Another project
- **WHEN** a member has TEST open, `sync-docs` of OPS is missing a clone, and the member opens the project switcher
- **THEN** the switcher itself carries no mark, and its menu marks OPS and not TEST

#### Scenario: Collapsed sidebar
- **WHEN** the sidebar is collapsed while OPS is open with a change missing a clone
- **THEN** the project's initial in the rail carries the "!" mark

#### Scenario: Mark goes away
- **WHEN** the change stops missing a clone while a member has OPS open
- **THEN** within 60 seconds, without reloading the page, the mark goes away

### Requirement: Agents screen refreshes itself
While the Agents screen is shown and its browser tab is visible, it SHALL reload the project's agents every 10 seconds, without a loading indicator. A reload SHALL NOT close an open dialog or form, or change what is typed in it. A reload that fails SHALL show no error and SHALL leave the list as it was.

#### Scenario: Worker stops
- **WHEN** a member has the Agents screen open, and Fish's worker is stopped with Ctrl-C
- **THEN** within 10 seconds the list shows Fish as offline, without a page reload

#### Scenario: Editing
- **WHEN** a member is typing Fish's instructions in the edit form while the list reloads
- **THEN** the form stays open with what they typed

#### Scenario: Hidden tab
- **WHEN** the browser tab with the Agents screen is hidden
- **THEN** the screen does not reload the agents until the tab is visible again

### Requirement: Context meter on the change page
On the page of an open change whose agent has a current context (spec `context-usage`, "Current context of a change"), the client SHALL show a context meter beside the line of the request and agent: a bar filled to the share of the window the tokens use, and the tokens, the window and the share, such as "277k / 1M · 28%", with the model. Numbers SHALL be short and in the interface language.

#### Scenario: Agent at work
- **WHEN** a member opens the page of `export-csv` while Fish is implementing it, and Fish's latest reading is 277,113 tokens of 1,000,000 with `claude-opus-5-5`
- **THEN** the page shows the meter filled to 28%, with "277k / 1M · 28%" and `claude-opus-5-5`

#### Scenario: No reading yet
- **WHEN** a member opens the page of `export-csv` while Fish has just taken its explore request and no reading has arrived
- **THEN** the page shows no context meter

#### Scenario: Agent released
- **WHEN** a member releases Fish from `export-csv`
- **THEN** the page no longer shows the context meter

### Requirement: Details of the context meter
The context meter SHALL have an accessible name, also its tooltip, that gives the provider, the model, the effort (or that the run reported none), the exact tokens and window, and when the reading was taken. Assistive technology SHALL get it as a meter with its value and range. Without a known window, the meter SHALL show only the tokens, such as "41k tokens", and no bar.

#### Scenario: Tooltip
- **WHEN** a member points at the meter of `export-csv`, whose reading has provider `anthropic`, model `claude-opus-5-5`, no effort, and 277,113 tokens of 1,000,000 taken 2 minutes ago
- **THEN** the tooltip names `anthropic`, `claude-opus-5-5`, that no effort was reported, 277,113 of 1,000,000 tokens and 2 minutes ago

#### Scenario: Window not known
- **WHEN** the current reading of `export-csv` has 41,200 tokens and no window
- **THEN** the meter shows "41k tokens" and no bar

### Requirement: Context meter states
The context meter SHALL use a warning colour from 80% of the window, and SHALL show a full bar in the danger colour with the word "full" while the change is blocked (spec `change-requests`, "Full context"), whatever the share of its last reading. Colours SHALL meet the contrast requirement ("Colour contrast") and SHALL not be the only sign: the share or "full" SHALL be written too.

#### Scenario: Near the limit
- **WHEN** the current reading of `export-csv` is 830,000 tokens of 1,000,000
- **THEN** the meter shows "830k / 1M · 83%" in the warning colour

#### Scenario: Blocked
- **WHEN** Fish's context filled up while implementing `export-csv`, and its last reading was 900,000 tokens of 1,000,000
- **THEN** the meter shows a full bar in the danger colour and says "full"

### Requirement: Context on the changes screen
On the changes screen, the header of an open change whose agent has a current context SHALL show a small bar and the share of the window, such as "28%", with the same tooltip, states and accessible name as the change page's meter. It SHALL be kept up to date with the rest of the screen ("Changes screen kept up to date").

#### Scenario: Two changes at work
- **WHEN** Fish is implementing `export-csv` at 28% of its window, and `add-tags` has no agent
- **THEN** the header of `export-csv` shows the small meter with "28%", and the header of `add-tags` shows none

#### Scenario: Reading changes
- **WHEN** the changes screen is open, and Fish's next reading on `export-csv` is at 35%
- **THEN** the header of `export-csv` shows "35%" after the screen's next refresh, without reloading the page

### Requirement: Context in the history lines
In the thread of a change, the history line of a request that is done or failed SHALL end with the request's context at its end (spec `context-usage`, "Context at the end of a request"), such as "Fish finished implementing · 412k / 1M (41%)". A request with no context SHALL keep its line as it is.

#### Scenario: Finished with a reading
- **WHEN** Fish finished the explore request of `export-csv` at 96,400 tokens of 1,000,000
- **THEN** the history line says "Fish finished exploring · 96k / 1M (10%)"

#### Scenario: Finished before readings
- **WHEN** a member opens a change whose explore request finished before workers sent readings
- **THEN** its history line says "Fish finished exploring", with no context

### Requirement: Steps on the change page
The change page SHALL show the steps Idea, Exploring, Proposed, Implementing, Done and Archived, in that order. One step SHALL be marked as current: the change's phase, or Archived once the change is archived. Each step before the current one that the change reached SHALL be marked as passed; a step it skipped SHALL be marked as neither. The marks SHALL be given in text and not only by colour.

#### Scenario: Open change
- **WHEN** a member opens the page of `export-csv`, which is in Exploring
- **THEN** Idea is marked as passed, Exploring as current, and Proposed, Implementing, Done and Archived as neither

#### Scenario: Archived change
- **WHEN** a member opens the page of `fix-login`, which was archived in Done
- **THEN** Idea, Exploring, Proposed, Implementing and Done are marked as passed, and Archived as current

#### Scenario: Archived before it was done
- **WHEN** a member opens the page of `old-idea`, which was archived in Proposed
- **THEN** Idea, Exploring and Proposed are marked as passed, Implementing and Done as neither, and Archived as current

#### Scenario: Reopened from the page
- **WHEN** a member reopens `export-csv`, which was archived in Done, from its page
- **THEN** without reloading the page, Idea to Implementing are marked as passed, Done as current and Archived as neither

### Requirement: Steps under way on the change page
While an agent works on an open change (requirement "Agent at work on the changes screen"), the current step SHALL carry a spinner whose accessible name and tooltip say what the changes screen's spinner says. While it writes the proposal of a change in Idea or Exploring, Proposed SHALL be current and read "Proposing". While it archives a change, Archived SHALL be current and read "Archiving". The change's phase SHALL then be marked as passed.

#### Scenario: Writing the proposal
- **WHEN** Fish, who is online, has taken the propose request of `export-csv`, which is in Exploring, and a member opens its page
- **THEN** Idea and Exploring are marked as passed, and the current step reads "Proposing" and carries the spinner, named "Fish is working: writing the proposal"

#### Scenario: Proposal written
- **WHEN** a member has the page of `export-csv` open while Fish writes its proposal, and Fish imports it and finishes the request
- **THEN** within 10 seconds, without reloading the page, Proposed is current and reads "Proposed", and no step carries the spinner

#### Scenario: Archiving
- **WHEN** Fish, who is online, has taken the archive request of `fix-login`, which is in Done, and a member opens its page
- **THEN** Idea to Done are marked as passed, and the current step reads "Archiving" and carries the spinner, named "Fish is working: archiving and syncing specs"

#### Scenario: Archiving before it was done
- **WHEN** Fish, who is online, has taken the archive request of `old-idea`, which is in Proposed
- **THEN** Idea, Exploring and Proposed are marked as passed, Implementing and Done as neither, and the current step reads "Archiving" and carries the spinner

#### Scenario: Implementing
- **WHEN** Fish, who is online, has taken the implement request of `export-csv`
- **THEN** Implementing is current, reads "Implementing" and carries the spinner, named "Fish is working: implementing"

#### Scenario: Replying
- **WHEN** Fish, who is online, has taken the reply request of `export-csv`, which is in Proposed
- **THEN** Proposed is current, reads "Proposed" and carries the spinner, named "Fish is working: replying"

#### Scenario: Request still waiting
- **WHEN** the propose request of `export-csv`, which is in Exploring, is waiting for an agent
- **THEN** Exploring is current, no step reads "Proposing", and no step carries the spinner

#### Scenario: Worker stopped
- **WHEN** Fish has taken the archive request of `fix-login`, which is in Done, and its last check-in was 10 minutes ago
- **THEN** Done is current, no step reads "Archiving", and no step carries the spinner

#### Scenario: Blocked change
- **WHEN** Fish's context filled up while it was writing the proposal of `export-csv`
- **THEN** Exploring is current, and no step carries the spinner

#### Scenario: Reduced motion
- **WHEN** a member whose system asks for reduced motion opens the page of `export-csv` while Fish implements it
- **THEN** Implementing carries the spinner with the same name, and it does not turn

### Requirement: Steps under way on the board tabs
While an agent works on an open change (requirement "Agent at work on the changes screen"), the change's board tab SHALL show a spinner beside its phase, named as on the changes screen. While the agent writes the proposal of a change in Idea or Exploring, or archives a change, the tab SHALL show "Proposing" or "Archiving" in place of the phase (requirement "Steps under way on the change page").

#### Scenario: Step under way
- **WHEN** Fish, who is online, has taken the propose request of `export-csv`, which is in Exploring, and nobody works on `add-labels`, which is in Implementing
- **THEN** the tab `export-csv` shows "Proposing" and the spinner, named "Fish is working: writing the proposal", and the tab `add-labels` shows Implementing and no spinner

#### Scenario: Agent at work
- **WHEN** Fish, who is online, has taken the implement request of `add-labels`
- **THEN** the tab `add-labels` shows Implementing and the spinner, named "Fish is working: implementing"

#### Scenario: Archiving
- **WHEN** Fish, who is online, has taken the archive request of `fix-login`, which is in Done
- **THEN** the tab `fix-login` shows "Archiving" and the spinner

#### Scenario: Request still waiting
- **WHEN** the propose request of `export-csv`, which is in Exploring, is waiting for an agent
- **THEN** the tab `export-csv` shows Exploring and no spinner

### Requirement: Board tabs kept up to date
While the board is shown and the page is visible, the client SHALL reload the project's open changes and its agents every 10 seconds. Each tab SHALL then follow its change's phase, its step under way, its spinner and its waiting marker. The row SHALL keep the same tabs: a change created or archived meanwhile SHALL be added to or taken from the row when the board is loaded again.

#### Scenario: Proposal written
- **WHEN** a member has the board of `export-csv` open while Fish writes its proposal, and Fish imports it and finishes the request
- **THEN** within 10 seconds, without reloading the page, the tab `export-csv` shows Proposed and no spinner

#### Scenario: Question asked
- **WHEN** a member has the board of `add-labels` open, and Fish finishes the explore request of `export-csv` with questions
- **THEN** within 10 seconds, the tab `export-csv` shows the waiting marker and no spinner

#### Scenario: Change created elsewhere
- **WHEN** a member has the board of `add-labels` open, and another member creates `fix-login`
- **THEN** the row of tabs stays as it was, and shows `fix-login` once the board is loaded again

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
While the latest merge of an open change failed with a conflict and the change has no open request, its page SHALL offer "Resolve conflicts" beside "Merge". Choosing it SHALL post a comment as the member that asks to resolve the conflicts, and names the target branch, the way of merging and the conflicting files. It SHALL also ask the change's agent for a reply and continue the merge (spec `change-merges`, "Resolve the conflicts of a merge").

#### Scenario: Ask the agent
- **WHEN** the squashed merge of `export-csv` into `main` failed with a conflict in `app/models/task.rb`, and a member chooses "Resolve conflicts"
- **THEN** the thread shows the member's comment naming `main` and `app/models/task.rb`, a reply request is open for the agent on `export-csv`, and the page shows no failure and offers neither "Resolve conflicts" nor "Merge"

#### Scenario: Resolved
- **WHEN** Fish resolves the conflict and finishes that request as done, and the worker merges
- **THEN** without reloading, the thread shows Fish's comment, and the page says that `export-csv` was merged into `main`, with the commit, and offers neither "Resolve conflicts" nor "Merge"

#### Scenario: Own words
- **WHEN** a member instead writes "Keep our version of the task model." in the thread
- **THEN** the comment is posted, Fish is asked to reply, no merge is asked for, and once Fish has replied the page shows the failure as before and offers "Resolve conflicts"

#### Scenario: Other failure
- **WHEN** the latest merge of `export-csv` failed because of uncommitted changes
- **THEN** the page offers "Merge" and no "Resolve conflicts"

#### Scenario: Conflicts left
- **WHEN** Fish instead finishes the request as done with a question, and the worker finds that the branch still conflicts
- **THEN** without reloading, the page shows the failure with the files that conflict, and offers "Resolve conflicts" and "Merge"

#### Scenario: Agent failed
- **WHEN** Fish finishes the request as failed
- **THEN** without reloading, the page says that merging into `main` was cancelled, and offers "Merge"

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

### Requirement: Session on the change page
While the change has a workspace and its agent has a session (spec `agent-workspaces`, "Session in change responses"), the workspace panel (requirement "Workspace on the change page") SHALL show a row below its branch, state and checkpoint: "Session id" and the command `claude --resume <session id>`, with a copy control that copies that command. A change without a workspace, or whose agent has no session, SHALL show no session row.

#### Scenario: Session below the workspace
- **WHEN** a member opens the page of `export-csv`, whose workspace is active on "laptop" on the branch `export-csv`, and whose agent Fish is on it with the session id `0b7e…`
- **THEN** the workspace panel shows, below the branch, state and checkpoint, the row "Session id" with `claude --resume 0b7e…`, and copying puts `claude --resume 0b7e…` on the clipboard

#### Scenario: No workspace
- **WHEN** a member opens the page of `add-tags`, which has no workspace and whose agent Fish is on it with a session
- **THEN** the page shows no session row

#### Scenario: No session
- **WHEN** a member opens the page of `fix-login`, which has a workspace and whose agent was released, or which was archived
- **THEN** the workspace panel shows no session row

### Requirement: Note on a running session
While the change's agent has taken the change's request, the session row (requirement "Session on the change page") SHALL say that the agent's worker is running the session, and that resuming it by hand now would split the conversation.

#### Scenario: Request taken
- **WHEN** Fish has taken the implement request of `export-csv`, which has a workspace, and a member opens its page
- **THEN** the session row says that Fish's worker is running the session

#### Scenario: No request taken
- **WHEN** Fish is on `export-csv`, which has a workspace and no open request, and a member opens its page
- **THEN** the session row is shown without the note

### Requirement: Reset button on the change page
The page of an open change past the phase Idea SHALL offer "Reset to idea" next to the action that archives the change. The pages of changes in Idea and of archived changes SHALL NOT offer it.

#### Scenario: Offered
- **WHEN** a member opens the page of `export-csv`, which is in Proposed
- **THEN** the page offers "Reset to idea" next to the archive action

#### Scenario: Not offered
- **WHEN** a member opens the page of `add-tags`, which is in Idea, or of the archived change `fix-login`
- **THEN** the page does not offer "Reset to idea"

### Requirement: Confirm a reset
"Reset to idea" SHALL ask for confirmation in a dialog before anything is sent. The dialog SHALL say that only the name, idea, effort and picked agent stay, that the thread, history, run logs and OpenSpec files are deleted, how many cards are, and that this cannot be undone. With a workspace, it SHALL name the branch deleted with its commits and say that uncommitted files are deleted. When an agent has taken the request, it SHALL say that the agent's work stops.

#### Scenario: What is lost
- **WHEN** a member chooses "Reset to idea" for `export-csv`, which has 4 cards and a workspace, and whose implement request Fish has taken
- **THEN** the dialog says that 4 cards, the branch `export-csv` with its commits and uncommitted files are deleted, that Fish's work stops, and that this cannot be undone

#### Scenario: What stays
- **WHEN** a member chooses "Reset to idea" for `export-csv`
- **THEN** the dialog says that only its name, its idea, its effort and the picked agent stay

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

### Requirement: Progress of a merge on the change page
While the latest merge waits for the open reply request it was asked for with (spec `change-merges`, "Resolve the conflicts of a merge"), the change page SHALL say, in place of the merge's state, that the conflicts with the target branch are being resolved and that the merge follows. It SHALL show a spinner beside the merge while an agent is at work on that request (requirement "Agent at work on the changes screen"), and while the merge is running.

#### Scenario: Agent resolving
- **WHEN** a member chose "Resolve conflicts" for the merge of `export-csv` into `main`, and Fish, who is online, has taken the reply request
- **THEN** the page shows a spinner and says that the conflicts with `main` are being resolved and that the merge follows, and offers "Cancel merge"

#### Scenario: Nobody at work yet
- **WHEN** the reply request is still waiting for Fish
- **THEN** the page says the same, without a spinner

#### Scenario: Merging
- **WHEN** Fish has finished the request as done, and a worker has taken the merge
- **THEN** without reloading, the page says that the branch is being merged into `main`, with a spinner

#### Scenario: Merge cancelled while resolving
- **WHEN** a member chooses "Cancel merge" while Fish resolves the conflicts
- **THEN** the page says that merging into `main` was cancelled, and Fish's request is still taken

#### Scenario: Other merge that waits
- **WHEN** a merge asked for with "Merge" waits for a worker, and a member's comment creates a reply request
- **THEN** the page says that the merge waits for a worker, and not that conflicts are being resolved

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

### Requirement: Effort slider
The client SHALL let members choose an effort (spec `change-effort`) with a slider whose positions are Auto, low, medium, high, xhigh and max, in that order. The slider SHALL show the name of the chosen position as text and give it to assistive technology, and SHALL work with the keyboard.

#### Scenario: Keyboard
- **WHEN** a member focuses a slider that is at medium and presses the right arrow key
- **THEN** the slider is at high, and says "high"

#### Scenario: Screen reader
- **WHEN** the slider is at its first position
- **THEN** its value is given to assistive technology as "Auto", not as a number

### Requirement: Effort on the change page
The page of an open change SHALL show the effort slider at the change's effort, and SHALL save a new position once the member has chosen it. When saving fails, the page SHALL say so, and the slider SHALL go back to the saved effort. While the page reloads the change, a slider that is being moved SHALL stay where the member holds it. The page of an archived change SHALL show the effort as text, without a slider.

#### Scenario: Change the effort
- **WHEN** a member moves the slider of `export-csv` from Auto to high and reloads the page
- **THEN** the slider is at high

#### Scenario: Saving fails
- **WHEN** a member moves the slider from Auto to high, and the server cannot be reached
- **THEN** the page shows an error, and the slider is at Auto

#### Scenario: Archived change
- **WHEN** a member opens the page of the archived change `fix-login`, whose effort is high
- **THEN** the page says that its effort is high, and offers no slider

### Requirement: Restart a step from the change page
While an agent works on a step with another effort than the change's, the page SHALL say which effort the step runs with and that the new one applies from the next step. Unless the change is blocked, it SHALL offer "Restart step with this effort", and say that the agent is interrupted and then carries on. After a restart, the note and the button SHALL be gone.

#### Scenario: Moved during a step
- **WHEN** Fish works on the implement request of `export-csv` with medium, and a member moves the slider to max
- **THEN** the page says that the running step keeps medium and that max applies from the next step, and offers "Restart step with this effort"

#### Scenario: Restart
- **WHEN** the member then chooses "Restart step with this effort"
- **THEN** the page still shows Fish working on the implement request, and shows neither the note nor the button

#### Scenario: Moved back
- **WHEN** the member moves the slider back to medium instead
- **THEN** the page shows neither the note nor the button

#### Scenario: No running step
- **WHEN** a member moves the slider of `add-tags`, whose request is waiting
- **THEN** the page shows neither the note nor the button

### Requirement: Effort in the new change dialog
The "New change" dialog (requirement "New change dialog") SHALL offer the effort slider, at Auto each time it opens, and SHALL create the change with the chosen effort. A validation error on the effort SHALL be shown next to the slider.

#### Scenario: With an effort
- **WHEN** a member creates `add-tags` in the dialog with the slider at high
- **THEN** the page of `add-tags` shows the slider at high

#### Scenario: Opened again
- **WHEN** the member then opens the dialog again
- **THEN** its slider is at Auto

### Requirement: Keyboard shortcut to post a comment
While the comment field of the task page or of the change page has keyboard focus, pressing Cmd+Enter or Ctrl+Enter SHALL post the comment as the "Post comment" button does, attached files included, on every platform. While that button is disabled, the shortcut SHALL do nothing. Enter alone SHALL still add a line break. The hint of the comment field SHALL name the shortcut. On the change page the shortcut SHALL post the comment only, and SHALL NOT ask for a step.

#### Scenario: Post with Ctrl+Enter on a task
- **WHEN** a member types "Looks good" into the comment field of a task and presses Ctrl+Enter
- **THEN** the comment "Looks good" is shown among the task's comments, and the comment field is empty

#### Scenario: Post with Cmd+Enter on a change
- **WHEN** a member types "No archived tasks." into the comment field of `export-csv`, which is in Proposed, and presses Cmd+Enter
- **THEN** the comment is shown in the thread, the comment field is empty, and no implement request was asked for

#### Scenario: Attached files go with the comment
- **WHEN** a member types "See the plan", attaches `plan.txt` and presses Ctrl+Enter
- **THEN** the comment is posted with `plan.txt` attached

#### Scenario: Empty comment field
- **WHEN** a member presses Ctrl+Enter in a comment field that holds only spaces
- **THEN** no comment is posted

#### Scenario: Enter alone
- **WHEN** a member types "First", presses Enter and types "Second"
- **THEN** the comment field holds two lines, and no comment is posted

#### Scenario: Pressed twice
- **WHEN** a member types "Looks good" and presses Ctrl+Enter twice before the first answer has come
- **THEN** one comment "Looks good" is posted

#### Scenario: Shortcut named in the hint
- **WHEN** a member opens a task
- **THEN** the hint under the comment field says that Ctrl+Enter or Cmd+Enter posts the comment

### Requirement: Keyboard shortcut to save an edited comment
While the text field of a comment that is being edited has keyboard focus, on the task page or on the change page, pressing Cmd+Enter or Ctrl+Enter SHALL save the comment as its "Save" button does. While the text is blank or a save is under way, the shortcut SHALL do nothing. Enter alone SHALL still add a line break.

#### Scenario: Save an edit with Ctrl+Enter
- **WHEN** a member edits their comment on a task, replaces its text with "Updated plan" and presses Ctrl+Enter
- **THEN** the comment shows "Updated plan", marked as edited, and is no longer being edited

#### Scenario: Save an edit with Cmd+Enter on a change
- **WHEN** a member edits their comment on `export-csv`, replaces its text with "No archived tasks, please." and presses Cmd+Enter
- **THEN** the thread shows the comment with the new text

#### Scenario: Blank edit
- **WHEN** a member edits their comment "See the plan", clears its text and presses Ctrl+Enter
- **THEN** the comment is still being edited, and it still reads "See the plan" once the member cancels
