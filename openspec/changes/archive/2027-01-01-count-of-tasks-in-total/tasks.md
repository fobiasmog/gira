# Tasks

## 1. Task count by phase on the changes screen <!-- goalner:TEST-381 -->

- [x] 1.1 Add the plural strings `changes.someDone` and `changes.allDone` to `app/frontend/i18n/en.ts` and `ru.ts` with the texts of design.md, decision 3. Verify with `pnpm test` (both languages have the same keys) and `pnpm typecheck` <!-- goalner:TEST-382 -->
- [x] 1.2 Add `taskCountText(change, columns)` to `app/frontend/composables/changes.ts` by the rules of design.md, decision 1. Verify in `composables/changes.test.ts`: each of the five phases, Implementing with no tasks, a done column with no key in `by_status`, and archived changes with every, some and no tasks done and with no tasks, including one archived in Exploring with tasks <!-- goalner:TEST-383 -->
- [x] 1.3 Use it in both places of `app/frontend/pages/ChangesPage.vue`, leaving out the `span`, and the " · " of an archived change, when there is no count; "Show tasks" stays as it is. Update the page's comment that cites the spec. In `test/system/changes_test.rb`, update the tests that expect "tasks in total": the field-less screen, the archived change with one of two tasks done ("1/2 tasks done"), the changes without tasks, the last task moved away, the finished card ("1/2 tasks done"), the first tasks added by an import (no count before it) and the one-line header (put `add-labels` in Proposed). In `test/system/accessibility_test.rb`, put the change in a phase that shows the awaited "1 task in total", or wait for another text. Verify that both files pass <!-- goalner:TEST-384 -->
- [x] 1.4 Add system tests to `test/system/changes_test.rb` for the scenarios of "Task count of an open change" and "Task count of an archived change" that 1.3 leaves uncovered: no count but "Show tasks" in Idea and Exploring, "1/2 tasks done" turning into "2 tasks done" without reloading when the last card is finished, and an archived change with every task done. Verify that they pass <!-- goalner:TEST-385 -->

## 2. Integration <!-- goalner:TEST-386 -->

- [x] 2.1 Run the whole suite (`bin/rails test`, `bin/rails test:system`, `pnpm test`, `pnpm typecheck`, `pnpm policy`) and verify that all of it passes <!-- goalner:TEST-387 -->
