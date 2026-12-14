## 1. Grouping function <!-- goalner:TEST-66 -->

- [x] 1.1 Add `PHASE_GROUP_ORDER` (`done, implementing, proposed, exploring, idea`) and `phaseGroups(changes)` to `app/frontend/composables/changes.ts` (design decisions 1 and 2): one `{ phase, changes }` per phase that has a change, in that order. Each group has the changes waiting for people first, then the rest, each part in the input's order. Add unit tests in `app/frontend/composables/changes.test.ts` for the group order with phases left out, waiting first, the input's order kept inside each part, and an empty list. Verify that `npm test` and `npm run typecheck` pass. <!-- goalner:TEST-67 -->

## 2. Phase groups on the changes screen <!-- goalner:TEST-68 -->

- [x] 2.1 Render the open changes grouped in `app/frontend/pages/ChangesPage.vue` with `phaseGroups` (design decision 3). Each group gets an `<h2>` holding a button with the chevron, the phase's name and a count badge, and each change's name moves to an `<h3>` sized as the `<h2>` was. Add the plural message `changes.changeCount` ("2 changes") to `app/frontend/i18n/en.ts` and `ru.ts`, read by screen readers in place of the badge's number, as on the board's list. Leave the move menu and the archived list as they are. Add system tests in `test/system/changes_test.rb` for the scenarios "Order of the groups", "Waiting for people first", "Newest first in a group" and "A group's last change archived". Verify that these tests and the rest of `changes_test.rb` pass, and that `npm run typecheck`, `npm test` and `npm run policy` pass. <!-- goalner:TEST-69 -->
- [x] 2.2 Make each group collapsible (design decision 4). Keep a `collapsed` set of phases, cleared in the project watcher next to `toggled`. The heading button toggles its phase and sets `aria-expanded` and `aria-controls`, and the group's list is hidden with `v-show`. Add system tests for "Collapse and open a group", "A closed section stays closed" and "Groups start open". Verify that they and the rest of `changes_test.rb` pass, and that `npm run typecheck` passes. <!-- goalner:TEST-70 -->

## 3. Behaviour that stays <!-- goalner:TEST-71 -->

- [x] 3.1 In `test/controllers/api/projects/changes_controller_test.rb`, move the older change of "open changes newest first…" to Implementing, so the test checks that the phase does not change the API's order (design decision 6, scenario "The list elsewhere"). Verify that the test passes, and that `test/mcp/change_tools_test.rb` passes. <!-- goalner:TEST-72 -->
- [x] 3.2 Add system tests in `test/system/changes_test.rb` for the scenarios of the two requirements split out of "Changes screen" (design decision 7): "Move a task into another change" (the move menu's change entry; TEST-9 is listed under the other change, keeps its column, and the toast names the change) and "Order of the archived changes" (two archived changes, most recently archived first, each name linking to its page). Verify that both pass on the page as built in group 2. <!-- goalner:TEST-73 -->

## Workflow follow-up

- Archive the change after review. `openspec validate --specs --strict` already fails on 15 main specs, `web-client` included, because their requirement texts are over 500 characters (design decision 7). After archiving, check that it reports no new issue.
