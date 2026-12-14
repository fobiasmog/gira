## Why

A change's thread on its page runs from oldest to newest, with the comment field at the bottom. On a long thread, a member who opens the page to read the latest answer and reply has to scroll to the end every time. The task page already shows its comments newest first with the field on top, but the change page offers no such order.

## What Changes

- **A switch for the thread's order.** The Thread heading on the change page gets a switch between "Oldest first" and "Newest first".
  - With newest first, the Thread tab shows the idea, then the comment field, then the thread from its newest entry to its oldest. History lines (phase moves, imports, requests and the like) take their place among the comments in the same order.
  - With oldest first, the page looks as it does today: the idea, the thread from oldest to newest, then the comment field.
- **The choice is remembered in the browser.** One choice covers every change's page and survives reloads. A member who never used the switch, or whose browser storage is unavailable, sees oldest first, as today.
- **A "Jump to newest" link while the thread is oldest first.** It sits in the Thread heading next to the switch and shows while the thread has entries. It scrolls to the newest entry and moves keyboard focus there, with the comment field just below. It does not put the cursor in the comment field, so no on-screen keyboard opens on phones. With newest first the newest entry is already at the top, so the link is not shown.

Not included:
- any change to the API: the change's comments are still listed oldest first (spec `comments`, "Comment on a change"), so agents read the thread as before;
- the task page: its comments stay newest first, with no switch;
- remembering the choice on the member's profile, or a separate choice per change;
- the Log tab, whose requests are already listed newest first.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-client`:
  - "Change page" changes. The thread is shown in the order the member chose instead of always oldest first. Two of its scenarios now say that they read the thread oldest first.
  - New requirement "Thread order": the switch, and what each order shows.
  - New requirement "Remembered thread order": one choice for every change, kept in the browser, oldest first by default.
  - New requirement "Jump to newest": the link, when it is offered, and where it takes keyboard focus.

## Impact

- Web client:
  - `app/frontend/pages/ChangePage.vue`: the switch, the link, and the order of the thread and the comment field;
  - `app/frontend/stores/ui.ts`: the remembered order, kept like the collapsed sidebar;
  - `app/frontend/i18n/en.ts` and `ru.ts`: the new labels.
- No change to the server, the API, the MCP tools or `CommentItem.vue` and `CommentForm.vue`, which the task page shares.
- Tests:
  - `test/system/change_page_test.rb`: the switch, the remembered choice and the link. The existing thread tests keep the default order;
  - `app/frontend/composables/changes.test.ts`: the thread in both orders.
