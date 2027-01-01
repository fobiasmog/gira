# Tasks

## 1. Server <!-- goalner:TEST-388 -->

- [x] 1.1 Add a migration with the nullable columns `changes.effort` and `change_requests.effort` and their check constraints (design.md, decision 1); verify that it migrates, rolls back and migrates again, and that `db/schema.rb` has both <!-- goalner:TEST-389 -->
- [x] 1.2 Add `Change::EFFORTS`, the validation of the effort and its error messages in `config/locales/en.yml` and `ru.yml`, and keep the effort on a reset; verify in `test/models/change_test.rb` with levels, null, an unknown level, an archived change and a reset <!-- goalner:TEST-390 -->
- [x] 1.3 Copy the change's effort to a request in `ChangeRequest#taken_by!`, and add `#restart_with_effort!` (decisions 1 and 4); verify in `test/models/change_request_test.rb` that a step keeps its effort when taken again, that the next step gets the new one, and every scenario of "Restart a step with the change's effort" that the model decides <!-- goalner:TEST-391 -->
- [x] 1.4 Add `effort` to `ChangeSerializer` and `ChangeRequestSerializer`, accept it in `ChangesController` create and update, refuse it to agents and together with an idea that restarts exploring (decision 3), and describe the fields in `docs/openapi.yaml`; verify in `changes_controller_test.rb`, `requests_controller_test.rb`, the lease tests, `test/mcp/change_tools_test.rb` and the contract tests in `test/openapi` <!-- goalner:TEST-392 -->
- [x] 1.5 Add the session-only route `requests/:id/effort_restart` and its action (decision 4); verify in `requests_controller_test.rb` with a member, a non-member, a person's token and an agent's token, and that the API document contract still passes without it <!-- goalner:TEST-393 -->
- [x] 1.6 Describe the effort and restarting a step in README.md, "Changes" and "Requests and the agent pool", with the fallback for levels a model does not support and the prompt cache cost; verify that the texts match the built behaviour <!-- goalner:TEST-394 -->

## 2. Worker <!-- goalner:TEST-395 -->

- [x] 2.1 Pass `--effort` and remove `CLAUDE_CODE_EFFORT_LEVEL` for runs of a request with an effort (decision 5); verify in `test/worker/run_test.rb` the scenarios of "Effort of a run", letting `test/support/bin/claude` record that variable, and in `restart_test.rb` that a worker started again keeps the effort <!-- goalner:TEST-396 -->
- [x] 2.2 Stop a run whose request comes back with another effort, take again, and continue it with the `effort_changed` note (decision 5); verify in `test/worker/run_test.rb` the scenarios "Restarted by a person", "Same session", "Finished while stopping" and "Effort changed without a restart" <!-- goalner:TEST-397 -->
- [x] 2.3 Continue with the request as last taken in `#after_run` and `#retry_wait`, at once when its effort changed; verify the scenario "Restarted between two runs", and that the existing retry tests still pass <!-- goalner:TEST-398 -->
- [x] 2.4 Describe in README.md, "Start agents", how the worker passes and changes the effort, and that workers have to be updated and restarted; verify that the text matches the built behaviour <!-- goalner:TEST-399 -->

## 3. Web client <!-- goalner:TEST-400 -->

- [x] 3.1 Add the effort to `app/frontend/api/types.ts` and `changes.ts`, with the call that restarts a step, and `components/changes/effort.ts` with the levels and when a restart is offered; verify with `node --test` unit tests and `pnpm run typecheck` <!-- goalner:TEST-401 -->
- [x] 3.2 Build `EffortSlider.vue` (decision 6) with its English and Russian texts; verify that `pnpm run policy` and `pnpm run typecheck` pass <!-- goalner:TEST-402 -->
- [x] 3.3 Put the slider, the note and "Restart step with this effort" on `ChangePage.vue`, and the effort as text for an archived change; verify in `test/system/change_page_test.rb` every scenario of "Effort slider", "Effort on the change page" and "Restart a step from the change page", and that a reload does not move a slider being dragged <!-- goalner:TEST-403 -->
- [x] 3.4 Put the slider in `NewChangeDialog.vue` and pass the effort through every caller of its `create`; verify in `test/system/changes_test.rb` both scenarios of "Effort in the new change dialog", and creating from the board <!-- goalner:TEST-404 -->
- [x] 3.5 Cover the page and the dialog with the slider in `test/system/accessibility_test.rb`, and look at both in the light and dark themes and at a narrow width; verify that the accessibility tests pass and nothing overflows <!-- goalner:TEST-405 -->
- [x] 3.6 Say in the "Reset to idea" dialog that the effort stays too, in English and Russian; verify in the reset tests of `test/system/change_page_test.rb` <!-- goalner:TEST-409 -->

## 4. Whole <!-- goalner:TEST-406 -->

- [x] 4.1 Run a real worker against a development server, move the slider during a step and restart it; verify in the Log tab and in `log/agents/` that the run stopped and the same session went on, and in the process list that it has the new `--effort` <!-- goalner:TEST-407 -->
- [x] 4.2 Run the whole test suite, `pnpm run test`, `pnpm run typecheck`, `pnpm run policy` and `openspec validate model-effort --strict`; verify that all pass <!-- goalner:TEST-408 -->
