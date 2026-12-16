# Design

## Context

`ChangePage.vue` renders everything, its dialogs included, inside `<article v-else-if="loaded && change">`. Whether a dialog is open is held by the page in two refs, `archiving` and `confirmingRestart`, bound with `v-model:open`.

An open change's address has its name, an archived one's its id. So archiving ends in a move to another address of the same route, and Vue Router reuses the page component. What happens today after the member confirms:

1. `ArchiveChangeDialog` awaits the page's `archive()`, which archives the change and awaits `router.replace("/changes/<id>")`.
2. The new `changeRef` triggers the page's watcher, which sets `loaded` to false. The article is unmounted, and the dialog with it, while `archiving` is still true.
3. `archive()` returns and the dialog sets `open.value = false`. Vue drops events of unmounted components (`emit` returns at once when `instance.isUnmounted`), so the page never hears it.
4. The archived change is loaded, the article is mounted again with `archiving` still true, and `AppDialog`, which watches `open` with `immediate: true`, opens.

Cancel, the close button and Escape do not navigate, so the event reaches the page and the dialog stays closed. This was checked in headless Chrome, also with an open request, when the page reloads its data every 10 seconds.

The same happens without archiving whenever the page goes from one change to another with a dialog open, such as through the browser's history. For the restart confirmation that is worse than a stray dialog: confirming it would send the idea typed for one change to the other, and save it if that one is in Idea or Exploring.

A page opened by the change's id has the opposite problem. The address an archived change gets is the one the page already has, so `router.replace` changes nothing, the watcher does not run, and the page keeps the data of the open change. Links in the app use the name, except for a change whose name is only digits, which goes by its id; `bin/sync-specs` prints addresses with ids.

## Goals / Non-Goals

**Goals:**
- Both dialogs of the page are closed whenever the page starts to show another address.
- After archiving, the page is in the same state whichever address it was opened by.
- Tests that fail on today's code.

**Non-Goals:**
- Changing `AppDialog`, `ConfirmDialog` or `ArchiveChangeDialog`.
- Moving an open change opened by its id to the address with its name.

## Decisions

1. **The page's watcher closes its dialogs.** The watcher on `[projectId, changeRef]` already resets what belongs to the change shown before (`change`, `editingIdea`, `fileTexts`, `source`). It now also sets `archiving` and `confirmingRestart` to false. Their declarations move up to the other refs the watcher resets: it runs with `immediate: true` during setup, so a ref declared below it would not exist yet. Tried on this branch before writing this: with the reset of `archiving`, the dialog opened once on archiving and did not come back through the history.
   - Alternative: `archive()` sets `archiving` to false before it navigates. It fixes the reported case only, not the history one, nor the restart confirmation.
   - Alternative: `AppDialog` sets `open` to false before it is unmounted, while its events still arrive. It would fix every such dialog at once, but it changes a component that some twenty dialogs use, for a case only this page has: the other pages that archive something go to another route, where their state goes with them.
   - Alternative: move the dialogs out of the `v-else-if` article so that they stay mounted. The dialog would then hear its own close, but it would stay open over a page that is loading or shows another change.

2. **The dialog stays open until the archived change's page takes over.** As today, its button is disabled while archiving runs, and when archiving fails the dialog stays open with the error in a toast.

3. **System tests, not unit tests.** The bug is in how the router, the page and a native `<dialog>` work together, and the frontend's unit tests mount no components. Once the notice "This change was archived on" is shown, `assert_no_selector "dialog[open]", visible: :all` is a reliable check: the second dialog opens in the same task that puts the notice on the page, so a test cannot look in between. `visible: :all` is needed because the dialog fades in from opacity 0, at which Selenium takes it for hidden: without it, the test for going back with the archive dialog open passed on the unfixed page in 4 of 5 runs. The history cases use `history.go(-2)` from the second change to the first, past the changes screen. This is what choosing an entry from the Back button's list does, and it reuses the page component, whereas two `visit`s would reload the app.

4. **Archiving a change opened by its id runs the page's own load.** The watcher's callback becomes a named function, `load`, which the watcher still calls. `archive()` calls it too when the page's `changeRef` is the change's id, since its address then stays the same. So both ways end in the same reset and the same requests: the dialogs close, idea editing ends, and the change, its thread and its history are loaded again.
   - Alternative: `reload()`, which refreshes the page while a request is open. It loads the same data but resets nothing, so archiving while the idea is being edited would leave the edit form on the archived change's page.
   - Alternative: take `archived_at` from the answer of the archive request. It needs no further request, but the thread would not show that archiving cancelled the open request.
   - Alternative: move an open change opened by its id to the address with its name as soon as it is loaded. It would not help a change whose name is only digits, and it changes addresses people opened on purpose.

## Risks / Trade-offs

- [A dialog added to the page later can have the same bug] → The requirement covers every confirmation on the page, and the refs to reset are declared next to the watcher.
- [Focus after archiving] → The button that opened the dialog is gone with the open change's page, so focus cannot return to it. It is the same today once the second dialog is closed.
- [The report says the dialog shows twice also when cancelled] → The first dialog did not come back after Cancel, the close button or Escape in Chrome, so this is read as cancelling the second dialog. The cancel scenario gets a test. If someone still sees it, the browser and steps are needed.
