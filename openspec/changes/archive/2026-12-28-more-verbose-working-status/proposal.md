## Why

A change's page does not show that an agent is working on it. While an agent archives a change, the page shows Done as the current phase, and only the "Cancel request" button hints that something is happening. Two steps also have no state of their own: while an agent writes the proposal, the change still reads Exploring, and while it archives, the change still reads Done.

## What Changes

- **A spinner in the current step** of the phase steps under the change's name, while an agent works on the change. It uses the rule of the changes screen's spinner: the agent has taken the change's open request, the change is not blocked, and the agent is online. Its tooltip and accessible name say the same as there, such as "Fish is working: writing the proposal".
- **"Proposing":** while an agent writes the proposal of a change in Idea or Exploring, the Proposed step reads "Proposing", carries the spinner and is marked as current. Exploring is marked as passed.
- **A sixth step, "Archived",** after Done. While an agent archives the change, it reads "Archiving", carries the spinner and is marked as current, and Done is marked as passed. Once the change is archived, Archived is the current step.
- **Exploring, implementing and replying** keep the current step's name and add the spinner. Taking an explore or implement request already moves the change to Exploring or Implementing.
- **Steps that were skipped** are not marked as passed. A change archived while in Proposed shows Idea, Exploring and Proposed as passed, Implementing and Done as neither passed nor current, and Archived as current.
- **The board's change tabs** show the same: the tab reads "Proposing" or "Archiving" instead of the phase while an agent does that step, and shows the spinner while an agent works on the change. Today the tabs are loaded once and never updated, so the board will refresh its tabs every 10 seconds while the page is visible, along with each tab's phase and waiting marker.
- **Display only.** The two states in between are worked out in the browser from the change's taken request. No phase is added, and nothing changes in the API, the MCP server, the worker or the changes screen's groups.
- **The spinner on the filled current step** has a white arc and a translucent white track, so it shows on the primary colour. With reduced motion it does not turn, as on the changes screen.

Assumed: the explore step's seven questions got no answer before this proposal was asked for, so it follows the answers suggested there. One new finding changed the plan: the board tabs load once and never update, so showing the spinner there also means refreshing them (see design.md, decision 5).

Not included:
- a "Merging" state, since the merge panel already shows a merge's state;
- anything for a request that waits for an agent: the request line already says it is queued;
- tabs for changes created or archived while the board is open, which still show up only when the board is loaded again;
- a change to the changes screen, which already has its spinner and groups changes by their stored phase.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-client`: "Change page" now names its steps and points to two new requirements: "Steps on the change page" (the six steps, the Archived step, and steps passed or skipped) and "Steps under way on the change page" (Proposing, Archiving and the spinner). Two more new requirements cover the board: "Steps under way on the board tabs" and "Board tabs kept up to date". "Board change tabs" itself does not change, since the new tab requirement adds to it.

## Impact

- Web client: `app/frontend/pages/ChangePage.vue` (the phase steps), `app/frontend/components/changes/ChangeTabs.vue`, `WorkingMarker.vue` (a variant for filled backgrounds), `app/frontend/composables/changes.ts` (the steps of a change and the step shown), `app/frontend/stores/board.ts` (the project's agents and a light refresh of the tabs), `app/frontend/pages/BoardPage.vue` (running that refresh), and new strings in `app/frontend/i18n/en.ts` and `ru.ts`. The README's description of the change page and the board tabs names the steps and the spinner.
- No change to the server, the API, the worker or the MCP server: the change and the change list already carry the open request and the agent, and the project's agent list says who is online.
- Load: each visible board sends two small requests every 10 seconds, as the changes screen already does.
