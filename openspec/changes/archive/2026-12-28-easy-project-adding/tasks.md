# Tasks

## 1. Personal tokens reach all their owner's projects <!-- goalner:TEST-235 -->

- [x] 1.1 Add the migration that drops `api_tokens.project_id` and its index and rewrites the `api_tokens_kind` check constraint (design.md, Decision 1); its `down` deletes personal tokens, then restores the column, index and old constraint. Verify `bin/rails db:migrate`, `db:rollback` and `db:migrate` again succeed and `db/schema.rb` has no `project_id` on `api_tokens` <!-- goalner:TEST-236 -->
- [x] 1.2 Remove the project from `ApiToken` (association, validation), `Project` (`has_many :api_tokens`, token deletion in `archive!` and `remove_member!`) and give personal tokens `user.projects.kept` in `Current#projects`; cover spec api-tokens "Token reach" and "Token lifetime and revocation" scenarios in `test/models/api_token_test.rb`, `test/models/project_test.rb` and `test/integration/api_token_access_test.rb`, and verify they pass <!-- goalner:TEST-237 -->
- [x] 1.3 Create and list tokens without a project in `Api::Me::ApiTokensController` and `ApiTokenSerializer` (a given `project_id` is ignored); update `test/controllers/api/me/api_tokens_controller_test.rb` for "Successful creation" and "Project the user does not belong to", and verify it passes <!-- goalner:TEST-238 -->
- [x] 1.4 Update the remaining tests that assumed one-project tokens (files, columns of another project, the security-baseline "Foreign id with a token" scenario, token authentication), and verify `bin/rails test` passes <!-- goalner:TEST-239 -->
- [x] 1.5 Reword token reach in `docs/openapi.yaml` (`GET /projects` and the security scheme) and in the README's "API tokens" section (reach, revocation no longer tied to a project), and verify `bin/openapi-verify` passes <!-- goalner:TEST-240 -->

## 2. Endpoints for personal tokens only <!-- goalner:TEST-241 -->

- [x] 2.1 Add `allow_personal_token_access only:` to `ApiTokenAuthentication` and the `personal_token_only` error to `ApiErrors`, refusing agent, connection and run tokens and any request carrying `X-Goalner-Service-Key`, before the read-only check (design.md, Decision 2); cover each refusal and the read-only order in `test/integration/api_token_access_test.rb` and verify it passes <!-- goalner:TEST-242 -->
- [x] 2.2 Open `Api::ProjectsController#create`, `Api::AgentsController#index` and `Api::Projects::AgentMembershipsController#create` with it; add controller tests for spec projects "With a personal token", spec agents "Agents through a personal token" and spec api-tokens "Endpoints for personal tokens only", and verify they pass <!-- goalner:TEST-243 -->
- [x] 2.3 Document `createProject`, `listAgents` and `addAgentToProject` in `docs/openapi.yaml` with `x-mcp: false`, a description of who may call them and the 403 `personal_token_only` response; add their examples to the contract suite and make `test/openapi/parity_contract.rb` check the mark against the personal-token actions both ways; verify `bin/openapi-verify` passes and fails when the mark is removed <!-- goalner:TEST-244 -->
- [x] 2.4 List the three endpoints and the `personal_token_only` row in the README's "API tokens" section, and verify the error table matches `ApiErrors` <!-- goalner:TEST-245 -->

## 3. MCP server <!-- goalner:TEST-246 -->

- [x] 3.1 Make `GoalnerMcp::ToolBuilder` skip operations marked `x-mcp: false`; add a test in `test/mcp/tool_builder_test.rb` that the three tools are absent and a call naming one changes nothing, update the MCP tests that relied on one-project personal tokens ("Another project of the owner", "Project of others"), and verify `bin/rails test test/mcp` passes <!-- goalner:TEST-247 -->
- [x] 3.2 Say in the README's MCP "With a personal API token" section that the token reaches all your projects, and that creating projects and adding agents are not MCP tools <!-- goalner:TEST-248 -->

## 4. API tokens screen <!-- goalner:TEST-249 -->

- [x] 4.1 Drop the project field and column from `ApiTokensSettingsPage.vue` and `project_id`/`project` from `app/frontend/api/apiTokens.ts`, add the "reaches all your projects" line to `en` and `ru`, update the screen's tests for "No project", and verify `pnpm typecheck`, `pnpm test`, `pnpm policy` and the API tokens system test pass <!-- goalner:TEST-250 -->

## 5. bin/sync-specs --project <!-- goalner:TEST-251 -->

