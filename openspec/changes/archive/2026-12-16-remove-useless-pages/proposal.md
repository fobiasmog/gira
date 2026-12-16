# Proposal

## Why

Work in Goalner is done in changes, but the app still offers screens from before that: a board that is opened on its own, a board of tasks in no change, a list of archived tasks, and a "Write to us" form. They are no longer needed, and they stand in the way of the screens that are.

## What Changes

**Opening a project**
- The project switcher, the project list, the dashboard, a new project, an accepted invitation, the project's name in the breadcrumb and `/app/projects/<id>` open the project's Changes screen instead of its board. The dashboard's link reads "Open project".

**Board**
- The menu offers no Board. A board is opened from its change's page. While a board or a task is open, the menu and the breadcrumb show Changes as the section.
- The board has tabs for open changes only: the "Other tasks" tab is gone. A board address in a project without an open change, and the old addresses of "Other tasks", lead to the Changes screen.
- A task can be moved to another open change, but no longer out of its change: "Other tasks" leaves the move menu on the Changes screen, and "No change" leaves the change field of a task in a change.

**Archived tasks**
- The archive list (`/app/projects/<id>/archive`), its menu entry and the read-only page of an archived task are removed. The address of an archived task shows the not-found screen.
- "Archive task" stays, so that people can remove a card or subtask added by mistake. It is offered on tasks of open changes only, says that the task can then no longer be opened or restored in the app, and returns to the board of the task's change.

**"Write to us"**
- **BREAKING**: the menu button, the dialog, `POST /api/feedback` and the email to the operators are removed. Production no longer needs the `feedback.operators_email` credential.

Not included:
- The API and the MCP tools, apart from `POST /api/feedback`, which tokens could never use: agents can still create tasks in no change, take tasks out of a change, read the board of other tasks, and list, open and archive tasks.
- Data: no task is changed or deleted. Tasks in no change open by their own address, and from the dashboard while they are open and assigned.
- Archived changes: they stay listed on the Changes screen, and their tasks can still be opened from there.
- The board's layouts, columns and drag and drop.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-client`: where a project opens, the project's sections, the board's tabs and addresses, moving tasks between changes, archiving a task, and no screens for archived tasks or feedback.
- `feedback`: both requirements are removed, and the capability with them.
- `project-board`: the board of other tasks is something clients request from the API, no longer a board members open.
- `tasks`: archived tasks are listed and read through the API only.
- `markdown-content`: archived tasks are no longer among the places that display Markdown. "Read-only Markdown views" is replaced by "Markdown shown without editing", which covers the places that stay.
- `api-tokens`: sending feedback is no longer among the requests refused to tokens.

## Impact

- **Web client**: the router and its sections, `AppShell`, `SideNav`, `BoardPage`, `ChangeTabs`, `ChangesPage`, `TaskPage`, `TaskDetails`, `TaskRow`, `ProjectsPage`, `ProjectNewPage`, `DashboardPage`, and the texts in both languages. `ArchivePage`, `ArchivedTaskPage`, `FeedbackDialog` and the archive store are deleted.
- **Server**: the feedback controller, model, mailer, view and route are deleted, and `feedback.operators_email` leaves the required secrets and `config/credentials.example.yml`. No migration.
- **Operators**: the credential can be deleted once a rollback is no longer expected.
- **Tests**: most system tests that open a board use one without a change and move to the board of a change.
- **Docs**: the README's parts on changes and on the endpoints closed to tokens.
