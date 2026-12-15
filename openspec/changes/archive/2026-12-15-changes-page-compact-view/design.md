## Context

`app/frontend/pages/ChangesPage.vue` renders each open change as an `<li class="change panel">`. Its `<header>` has a row (the arrow button, the name in an `<h3>`, `PhasePill`, `WaitingMarker`, the "Board" link, the "Archive only" button), then a line with the total, then a line with the counts per column. Below it, `.change__body` holds the task list. Archived changes are rendered by a second, shorter template in a `<details>`: one row with the arrow, the name, the phase and the date with the total, then the task list.

The open or closed state is `toggled`, a `Map` by change id of what the viewer changed, over a default: open changes open, archived ones closed. Tasks load through `store.loadTasks` when a section is open. For open changes, a watcher on `loaded` and `open` does this on load and after every reload of the store. For archived changes, only `toggle` does.

`Change.task_counts` and the change's task list both cover its root tasks that are not archived, so `task_counts.total` says whether the list has anything in it.

## Goals / Non-Goals

**Goals:**
- Meet the spec in the page alone, with no new request, store state or API field.
- Leave no code behind that only the removed parts used.

**Non-Goals:**
- Sharing one template between open and archived changes. They differ in their markers, their chips, their move menu and their date.
- Changing the change list in the API. `by_status` is in `docs/openapi.yaml` and the MCP tools, and is used to report the Done phase.

## Decisions

1. **"Show tasks" is a button, styled as text.** It expands something on the page and leads nowhere, so it is a `<button class="button button--text">` with `aria-expanded` and `aria-controls`, as the arrow is today, in place of the arrow. It sits last in the row and is pushed to the end with `margin-inline-start: auto`, with `--target-size: 32px` as on the "Move" button.
   - Its text changes between "Show tasks" and "Hide tasks". Its `aria-label` is "Show tasks of add-labels" or "Hide tasks of add-labels": a screen reader can tell the buttons apart, and the name still starts with the visible text, which voice control needs.
   - New strings `showTasks`, `hideTasks`, `showTasksOf` and `hideTasksOf` in `en.ts` and `ru.ts` replace `tasksOf`.
   - Alternative: a real link with the open change in the address. Rejected: nobody asked to share or reload that state, and the spec hides the tasks on every load.

2. **`toggled` becomes `shown`, a `Set` of change ids.** Every change now starts closed, so there is no default to override, and the state takes the same form as `collapsed`. It is cleared with it when the project changes. A change's tasks are shown when its id is in `shown` and `task_counts.total` is above 0. The second condition removes the button and the list together when the last task is moved away.
   - If a task is moved into that change later, its list shows again, as the viewer had left it.

3. **The watcher that loads the tasks of open sections goes away.** Tasks load in `toggle`, the only way to show them now. `store.load` already loads the lists shown before again, so counts and lists agree after a task is moved, and `store.refresh` does the same for a shown list whose counts changed elsewhere. If a load fails, the toast says so, and hiding and showing the tasks tries again.

4. **"No tasks in this change yet." stays for one case.** The total is from the last load or refresh. If someone else moves the only task away before the viewer shows the list, the list comes back empty, and an empty space would look broken.

5. **The header is one wrapping row.** It holds the name, `WorkingMarker`, `WaitingMarker`, the total and the button. The two markers never show together. It keeps `.row--wrap`, so at phone width the total and the button move to a second line, and a long name breaks anywhere (`overflow-wrap`, as today). `.change` gets less vertical padding (`--space-2` instead of `--space-4`), and the row gets the button's height as its minimum, so that changes with and without a button are equally high. The size of the name stays.
   - Archived changes keep `PhasePill` and the date, and their row gets the same button.

6. **Archiving is removed from the page, and code that only it used is deleted.** This is `ArchiveChangeDialog` and its state in `ChangesPage.vue`, `archive` in `stores/changes.ts`, `countsProgress` with its unit test in `composables/changes.ts`, and the string `archiveChange`. The dialog, `unfinished` and `board.archiveChange` stay: the change's page uses them. The comment in `ChangeSummary.vue` that names this screen is corrected.
   - The screen's introduction says "Archive a change when its work is done." It becomes "Archive a change from its page when its work is done.", as the button is no longer in sight.

7. **Tests.** Most tests of this screen read a task without opening anything, so they first need to show the tasks. These are in `changes_test.rb`, plus "the changes screen's move button…" in `board_list_test.rb` and the marker "Accessible task" for `/changes` in `accessibility_test.rb`. The tests that archive from this screen go to the change's page for it. "One line" is checked by comparing the vertical centres of the name, the total and the button at the tests' 1400 px, and "Phone width" at an emulated 375 px, as for the change's page. Of the tests of the screen's refresh, "Change moves to another group" now shows the tasks first, "Card finished" looks at the list alone, and "First tasks added" is new.

## Risks / Trade-offs

- [Reaching a board or archiving takes one more click] → Asked for in the idea. The name leads to the page that has both, and the board's own tabs list every open change.
- [On the change's page, the "Archive only" dialog comes back once after it is confirmed, and that page is now the only place to archive from] → The change is archived all the same, and closing the dialog again ends it. The bug is on `main` too and has its own change, `double-archive-dialog`, so it is not fixed here.
- [Progress is no longer visible on this screen: "6 tasks in total" does not say how many are done] → The phase groups tell implementing changes from done ones, and the board summary shows "1 of 4 done". If people miss it, "2 of 6 done" in place of the total would fit on the same line.
