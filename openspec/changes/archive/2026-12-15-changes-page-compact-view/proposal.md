## Why

Each open change on the changes screen takes at least three lines and starts with its whole task list open, so a project with a dozen changes needs a lot of scrolling to see what is going on. People want to scan the changes first and look into one change's tasks when they need to.

## What Changes

- **An open change is one line.** Its header shows its name, the "Waiting for you" dot, "6 tasks in total" next to the name, and "Show tasks" at the right. On a narrow screen the line wraps.

  ```
  add-labels  ●  6 tasks in total                         Show tasks
  ```
- **"Show tasks" replaces the arrow to the left of the name.** It lists the change's tasks below the line and then reads "Hide tasks". A change with no tasks has no "Show tasks".
- **Tasks are hidden when the screen loads.** Today the tasks of every open change are shown.
- **"Board" and "Archive only" are removed from this screen.** A change's page, one click away through its name, keeps both: "Open board" and "Archive only".
- **The counts per column ("To Do 3 · Work 1 · Done 2") and the phase label are removed from open changes.** The expanded list shows each task's column, and the heading of the group shows the phase.
- **Archived changes get the same "Show tasks".** They keep their phase label and their date, as no heading shows these.

The idea asks for the one line, "Show tasks" and the removed buttons. The other points (tasks hidden at first, no arrow, no counts per column, no phase label, archived changes too) are the answers suggested in the change's thread. Nobody has confirmed them there, so please check them in this review.

Not included:
- the phase groups and their order, the list of tasks itself with its move menu, and "New change";
- the change's page, the board and its tabs;
- remembering whose tasks were shown across visits;
- the API and the MCP server: the change list keeps its counts per column.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-client`:
  - "Changes screen": the header of a change no longer shows its phase, its counts per column and its actions.
  - Two new requirements: "Compact change headers" (one line, and what it leaves out) and "Showing a change's tasks on the changes screen".
  - "Archiving a change" and "Board change summary": changes are archived from their page only.
  - "Changes grouped by phase" and "Collapsible phase groups": one scenario each starts from today's behaviour (archiving on this screen, sections that start open) and is updated. Their rules stay.
  - "Changes screen kept up to date": its rule stays. Two scenarios no longer speak of counts per column and of a section closed by hand, and a new one covers a change that gets its first tasks.

## Impact

- Web client: `app/frontend/pages/ChangesPage.vue`, strings in `app/frontend/i18n/en.ts` and `ru.ts`, and code that only this screen used: `archive` in `app/frontend/stores/changes.ts` and `countsProgress` in `app/frontend/composables/changes.ts`.
- Fewer requests: the screen loads a change's tasks when they are shown, not for every open change at once, and its refresh every 10 seconds only follows the lists that were shown.
- Tests: `test/system/changes_test.rb`, `board_list_test.rb` and `accessibility_test.rb`, and `app/frontend/composables/changes.test.ts`.
- `spinner-on-changes-page-for-active-specs` was merged first, and this change is rebased on it. Its spinner stays, between the name and the waiting dot, and so does its refresh of the screen.
