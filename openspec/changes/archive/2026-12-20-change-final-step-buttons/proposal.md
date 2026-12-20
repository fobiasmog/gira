# Proposal

## Why

When a change is in Done, the "Archive and sync specs" button has an arrow that adds "Archive and merge" and "Archive, rebase and merge". Archiving and merging are then asked for in one step, and the merge waits for the agent. That is two things on one button, and the page an archived change opens on already offers "Merge". The flow should be one step at a time: archive first, then merge.

## What Changes

- **"Archive and sync specs" is a plain button.** It has no arrow and no menu, and asks for the archive request only, as it already does when chosen without the menu.
- **Merging comes after archiving.** The page of an archived change offers "Merge", as it does today, with an arrow for "Rebase and merge". The choice is "Merge" whenever the page is opened.
- **Goalner refuses to merge a change that is still open**, and says to archive it first, so that a page left open from before cannot ask for both at once. Asking for a merge no longer takes a comment, since the comment only went with the archive request.
- **Both dialogs have "Squash into one commit".** Today only "Merge" has the checkbox. "Rebase and merge" gets it too. With the box ticked, either choice puts the change on the target as one commit, which is what a squashed merge does today. The box starts as the member last left it in either dialog, and is saved in their account once they confirm.
- **The dialog says what will happen** by the choice and the box: merged with every commit, rebased with every commit, or one commit.

Not included:
- A third choice "Squash and merge". The idea asked for it, and the thread chose the checkbox on both choices instead.
- Remembering which of the two choices a member last used. The button starts on "Merge", as it does today.
- Merges that were asked for together with archiving before this change. They still wait for their archive request and run or are cancelled as before.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `change-merges`: "Merges that cannot be done" adds a change that is not archived; "Archive and merge" is removed.
- `web-client`: "Ways to archive a change" is removed, and "Merge an archived change" takes over its menu rules. "Squash checkbox" covers both dialogs. "Merge dialog", "Follow and cancel a merge on the change page" and "Merges in the list of archived changes" no longer archive and merge in one step.
- `changes`: the scenario of "Merges in the change history" that cancels a merge with its archive request now speaks of a merge asked for before this change.

## Impact

- Server: `app/models/change_merge.rb`, `app/controllers/api/projects/changes/merges_controller.rb`, and the error texts in `config/locales/en.yml` and `ru.yml`. No migration.
- Web client: `app/frontend/pages/ChangePage.vue`, `components/changes/MergeDialog.vue`, `composables/changes.ts`, `api/changes.ts`, and texts in `i18n/en.ts` and `ru.ts`.
- Worker: none. A squashed rebase is asked for as the strategy `squash`, which the worker already does.
- API: no documented operation changes, since asking for a merge is not in the API document. The user's squash choice in the profile keeps its name and meaning.
- Docs: "Merge a change" in `README.md`.
- Tests: those that archive and merge in one step are adapted to archive first.
