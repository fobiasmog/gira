# Proposal

## Why

When a member archives a change with "Archive only" on its page, the confirmation dialog opens a second time, now over the page of the change that was just archived. Whatever the member does with the second dialog, confirm or cancel, it only closes: the change is already archived. It looks as if the first answer was lost.

Reproduced in Chrome in a system test: after every confirmed archive the dialog was opened twice, first on `/changes/fix-login` and then on `/changes/<id>`. Cancelling or closing the first dialog (Cancel, the close button, Escape) did not bring it back.

A second bug sits in the same action. When the page was opened by the change's id (`/changes/12`, the address `bin/sync-specs` prints), archiving works, but the page keeps showing the change as open, with its "Archive only" action, until it is reloaded. It was found while exploring the first one and added to this change on request.

## What Changes

- **The archive dialog opens once.** After the member confirms, the dialog closes and the page shows the archived change with nothing over it.
- **A confirmation never carries over to another change.** The page is reused when it goes from one change to another. A dialog left open, for example when the member jumps back in the browser's history, now closes instead of opening again for the other change. This covers both dialogs of the page: "Archive only" and "Restart exploring?". They share the cause and the fix.
- **The page shows the archived change however it was opened.** After archiving, a page opened by the change's id loads the change again, as a page opened by its name does when it moves to the new address. So it shows the archived notice, offers no actions, and its thread says that an open request was cancelled.
- **System tests guard all of this**, and the detour that an existing test takes around the second dialog (`test/system/changes_test.rb`) is removed.

Not included:
- the text, look or place of the dialogs, and what archiving does on the server;
- the dialogs of other pages: archiving a task or a project leaves its page, so its dialog does not come back;
- the addresses themselves: an open change opened by its id keeps that address.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-client`: two new requirements:
  - "Confirmations on the change page": a confirmation opens only when the member chooses its action, and closes when the change is archived or the page shows another change;
  - "Change page after archiving": once a member archives a change from its page, the page shows it as archived without being reloaded, whichever address it was opened by.

## Impact

- Web client: `app/frontend/pages/ChangePage.vue`. No change to the dialog components, the stores, the API or the texts.
- Tests: `test/system/change_page_test.rb` and `test/system/changes_test.rb`.
