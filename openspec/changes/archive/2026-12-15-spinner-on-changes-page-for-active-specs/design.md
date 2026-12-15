## Context

`app/frontend/pages/ChangesPage.vue` shows the changes store's `open` list (`stores/changes.ts`), grouped by phase. The store loads when the screen opens and after each action on it, and never by itself. `store.load` fetches the open changes, the archived changes, and the tasks of every change whose section was opened, which is every open change by default.

What exists already:
- Each listed change carries its open `request` (kind, state, who took it and when) and its `agent` (with `blocked_at`).
- `statusLine` in `composables/changes.ts` turns these into the change page's line. Its `working` case is a taken request on a change that is not blocked. It does not look at whether the agent is online.
- `GET /projects/:id/agents` says whether each agent is `online`: its last take was within 3 minutes. `bin/goalner-worker` takes every 30 seconds while a run goes on (`lib/goalner_worker/worker.rb`), so an agent run by it stays online for the whole step.
- `refresher` in `composables/changes.ts` calls a function every 10 seconds while the page is visible. The change page and the Log tab use it.
- `WaitingMarker.vue` is the pattern for a marker: a shape hidden from assistive technology, a visually hidden text, and the same text as `title`.

## Goals / Non-Goals

**Goals:**
- One rule for "an agent is working", built on `statusLine`, so the changes screen and the change page cannot disagree about taken and blocked requests.
- A reload cheap enough to run all the time the screen is visible.

**Non-Goals:**
- Pushing updates from the server.
- Changing the change page's "has been working on it since" line, which stays when the agent goes offline.

## Decisions

1. **`agentAtWork(change, agents)` in `composables/changes.ts` decides.** It returns `{ agent, step }`, with the request's kind as `step`, when `statusLine` says `working` and the agent is online in `agents`, and `null` otherwise. An agent missing from the list counts as offline.
   - Alternative: add a `working` field to the change JSON. Rejected: it changes the API and the MCP tools for what the client can already tell.
   - Alternative: ignore the online state. Rejected: a request stays taken when its worker is killed, so the spinner would turn until someone cancels the request or the worker comes back.
   - Alternative: use the age of the request's last output line. Rejected: the change list does not have it, and an agent can think or run tests for minutes without printing.

2. **A component `WorkingMarker.vue`, next to `WaitingMarker.vue`.** It takes the agent and the step, and shows a small ring whose coloured arc turns, drawn and animated in CSS only. The arc uses `--color-primary`, which meets the 3:1 contrast for markers. Under `prefers-reduced-motion: reduce` the animation is off and the ring stays. The text comes from `workingText` in `requestTexts.ts`: a new message `changes.working` ("{name} is working: {step}") filled with the existing `changePage.requestSteps`. It is no live region, so a reload does not interrupt a screen reader.
   - The page puts it right after the change's name, outside the link, so that the link's name stays the change's name.
   - It never stands beside the waiting marker: a change waits for people only when it has no open request or is blocked, and neither shows the spinner.
   - Alternative: an icon from the sprite, turned. Rejected: the sprite has no fitting icon, and a ring needs none.

3. **The store keeps the project's agents by id.** `load` fetches them with the changes, so the spinner is right on the first render. `NewChangeDialog` keeps fetching its own list when it opens.

4. **A lighter `refresh(projectId)` in the store, beside `load`.** It fetches the open changes and the agents, then only what those show to be stale:
   - the archived changes, when a change that was open is no longer listed;
   - the tasks of each change already shown whose `task_counts` differ from before.

   It updates the entries of `tasks` one by one, so a section opened meanwhile keeps its list. It drops its result when the project changed or a `load` started after it began, so that it never puts old data over the result of an action. It does nothing while another refresh is running.
   - Alternative: call `load` every 10 seconds. Rejected: with the sections open by default, that is one request per open change plus three, every time.
   - Alternative: reload only while some change has an open request, as the change page does. Rejected: the screen would miss a step asked for elsewhere, which is when a spinner should appear.

5. **The page runs it with `refresher`,** set running once the screen has loaded and stopped when it is left. Failures are quiet, as in the Log tab: the next turn tries again, and an error message every 10 seconds would help nobody. `toggled` and `collapsed` are keyed by change and phase and are not touched, so sections and groups stay as they were.

6. **Tests.**
   - Unit tests for `agentAtWork` in `composables/changes.test.ts`, and for `refresh` in a new `stores/changes.test.ts` with `fetch` mocked, as in `api/client.test.ts`.
   - System tests in `test/system/changes_test.rb`, one per scenario of the two requirements except "Failed reload", which the store's and the page's quiet handling make a unit test. Those that wait for a reload use `using_wait_time(15)`, as `change_page_test.rb` does. Reduced motion is emulated through the browser's `Emulation.setEmulatedMedia`.

## Risks / Trade-offs

- [The spinner stays up to 3 minutes after a worker is killed] → That is the online window, the same one the Agents screen uses.
- [An agent that takes requests over MCP without `bin/goalner-worker` checks in only when it takes one, so its spinner goes away after 3 minutes although it still works] → Accepted: Goalner cannot tell such an agent from a stopped one. A check-in on every call an agent makes would fix it, as a change of its own.
- [A change moves to another group under the reader, and an open "Move" menu or the keyboard focus inside its section is lost, because the section is created again there] → It happens only when that change's phase changes, and people asked for a step rarely edit that change's tasks at the same moment.
- [A task renamed or assigned elsewhere does not show until its change's counts change or the screen loads again] → As today. The spec promises the list only when the counts changed.
