# Tasks

System tests need a test build of the client first: `pnpm exec vite build --mode test`. "The client checks" below are `pnpm typecheck`, `pnpm policy` and `pnpm test`.

## 1. "Write to us" <!-- goalner:TEST-127 -->

- [x] 1.1 Remove feedback from the server (design decision 9): the route, `Api::FeedbacksController`, `Feedback`, `FeedbackMailer`, its view and its preview, with `test/controllers/api/feedbacks_controller_test.rb`. Use another path as the example in `test/initializers/sentry_test.rb`. Verify that `bin/rails test` passes and `bin/rails routes -g feedback` lists nothing. <!-- goalner:TEST-128 -->
- [x] 1.2 Remove `feedback.operators_email` from `config/initializers/required_secrets.rb` and `config/credentials.example.yml`, and from the complete credentials in `test/initializers/required_secrets_test.rb`. Verify that this test passes without the key. <!-- goalner:TEST-129 -->
- [x] 1.3 Remove the form from the client: `FeedbackDialog.vue`, its two buttons and its state in `AppShell.vue`, `accountApi.sendFeedback`, and the texts `navigation.feedback` and `feedback` in both languages; use another path as the example in `api/client.test.ts`. Remove "send feedback" from `dashboard_test.rb`, and the dialog from the narrow-screen test in `accessibility_test.rb`, which keeps checking the menu. Verify that the client checks and both system tests pass. <!-- goalner:TEST-130 -->
- [x] 1.4 Remove feedback from the list of endpoints closed to tokens in `README.md`. Verify that `grep -rniE "feedback|write to us"` over `app`, `config`, `test` and `README.md` finds only Sentry's Feedback integration in `app/frontend/sentry/index.ts`. <!-- goalner:TEST-131 -->

## 2. Opening a project, and its sections <!-- goalner:TEST-132 -->

