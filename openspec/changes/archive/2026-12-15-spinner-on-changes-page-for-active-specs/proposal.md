## Why

The changes screen does not say whether an agent is working on a change. A change that an agent is implementing right now looks the same as one where nothing happens, so people open each change's page to find out.

## What Changes

- **A spinner next to the change's name** on the changes screen, while an agent is working on that change. It shows for every kind of request an agent takes: exploring, writing the proposal, implementing, archiving and replying.
- **Its tooltip and accessible name say who does what,** such as "Fish is working: implementing". There is no visible text beside the spinner.
- **No spinner when nobody is working:** while a request waits for an agent, while an agent is on the change without a request, while the change is blocked because the agent's context is full, and once the agent is offline (no check-in for 3 minutes), as when its worker was stopped in the middle of a step.
- **The changes screen keeps itself up to date.** It loads once today, so a spinner would stay after the agent finished. It now reloads every 10 seconds while the page is visible. Phases, groups, the waiting marker and task counts follow too, so a change can move to another group while someone looks at the screen.
- **With reduced motion** turned on in the viewer's system, the marker is shown but does not turn.

Assumed: the thread's questions about reloading, stopped workers, visible text and scope were not answered before this proposal was asked for. It follows the answers suggested there.

Not included:
- a spinner on the change's own page or on the board's tabs. The idea `more-verbose-working-status` asks for one on the change's page and can reuse this one;
- a sign on a collapsed phase group that an agent works on one of its changes;
- sorting the changes being worked on first;
- any change to when an agent counts as online.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-client`: two new requirements, "Agent at work on the changes screen" (when the spinner shows and what it says) and "Changes screen kept up to date" (the reload and what follows it). No existing requirement changes.

## Impact

- Web client: `app/frontend/pages/ChangesPage.vue`, a new `app/frontend/components/changes/WorkingMarker.vue`, the store `app/frontend/stores/changes.ts`, a function in `app/frontend/composables/changes.ts`, a text in `components/changes/requestTexts.ts`, and one new string in `app/frontend/i18n/en.ts` and `ru.ts`. The README's description of the screen names the spinner.
- No change to the API, the server, the worker or the MCP server: the change list already has each change's request and agent, and the project's agent list says who is online.
- Load: each visible changes screen sends two small requests every 10 seconds, and more only when something changed.
- `changes-page-compact-view`, being explored now, changes the same header line in `ChangesPage.vue`. Whichever is merged second will probably have a small conflict there.
