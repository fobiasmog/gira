## 1. Toast layout <!-- goalner:TEST-1 -->

- [x] 1.1 Add the system tests for the toast layout in `test/system/ui_components_test.rb` (design decision 4). One toast: it sits at the bottom-right corner, and the region's top edge is at the toast's top edge. Then, with the region made taller than the window through its inline style, the toast keeps its height and bottom edge, and `document.elementFromPoint` above the toast inside the region does not hit the region. Two toasts ("Show toast", then "Show error"): the error is at the bottom, and each is as tall as one toast. Verify that the taller-region test fails on the current `AppToast.vue`, with the toast stretched to the window's height. <!-- goalner:TEST-2 -->
- [x] 1.2 Give `.toasts` in `app/frontend/components/ui/AppToast.vue` `block-size: auto` and `align-content: end` (design decisions 1 and 2). Verify that the new tests and every other test in `ui_components_test.rb` pass, and that `npm run typecheck` and `npm run policy` pass. <!-- goalner:TEST-3 -->

## 2. Safari check <!-- goalner:TEST-4 -->

- [x] 2.1 Check the fix in the latest Safari on macOS, and on iOS if possible (design decision 5). Check one toast and two toasts on `/app/__fixtures/components` and after a real save: each sits at the bottom-right corner and is only as tall as its message, and the page behind stays clickable. Verify by a comment in the change's thread with the Safari version, the platform and the result. This needs a person, or Safari's remote automation turned on on the runner. <!-- goalner:TEST-5 -->

## Workflow follow-up

- Archive the change after the Safari check is posted and the review is done; `openspec validate --specs --strict` passes after archiving.
