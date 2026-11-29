## 1. Before starting

- [ ] 1.1 Archive `add-runners-and-workspaces` (its task 8.3 settled first), so that `agent-worker` and `agent-runners` exist under `openspec/specs/`; verify that `openspec list --specs` lists both and `openspec validate add-change-run-log --strict` passes.

## 2. Data model

- [ ] 2.1 Add the migration for `request_output_lines` (`change_request_id` with cascade delete, `stream` uuid, `seq`, `text`, `created_at`; unique index on request, stream and seq; index on request and id) and for `output_lines_count`, `output_cut` and `output_at` on `change_requests` (design decision 5); verify that `bin/rails db:migrate` and a rollback succeed, and that the database refuses a second line with the same request, stream and seq.
- [ ] 2.2 Add `ChangeRequest#add_output!(stream:, lines:)`: under a row lock, skip lines already received, cut lines to 4,000 characters, keep at most 20,000 lines and mark the output as cut, and update the count and the time of the last line; verify with model tests for every scenario of "Output of a request" and "Output cap", and "Batch sent again" of "Send output".

## 3. API

- [ ] 3.1 Add `POST /api/runner/requests/:id/output` (design decision 6): 404 unless the request was taken by an agent the runner holds a live lease of, any request or change state accepted, 422 for a malformed batch or more than 1,000 lines, 200 with `received` and `cut`; verify with controller tests for every scenario of "Send output", including 401 for a session and an API token.
- [ ] 3.2 Add `GET /api/projects/:project_id/changes/:change_id/requests`, the change's requests with output, newest first, with step, state, agent, times, line count, cut and last line; verify with controller tests for "Requests with output" and "Not a member", and 403 for an API token.
- [ ] 3.3 Add `GET /api/projects/:project_id/changes/:change_id/requests/:id/output?after=`, up to 1,000 lines after a line id, with `more` and `cut`, for open and archived changes; verify with controller tests for "New lines only", "API token" and "Not a member", and a request of another change being a 404.
- [ ] 3.4 Check that the new read endpoints stay out of the API document and the MCP tools; verify that `bin/openapi-verify` passes unchanged and the MCP tool list test still passes.

## 4. Worker

- [ ] 4.1 Give `Console` an output sink: each printed line, split on newlines, is handed to the sink with the current request's id, and lines are only printed while no request is current (design decision 1); verify with unit tests that events, run text, tool lines and the run's end reach the sink exactly as printed, and that nothing reaches it with no current request.
- [ ] 4.2 Set and clear the current request in `Worker#work`, including when the loop moves on to another request and when `resume_taken_request` continues one (design decision 2); verify with worker tests for "Waiting is not sent" and "Handed another request" against the stand-in Goalner.
- [ ] 4.3 Add the sender thread: a queue, one batch per request at most every 2 seconds, a stream id per process and line numbers per request, retries with backoff from 2 to 30 seconds in order, a 404 dropping the batch, at most 5,000 waiting lines with the oldest dropped, and one last send of up to 5 seconds when the worker stops (design decisions 3 and 4); verify with worker tests for "Run in the app" and "Goalner unreachable for a while", and that a stand-in Goalner that hangs on the output endpoint does not delay the run's end.
- [ ] 4.4 Teach the stand-in Goalner in `test/support/stand_in_goalner.rb` the output endpoint, recording batches and answering 404 or hanging as told; verify that the worker tests above use it.

## 5. Change page

- [ ] 5.1 Add the API client and types for the requests with output and a request's lines (`app/frontend/api/changes.ts`, `types.ts`); verify that `npm run typecheck` passes.
- [ ] 5.2 Replace the two columns of `ChangePage.vue` with one panel and the tabs Thread, OpenSpec and Log: `role="tablist"` with arrow keys, the tab in the query set with `router.replace`, panels kept with `v-show`, and the comment draft kept across tabs (design decision 7); verify with system tests in `test/system/change_page_test.rb` for "Thread first", "Tab in the address", "Comment kept across tabs" and the updated "Review a proposal" and "Archived change", and that the other change page tests still pass.
- [ ] 5.3 Add the `ChangeLog` component: the list of requests with output, the newest open and the others opened on demand, output in a fixed-height `<pre>` as text, the cut notice, and the empty state; verify with system tests for "Earlier requests", "Output is text" and "No output yet".
- [ ] 5.4 Add polling and following: every 2 seconds while the tab is shown, the page is visible, and a request is taken or the newest output got a line in the last 30 seconds; follow the end only when the reader is at it, and offer "Jump to the end" otherwise; mark the tab as live in text while a request is taken; verify with node tests for the polling condition and the at-the-end check, and system tests for "Watch a run" and "Reading back".
- [ ] 5.5 Add the English and Russian texts for the tabs, the live marker, the request lines, the cut notice, the empty state and "Jump to the end"; verify that the i18n test passes, with both languages holding the same keys.
- [ ] 5.6 Check the page with the accessibility system test and at phone width; verify that `test/system/accessibility_test.rb` passes with the change page on each tab and that the page has no horizontal scroll at 375px.

## 6. End to end

- [ ] 6.1 Run Fish through `bin/goalner-worker` on a change of the TEST board with the Log tab open in a browser; verify that the lines appear within seconds of the terminal showing them, that the run's duration and cost line arrives after the request is finished, and record the result in design.md.
- [ ] 6.2 Update the README's "Running agents" section to say that the change page's Log tab shows the worker's output of each request; verify by reading the section.
