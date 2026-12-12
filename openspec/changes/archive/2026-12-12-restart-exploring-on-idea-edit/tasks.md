## 1. Data model

- [x] 1.1 Add the migration for `change_requests.restart` (boolean, not null, default false), whose down drops the column and deletes `change_events` of kind `restart` (design, Migration Plan); verify that `bin/rails db:migrate` and a rollback succeed and that existing requests read `restart: false`.
- [x] 1.2 Add `restart` to `ChangeEvent::KINDS`, with no phase, paths or agent, as for `block`; verify with `test/models/change_event_test.rb` that a `restart` event is valid without them and invalid with any of them.

## 2. Restart in the model

- [x] 2.1 Add `Change#restart_exploring!(idea:, by:)` (design decisions 2 and 3): in one transaction, create the `restart` event, cancel the open request as `by`, start a new stint when an agent is on the change (new `agent_session_id`, `agent_taken_at` now, `agent_blocked_at` nil, same `agent_id`), save the idea, and create a waiting explore request asked for by `by` with `restart: true`. Verify with `test/models/change_test.rb` for every scenario of `change-requests` "Restart exploring" and "Agent kept across a restart": explore, reply and propose requests, waiting and taken; no open request; blocked; no agent on the change.
- [x] 2.2 Let `idea_fixed_once_exploring` allow an Exploring edit only while `restart_exploring!` runs (design decision 6). Verify that the existing model tests "fixed once exploring starts: changing the idea in any other phase is refused", "the idea and the move out of Idea in one update" and "the same idea again is no change, whatever the phase" in `test/models/change_test.rb` pass unchanged: a plain `save!` in Exploring is still refused.
- [x] 2.3 Check the take path against a restarted change; verify with `test/models/change_request_test.rb` that the agent's next take returns the new explore request with a new session id, that a free agent's take gets nothing while the agent is on the change, that a blocked change's agent gets the request after a restart, and that the change's agent "since" is the restart's time.

## 3. API

- [x] 3.1 Route idea edits in Exploring through `restart_exploring!` in `Api::Projects::ChangesController#update` (design decisions 1 and 6): an agent gets the `:fixed` error, an idea sent with a move to another phase or a change of agent gets a validation error on `idea`, an unchanged idea changes nothing, and Proposed or later is still refused. Rewrite the existing test "fixed once exploring starts: 422 on the idea, the idea unchanged" in `test/controllers/api/projects/changes_controller_test.rb`, where a member's edit in Exploring now restarts, so that it covers the agent's edit instead. Verify with that file for every scenario of `changes` "Idea of a change" and the "Restart" scenario of "Change history", and that "the idea and the phase in one request: the idea is taken as exploring starts" still passes.
- [x] 3.2 Add `restart` to `ChangeRequestSerializer#as_json` (design decision 4); verify with controller tests that a take (`requests_controller_test.rb`) and a lease (`test/controllers/api/runners/leases_controller_test.rb`) return `restart: true` for a restarted explore request and `false` for a request asked for as usual.
- [x] 3.3 Update `docs/openapi.yaml`: the `updateChange` description (the idea is editable in Exploring by people, which restarts exploring; agents still can't edit it after Idea; an idea edit in Exploring can't come with a phase move or a change of agent), the `restart` field in `RequestFields`, and `restart` in `ChangeEvent.kind` and its description. Verify that `bin/openapi-verify` passes and that the MCP tool tests in `test/mcp/` still pass with the new `updateChange` description.

## 4. Worker

- [x] 4.1 Add the `restarted` note to `Worker::NOTES`, worded as in the `agent-worker` delta, and in `run_request` add it when the session is created for a request with `restart`, and leave out `context_lost` for such a request (design decision 5). Verify with `test/worker/run_test.rb` against the stand-in Goalner for the scenarios "Restarted exploring" and "Restarted request continued".
- [x] 4.2 Verify with a worker test that a restart during a run stops the run and starts the restarted request in the new session ("Restart during a run"), and that the stopped run's lines go to the cancelled request's output and the new run's lines to the new request's. Teach `test/support/stand_in_goalner.rb` to hand out a restarted request if it can't already.

## 5. Change page

- [x] 5.1 Add `restart` to the request type and `"restart"` to `ChangeEvent["kind"]` in `app/frontend/api/types.ts`; verify that `pnpm typecheck` passes.
- [x] 5.2 Make the idea editable in Exploring and confirm a restart in `ChangePage.vue` (design decision 7): the `ConfirmDialog` names the agent while it has taken the request, cancelling keeps the draft, and saving an unchanged idea asks nothing. Rewrite the existing system test "idea fixed: in Exploring the idea is shown without an edit action" in `test/system/change_page_test.rb` for a change in Proposed. Verify with system tests in that file for "Edit the idea while exploring", "Confirmation names the agent", "Restart not confirmed" and the rewritten "Idea fixed".
- [x] 5.3 Show the `restart` history line with the `undo` icon, "{actor} edited the idea and restarted exploring", and add the English and Russian texts for the line and the dialog. Verify that the i18n test passes with both languages holding the same keys, and that the "Edit the idea while exploring" system test sees the line.

## 6. Docs and end to end

- [x] 6.1 Update the README's paragraph on the idea ("fixed once exploring starts") and the "Running agents" list to say that editing the idea in Exploring restarts exploring with the same agent in a new conversation; verify by reading both sections.
- [x] 6.2 Run Fish through `bin/goalner-worker` on a change of the TEST board: start exploring, edit the idea while the run works, and confirm. Verify that within 30 seconds the terminal shows the run stopping and a new session starting with the "restarted" note, that the Log tab shows the two requests separately, and that the thread shows the restart line. Record the result in design.md.

## Workflow follow-up

- Archive the change after review, syncing the deltas into `changes`, `change-requests`, `agent-workspaces`, `agent-worker` and `web-client`.
