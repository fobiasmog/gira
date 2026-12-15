## 1. Storage <!-- goalner:TEST-25 -->

- [x] 1.1 Add the migration for `request_tool_results` (`change_request_id` with cascade delete, `call_id`, `offset`, `length`, `size`, `error`, `cut`, `created_at`; unique on request and call id), `call_id` on `request_output_lines`, and `results_size` and `results_cut` on `change_requests` (design decision 6); verify that `bin/rails db:migrate` and a rollback succeed, and that the database refuses a second result with the same request and call id. <!-- goalner:TEST-26 -->
- [x] 1.2 Add the result file store: `config.x.tool_results_root` (`storage/tool_results`, and a directory per test process in tests), appending each result as its own gzip member to `<root>/<change id>/<request id>.gz` and reading one back by offset and length (design decision 6); verify with model tests that two results appended in one batch and one in a later batch each read back exactly, and that a missing file or bad bytes read as no result. <!-- goalner:TEST-27 -->
- [x] 1.3 Extend `ChangeRequest#add_output!` with `results:` and call ids on lines: skip results already indexed, cut results to 100,000 characters, drop those past 5,000,000 characters per request and set `results_cut`, write the file and fsync it before inserting the index rows, all under the existing row lock; verify with model tests for "Result sent again" and "Runaway results", for a result cut at 100,000 characters, for "Lines of a tool call", and that an error raised after the file write leaves no index row. <!-- goalner:TEST-28 -->
- [x] 1.4 Remove a change's result directory in an `after_destroy_commit` on `Change`; verify with a model test for "Project deleted" that destroying a project with results removes their files and rows. <!-- goalner:TEST-29 -->
- [x] 1.5 Add `:text` to `filter_parameters` (design decision 8); verify by extending `test/integration/log_filtering_test.rb` with an output batch whose line and result texts do not appear in the log. <!-- goalner:TEST-30 -->
- [x] 1.6 Say in DEPLOYMENT.md that the `goalner_storage` volume holds tool results and needs a backup alongside the database; verify by reading the section. <!-- goalner:TEST-31 -->

## 2. API <!-- goalner:TEST-32 -->

- [x] 2.1 Accept `call_id` on lines and `results` (at most 100) in `POST /api/runner/requests/:id/output`, with a 422 for the whole batch when a line or result is malformed, and `results_received` and `results_cut` in the answer (design decision 7); verify with controller tests for "Lines of a tool call", "Result arrives", "Result sent again" and "Malformed result", and that the existing "Send output" tests still pass. <!-- goalner:TEST-33 -->
- [x] 2.2 Add `call_id` to each line of `GET .../requests/:id/output` and `results_cut` to each request of `GET .../requests`; verify with controller tests for "Lines with their call" and an updated "Requests with output". <!-- goalner:TEST-34 -->
- [x] 2.3 Add `GET .../requests/:request_id/output/calls/:call_id`, answering `{ text, error, cut }` or 404, session only; verify with controller tests for "Read a result", "No result yet", "Not a member" and "API token", a call of another change's request being a 404, and an unreadable file being a 404. <!-- goalner:TEST-35 -->
- [x] 2.4 Check that the new and changed endpoints stay out of the API document and the MCP tools; verify that `bin/openapi-verify` passes unchanged and the MCP tool list test still passes. <!-- goalner:TEST-36 -->

## 3. Worker <!-- goalner:TEST-37 -->

- [x] 3.1 Replace `Console#tool_summary` with the per-tool lines of design decision 2: never cut, a detail of several lines printed on as many lines indented under its first character, and every line handed to the sink with the call id; verify with console tests for "Long command", "Command of several lines" and "Search", and that replaying `log/agents/2/4.jsonl` prints every Bash command whole. <!-- goalner:TEST-38 -->
- [x] 3.2 Turn `tool_result` blocks of `user` messages into results handed to the sink and never printed: text as the agent received it, images as `[image]`, the failed mark, a cut at 100,000 characters, and for Edit, MultiEdit, Write and NotebookEdit the change built from the kept input (design decisions 1 and 3); verify with console tests for "Command output", "Failed call", "Long result", "Edit" and "Failed edit", and for a subagent's call. <!-- goalner:TEST-39 -->
- [x] 3.3 Hide the secrets the worker knows: `Console` replaces each run token with `[run token]` and the runner's secret with `[runner secret]` in every printed line and every result, and `Worker` adds each token on `lease!` and `lease_again!` and the runner's secret at start (design decision 4); verify with tests for "Environment printed", "Runner configuration read" and "Other secrets", and that a terminal line holding the token shows `[run token]`. <!-- goalner:TEST-40 -->
- [x] 3.4 Give `OutputSender` a results queue of its own: at most 5,000,000 characters with the oldest dropped, never dropping lines, at most 100 results and about 1,000,000 characters of results per batch, results retried and sent on stop with their batch (design decision 5); verify with sender tests for "Goalner unreachable during long output", a batch with results and no lines, and a full results queue leaving the lines queue untouched. <!-- goalner:TEST-41 -->
- [x] 3.5 Teach the stand-in Goalner in `test/support/stand_in_goalner.rb` to record results and call ids; verify with the worker test for "Run in the app", updated so the `Read` line carries its call id and the call's result reaches the stand-in. <!-- goalner:TEST-42 -->

