# Tasks

## 1. Reset in the model <!-- goalner:TEST-333 -->

- [x] 1.1 Add a migration that allows `discarding` in the `workspaces_state` check constraint, and the state in `Workspace` with a scope for a runner's workspaces to discard. Verify with `db:migrate`, `db:rollback`, `db:migrate` and `test/models/workspace_test.rb` <!-- goalner:TEST-334 -->
- [x] 1.2 Add `Change#reset!` (design decision 1): refusals, deletions, kept fields, picked agent, place 0, and the active workspace set to discarding, or deleted on a revoked runner. Verify in `test/models/change_test.rb` with a change that has every kind of record, including archived tasks, attachments and a block, and check that other changes' tasks stay and numbers are not reused <!-- goalner:TEST-335 -->
- [x] 1.3 Remove the tool result files of the deleted requests after the commit. Verify that the files are gone, that they stay when the reset is rolled back, and that a late `add_output!` writes nothing <!-- goalner:TEST-336 -->

## 2. Holding a reset change <!-- goalner:TEST-337 -->

- [x] 2.1 Leave changes with a discarding workspace out of `ChangeRequest.take!` for every runner and token. Verify in `test/models/change_request_test.rb` with the workspace's own runner, another runner and no runner, and that the request is taken once the workspace is gone, with a new session and no restart mark <!-- goalner:TEST-338 -->
- [x] 2.2 Refuse agents' writes to a held change (design decision 4) in import, comments, update, archive, asking for a step, and tasks. Verify each with a controller test for an agent (422, nothing changed), and that a person can still comment and edit the idea <!-- goalner:TEST-339 -->
- [x] 2.3 Refuse merges of a change whose workspace is discarding, and delete discarding workspaces when their runner is revoked. Verify in `test/models/change_merge_test.rb` and `test/models/runner_test.rb` <!-- goalner:TEST-340 -->

## 3. Endpoints <!-- goalner:TEST-341 -->

- [x] 3.1 Add the session-only `POST /api/projects/:project_id/changes/:id/reset`. Verify with a controller test: 200 with the detail, 422 for an idea and an archived change, 404 for a non-member, 403 for an API token, and that the parity contract and `test/mcp/change_tools_test.rb` find no tool for it <!-- goalner:TEST-342 -->
- [x] 3.2 Add `?to_discard=true` and `DELETE` to the runner's workspaces. Verify in `test/controllers/api/runners/workspaces_controller_test.rb`: only its own discarding ones are listed, `to_remove` does not list them, confirming clears the workspace, 422 for another state, and 404 for another runner <!-- goalner:TEST-343 -->
- [x] 3.3 Add `discarding` to `Workspace.state` in `docs/openapi.yaml` and describe it. Verify that `test/openapi` passes <!-- goalner:TEST-344 -->

## 4. Discarding in the worker <!-- goalner:TEST-345 -->

- [x] 4.1 Add the lock per change to `LocalState`, held by `work` from attach to checkpoint. Verify with a worker test that it is held during a run and an attach hook, and free after them <!-- goalner:TEST-346 -->
- [x] 4.2 Add the discard to `worker.rb` and `git.rb` (design decision 6), at start and before each round of takes, and teach `StandInGoalner` the two endpoints. Verify with a new `test/worker/discard_test.rb`: commits and uncommitted files, missing path, failing detach hook, a path that is no worktree, a branch checked out elsewhere and then freed, the reason printed once, and a server without `to_discard` <!-- goalner:TEST-347 -->
- [x] 4.3 Verify in `test/worker/discard_test.rb` that a reset during a run stops the run before the worktree goes, also when another worker of the runner is idle, that late output of the deleted request does no harm, and that the next explore gets a new branch from `main` and a new session without notes <!-- goalner:TEST-348 -->
- [x] 4.4 Describe resetting, the held change, revoking a lost runner and updating workers in `README.md`. Verify the text against the behaviour of 4.2 <!-- goalner:TEST-349 -->

## 5. Change page <!-- goalner:TEST-350 -->

- [x] 5.1 Add `reset` to `api/changes.ts`, `discarding` to `api/types.ts`, and the texts to `en.ts` and `ru.ts`. Verify with `pnpm typecheck` and `pnpm test` <!-- goalner:TEST-351 -->
- [x] 5.2 Add `ResetChangeDialog.vue` and the "Reset to idea" button to `ChangePage.vue`, and show the change as reset without a reload. Verify in `test/system/change_page_test.rb`: where the button is offered, the dialog's facts, cancelling, a failed reset, going back in the history, and the page and board after confirming <!-- goalner:TEST-352 -->
- [x] 5.3 Show a discarding workspace in `ChangeWorkspace.vue`, hide the merge panel for it, and poll until it is gone. Verify with a system test that the page names the runner, offers no resume command, and drops the workspace without a reload <!-- goalner:TEST-353 -->
- [x] 5.4 Verify the page and the dialog with `test/system/accessibility_test.rb` <!-- goalner:TEST-354 -->

## 6. Integration <!-- goalner:TEST-355 -->

- [x] 6.1 Reset a change end to end with a real worker, in the middle of a run and with uncommitted files, then explore it again. Verify that the worktree and branch were replaced and the session is new, and record the run in this folder <!-- goalner:TEST-356 -->
- [x] 6.2 Run `bin/rails test`, `bin/rails test:system`, `pnpm test`, `pnpm typecheck` and `pnpm policy`, and verify that all pass <!-- goalner:TEST-357 -->
