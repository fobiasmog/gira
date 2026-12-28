# Tasks

## 1. Archiving by people, and reopening <!-- goalner:TEST-308 -->

- [x] 1.1 Add `Change#specs_archived?` and stop `ChangeRequest#finish!` from archiving the change (design decision 1); update the comments that say so. Verify in `test/models/change_request_test.rb` and `change_test.rb` with the scenarios of `changes` "Specs of a change archived" and "Archive" of `change-requests` "Finish a request", and that a comment posted during an archive request gets its reply request. <!-- goalner:TEST-309 -->
- [x] 1.2 Answer agents with 403 `people_only` in `ArchivalsController`, with the texts in `config/locales/en.yml` and `ru.yml` (decision 5). Verify in the archivals controller test with both scenarios of `changes` "Agents do not archive changes", and that `export-csv` keeps its open request when refused. <!-- goalner:TEST-310 -->
- [x] 1.3 Add `Change#left_to_merge?`, with the rule about work after a merge in `ChangeMerge#nothing_left` (decision 3). Verify in `test/models/change_merge_test.rb` with every scenario of `change-merges` "Whether something is left to merge", "Work after a merge" and "Nothing left to merge". <!-- goalner:TEST-311 -->
- [x] 1.4 Migrate `change_events_kind` to allow `reopen`; add the kind to `ChangeEvent`, `Change#reopen!`, and the workspace's return to active (decision 6). Verify in the model tests with the scenarios of `changes` "Reopen a change", "Changes that cannot be reopened" and "Reopened", and of `agent-workspaces` "Workspace of a reopened change", for a workspace that was active, kept and removed; and that the migration runs down and up. <!-- goalner:TEST-312 -->
- [x] 1.5 Add `POST /api/projects/:project_id/changes/:change_id/reopening`, for sessions only. Verify in a controller test: a member gets the open change, a token 403, a stranger 404, and a refusal 422 with its text. <!-- goalner:TEST-313 -->

## 2. Merging open changes <!-- goalner:TEST-314 -->

- [x] 2.1 Change the refusals of `ChangeMerge.ask!` and the conditions of `.take!` (decision 2), with the texts in both locales. Verify in `test/models/change_merge_test.rb` and the merges controller tests with every scenario of `change-merges` "Ask for a merge", "Merges that cannot be done", "Merges wait for the agent", "Take a merge" and "Cancel a merge", the linked merge from before included. <!-- goalner:TEST-315 -->
- [x] 2.2 Return `specs_archived` and `left_to_merge` when a change is opened; describe them, the history kind `reopen`, the 403 of `archiveChange`, what finishing an archive request does, and step 8 of the import in `docs/openapi.yaml`. Verify in `test/controllers/api/projects/changes_controller_test.rb` and with `bin/openapi-verify`, and that the lists run no more queries than before. <!-- goalner:TEST-316 -->

## 3. Worker <!-- goalner:TEST-317 -->

- [x] 3.1 Add the lock of a workspace path and the lock for removing to `LocalState`; hold the first from before attaching until the worker leaves the request (decision 7). Verify in `test/worker` that a workspace with a run, and one with its attach hook running, is not removed by a second worker, and is removed once the run has stopped. <!-- goalner:TEST-318 -->
- [x] 3.2 Remove workspaces at the start and in each waiting round, and drop both steps from `leave`; try kept and failed ones only at a start. Verify in `test/worker` with every scenario of `agent-worker` "Remove finished workspaces", "Workspaces that cannot be removed" and "Workspaces in use are not removed", and that several rounds print one line about a kept workspace. <!-- goalner:TEST-319 -->
- [x] 3.3 Rename `merge_archived_changes`, and cover merging a change whose worktree is in place. Verify in `test/worker` with the scenarios of `agent-worker` "Merge the changes of a runner", and that the worktree's branch, files and uncommitted changes are untouched by each strategy. <!-- goalner:TEST-320 -->
- [x] 3.4 Rewrite `archive` in `lib/goalner_worker/instructions.md`, add resolving conflicts under `reply`, and word the rule as never merging into another branch (decision 4). Verify in `test/worker` that a conflict resolved by the steps for each strategy merges cleanly afterwards with `main` unchanged until then, and by a test that the instructions name both commands. <!-- goalner:TEST-321 -->

## 4. Change page <!-- goalner:TEST-322 -->

- [x] 4.1 Take the types, `nextStep`, `canMerge` and `mergeStatus` in `composables/changes.ts` to the new fields, and drop `nothingLeftToMerge` and the status "archiving" (decisions 3 and 8). Verify in `changes.test.ts`: no step in Done with archived specs, and "Merge" only for an open change with archived specs, no open request or merge, and something left. <!-- goalner:TEST-323 -->
- [x] 4.2 Show on `ChangePage.vue` that the specs are archived, and offer "Merge" on the open change. Verify in `test/system/change_page_test.rb` with the scenarios of `web-client` "Merge a change", "Merge dialog", "State of a merge on the change page" and "Follow and cancel a merge on the change page", and "Specs archived" of "Requests on the change page". <!-- goalner:TEST-324 -->
- [x] 4.3 Add "Resolve conflicts" to `ChangeMerge.vue`, with its comment in `i18n/en.ts` and `ru.ts` (decision 4). Verify in the system tests with every scenario of `web-client` "Resolve conflicts from the change page", and that text in the comment field stays. <!-- goalner:TEST-325 -->
- [x] 4.4 Show the parts of `ArchiveChangeDialog.vue` by `specs_archived` and `left_to_merge`, and go to the changes screen after archiving. Verify in the system tests with the scenarios of `web-client` "Archiving a change", "Confirmations on the change page" and "Changes screen after archiving", replacing those of "Change page after archiving". <!-- goalner:TEST-326 -->
- [x] 4.5 Add "Reopen" to an archived change's header, and the history line `reopen` in both languages. Verify in the system tests with every scenario of `web-client` "Reopen from the change page". <!-- goalner:TEST-327 -->
- [x] 4.6 Adapt `test/system/changes_test.rb` to "Archived by its agent" of `web-client` "Changes screen kept up to date" and "Failed merge noticed later" of "Merges in the list of archived changes". Verify that the file passes. <!-- goalner:TEST-328 -->
- [x] 4.7 Rewrite the parts of `README.md` about archiving, merging and removing workspaces: the order of the steps, "Resolve conflicts", "Reopen", and restarting the workers after the update. Verify by reading them against the specs. <!-- goalner:TEST-329 -->

## 5. Whole suite <!-- goalner:TEST-330 -->

- [x] 5.1 Go through the whole flow in the running app with a worker and two changes that conflict: archive the specs, merge, resolve, merge again, archive, and see the worktree gone; then reopen a change archived with a conflict. Verify by noting each result in design.md. <!-- goalner:TEST-331 -->
- [x] 5.2 Run `bin/rails test`, `bin/rails test:system`, `bin/openapi-verify`, `pnpm typecheck`, `pnpm policy`, `pnpm test` and `bin/rubocop`. Verify that all pass. <!-- goalner:TEST-332 -->

## Workflow follow-up

- Bring the purposes of `change-merges` and `change-requests` in the main specs in line when archiving: merging comes before archiving.
- Archive the change after review.