## 4. Log tab <!-- goalner:TEST-43 -->

- [x] 4.1 Add `call_id` to `OutputLine`, `results_cut` to `RequestWithOutput`, a `ToolResult` type and `changesApi.toolResult` (`app/frontend/api/types.ts`, `changes.ts`); verify that `pnpm typecheck` passes. <!-- goalner:TEST-44 -->
- [x] 4.2 Add a pure grouping of a request's lines into plain lines and calls to `app/frontend/composables/changeLog.ts`; verify with node tests (`pnpm test`) for consecutive lines of one call, two calls in a row, a call straddling two pages, and lines with no call id. <!-- goalner:TEST-45 -->
- [x] 4.3 Render calls in `ChangeLog.vue` as buttons with `aria-expanded` and `aria-controls`, the box as a `<div>` keeping the font and wrapping, and an opened result in a nested, height-limited `<pre>` of text nodes that says when the call failed or was cut (design decision 9); verify with system tests in `test/system/change_page_test.rb` for "Open a command's output", "Keyboard", "Call of several lines", "Failed call", "Result is text" and "Output from before tool results", and that "Watch a run" and "Reading back" still pass. <!-- goalner:TEST-46 -->
- [x] 4.4 Show the not-yet and not-kept states, and ask again for open calls with no result on each poll while the request is taken; verify with system tests for "Command still running" and "Result dropped". <!-- goalner:TEST-47 -->
- [x] 4.5 Add the English and Russian texts for failed, cut, loading, not yet and not kept; verify that `app/frontend/i18n/i18n.test.ts` passes with both languages holding the same keys. <!-- goalner:TEST-48 -->
- [x] 4.6 Check the tab with a result open in the accessibility system test and at phone width; verify that `test/system/accessibility_test.rb` passes and the page has no horizontal scroll at 375px with a long command and a long result open. <!-- goalner:TEST-49 -->
- [x] 4.7 Update the README's "Running agents" section to say that the Log tab opens a tool call to show its result; verify by reading the section. <!-- goalner:TEST-50 -->

## 5. End to end <!-- goalner:TEST-51 -->

- [x] 5.1 Run Fish through `bin/goalner-worker` on a throwaway change of the TEST board with the Log tab open, on a request that runs a long command, a heredoc, a failing command, an Edit and `env`; verify that the terminal and the tab show every command whole, that each call opens to its result in the tab (the heredoc as one control, the failure marked, the Edit as its change, `env` with `[run token]`), and that the terminal shows no results; record the result in design.md. <!-- goalner:TEST-52 -->
- [x] 5.2 Compare the run's result file under `storage/tool_results/` with the request's `results_size`; verify that the file is smaller than the characters it holds, and record both in design.md. <!-- goalner:TEST-53 -->

## 6. Failed calls in red <!-- goalner:TEST-54 -->

- [x] 6.1 Add `failed_calls` to each request's `output` in `GET .../requests` (the ids of its calls whose result failed, in the order they arrived) and to `RequestWithOutput` in `app/frontend/api/types.ts` (design decision 7); verify with a controller test for "Failed calls listed" and that `pnpm typecheck` passes. <!-- goalner:TEST-55 -->
- [x] 6.2 Show a failed call's lines in `ChangeLog.vue` in `--color-danger`, with a visually hidden "Failed" in the button's accessible name, marked on the next poll when the call fails after its lines are shown (design decision 9); verify with system tests for "Failed command in red" and "Fails while shown", and that `test/system/accessibility_test.rb` still passes. <!-- goalner:TEST-56 -->

## Workflow follow-up

- Archive the change after review, syncing the `agent-worker`, `run-logs` and `web-client` deltas into the main specs.
