## Context

See proposal.md for why. The specs are the delta of `web-client`.

What exists already:
- `ChangePage.vue` builds its phase steps from `CHANGE_PHASES` in a computed `steps`: each phase is passed (before the reported phase), current, or neither. An archived change shows the phase it kept as current.
- The change page already reloads the change, its thread and the project's agents every 10 seconds while the change has an open request or merge (`refresher(reload)`), and holds the agents by id (`agentsById`).
- `agentAtWork(change, agents)` in `composables/changes.ts` returns the agent and the step (the request's kind) while an agent works on the change: its request is taken, the change is not blocked, and the agent is online. The changes screen's `WorkingMarker.vue` shows it, with its text from `workingText` in `requestTexts.ts`.
- `ChangeTabs.vue` shows each tab's name, `WaitingMarker` and `PhasePill`, from the board store's `changes`. The board store loads the changes once with the board (`board.load`), holds no agents and never refreshes by itself. `ChangePage.syncBoard` writes the change it shows back into `board.changes`.
- On the server, taking an explore request moves a change in Idea to Exploring, and taking an implement request moves it to Implementing (`ChangeRequest#taken_by!`). A propose request leaves the change in Exploring until the import, and an archive request leaves it in Done until Goalner archives it when the request is finished.

## Goals / Non-Goals

**Goals:**
- One function decides the steps a change shows, for both the page and the tabs, built on `agentAtWork` so that the spinner shows by the same rule everywhere.
- The tabs' refresh changes only the tabs, never the columns or cards under someone's mouse.

**Non-Goals:**
- New stored phases, or any change to the server, the API, the MCP tools or the worker.
- Pushing updates from the server.
- Adding or removing tabs between loads of the board.

## Decisions

1. **`stepUnderWay(change, work)` in `composables/changes.ts`.** It returns `"proposing"` while `work` is a propose request and the change is in Idea or Exploring, `"archiving"` while `work` is an archive request, and `null` otherwise. `work` is the result of `agentAtWork`, so a waiting request, a blocked change and an offline agent give `null`.
   - Alternative: add phases Proposing and Archiving on the server. Rejected: a phase is also what agents set and the changes screen groups by. A request that fails or is cancelled would have to move the change back, and every client and the MCP tools would see two new values for something the browser can already tell.
   - A propose request on a change already in Proposed (writing the proposal again) gives `null`: the change is already in the step the request leads to, so it reads Proposed with the spinner.

2. **`changeSteps(change, work)` in the same file returns the page's steps.** The steps are `PAGE_STEPS = [...CHANGE_PHASES, "archived"]`, and each comes back with its mark (`passed`, `current` or `none`), its label key, and whether it carries the spinner. The current step is:
   - `archived` once `archived_at` is set;
   - `proposed` while proposing, and `archived` while archiving;
   - the reported phase otherwise.

   A step is passed when it comes before the current step and is not after the reported phase. So the steps between the phase and a step under way, such as Implementing and Done while a change in Proposed is archived, are neither passed nor current. The current step carries the spinner while `work` is set and the change is open.
   - Alternative: keep the phase current and put the spinner on the next step. Rejected: the idea asks for the step in between to read as the change's state, and question 2 suggested it count as current.

3. **The page renders `changeSteps`.** It replaces the computed `steps` and keeps the list's markup: the check icon on passed steps, `aria-current="step"` on the current one, and the hidden "(passed)" and "(current)" texts. A step under way reads `changes.underWay.proposing` or `changes.underWay.archiving`. The Archived step reads `changePage.archivedStep`, and every other step reads its phase name. No new reload is needed: the page already reloads the change and the agents while a request is open, which is exactly while a step can be under way, and once the archive request is done the reload finds the change archived.

4. **`WorkingMarker` gets a variant for filled backgrounds.** A boolean prop, `inverse`, draws the arc in `#fff` and the track in translucent white, for the current step's `--color-primary` fill. White on `#7c3fd0` is above 6:1, well over the 3:1 needed for a marker. The spinner only ever sits on the current step, so the page always uses this variant, and the tabs use the normal one. Reduced motion stops the turning in both variants. The marker sits after the step's label, inside the `li`, so the step reads "Proposing (current)" and then the marker's hidden text "Fish is working: writing the proposal".

5. **The board store keeps the project's agents, and refreshes the tabs.**
   - `board.load` fetches `agentsApi.inProject` in parallel with the board and keeps the active agents by id in `agents`, as the changes store does, so the spinner is right on the first render. The change page also loads the board for its columns and gets one more small request.
   - A new `refreshTabs(projectId)` fetches the open changes and the agents. It replaces each tab's change with its fresh copy by id, keeping the order and the set of tabs, and replaces `agents`. A tab whose change is no longer listed stays as it was. It runs one at a time, and drops its result when the project changed or a `load` started after it began, using a load counter as `stores/changes.ts` does.
   - Alternative: rebuild the tab row from the fresh list. Rejected: a tab could disappear while its board is shown, and the shown tab, the address and the tab panel's label would have to be reconciled under the reader. The spec leaves new and archived changes to the next load.
   - Alternative: call `board.load` every 10 seconds. Rejected: it also reloads columns and cards, which would fight a drag in progress.
   - Alternative: no refresh, and no spinner on the tabs. Kept as the fallback if reviewers want this change smaller: drop task groups 3 and 4 and the two board requirements.

6. **`BoardPage` runs `refreshTabs` with `refresher`** while a change's board is shown, and stops it when the page is left. Failures are quiet, as on the changes screen: the next turn tries again.

7. **`ChangeTabs` takes the agents and shows the step.** It gets `agents` as a prop from `BoardPage` (the board store's map). For each tab it computes `agentAtWork` and `stepUnderWay`. It shows `WorkingMarker` (normal variant) before the phase while an agent works. `PhasePill` gets an optional `label` that replaces the phase's name, which the tab sets to the step under way. The marker and the waiting marker never show together, as on the changes screen.

8. **Texts.** In `en.ts` and `ru.ts`: `changes.underWay.proposing` ("Proposing" / "Предлагается"), `changes.underWay.archiving` ("Archiving" / "Архивация"), and `changePage.archivedStep` ("Archived" / "В архиве"). The spinner's name reuses `changes.working` and `changePage.requestSteps`.

9. **Tests.**
   - Unit tests in `composables/changes.test.ts` for `stepUnderWay` and `changeSteps`: one per scenario of "Steps on the change page" and "Steps under way on the change page", plus a propose request in Proposed. In `stores/board.test.ts`, tests for `refreshTabs` with `fetch` mocked: it keeps the tabs, updates them, and drops a result that a load overtook.
   - System tests in `test/system/change_page_test.rb` for the page's scenarios, and in `test/system/changes_test.rb`, beside the other tests of the board tabs, for the tabs' scenarios. Those that wait for a reload use `using_wait_time(15)`, and reduced motion is emulated as in `changes_test.rb`.

## Risks / Trade-offs

- [A propose request that fails or is cancelled shows Exploring as current again after showing Proposing] → That is the truth: the proposal was not written. The thread says why.
- [The spinner and "Archiving" stay up to 15 seconds after a worker is killed] → That is the online window that `agent-online-pinging-timings` set, the same as on the changes screen.
- [Each visible board now sends two small requests every 10 seconds] → The same load as the changes screen, which already does this. It runs only while the page is visible.
- [Tabs of changes created or archived elsewhere are out of date until the board is loaded again] → As today, and said in the spec. Switching tabs, or any action that loads the board, brings them in.
- [The Archived step adds a sixth pill to the header, which wraps sooner on narrow screens] → The steps list already wraps (`flex-wrap`).
