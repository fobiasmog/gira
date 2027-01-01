# Design

## Context

See proposal.md for the motivation and the table of texts. What shapes the approach:

- `ChangesPage.vue` shows `tc("changes.total", change.task_counts.total)` in two places: the header of an open change, and the line of an archived one, where it follows "archived {date} · ".
- `task_counts` is `{ by_status: { "<column id>": n }, total }`. Its keys are strings in JSON, and a column with no tasks has no key.
- The server reports `phase: "done"` for a change in Implementing that has cards, all in the done column (`Change.reported_phase`). So a change reported as `implementing` has unfinished cards or none at all.
- The page already loads the board store before it shows anything, and uses `board.columns` with their `done` flag for the "Done" chips.
- The screen refreshes the changes by itself, so the count follows without extra work.

## Goals / Non-Goals

**Goals:**
- One place that decides which text a change gets, testable without a browser.

**Non-Goals:**
- Sharing texts with the change page ("{done} of {total} cards done") or the board summary.

## Decisions

### 1. A pure function in `composables/changes.ts` picks the text

`taskCountText(change, columns)` takes a change's `phase`, `archived_at` and `task_counts`, and the project's columns. It returns `{ key, count, done }`, or `null` when no count is shown. The rules, in order:

1. Archived: `null` with no tasks; `changes.allDone` when every task is done; otherwise `changes.someDone`. The phase is not looked at.
2. Idea or Exploring: `null`.
3. Done: `changes.allDone`.
4. Implementing with tasks: `changes.someDone`.
5. Otherwise (Proposed, or Implementing with no tasks): `changes.total`.

`done` sums `by_status` over the done columns, found with the existing `doneColumnIds` helper, reading a missing key as 0. The page renders both places from this function. Conditions in the template were the alternative; they would be written twice and only testable in a browser.

An open change in Done trusts the reported phase rather than comparing counts again, so the text always agrees with its group's heading.

### 2. Count in the client, not in the API

The alternative was a `done` number in `task_counts`. That would change the API document and the MCP output for something the client can already work out.

### 3. Two new plural strings

`changes.total` stays. The plural follows the total, which `tc` puts in `{count}`; `{done}` is passed as a parameter.

| Key | en | ru |
| --- | --- | --- |
| `changes.someDone` | one "{done}/{count} task done", other "{done}/{count} tasks done" | one "Выполнено {done}/{count} задачи", few, many and other "Выполнено {done}/{count} задач" |
| `changes.allDone` | one "{count} task done", other "{count} tasks done" | one "Выполнена {count} задача", few "Выполнено {count} задачи", many "Выполнено {count} задач", other "Выполнено {count} задачи" |

### 4. No empty element, no dangling separator

With no count, the `span` of an open change's header is not rendered, and the archived line ends after its date, without " · ".

"Show tasks" keeps depending on `hasTasks` only. It is pushed to the end of the line by its own `margin-inline-start: auto`, so it stays there without the count.

## Risks / Trade-offs

- [The columns are loaded once, so if someone changes the done column while the screen is open, the count is off until a reload] → Accepted: the "Done" chips in the same list already behave so.
- [System tests create changes in Idea by default and expect "tasks in total"] → tasks.md lists each place to update.
