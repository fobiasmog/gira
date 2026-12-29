# Tasks

## 1. Continue the merge on the server <!-- goalner:TEST-367 -->

- [x] 1.1 Extract the checks of `ChangeMerge.ask!` and add `ChangeMerge#resolve!`, which creates the reply request, the comment and the waiting merge linked to the request, or nothing (design decisions 1 and 2), with the texts of its refusals in both locales. Update the comments of `ChangeMerge`, `ChangeRequest#merge_after` and `close!` that say that no new merge is linked to a request. Verify in `test/models/change_merge_test.rb` with the scenarios of `change-merges` "Resolve the conflicts of a merge" and "Continued merges wait for their request", except those about tokens and late comments, that an ordinary comment creates only its reply request, and that the existing tests of linked archive merges pass. <!-- goalner:TEST-368 -->
- [x] 1.2 Add `POST /api/projects/:project_id/merges/:id/resolution`, for sessions only (decision 2). Verify in a controller test: a member gets the waiting merge, a token 403, a stranger 404, and each refusal 422 with its text and nothing created. <!-- goalner:TEST-369 -->
- [x] 1.3 Move the link to the reply request that `ChangeRequest#finish!` creates for a late comment (decision 4). Verify in `test/models/change_request_test.rb` with the scenario "Comment while the agent resolves": `ChangeMerge.take!` returns nothing until the second request is done. <!-- goalner:TEST-370 -->
- [x] 1.4 Add `request_id` to `ChangeMergeSerializer` and to `Merge` in `docs/openapi.yaml`, whose texts about waiting and about who asks for merges are brought in line (decision 5). Verify in `changes_controller_test.rb` with the scenarios of `change-merges` "Merge in change responses", with `bin/openapi-verify`, and that the lists run no more queries than before. <!-- goalner:TEST-371 -->

## 2. Instructions of the agent <!-- goalner:TEST-372 -->

- [x] 2.1 Rewrite resolving conflicts under `reply` in `lib/goalner_worker/instructions.md`: only when the change's merge waits for the agent's request, and what follows (decisions 3 and 7). Verify in `test/worker/merge_test.rb` that the instructions name `request_id`, "Resolve conflicts" and both git commands and never tell the agent to merge into the target, and that a merge tried on a branch with the conflict left in place fails with `main` unchanged. <!-- goalner:TEST-373 -->

## 3. Change page <!-- goalner:TEST-374 -->

- [x] 3.1 Add `request_id` to the type `Merge` and the status `resolving` to `mergeStatus`, with its texts and the new toast in `i18n/en.ts` and `ru.ts` (decisions 5 and 6). Verify in `changes.test.ts`: resolving only for a waiting merge linked to the open reply request; waiting for one without a link, or whose request has ended. <!-- goalner:TEST-375 -->
- [x] 3.2 Call the new endpoint from "Resolve conflicts", and show the spinner in `ChangeMerge.vue` while an agent resolves and while the merge runs (decision 6). Verify in `test/system/change_page_test.rb` with every scenario of `web-client` "Resolve conflicts from the change page" and "Progress of a merge on the change page", in English and Russian, and that text in the comment field stays, replacing the assertion that no merge was asked for. <!-- goalner:TEST-376 -->
- [x] 3.3 Bring `README.md` in line: step 3 of finishing a change, the paragraph on "Resolve conflicts" under "Merge a change", and restarting the workers after the update. Verify by reading them against the specs. <!-- goalner:TEST-377 -->

## 4. Whole suite <!-- goalner:TEST-378 -->

- [x] 4.1 Go through the flow in the running app with a worker and two changes that conflict: merge, resolve, and see the page go from the red box to the spinner to merged without pressing "Merge" again; then once with an agent that leaves the conflict in place, where a comment afterwards merges nothing. Verify by noting each result in design.md. <!-- goalner:TEST-379 -->
- [x] 4.2 Run `bin/rails test`, `bin/rails test:system`, `bin/openapi-verify`, `pnpm typecheck`, `pnpm policy`, `pnpm test` and `bin/rubocop`. Verify that all pass. <!-- goalner:TEST-380 -->
