# Tasks

## 1. Shortcut in the comment field <!-- goalner:TEST-410 -->

- [x] 1.1 Add `app/frontend/composables/submitShortcut.ts` with `isSubmitShortcut` and `submitOnShortcut` as in design.md, and `submitShortcut.test.ts` covering Ctrl+Enter, Cmd+Enter, Enter alone, Shift and Alt combinations, other keys, `isComposing` and `repeat`, and that `submitOnShortcut` prevents the default and calls `requestSubmit()` of the field's form once for the shortcut and not at all otherwise; verify with `pnpm test` <!-- goalner:TEST-411 -->
- [x] 1.2 In `app/frontend/components/task/CommentForm.vue`, put `@keydown="submitOnShortcut"` on the `AppTextarea`, make `submit()` return early while `busy`, and add `aria-keyshortcuts="Control+Enter Meta+Enter"` to the "Post comment" button; verify with `pnpm typecheck` <!-- goalner:TEST-412 -->
- [x] 1.3 Add `task.commentShortcut` to `app/frontend/i18n/en.ts` and `ru.ts` (texts in design.md) and show it after `task.commentHint` in the field's hint; verify with `pnpm test` (`i18n.test.ts`) and `pnpm policy` <!-- goalner:TEST-413 -->
- [x] 1.4 In `test/system/task_page_test.rb`, add tests: Ctrl+Enter posts the typed comment with an attached file and empties the field; Ctrl+Enter sent twice at once posts one comment; Ctrl+Enter in a field of spaces posts nothing; Enter alone adds a line and posts nothing; the hint names the shortcut. Verify with `pnpm exec vite build --mode test` and then `bin/rails test test/system/task_page_test.rb` <!-- goalner:TEST-414 -->
- [x] 1.5 In `test/system/change_page_test.rb`, add a test: Cmd+Enter (`[:meta, :enter]`) in the comment field of a Proposed change posts the comment to the thread, empties the field and creates no implement request. Verify with `bin/rails test test/system/change_page_test.rb`, on the build of 1.4 <!-- goalner:TEST-415 -->

## 2. Shortcut in the edit form of a comment <!-- goalner:TEST-418 -->

- [x] 2.1 In `app/frontend/components/task/CommentItem.vue`, put `@keydown="submitOnShortcut"` on the `AppTextarea` of the edit form, make `submit()` return early while `busy`, and add `aria-keyshortcuts="Control+Enter Meta+Enter"` to its "Save" button; verify with `pnpm typecheck` <!-- goalner:TEST-419 -->
- [x] 2.2 In `test/system/task_page_test.rb`, add tests: Ctrl+Enter in the edit form saves the new text, shows it and closes the form; Ctrl+Enter with the text cleared saves nothing and leaves the form open, and the comment keeps its text after "Cancel". In `test/system/change_page_test.rb`, add a test: Cmd+Enter saves the member's edited comment in the thread. Verify with `pnpm exec vite build --mode test` and then `bin/rails test test/system/task_page_test.rb test/system/change_page_test.rb` <!-- goalner:TEST-420 -->

## 3. Checks <!-- goalner:TEST-416 -->

- [x] 3.1 Run `pnpm typecheck`, `pnpm test`, `pnpm policy`, `bin/rubocop`, `bin/rails test`, and, after `pnpm exec vite build --mode test`, `bin/rails test:system`; verify all pass <!-- goalner:TEST-417 -->
