# Proposal

## Why

To post a comment, a member has to leave the keyboard and press the "Post comment" button. People who write a comment expect Cmd+Enter (Mac) or Ctrl+Enter to send it, as in most trackers and chats.

## What Changes

- In the comment field of the task page and of the change page, pressing Cmd+Enter or Ctrl+Enter posts the comment, exactly as the "Post comment" button does (same text, same attached files, same errors, field emptied afterwards).
- In the edit form of a comment, on both pages, the same keys save the edit, exactly as its "Save" button does. Someone who posts with the shortcut tries it there too, and it is the same small handler.
- Both combinations work on every platform: the client does not detect the operating system.
- The shortcut does nothing whenever the button could not be used or would do nothing: blank text, a post or save under way, or, for a new comment, attached files that break the attachment limits. Pressing it twice posts once.
- Plain Enter keeps adding a line break.
- The hint under the comment field names the shortcut, in English and Russian. The edit form has no hint and gets none.
- On the change page the shortcut posts the comment only: it never asks for the next step, which stays a button.
- Out of scope: the idea form, the description editors and every other form; a list of shortcuts or a way to change them.

The thread left three points to the proposer ("up to you"): whether the shortcut also saves an edit (yes), whether it may send the text with the next step on the change page (no), and whether the hint is shown (yes). They are decided as written above.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-client`: adds two requirements: the comment field posts on Cmd+Enter or Ctrl+Enter, and the edit form of a comment saves on the same keys.

## Impact

- `app/frontend/components/task/CommentForm.vue`: the only field for a new comment, used by `TaskPage.vue` and `ChangePage.vue`.
- `app/frontend/components/task/CommentItem.vue`: the edit form of a comment, used by both pages too.
- `app/frontend/i18n/en.ts`, `app/frontend/i18n/ru.ts`: the hint text.
- A small helper with a unit test under `app/frontend/composables/`, and system tests in `test/system/task_page_test.rb` and `test/system/change_page_test.rb`.
- No API, server, database or dependency changes.