- [x] 2.1 In `router/sections.ts`, remove the section "board" and list the board routes and "task" under "changes" (design decision 1); in `router/routes.ts`, redirect `/projects/:pid` to "changes". Remove the text `navigation.board`. Verify with `routes.test.ts`, updated for the sections, for the section of each board route and of "task", and for the redirect, and with the client checks. <!-- goalner:TEST-133 -->
- [x] 2.2 Link to "changes" instead of "board" in `SideNav.vue` (project switcher), `AppShell.vue` (the project's name in the breadcrumb), `ProjectsPage.vue`, `ProjectNewPage.vue` and `DashboardPage.vue`, whose link reads "Open project" ("Открыть проект"; `dashboard.openBoard` becomes `dashboard.openProject`). Verify with system tests for the scenarios of "Opening a project", "Project sections" and "Project switcher": update `app_shell_test.rb`, `projects_test.rb`, `dashboard_test.rb` and `invitations_test.rb`, add choosing a project in the project list, and let `markdown_test.rb` leave the page through "Changes". <!-- goalner:TEST-134 -->
- [x] 2.3 Update "Changes" in `README.md`: a project opens on its Changes screen, and a board is opened with "Open board" on its change's page. Verify by following the text in the running app. <!-- goalner:TEST-135 -->

## 3. Boards of open changes only <!-- goalner:TEST-136 -->

- [x] 3.1 Let the system tests that use the board of other tasks work on the board of a change (design decision 10): `board_test.rb`, `board_drag_test.rb`, `board_keyboard_test.rb`, `board_list_test.rb`, and the board cases of `agents_test.rb`, `content_security_policy_test.rb`, `app_shell_test.rb`, `projects_test.rb` and `accessibility_test.rb`. Verify that they pass before 3.2 changes the client. <!-- goalner:TEST-137 -->
- [x] 3.2 Remove the tab "Other tasks" from `ChangeTabs.vue` with its text, redirect `/board/other` and `/list/other` to "changes", and let `boardLocation` accept only the default tab and a change (design decisions 2 and 4). Drop `/board/other` from the screens in `accessibility_test.rb`. Verify with `routes.test.ts` (both redirects, and a change named `other` keeps its address) and the client checks. <!-- goalner:TEST-138 -->
- [x] 3.3 Let `board.load` resolve to whether its answer was taken, and let `BoardPage.vue` replace the address with "changes" when the loaded board has no change, with the toast when the address named one, and show a board only when it has a change (design decisions 2 and 3). Verify with system tests in `changes_test.rb` for the scenarios of "Board change tabs", "Board change summary" and "Board addresses without a board", going back in the history included, and for a board request that fails after coming from a change's page: an error is shown, with no redirect and no board of other tasks. <!-- goalner:TEST-139 -->
- [x] 3.4 Remove the **Other tasks** tab from "Changes" in `README.md`, and say that tasks in no change are reached through the API. Verify that `grep -n "Other tasks" README.md` finds nothing. <!-- goalner:TEST-140 -->

## 4. Tasks stay in a change <!-- goalner:TEST-141 -->

- [x] 4.1 In `ChangesPage.vue`, remove "Other tasks" from the move menu and render the menu only when another change is open; the changes store's `moveTask` takes a change's id (design decision 8). Remove the texts `changes.toOther` and `changes.movedToOther`. Verify with system tests for "Moving tasks on the changes screen", "Changes screen" and the last task moved away to another change, in `changes_test.rb` and `board_list_test.rb`, and the client checks. <!-- goalner:TEST-142 -->
- [x] 4.2 In `TaskDetails.vue`, list "No change" only for a task in no change (design decision 7). Verify with system tests in `task_page_test.rb` for both scenarios of "Change of a task on its page". <!-- goalner:TEST-143 -->

## 5. Archived tasks <!-- goalner:TEST-144 -->

- [x] 5.1 In `TaskPage.vue`, offer "Archive task" only when the task's change is open, and go to the board of that change after archiving (design decision 6). Change the texts in both languages: `task.archiveConfirm` says that the task leaves the board and can then no longer be opened or restored in the app, and `task.archived` reads "{key} was archived". Verify with system tests in `task_page_test.rb` for the four scenarios of "Archiving a task". <!-- goalner:TEST-145 -->
- [x] 5.2 Remove `ArchivePage.vue`, `ArchivedTaskPage.vue`, the archive store, their routes, the section "archive", the property `archived` of `TaskRow.vue`, `tasksApi.list` with `TaskView`, and the texts `navigation.archive` and `archive`. Show the not-found screen for an archived task in `TaskPage.vue` (design decision 5), and correct the comment on `Task#archive!`. Verify with `routes.test.ts`, the client checks, and `archive_test.rb`, rewritten for the two scenarios of "No screens for archived tasks"; drop both screens from `accessibility_test.rb`. The tests of archived tasks in `tasks_controller_test.rb` pass unchanged, since the API stays as it is. <!-- goalner:TEST-146 -->
- [x] 5.3 Name "Markdown shown without editing" instead of "Read-only Markdown views" in the comment of `change_page_test.rb`. Verify that `grep -rn "Read-only Markdown views" app test` finds nothing. <!-- goalner:TEST-147 -->

## 6. Everything together <!-- goalner:TEST-148 -->

- [x] 6.1 Run `bin/rubocop`, `bin/brakeman`, `bin/rails test`, the client checks and, after a test build, `bin/rails test:system`. Verify that all pass. <!-- goalner:TEST-149 -->
- [x] 6.2 In the running app, in both languages, on a wide and on a narrow screen: open a project in each way, open a board from a change's page, archive a subtask, and open the old addresses (`/board/other`, `/archive`, an archived task). Verify that each ends where the specs say, and that no menu, text or icon of the removed screens is left. <!-- goalner:TEST-150 -->

## Workflow follow-up

- Archive the change after the review is done. The capability `feedback` has no requirement left then, so archiving deletes `openspec/specs/feedback` (`retire_capabilities` in `.openspec.yaml`).