- [x] 5.1 Move the `GOALNER_URL` check from `GoalnerSync::Cli#address` into `GoalnerWorker::Address.check!` with unchanged messages (design.md, Decision 5), and verify `bin/rails test test/sync` passes unchanged <!-- goalner:TEST-252 -->
- [x] 5.2 Add `--project <id>` to `bin/sync-specs` and pick the project in `GoalnerSync::Sync#project` as spec openspec-sync "The token's project" says, listing the reachable projects when it cannot; cover "Invalid project id", "Personal token", "One project reached", "Token of several projects" and "Project out of reach" in `test/sync/sync_specs_test.rb`, and verify it passes <!-- goalner:TEST-253 -->
- [x] 5.3 Update the usage text, the `bin/sync-specs` header comment and the README's "Syncing from a working copy" section for `--project`, and verify the documented commands match `bin/sync-specs --help` <!-- goalner:TEST-254 -->

## 6. bin/gira skeleton <!-- goalner:TEST-255 -->

- [x] 6.1 Add `bin/gira` and `lib/gira/cli.rb` with the groups table, listing, `help`/`--help`, per-command `--help` and unknown group, command and option errors (design.md, Decision 4), using Ruby's standard library only; cover spec gira-cli "Command groups" and "Unknown groups, commands and options" in `test/gira/cli_test.rb`, run as a process without the bundle, and verify it passes <!-- goalner:TEST-256 -->
- [x] 6.2 Add `test/support/gira_harness.rb` on the pattern of `sync_specs_harness.rb`: temporary folders, a private `XDG_CONFIG_HOME`, a stub `openspec` on `PATH`, the test application or a scripted Goalner, and a way to feed the confirmation answer; verify a smoke test runs `bin/gira project init --help` through it <!-- goalner:TEST-257 -->

## 7. gira project init: checks before changes <!-- goalner:TEST-258 -->

- [x] 7.1 Parse `project init KEY [PATH] [--title] [--agent]... [--yes]`, validate KEY, default the title to the folder's name, and ask for confirmation without PATH (only `y`/`yes`; refuse without a terminal unless `--yes`); cover "Project init arguments" and "Confirmation for the current folder" scenarios and verify they pass <!-- goalner:TEST-259 -->
- [x] 7.2 Check `GOALNER_URL` and `GOALNER_TOKEN` with `GoalnerWorker::Address` and `GET /api/me`; cover "Goalner address and token" scenarios and verify nothing is changed in each <!-- goalner:TEST-260 -->
- [x] 7.3 Plan before acting (design.md, Decision 6): projects with KEY, agents by name or id, the folder (inside another repository, no `main`, OpenSpec missing on another branch, no `openspec` command) and the runner configuration and clone conflicts; cover every "Checks before changes" scenario and "Short name taken by another clone", asserting the folder, Goalner and `runners.yml` are unchanged, and verify they pass <!-- goalner:TEST-261 -->

## 8. gira project init: the steps <!-- goalner:TEST-262 -->

- [x] 8.1 Prepare the repository: create the folder, `git init -b main`, point an unborn HEAD at `main`, and make the empty first commit; cover "Prepare the repository" scenarios and verify they pass <!-- goalner:TEST-263 -->
- [x] 8.2 Set up OpenSpec: run `openspec init --tools claude --scope project`, then commit with `--only` exactly the paths that were clean before and dirty after, naming paths left uncommitted; cover "Set up OpenSpec" scenarios with the stub `openspec`, and verify they pass <!-- goalner:TEST-264 -->
- [x] 8.3 Create the project or reuse the only one with KEY, printing its address, and say a read-write token is needed on `insufficient_scope`; cover "Create or reuse the project" scenarios against the test application and verify they pass <!-- goalner:TEST-265 -->
- [x] 8.4 Add the named agents, saying which already are members, and say how to add one when none is named; cover "Add agents to the project" scenarios and verify they pass <!-- goalner:TEST-266 -->
- [x] 8.5 Add the clone to the runner for `GOALNER_URL` in `runners.yml`, or print the register command when there is none; cover "Register the clone" scenarios and verify the file keeps its other clones and its permissions <!-- goalner:TEST-267 -->
- [x] 8.6 Print one line per step and the next steps (start commands with the path of `bin/goalner-worker`, `--url` when several runners are registered, and the restart reminder), and make a second run report every step as already done; cover "Report and next steps" and "Running again" scenarios, including Goalner going away after the repository steps, and verify they pass <!-- goalner:TEST-268 -->
- [x] 8.7 Add a README section "Start a project with bin/gira", and point "Set up a machine" steps 2 and 3 to it, then verify the documented command works against a local Goalner as written <!-- goalner:TEST-269 -->

## 9. Integration <!-- goalner:TEST-270 -->

- [x] 9.1 Run `bin/rails test`, `bin/openapi-verify`, `bin/rubocop`, `pnpm typecheck`, `pnpm test` and `pnpm policy`, and verify all pass <!-- goalner:TEST-271 -->
- [x] 9.2 Against a local Goalner, run `bin/gira project init DEMO <new temporary folder> --agent <an agent>` with a personal token, then verify the project and its agent in the app, the OpenSpec commit on `main`, the clone in `runners.yml`, and that a second run reports everything as already done <!-- goalner:TEST-272 -->
