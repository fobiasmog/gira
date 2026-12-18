# Tasks

## 1. Order of ideas in the database and model <!-- goalner:TEST-151 -->

- [x] 1.1 Add a migration for `changes.position`: a nullable integer, an index on `[project_id, position]`, a check constraint `position IS NULL OR (phase = 'idea' AND archived_at IS NULL)`, and a backfill that numbers each project's open ideas newest first from 0. Verify with `bin/rails db:migrate`, `db:rollback` and `db:migrate` again, and check that `db/schema.rb` shows the column, index and constraint <!-- goalner:TEST-152 -->
- [x] 1.2 Give `Change` `acts_as_list scope: :project, top_of_list: 0, add_new_at: nil` and a save callback that puts a change at 0 when it becomes an open idea and takes it out of the list when it stops being one. In `test/models/change_test.rb` and the request tests, verify that a created idea goes to 0, taking the explore request takes it out and the rest close up, moving a change back to Idea puts it at 0, archiving an idea takes it out, and archiving twice changes nothing <!-- goalner:TEST-153 -->
- [x] 1.3 Verify in `test/models/change/` (import tests) that an import that creates a change gives it no place, and that an import that moves an idea to Proposed takes it out of the order <!-- goalner:TEST-154 -->

## 2. Moving an idea and its place in the API <!-- goalner:TEST-155 -->

- [x] 2.1 Add `position` to `ChangeSerializer#as_json` and a required `position` (`integer | null`, described) to `ChangeFields` in `docs/openapi.yaml`. Verify that `test/openapi` passes and that `changes_controller_test.rb` sees `position` for an idea and `null` for a change at work, in the list and the detail, with the list still newest first <!-- goalner:TEST-156 -->
- [x] 2.2 Add the session-only route `resource :placement, only: :update` under changes and `Api::Projects::Changes::PlacementsController`. It moves an open idea `before` or `after` another open idea under the project's lock and answers 200 with the change. Verify with a new `test/controllers/api/projects/changes/placements_controller_test.rb` covering before, after, the end of the list, every 422 case in spec `changes` ("Move an idea in the order"), 404 for a non-member, and 403 for an API token <!-- goalner:TEST-157 -->
- [x] 2.3 Verify that the MCP server offers no tool to move an idea and that `listChanges` output carries `position`: extend `test/mcp/change_tools_test.rb`, and run `test/openapi/parity_contract.rb` to confirm the session-only route needs no document entry <!-- goalner:TEST-158 -->

## 3. Client data: order, grouping and the move <!-- goalner:TEST-159 -->

- [x] 3.1 Add `position: number | null` to `Change` in `api/types.ts`, and a `changesApi.place(projectId, changeId, { before } | { after })` call in `api/changes.ts`. Verify with `pnpm typecheck` <!-- goalner:TEST-160 -->
- [x] 3.2 Make `phaseGroups` sort the Idea group by `position` and keep the other groups waiting-first, then in the given newest-first order. Update the comment that cites the spec, and verify in `composables/changes.test.ts` that ideas follow their positions whether or not they are waiting, and that the other groups keep their order <!-- goalner:TEST-161 -->
- [x] 3.3 Add `moveChange(projectId, changeId, toIndex)` to the store. It picks the `before`/`after` neighbour among the other ideas, gives the ideas their new positions at once, bumps `loads`, saves, and restores the snapshot on failure. Verify in `stores/changes.test.ts`: before, after at the end, a single idea (no request), rollback on a failed save, and a refresh in flight being dropped <!-- goalner:TEST-162 -->

## 4. Dragging ideas on the changes screen <!-- goalner:TEST-163 -->

- [x] 4.1 Add the `"change"` drag group to `useDragSort`. Verify that the board's drag tests (`test/system/board_drag_test.rb`) still pass and `pnpm test` is green <!-- goalner:TEST-164 -->
- [x] 4.2 On `ChangesPage.vue`, make only the Idea group a drag container and give only its changes a handle with the title "Move {name}". Draw the drop indicator, and run drops through `useBoardMove` with `store.moveChange`. Add the `changes.moveHandle` strings to `en.ts` and `ru.ts`, and verify by hand that an idea drags within the Idea group and that no other group offers a handle <!-- goalner:TEST-165 -->
- [x] 4.3 Add a system test in `test/system/changes_test.rb` covering a drag within the Idea group that survives a reload, no handle in the other groups, a drop on another group that sends nothing, and a failed save that puts the idea back with the error message <!-- goalner:TEST-166 -->

## 5. Keyboard moves of ideas <!-- goalner:TEST-167 -->

- [x] 5.1 Handle Alt+Up and Alt+Down on an idea's name link only: move one place in the Idea group through `moveChange`, and do nothing at either end. Keep focus on the name, and announce `changes.ideaMovedTo` ("{name} moved to place {position} in Idea"). Link a hidden `changes.keyboardHint` to each idea's name with `aria-describedby`, with strings in `en.ts` and `ru.ts`. Verify with a system test, as in `board_keyboard_test.rb`, for a move up with its focus and announcement, and for Alt+Up at the top and on a change in Proposed sending no request <!-- goalner:TEST-168 -->
- [x] 5.2 Check the changes screen with `test/system/accessibility_test.rb` and verify that it still passes with handles and the hint in place <!-- goalner:TEST-169 -->

## 6. Integration <!-- goalner:TEST-170 -->

- [x] 6.1 Run the whole suite (`bin/rails test`, `bin/rails test:system`, `pnpm test`, `pnpm typecheck`, `pnpm policy`) and verify that all of it passes <!-- goalner:TEST-171 -->
