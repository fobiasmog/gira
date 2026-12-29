# Tasks

## 1. New session when implementing is taken <!-- goalner:TEST-358 -->

- [x] 1.1 In `app/models/change_request.rb`, make `taken_by!` give the change a new `agent_session_id` when the request's kind is `implement`, leaving `agent_taken_at` as it is for an agent already on the change (design decisions 1 to 3), and update its comment and those of `app/models/change.rb` that say the session lasts as long as the stint. Verify with tests in `test/models/change_request_test.rb` for the four new scenarios of `agent-workspaces` "Session of a stint", and that the existing session tests there pass. <!-- goalner:TEST-359 -->
- [x] 1.2 In `docs/openapi.yaml`, say in the take's description and in both descriptions of `session_id` that taking an implement request gives the stint a new session. Verify that `bin/openapi-verify` passes. <!-- goalner:TEST-360 -->

## 2. Worker starts implementing with the skill <!-- goalner:TEST-361 -->

- [x] 2.1 In `lib/goalner_worker/worker.rb`, begin the prompt that creates an implement request's session with `/openspec-apply-change <change name>` and a blank line, and add no "context lost" note for implement requests (design decisions 4 and 5). Verify with tests in `test/worker/run_test.rb` for each scenario of `agent-worker` "Implement in a new conversation", with the stand-in Goalner naming a new session for the implement request, and that `test/worker/restart_test.rb` passes. <!-- goalner:TEST-362 -->
- [x] 2.2 In `lib/goalner_worker/instructions.md`, say that implementing starts a new conversation, that `propose` and `reply` leave every decision in the OpenSpec files, and that `implement` finishes with questions where the skill would pause and ask (design decision 6). Verify that `test/worker/run_test.rb` and `test/worker/merge_test.rb`, which read the file, pass. <!-- goalner:TEST-363 -->
- [x] 2.3 In `README.md`, describe the new session and its first prompt at step 3 of the worker's run, and that an interrupted implement request continues in its own session. Verify by reading the section against the specs. <!-- goalner:TEST-364 -->

## 3. Whole suite <!-- goalner:TEST-365 -->

- [x] 3.1 Run `bin/rails test`, `bin/rails test:system`, `bin/openapi-verify`, `bin/rubocop` and `openspec validate implement-with-new-context`. Verify that all pass. `openspec validate --strict` warns about the length of requirements that were long before this change; verify that it reports nothing else. <!-- goalner:TEST-366 -->

## Workflow follow-up

- Archive the change after review.
