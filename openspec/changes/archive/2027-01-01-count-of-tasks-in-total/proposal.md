# Proposal

## Why

Every change on the Changes screen says "x tasks in total", whatever its phase. That says nothing useful before there is a proposal, and it hides how far the work has come once an agent is implementing. The text should say what matters in each phase.

## What Changes

The task count in a change's header on the Changes screen follows the change's phase:

| Change | Text |
| --- | --- |
| Idea, Exploring | no count |
| Proposed | "10 tasks in total", as now |
| Implementing | "5/10 tasks done" |
| Done | "10 tasks done", "1 task done" for one |
| Archived, every task done | "10 tasks done" |
| Archived, some tasks not done | "5/10 tasks done", whatever its phase was |
| Archived, no tasks | no count |

- "Show tasks" stays on every change that has tasks, also in Idea and Exploring, where tasks may have been added by hand.
- A change in Implementing with no tasks keeps "0 tasks in total", since "0/0 tasks done" reads badly. This is an assumption: the thread does not mention the case.
- "Tasks" still means the change's cards (root tasks that are not archived), not their subtasks.
- The texts exist in English and Russian.

Not changing: the change page, the board's summary, the API and the MCP server.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `web-client`: the task count of a change on the changes screen depends on its phase, and for archived changes on whether every task is done.

## Impact

- **Frontend**: `pages/ChangesPage.vue`, `composables/changes.ts`, and the strings in `i18n/en.ts` and `i18n/ru.ts`.
- **Tests**: unit tests in `composables/changes.test.ts`; existing system tests in `test/system/changes_test.rb` and `test/system/accessibility_test.rb` that expect "tasks in total" on changes in Idea or archived.
- **Backend, database, API, dependencies**: none. The change list already sends `phase` and `task_counts` (`by_status`, `total`).
