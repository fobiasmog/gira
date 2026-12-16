# Tasks

## 1. Dialogs of the change page <!-- goalner:TEST-86 -->

- [x] 1.1 Add the system tests for the spec's four scenarios to `test/system/change_page_test.rb` (design decision 3): extend "archive from the page" with no open dialog once the archived notice is shown; add cancelling, after which no dialog is open and the change is not archived; and add going back with `history.go(-2)` to another change while the archive dialog is open, and while the restart confirmation is open, after which no dialog is open and both changes, their ideas included, are unchanged. Verify that, on the current `ChangePage.vue` built with `pnpm exec vite build --mode test`, the archive test and both history tests fail because a dialog is open, and the cancel test passes. <!-- goalner:TEST-87 -->
- [x] 1.2 In `app/frontend/pages/ChangePage.vue`, declare `archiving` and `confirmingRestart` with the refs above the watcher on `[projectId, changeRef]`, and set both to false in it (design decision 1). Verify that, after a new test build, the tests of 1.1 and the rest of `change_page_test.rb` pass, and that `pnpm typecheck`, `pnpm policy` and `pnpm test` pass. <!-- goalner:TEST-88 -->
- [x] 1.3 In `test/system/changes_test.rb`, "archiving a group's last change removes its heading…", go to the changes screen through the navigation instead of by its address, and remove the comment about the dialog that comes back. Verify that `changes_test.rb` passes. <!-- goalner:TEST-89 -->

## 2. Page opened by the change's id <!-- goalner:TEST-113 -->

- [x] 2.1 Add a system test for the spec's "Change page after archiving" to `test/system/change_page_test.rb`: open a change in Idea with an open explore request by its id, start editing its idea, and archive it. The page shows the archived notice at the same address, the saved idea with no field to edit it, a thread line saying that the member cancelled the request, and no "Archive only" action, comment field, "Cancel request" or open dialog. Verify that it fails on the current `ChangePage.vue` because the archived notice is missing. <!-- goalner:TEST-114 -->
- [x] 2.2 In `app/frontend/pages/ChangePage.vue`, name the callback of the watcher on `[projectId, changeRef]` `load`, and call it from `archive()` when the page was opened by the change's id (design decision 4). Verify that, after a new test build, the test of 2.1 and the whole suite pass, and that `pnpm typecheck`, `pnpm policy` and `pnpm test` pass. <!-- goalner:TEST-115 -->

## Workflow follow-up

- Archive the change after the review is done; `openspec validate --specs --strict` passes after archiving.
