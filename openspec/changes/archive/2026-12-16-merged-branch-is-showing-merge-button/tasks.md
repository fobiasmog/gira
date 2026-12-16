# Tasks

## 1. Check before merging <!-- goalner:TEST-116 -->

- [x] 1.1 In `lib/goalner_worker/merge.rb`, let `prepare` first check whether the branch as a whole would change anything in the target, before any strategy and any fast-forward, and drop the comparisons in `squash` and `merge` that it replaces (design decision 4). Verify with new tests in `test/worker/merge_test.rb` for the scenarios "Squashed by hand before", "Commits that cancel out" (with `main` moved on and where it was) and "First commit already there" of `agent-worker` "Check before merging", of which the first two fail on today's code, and that the rest of `merge_test.rb` and `merging_test.rb` pass. <!-- goalner:TEST-117 -->
- [x] 1.2 Add to the conflict tests in `merge_test.rb` that, by every strategy, no unfinished merge, rebase or cherry-pick is left in the clone, next to the branches and files they already compare, and that an uncommitted edit of another file is kept (design decision 5). Verify that they pass. <!-- goalner:TEST-118 -->
- [x] 1.3 Say in the README's "Merge a change" that the worker first checks whether the branch would change anything and otherwise adds no commit, and that a conflict leaves no commit and no unfinished merge. Verify by reading the section against the specs. <!-- goalner:TEST-119 -->

## 2. Nothing left to merge <!-- goalner:TEST-120 -->

- [x] 2.1 In `app/models/change_merge.rb`, add the rule for when nothing is left to merge, and let `ask!` refuse by it from one read of the latest merge (design decisions 1 to 3), with the two error texts in `config/locales/en.yml` and `ru.yml`. Verify with new tests in `test/models/change_merge_test.rb` for every scenario of `change-merges` "Nothing left to merge", and that a conflict, every other failure reason but `branch_missing`, and a cancelled merge still allow another; and in `test/controllers/api/projects/changes/merges_controller_test.rb` that the response is 422 with the text and creates no merge. <!-- goalner:TEST-121 -->
- [x] 2.2 Adapt the tests that ask for another merge after one that is done into `main` or failed with `branch_missing`, keeping what each of them checks: in `change_merge_test.rb`, `test/controllers/api/projects/changes_controller_test.rb`, `test/openapi/examples_contract.rb` and `test/system/change_page_test.rb`. Verify that `bin/rails test`, `bin/openapi-verify` and `change_page_test.rb` pass, the last but for the check of the button that 3.1 changes. <!-- goalner:TEST-122 -->

## 3. Change page <!-- goalner:TEST-123 -->

- [x] 3.1 In `app/frontend/composables/changes.ts`, add the same rule beside `mergeOpen` and let `canMerge` use it (design decision 1). Verify with `changes.test.ts` for the same cases as 2.1, and with `test/system/change_page_test.rb` for the scenarios "Merged" (without reloading), "Already merged by hand", "Branch gone" and "Merged into another branch" of `web-client` "Merge an archived change", and that a dialog left open while the change was merged shows the refusal. <!-- goalner:TEST-124 -->
- [x] 3.2 Say in the README's "Merge a change" when the button goes away and when it stays, and that after undoing a merge in git you merge by hand. Verify by reading the section against the specs. <!-- goalner:TEST-125 -->
- [x] 3.3 Run the whole suite: `bin/rails test`, `bin/rails test:system`, `bin/openapi-verify`, `pnpm typecheck`, `pnpm policy`, `pnpm test` and `bin/rubocop`. Verify that all pass. <!-- goalner:TEST-126 -->

## Workflow follow-up

- After merging, restart the workers that run from the checkout, so that they use the new check.
- Archive the change after review.
