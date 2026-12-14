## Context

`app/frontend/pages/ChangesPage.vue` renders the store's `open` list (`stores/changes.ts`) as one `<ul class="changes">`, one `<li class="change panel">` per change, with the change's name in an `<h2>`. The list comes from `GET /projects/:id/changes`, newest first. The MCP tool `listChanges` is generated from the same operation in `docs/openapi.yaml`. Each listed change carries:

- `phase`, as `ChangeSerializer` reports it: `idea`, `exploring`, `proposed`, `implementing`, or `done` for an implementing change whose root cards are all in the done column;
- `waiting_for_people`.

It carries no creation time, so the page knows "newest first" only from the list's order.

The page keeps each section's open or closed state in `toggled` (a `Map` by change id), which it resets when the project changes. The sections' task lists load when a section is open (`store.loadTasks`). The move menu lists `open` minus the change itself.

## Goals / Non-Goals

**Goals:**
- Group and order open changes on the changes screen as the spec says, with no change to the store, the API or the server.
- Keep the grouping a pure function that unit tests cover.

**Non-Goals:**
- Persisting the collapsed groups (for example in `localStorage` or the URL).
- Updating the groups while the screen is open, when a change moves phase elsewhere. They follow the store, which reloads after every action on the screen.

## Decisions

1. **A pure function `phaseGroups(changes)` in `composables/changes.ts`.** It returns `{ phase, changes }[]` in the order `done, implementing, proposed, exploring, idea` (a constant `PHASE_GROUP_ORDER`), leaving out the phases with no change. In each group, the changes waiting for people come first, then the rest, each part in the input's order. The page uses it as a `computed` over `open`. It lives next to `countsProgress` and `nextStep`, which are also unit tested with `node --test` in `changes.test.ts`.
   - Alternative: sort in the store's `load`. Rejected: the move menu and anything else using `open` would change order too, and the user asked to change only this page.
   - Alternative: group on the server with a new `view` or `order` parameter. Rejected: it widens the API and the MCP tools for a single screen.

2. **"Newest first" in a group is the list's order, kept by filtering.** The function filters each phase's changes in two passes (waiting, then not waiting) over the list as the API returns it. The API's newest-first order is already in the spec and tested, and filtering keeps it without a sort key.
   - Alternative: add `created_at` to the change JSON and sort by it. Rejected: it is a server and API change for an order the client already has.

3. **Each group is an `<li>` of a list, with a heading and the group's own list of changes.**
   ```
   <ul class="phase-groups">
     <li class="phase-group">
       <h2><button aria-expanded aria-controls="phase-implementing">▸ Implementing <span class="badge">2</span></button></h2>
       <ul id="phase-implementing" class="changes" v-show="…">  <!-- the change sections as today -->
   ```
   The heading is an `<h2>`, and each change's name moves from `<h2>` to `<h3>`, so the outline reads phase, then change. `.change__title` gets the `<h2>`'s current size (`var(--text-lg)`), so a section header looks the same as now. The button shows the phase name (from `changes.phases`) and the count in a `.badge`. As in the board's list view, the badge's number is hidden from screen readers and a visually hidden plural message, `changes.changeCount` in `en.ts` and `ru.ts`, is read instead, so the accessible name is "Implementing 2 changes". This keeps the visible text in the name, which an `aria-label` would replace. The chevron turns as on the sections.
   - Alternative: `<details>`/`<summary>` per group, as the archived list uses. Rejected: a `<summary>` cannot hold a heading's role in every screen reader, and the sections already use a button with `aria-expanded`, so the groups match them.

4. **A group's collapsed state is a `Set` of phases, reset with `toggled`.** `collapsed` starts empty, so every group starts open. It is cleared in the same project watcher that clears `toggled`, so loading the screen (or switching project) opens every group. Collapsing a group hides its list with `v-show`. `toggled` is not touched, so each section comes back as it was. A collapsed phase that later has no change is left in the set, which costs nothing: its heading is not shown, and the set is cleared on the next load.

5. **Tasks still load for every open section, collapsed group or not.** The watcher that loads the tasks of open sections stays as it is. Skipping sections in collapsed groups would add a second condition for little gain: a section's tasks are one request, made once.

6. **Tests.**
   - Unit tests for `phaseGroups` in `changes.test.ts`: group order and missing phases, waiting first, the input's order kept inside each part, an empty list.
   - System tests in `test/system/changes_test.rb`, one per scenario of "Changes grouped by phase" and "Collapsible phase groups". A change in Done needs an implementing change whose cards are all in the done column, and a waiting change uses the existing `waiting_for_people` helper.
   - The API test "open changes newest first…" in `test/controllers/api/projects/changes_controller_test.rb` gets the older change moved to Implementing, so it checks that the phase does not change the API's order. MCP `listChanges` uses the same operation, and `test/mcp/change_tools_test.rb` already checks that it lists through it.

7. **"Changes screen" is split so that it passes `openspec validate --strict`.** Its text is already over 500 characters, which strict validation flags in a delta. Under MODIFIED it keeps its header and all five scenarios, says "grouped by phase" instead of "newest first", and loses two sentences. Each of these becomes its own ADDED requirement, word for word except for the subject, with one new scenario:
   - the move menu → "Moving tasks on the changes screen" ("Each task in an open change's section…": the page has never offered the menu on an archived change's tasks);
   - the archived list → "Archived changes on the changes screen".

   No behaviour changes. Their new scenarios ("Move a task into another change", "Order of the archived changes") get system tests, which the screen does not have yet.
   - Alternative: keep the whole block under MODIFIED, as written, and leave the strict warning. Rejected: the project's workflow requires the change to pass `openspec validate --strict`.
   - Note: `openspec validate --specs --strict` already fails today on 15 of the 28 main specs, `web-client` included, for the same length warning. That is not this change's to fix, and the archive step will meet it.

## Risks / Trade-offs

- [Changing the section titles from `<h2>` to `<h3>` could break selectors in tests or styles] → The system tests find sections by `.change` and `.change__name`, not by the heading's level, and the scoped styles use `.change__title`. The task runs the whole `changes_test.rb`.
- [The order in a group depends on the API's order] → That order is in the spec ("Changes grouped by phase", "The list elsewhere") and the API test checks it.
- [A change can move group after an action on the screen, for example when a task is moved out of a Done change] → This is expected: the group follows the reported phase after the store reloads. No scroll position is kept on purpose.
