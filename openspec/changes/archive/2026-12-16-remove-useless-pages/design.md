# Design

## Context

See proposal.md for what goes and why. What shapes the work:

- **Sections.** `router/sections.ts` lists a project's sections and, under `also`, the routes shown inside each. The menu, its active mark and the breadcrumb all read it. Boards and task pages are inside the section "board" today.
- **The board of other tasks has two uses.** It is the "Other tasks" tab, and it is also what `ChangesPage`, `ChangePage` and `TaskPage` load (`OTHER_TAB`) to get the project's columns, members and labels. The default tab loads it first too, because its response lists the open changes to choose from.
- **The board store can hold that board while a board page opens.** Coming from a change's page, `board.projectId` is already the project and `board.change` is `null`. `BoardPage` shows the store's board as soon as a load ends, also when it failed. Today that would show "Other tasks".
- **The API returns archived tasks** from `GET /projects/:id/tasks/:ref`. `TaskPage` redirects them to the page that is removed here.
- **Most board system tests have no change**: they open `/board` in a project without open changes and work on "Other tasks".

## Goals / Non-Goals

**Goals:**
- No link or address in the app that leads to the board of other tasks, to an archived task or to feedback.
- Old addresses end on a useful screen, or on the not-found screen where nothing is left to show.

**Non-Goals:**
- Changing the API or the MCP tools, other than removing `POST /api/feedback`.
- Changing how the board itself works, or the model of tasks in no change.
- A way to restore archived tasks, or to find tasks in no change.

## Decisions

1. **Boards and tasks move into the section Changes.** "board" and "archive" leave `projectSections`, and "changes" lists the board routes and "task" under `also`. The menu, the active mark and the breadcrumb follow without further code. On a board the breadcrumb ends with "Changes" as plain text, as it does on a change's page today; the project's name before it links to the Changes screen.
   - Alternative: add the change's name to the breadcrumb on boards and change pages. Useful, but not asked for.

2. **The router redirects what it can decide alone, the board page the rest.** `/projects/:pid`, `/board/other` and `/list/other` become redirects to "changes". Whether a project has an open change is known only from the board's response, so `BoardPage` goes to "changes" with `router.replace` when the board it loaded has no change. When the address named a change, it shows the existing message `board.tabs.missing` as a toast, since the page that showed it is gone.
   - Alternative: a message on the empty board page with a link to Changes. It keeps a page that has nothing to show.

3. **The board page acts only on its own load.** `board.load` resolves to whether its answer was taken: not when it failed, and not when a later load overtook it. Only then does `BoardPage` look at `board.change` and redirect. It shows a board only when `board.change` is set. Without this, a failed or overtaken request would redirect, or show the tasks in no change, because of what another page had left in the store.

4. **The store keeps loading the board of other tasks for the other pages.** `OTHER_TAB` stays as what they load, and `boardLocation` no longer accepts it, so the type checker finds every link to it.
   - Alternative: a new endpoint for a project's columns, members and labels. Cleaner, but it adds to the API for a change that only removes screens.

5. **An archived task shows the not-found screen from the client.** `TaskPage` sets `ui.notFound`, as `ProjectSettingsPage` does for members who are not the owner. The API goes on returning archived tasks, which agents may read.
   - Alternative: let the API answer 404. That would change the API for agents.

6. **"Archive task" shows when the task's change is among the open changes.** `TaskPage` loads them already for the change field, and a subtask carries its card's change, so no request is added. After archiving, the page goes to `boardLocation` of the task's change. If that change was archived in the meantime, the board's own rules apply (decision 2 and "Board change tabs"). The server's rule is unchanged: the API archives any task.

7. **"No change" is listed only for a task that is in no change.** `ChoiceMenu` takes the label of the current value from its choices, so a task in no change still needs the entry to show its value. `TaskDetails` does the same for a task whose change is archived.

8. **The move menu is not rendered without a target.** On the Changes screen it lists other open changes only, so with one open change there is nothing to list. `changes.moveTask` takes a change's id and no longer `null`.

9. **Feedback is deleted as a whole**, the required secret included: production must not refuse to start over a value nothing reads. `rate_limit_per_user` stays, as five other controllers use it. `test/initializers/sentry_test.rb` and `api/client.test.ts` use the feedback path only as an example and get another one.

10. **System tests get a change instead of the default board.** `board_test`, `board_drag_test`, `board_keyboard_test`, `board_list_test` and the board cases of `agents_test` and `content_security_policy_test` create an open change, put their tasks in it, and open its board. What they check stays the same.

## Risks / Trade-offs

- [Tasks in no change are hard to find in the app: unassigned ones have no link at all] → Accepted in the thread. They keep their address, agents see them through the API, and TEST has none. Agents can still create them.
- [A card or subtask archived by mistake cannot be restored in the app] → The dialog says so. The data stays, and the API still returns it.
- [An email from the feedback form still queued while deploying fails, since its mailer is gone] → Such emails are queued for seconds. Look for failed jobs in `/admin/jobs` after deploying.
- [People with the app open during the deploy still see "Write to us"] → Sending fails with an error until they reload.

## Migration Plan

1. Deploy. There is no database migration.
2. Check `/admin/jobs` for failed feedback emails.
3. Delete `feedback.operators_email` from the production credentials only when a rollback is no longer expected: the previous version refuses to start without it.

Rollback: deploy the previous version. No data has changed.
