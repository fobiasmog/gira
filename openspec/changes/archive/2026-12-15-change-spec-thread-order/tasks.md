## 1. Thread order <!-- goalner:TEST-57 -->

- [x] 1.1 Give `threadEntries` in `app/frontend/composables/changes.ts` an order argument, `"oldest"` by default, that reverses the sorted list for `"newest"` (design decision 2). Add tests in `changes.test.ts`: the same comments and history lines in both orders, and a history line and a comment of the same moment, which swap places with newest first. Verify that `npm test` passes. <!-- goalner:TEST-58 -->
- [x] 1.2 Add `threadOrder` and `setThreadOrder` to `app/frontend/stores/ui.ts`, stored under `goalner.threadOrder` with `readStored` and `writeStored`. Any stored value other than `"newest"` reads as `"oldest"` (design decision 1). Verify that `npm run typecheck` passes. <!-- goalner:TEST-59 -->
- [x] 1.3 In `app/frontend/pages/ChangePage.vue`, add the "Oldest first" / "Newest first" switch to the Thread heading row: a `.segmented` `role="group"` labelled "Thread order", with `aria-pressed` buttons (design decision 3). Render the comment form and the list as keyed blocks, form first with newest first (design decision 4), and pass the order to `threadEntries`. Add the labels to `i18n/en.ts` and `i18n/ru.ts` (design decision 6). In `test/system/change_page_test.rb`, add tests for the scenarios of "Thread order": newest first, back to oldest first, reply with newest first, and an archived change newest first. Also check that a file attached in the comment field is still attached after switching the order. Verify that these tests pass, and that "history in the thread" and "answer in the thread" still pass unchanged with the default order. <!-- goalner:TEST-60 -->
- [x] 1.4 Add system tests for "Remembered thread order": first visit, with "Oldest first" chosen and the field below the thread; the choice remembered after a reload and on another change's page; and storage unavailable. For the last one, block `localStorage` with `Page.addScriptToEvaluateOnNewDocument` before visiting, and remove the script in an `ensure` so later tests are not affected. Verify that they pass, and that `npm run typecheck` and `npm run policy` pass. <!-- goalner:TEST-61 -->

## 2. Jump to newest <!-- goalner:TEST-62 -->

- [x] 2.1 Add "Jump to newest" to the Thread heading row of `ChangePage.vue`. It is a `button button--text`, shown only while the thread is oldest first and has entries. It scrolls the newest entry to the top of the window and focuses it: the entry gets `tabindex="-1"` and an id, which fall through to `CommentItem`'s `<li>` (design decision 5). Add its label in both languages. Add system tests for the scenarios of "Jump to newest". On a thread longer than the window, the newest comment is in view and is `document.activeElement`, and the comment field is in view and not focused. The link is not offered with newest first, and not on a change with no comments and no history lines. Verify that they pass. <!-- goalner:TEST-63 -->

## 3. Checks <!-- goalner:TEST-64 -->

- [x] 3.1 Run the whole suite: `bin/rails test`, `bin/rails test:system`, `npm test`, `npm run typecheck` and `npm run policy`. Verify that all pass. Then check the page by hand in a browser at a narrow width: the heading row wraps without overlapping, and the switch and the link can be reached and used with the keyboard. <!-- goalner:TEST-65 -->

## Workflow follow-up

- Archive the change after review; `openspec archive change-spec-thread-order --yes`, then `openspec validate --specs --strict`.
