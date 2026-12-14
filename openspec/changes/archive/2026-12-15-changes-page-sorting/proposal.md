## Why

The changes screen lists open changes newest first, whatever their phase. A change being implemented can sit below a row of fresh ideas, and a change whose cards are all done, waiting to be archived, is easy to miss. People want to see the changes in progress first and the ideas last.

## What Changes

- **Open changes are grouped by phase on the changes screen.** Each phase with at least one open change gets a heading with its name and its number of changes, such as "Implementing · 2". The groups come in this order: Done, Implementing, Proposed, Exploring, Idea. Done here is the reported phase: an implementing change whose cards are all done. A phase with no open change shows no heading.
- **Inside a group, changes waiting for people come first,** then newest first, as the whole list is today.
- **Each group can be collapsed and opened again** from its heading. Every group starts open. Collapsing a group hides its changes' sections but keeps each section's own open or closed state for when the group opens again.
- The rest of the screen stays as it is: each change's section, its actions, the move menu, "New change", and the archived changes below, most recently archived first.

Not included:
- the order of the API's and MCP `listChanges`'s change list (newest first), the board's change tabs, and the list of changes in the move menu;
- remembering which groups were collapsed across visits: like the sections, groups start open each time the screen loads;
- sorting or filtering chosen by the viewer.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-client`:
  - "Changes screen" shows the open changes grouped by phase instead of newest first.
  - Two new requirements say how: "Changes grouped by phase" (the order of the groups and of the changes in each, and the headings with counts) and "Collapsible phase groups".
  - The move menu and the archived list keep their behaviour, but move out of "Changes screen" into their own requirements, "Moving tasks on the changes screen" and "Archived changes on the changes screen", each with a new scenario. The edited "Changes screen" text would otherwise be over the 500 characters `openspec validate --strict` allows (design decision 7).

## Impact

- Web client: `app/frontend/pages/ChangesPage.vue`, a grouping function in `app/frontend/composables/changes.ts`, and new strings in `app/frontend/i18n/en.ts` and `ru.ts`. No change to the store, the API, the server or the MCP server.
- Tests: unit tests in `app/frontend/composables/changes.test.ts`, system tests in `test/system/changes_test.rb`, and the API's list-order test in `test/controllers/api/projects/changes_controller_test.rb`.
