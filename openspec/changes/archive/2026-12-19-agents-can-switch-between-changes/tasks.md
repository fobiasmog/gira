## 1. One request in progress, own changes first <!-- goalner:TEST-172 -->

- [x] 1.1 Add a migration that drops the partial unique index `index_changes_on_agent_id_on` (design decision 2), reversible, and update the header comment of `db/migrate/20261118100100_add_agents_to_changes.rb`. Turn the test "the database refuses one agent on two open changes" in `test/models/change_request_test.rb` into one where the database accepts it. Add `ChangeRequest.in_progress_for(agent)` (design decision 1). Make `ChangeRequest.take!` lock the agent's `agents` row before the project's lock (decision 2), and take in the order of decision 3 with a new `reach:` argument, defaulting to the agent's non-archived projects. Update the comments of `take!` and of `Change` that say an agent is on at most one change. Add model tests in `test/models/change_request_test.rb` for these scenarios: <!-- goalner:TEST-173 -->
  - "Request in progress": "Blocked step";
  - "Own changes first": "Waiting request in another project" and "Project out of reach";
  - "Take a request": "Busy agent", "One request at a time", "Step in progress in another project", "Free while waiting for people", "Back to the first change", "Oldest of its own first", "Picked while on another change" and "Blocked change";
  - "Agent of a change": "On two changes".

  Verify that `bin/rails test test/models/change_request_test.rb test/models/change_test.rb` passes.
- [x] 1.2 Pass `Current.projects` as `reach` from `Api::Projects::RequestsController#claim`. Add a test in `test/controllers/api/projects/requests_controller_test.rb`: an agent token whose issuer is not in OPS gets TEST's pool request while the agent has a waiting reply request in OPS. Verify that the file's tests pass. <!-- goalner:TEST-174 -->
- [x] 1.3 Add race tests in `test/integration/request_claim_race_test.rb`, each take in its own thread through the API (design decisions 2 and 11): <!-- goalner:TEST-190 -->
  - "Two projects at once": Fish takes in two projects at the same moment, each with one pool request. One take returns a request and the other none.
  - "Two agents in two projects at once": Fish and Heron each take in both projects at the same moment. Each request is taken once, each agent has at most one request in progress, and every thread ends within 10 seconds.
  - Two agents, each on a change that waits for people, take the only pool request at the same moment. One gets it.

  Verify that the file passes 10 times in a row.
- [x] 1.4 Rewrite the description of `claimRequest` in `docs/openapi.yaml` with the new order, and say that the agent stays on each change it takes while it goes on to others (design decision 9). In `README.md`, "Requests and the agent pool", replace "one change per agent", and say that an agent goes on to other changes while one waits for people and comes back to it first. Verify that `bin/openapi-verify` and `bin/rails test test/openapi test/mcp` pass. <!-- goalner:TEST-175 -->

## 2. A full context blocks one change <!-- goalner:TEST-176 -->

- [x] 2.1 Make `Change.block_for_full_context!` block the change of the agent's request in progress in the project, and answer not blocked without one (design decision 4). Update the comment of `bin/goalner-context-full`. Add tests in `test/models/change_test.rb` or `test/models/change_request_test.rb` for "Full with no step in progress", "Only the change of the step" and "Other changes go on". Verify that they pass, together with the existing tests of "Full context" in `test/controllers/api/projects/requests_controller_test.rb` and `test/bin/goalner_context_full_test.rb`. <!-- goalner:TEST-177 -->
- [x] 2.2 Rewrite the description of `reportContextFull` in `docs/openapi.yaml`: it blocks the change of your request in progress, and your other changes go on. In the README, say that a full context blocks only that change. Verify that `bin/openapi-verify` passes. <!-- goalner:TEST-178 -->

## 3. Leases of an agent on several changes <!-- goalner:TEST-179 -->

- [x] 3.1 Make `AgentLease.lease!` refuse with `workspace_elsewhere` when any open change the agent is on has its workspace active on another runner, and give a session to each such change without one (design decision 5). Add tests in `test/models/agent_lease_test.rb` for "One of its changes elsewhere" and for sessions given to two changes. Verify that the file passes. <!-- goalner:TEST-180 -->
- [x] 3.2 Make `AgentLeaseSerializer#change` the change of the agent's request in progress, in the run token's projects, with that request, or `null`. Add tests in `test/controllers/api/runners/leases_controller_test.rb` for "Several changes and a step in progress", "Changes waiting for people" and "Blocked step". Verify that the file and `test/worker/restart_test.rb` pass. <!-- goalner:TEST-181 -->

## 4. The worker across changes <!-- goalner:TEST-182 -->

- [x] 4.1 Add worker tests in `test/worker/run_test.rb` with the stand-in Goalner (design decision 8): <!-- goalner:TEST-183 -->
  - "Back to the first change": `--resume` with the first change's session in its workspace, without the "interrupted" or "context lost" note;
  - "A new change between two others": a new workspace and `--session-id`;
  - "Another change waits": after a block, the heartbeat hands over another change's reply request, and the worker stops the run and runs it in that change's workspace and session.

  Change `lib/goalner_worker/worker.rb` only where a test shows that it is needed. Verify that `bin/rails test test/worker` passes.

## 5. Screens <!-- goalner:TEST-184 -->

