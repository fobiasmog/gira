## Context

See proposal.md for why. The Thread tab is built in `app/frontend/pages/ChangePage.vue`:

- the idea section;
- a section holding the `Thread` heading with the comment count, the `<ol class="thread">` of entries (or "No comments yet"), and, for an open change, `CommentForm`.

`threadEntries(comments, history)` in `app/frontend/composables/changes.ts` merges comments and history lines into one list sorted oldest first. At the same time, a history line comes first. The page reloads the change and its thread every 10 seconds while a request is open, and appends a posted comment to `comments`.

`CommentForm` binds its text to the page's `draft` (`v-model:body`), so the step button can send it from any tab. The files attached in the form are the form's own state. `CommentItem` renders one `<li class="comment">` as its single root element. Both components are shared with the task page.

The UI store (`app/frontend/stores/ui.ts`) already keeps one browser-remembered choice, the collapsed sidebar, through `readStored` and `writeStored`. Both fall back quietly when storage is blocked. System tests clear local storage between tests (`test/support/chrome_storage_reset.rb`).

The thread's answers to the explore questions fix the behaviour: a switch, oldest first by default, remembered in the browser, one choice for all changes, change page only, the idea stays on top, history lines flip with comments, and a "Jump to newest" link while oldest first.

## Goals / Non-Goals

**Goals:**
- Reorder the Thread tab without changing the API, the components shared with the task page, or how the thread is loaded and refreshed.
- Switching the order keeps what the member typed and attached in the comment field.

**Non-Goals:**
- Keeping the scroll position or the entry being read when the order is switched. The page simply re-renders in the new order.
- Any change to the Log tab or the task page.

## Decisions

1. **The order is a UI-store preference, stored like the collapsed sidebar.**
   - `ui.ts` gets `threadOrder` (`"oldest" | "newest"`) and `setThreadOrder(order)`, stored under `goalner.threadOrder` with `readStored` and `writeStored`.
   - Any stored value other than `"newest"` reads as `"oldest"`. So a missing or broken value, or storage that is blocked, gives today's order.
   - Alternative: the member's profile on the server, which would follow them to other devices. Not chosen in the thread (answer 3). It would also need a migration and an API field.
   - Alternative: one key per change. Not chosen in the thread (answer 4).

2. **Newest first is oldest first reversed.**
   - `threadEntries` takes the order as a third argument, defaulting to `"oldest"`, and reverses its sorted list for `"newest"`.
   - Reversing the whole list flips history lines together with the comments (answer 7). A history line and a comment of the same moment also swap places: the comment now comes before the move it went with, which reads correctly from the top.
   - Unit tests in `changes.test.ts` cover both orders and the tie.
   - Alternative: sort by time descending with its own tie rule. Rejected: two rules to keep in step, for the same result.

3. **The switch is a `.segmented` pair of buttons with `aria-pressed`.**
   - It is inside `role="group"` labelled "Thread order", in the row of the Thread heading: "Oldest first" and "Newest first".
   - `.segmented` in `styles/base.css` already marks `[aria-pressed="true"]`, and it is how the component fixture shows Board/List. So the chosen order is visible in text and state, not only by colour.
   - Alternative: one toggle button. Its label would leave members unsure whether it names the current order or the one it switches to.
   - Alternative: `ChoiceMenu`. A popover for two choices hides the current order behind a click.

4. **The comment field and the list are two keyed blocks that swap places.**
   - The thread section renders `v-for` over `["form", "list"]` for newest first and `["list", "form"]` for oldest first, keyed by name.
   - Vue then moves the existing elements instead of creating them again. `CommentForm` keeps its attached files and its error messages when the order is switched. The text survives either way through `draft`.
   - The DOM order is the visual order, so reading order and tab order follow what is shown.
   - Alternative: CSS `order` on a flex container. Rejected: the visual order would differ from the reading and focus order.
   - Alternative: two `v-if` copies of `CommentForm`. Simpler, but switching would drop attached files.
   - An archived change has no form, so only the list is rendered.

5. **"Jump to newest" is a text button, not an anchor.**
   - It shows in the heading row, before the switch, while the order is `"oldest"` and the thread has entries.
   - It is styled `button button--text` so it reads as a link (the thread asked for a link). It is a button because it acts on the page and does not navigate.
   - An `<a href="#…">` would add a hash and a history entry to the address. The change page keeps only `?tab` there (spec `web-client`, "Change page").
   - When chosen, the newest entry's element gets `scrollIntoView({ block: "start" })` and then `focus({ preventScroll: true })`.
   - The newest entry, a `CommentItem` or a history line, carries `tabindex="-1"` and a known id. On `CommentItem` these fall through to its `<li>` root, so the shared component does not change.
   - The scroll is instant, as "Jump to the end" in the Log tab is, so there is no motion to respect `prefers-reduced-motion` for.
   - Focus is not put in the comment field, so phones do not open their keyboard (answer 10).

6. **New labels go in both languages.** `changePage.threadOrder`, `changePage.oldestFirst`, `changePage.newestFirst` and `changePage.jumpToNewest` are added to `i18n/en.ts` and `i18n/ru.ts`.

## Risks / Trade-offs

- [With newest first, a refresh adds entries above what the member is reading, which can push it down] → Chrome and Firefox keep the reading position through scroll anchoring. The page refreshes only while a request is open, at most every 10 seconds, and a new entry is usually what the member is waiting for.
- [Focusing an `<li>` with `tabindex="-1"` may show a focus ring around a long comment] → It is the expected sign of where focus went. It is the same as the Log output box after "Jump to the end".
- [Switching the order loses the scroll position] → Accepted (non-goal). Members switch rarely, and the choice is remembered.
- [Storage blocked] → The order falls back to oldest first and the switch still works until a reload. This is the same as the sidebar. The system test blocks `localStorage` through a CDP script that runs before the page's own scripts, and removes it afterwards so that later tests are not affected.
