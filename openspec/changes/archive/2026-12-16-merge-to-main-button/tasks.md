# Tasks

## 1. Merges in the model <!-- goalner:TEST-90 -->

- [x] 1.1 Add the migration for `change_merges`, with its check constraints and the partial unique index for one open merge per change, and for `users.squash_merges` (design decisions 1 and 8, Migration Plan). Verify that `bin/rails db:migrate` and a rollback succeed, and that existing users read `squash_merges: true`. <!-- goalner:TEST-91 -->
- [x] 1.2 Add `ChangeMerge` with its validations and `ChangeMerge.ask!` for archived changes, and `Change#merges` and `#latest_merge` (design decisions 1 and 2), with the error texts in `config/locales/en.yml` and `ru.yml`. Verify with a new `test/models/change_merge_test.rb` for every scenario of `change-merges` "Ask for a merge" that concerns the model, and of "Merges that cannot be done", with branch names such as `--force`, `my branch`, `a..b`, `main@{1}` and `x.lock` refused and `release/2.0` accepted. <!-- goalner:TEST-92 -->
- [x] 1.3 Let `ask!` on an open change ask for the archive request in the same transaction, and let `ChangeRequest#close!` cancel the merge that waits for a request that ends in any state but done (design decisions 2 and 3). Verify with `change_merge_test.rb` for every scenario of "Archive and merge", and for releasing the agent and restarting exploring while the archive request is open. <!-- goalner:TEST-93 -->
- [x] 1.4 Add `ChangeMerge#cancel!`, `.take!(runner:)` and `#finish!` (design decision 4). Verify with `change_merge_test.rb` for every scenario of "Cancel a merge", "Take a merge" and "Outcome of a merge", with files and text beyond their caps cut. <!-- goalner:TEST-94 -->

## 2. API <!-- goalner:TEST-95 -->

- [x] 2.1 Add the session-only endpoints to ask for a merge and to cancel one (design decision 2). Verify with new controller tests under `test/controllers/api/projects/` that a member can do both, that a run token, an API token and an MCP token get 403, that a stranger gets 404, that a comment for an archived change is refused, and that a refusal creates neither a request nor a merge. <!-- goalner:TEST-96 -->
- [x] 2.2 Add the runner endpoints `POST /api/runner/merges/claim` and `POST /api/runner/merges/:id/finish` (design decision 4). Verify with a new `test/controllers/api/runners/merges_controller_test.rb` for every scenario of `agent-runners` "Merge endpoints of runners", and that another runner's merge is a 404. <!-- goalner:TEST-97 -->
- [x] 2.3 Add `merge` to change lists and details, and merge entries to the history (design decision 9), and describe both in `docs/openapi.yaml`. Verify with `test/controllers/api/projects/changes_controller_test.rb` for the scenarios of `change-merges` "Merge in change responses" and `changes` "Merges in the change history", that a list of many changes loads its merges in one query, and that `bin/openapi-verify` and the tests in `test/mcp/` pass with no new tool listed. <!-- goalner:TEST-98 -->
- [x] 2.4 Add `squash_merges` to the profile's reading and updating, and to `Profile` in `docs/openapi.yaml`. Verify with `test/controllers/api/me_controller_test.rb` for both scenarios of `user-profile` "Squash choice", and that `bin/openapi-verify` passes. <!-- goalner:TEST-99 -->

## 3. Worker <!-- goalner:TEST-100 -->

- [x] 3.1 Add `GoalnerWorker::Merge` in `lib/goalner_worker/merge.rb` with the three strategies, the squashed commit's message, the case with nothing to merge and the check that git has `merge-tree --merge-base` (design decisions 5 and 6, Risks). Verify with a new `test/worker/merge_test.rb` on real repositories in a temporary directory, for every scenario of `agent-worker` "Merge strategies" and "Message of a squashed commit". <!-- goalner:TEST-101 -->
- [x] 3.2 Let `Merge` move the target branch, checked out or not, and report each failure (design decision 5). Verify with `merge_test.rb` for every scenario of "Target branch checked out" and "Failed merges change nothing", comparing every branch, `git status` and the files before and after each failure, and with a target being rebased. <!-- goalner:TEST-102 -->
- [x] 3.3 Add the lock on merges to `LocalState`, and `Worker#merge_archived_changes` at the start, in each waiting round and after an archive request (design decision 7), and teach `test/support/stand_in_goalner.rb` the two merge endpoints. Verify with tests that run the worker for every scenario of "Merge archived changes", that a worker handed another request right after archiving merges first, and that a Goalner that answers 404 to the take is treated as having no merge. <!-- goalner:TEST-103 -->
- [x] 3.4 Document merging in the README's "Running agents": what a merge does in the clone, that it pushes nothing and runs no tests, the git it needs, unsigned commits, and restarting workers to use merged worker code. Verify by reading the section against the specs, and that its passage on removing workspaces still holds. <!-- goalner:TEST-104 -->

## 4. Change page <!-- goalner:TEST-105 -->

- [x] 4.1 Add merges and the squash choice to `app/frontend/api/types.ts`, `changes.ts` and `me.ts`, and a `SplitButton.vue` with an example in `ComponentsFixture.vue` (design decision 9). Verify that `pnpm typecheck` passes, and with `test/system/ui_components_test.rb` that the button and its menu work with the mouse and the keyboard and have accessible names. <!-- goalner:TEST-106 -->
- [x] 4.2 Add `MergeDialog.vue` and the choices on the archive button, with the dialog closed when the page moves to another change, and the English and Russian texts. Verify with `test/system/change_page_test.rb` for every scenario of `web-client` "Ways to archive a change", "Merge dialog" and "Squash checkbox", and that the i18n test passes. <!-- goalner:TEST-107 -->
- [x] 4.3 Add `ChangeMerge.vue` with the merge's state, its failure, "Cancel merge" and, on an archived change, "Merge", and keep the page refreshing while a merge is open. Verify with `change_page_test.rb` for every scenario of "Merge an archived change", "State of a merge on the change page" and "Follow and cancel a merge on the change page", with each failure reason shown in both languages. <!-- goalner:TEST-108 -->
- [x] 4.4 Show merges as lines in the thread and in the list of archived changes. Verify with `change_page_test.rb` for "Merges in the thread", and with `test/system/changes_test.rb` for both scenarios of "Merges in the list of archived changes". <!-- goalner:TEST-109 -->

## 5. End to end <!-- goalner:TEST-110 -->

- [x] 5.1 Run `bin/goalner-worker` from this branch's checkout against a local Goalner that runs this branch, with a scratch repository as the project's clone, and go through "Archive and merge" with and without squash, "Archive, rebase and merge", a conflict and "Merge" again after solving it, and an uncommitted edit in the way. Verify in the clone with `git log --graph` and `git status` that each ended as the page says, and record the result in design.md. <!-- goalner:TEST-111 -->
- [x] 5.2 Run the whole suite: `bin/rails test`, `bin/rails test:system`, `bin/openapi-verify`, `pnpm typecheck`, `pnpm policy`, `pnpm test` and `bin/rubocop`. Verify that all pass. <!-- goalner:TEST-112 -->

## Workflow follow-up

- Bring `double-archive-dialog` into `main`, and `main` into this branch, before implementing: both changes touch the dialogs of `ChangePage.vue`. Agents do not merge, so a person does this.
- Archive the change after review.