- [x] 5.1 In `Api::Projects::AgentsController#index`, make `working_on` the change of the agent's request in progress, named only in a project the member shares, and add `changes`, the open changes of the project the agent is on (design decision 6). Update `ProjectAgent` in `app/frontend/api/types.ts`. Add tests in `test/controllers/api/projects/agents_controller_test.rb` for "On changes" and "Working in a project the member does not share", and update the existing `working_on` tests. Verify that the file passes and `npm run typecheck` passes. <!-- goalner:TEST-185 -->
- [x] 5.2 Show agent states on the Agents screen and in the pickers: <!-- goalner:TEST-186 -->
  - Make `agentState` read `working_on` as the request in progress, so an online agent whose changes all wait for people is free.
  - Change `agentBusy` and `agents.stateOn` to "working on {change}" in `en.ts` and `ru.ts`.
  - Show the changes an agent is on in `ProjectAgentsPage.vue`, with a new string in both languages.
  - Update the unit tests in `app/frontend/composables/changes.test.ts` and `app/frontend/api/agents.test.ts`.
  - Add system tests for "Agent states" and "Waiting for people" of the Agents screen, and for "Pick an agent" and "Agent waiting for people" of the New change dialog.
  - Mention the list of changes where the README describes the Agents screen.

  Verify that the touched system tests pass after `pnpm exec vite build --mode test`, together with `test/system/accessibility_test.rb`, and that `npm test`, `npm run typecheck` and `npm run policy` pass.
- [x] 5.3 Show the queued line on the change page: <!-- goalner:TEST-187 -->
  - Give the `queued` status line the field `elsewhere` (design decision 7).
  - Add `changePage.queuedWorking` and `changePage.queuedBusy` in `en.ts` and `ru.ts`, and pick them in `statusText`.
  - Add unit tests for `statusLine` in `app/frontend/composables/changes.test.ts` for: working on another change, on a change of an unshared project, on this change, offline, and working on nothing.
  - Add system tests in `test/system/change_page_test.rb` for "Queued for a busy agent" and "Queued while the agent works elsewhere".

  Verify that they pass after `pnpm exec vite build --mode test`, and that `npm test`, `npm run typecheck` and `npm run policy` pass.

## 6. Missing clones <!-- goalner:TEST-191 -->

- [x] 6.1 Add the migration for `agent_leases.cloned_project_ids` (design decision 10). Make `Api::Runners::LeasesController#create` keep the run token's projects named in an optional `clones` body. Add tests in `test/models/agent_lease_test.rb` and `test/controllers/api/runners/leases_controller_test.rb` for "Clones named", "Clones not named" and "Project out of reach" of "Clones of a lease". Verify that both files pass and that `db/schema.rb` holds the column. <!-- goalner:TEST-192 -->
- [x] 6.2 Make the worker name `@runner.clones.keys` in every lease request, at start and in `lease_again!`. Add tests in `test/worker/start_test.rb` with the stand-in Goalner for "Lease at start" and "Lease again". Verify that `bin/rails test test/worker` passes. <!-- goalner:TEST-193 -->
- [x] 6.3 Make Goalner tell a change missing a clone: <!-- goalner:TEST-194 -->
  - add `Change.missing_clone`;
  - give `ChangeSerializer#agent` its `missing_clone`, with the live leases preloaded for the change list;
  - give `ProjectSerializer` its `changes_missing_clone`, counted in one query for the list;
  - pass the lease's clones to `take!` from the claim, and leave projects without a clone out of "Own changes first".

  Add tests:
  - in `test/models/change_request_test.rb` for the scenarios of "Agent without a clone" and for "Project without a clone";
  - in `test/controllers/api/projects/changes_controller_test.rb` and `test/controllers/api/projects_controller_test.rb` for the new fields, and for "Changes missing a clone" of `projects`.

  Document both fields in `docs/openapi.yaml`. Verify that these tests, `bin/openapi-verify` and `bin/rails test test/openapi test/mcp` pass.
- [x] 6.4 Show missing clones in the client: <!-- goalner:TEST-195 -->
  - add the new fields to `app/frontend/api/types.ts`;
  - add `MissingCloneNotice.vue` at the top of `ChangesPage.vue`;
  - mark the project switcher and its menu in `SideNav.vue`, in the full sidebar and the rail;
  - refresh the projects store every 60 seconds with `refresher` while the page is visible;
  - add the strings in `en.ts` and `ru.ts`;
  - say in the README, where it describes `bin/goalner-worker register --clone`, that a missing clone shows on the Changes screen and the project's icon.

  Add unit tests for the store's refresh, and system tests for the scenarios of "Missing clone on the changes screen" and "Project marked for a missing clone". Add a case to `test/system/accessibility_test.rb` with a change missing a clone. Verify that they pass after `pnpm exec vite build --mode test`, and that `npm test`, `npm run typecheck` and `npm run policy` pass.

## 7. Whole suite <!-- goalner:TEST-188 -->

- [x] 7.1 Run `bin/rubocop`, `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`, `bin/rails test`, `bin/rails test:system`, `npm test`, `npm run typecheck` and `npm run policy`, and verify that all pass. <!-- goalner:TEST-189 -->

## Workflow follow-up

- Archive the change after review. `openspec validate agents-can-switch-between-changes --strict` reports only warnings, all for requirements that were already over 500 characters in the main specs before this change. After archiving, check that `openspec validate --specs --strict` reports no new issue.
