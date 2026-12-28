## Why

Starting a new project in Goalner takes five manual steps across the app and the terminal:
- create the project in the app;
- add agents to it on the Agents screen;
- give the repository a commit on `main` and run `openspec init`;
- register the clone with `bin/goalner-worker register --clone`;
- restart the workers.

None of the app steps can be scripted, because a personal API token reaches one project and cannot create projects or add agents. One command should do all of it, and that command should be the first piece of a single `gira` tool that later takes in the runner, the worker and the specs commands.

## What Changes

- **New `bin/gira`** command-line tool with command groups from day one: `bin/gira <group> <command>`. The only command for now is `bin/gira project init KEY [PATH] [--title …] [--agent <name>]... [--yes]`.
  - It prepares the folder: it creates the folder, runs `git init -b main` with a first commit, and runs `openspec init` and commits its files to `main`.
  - It creates the project in Goalner, or reuses the one of yours with that short name, and adds the named agents to it.
  - It adds the clone to this machine's runner configuration, and prints what to do next.
  - Without PATH, it asks before working on the current folder. `--yes` skips the question.
  - It uses only Ruby's standard library, and reads `GOALNER_URL` and `GOALNER_TOKEN` as `bin/sync-specs` does.
- **BREAKING:** a personal API token reaches **every** non-archived project its owner is a member of, as it stands at each request, and is no longer created for one project.
  - Existing tokens are widened when this ships.
  - Leaving a project, being removed from it, or its archiving no longer revokes a token; the token just stops reaching that project.
- **Three endpoints open to personal tokens:**
  - creating a project (`createProject`);
  - listing the agents you can see (`listAgents`);
  - adding one of them to a project (`addAgentToProject`).

  They accept only a person's own API token, sent straight to the API. Agent tokens, MCP connection tokens and any request that comes through the MCP server get HTTP 403 `personal_token_only`.
- **MCP:** the API document marks these operations `x-mcp: false`, and the MCP server offers no tool for an operation so marked.
- **Settings → API tokens:** creating a token no longer asks for a project. The list no longer shows one, and says that a token reaches all your projects.
- **`bin/sync-specs --project <id>`** picks the project to sync into. Without the flag, the command works as today when the token reaches exactly one project. When it reaches several, the command stops and lists them with their ids.

## Capabilities

### New Capabilities
- `gira-cli`: the `bin/gira` command-line tool. Covers its command groups, help and errors, how it finds Goalner, and `project init`.

### Modified Capabilities
- `api-tokens`:
  - personal tokens reach all of their owner's projects, and are created without a project;
  - revocation no longer depends on a project;
  - three endpoints open to personal tokens sent straight to the API.
- `projects`: a project can be created with a personal API token.
- `agents`: the agents you can see can be listed, and one added to a project, with a personal API token.
- `mcp-server`: no tool for operations marked API-only; personal tokens used at MCP reach all their owner's projects.
- `api-documentation`: operations that only personal tokens sent straight to the API may call are marked `x-mcp: false`.
- `openspec-sync`: `--project <id>` picks the project.
- `web-client`: the API tokens screen creates tokens without a project.
- `security-baseline`: the cross-project scenario for tokens is restated for tokens that reach several projects.

## Impact

- **Database:** migration dropping `api_tokens.project_id` and rewriting the `api_tokens_kind` check constraint.
- **Models and controllers:**
  - models: `ApiToken`, `Project` (`archive!`, `remove_member!`) and `Current#projects`;
  - `Api::Me::ApiTokensController`, `ApiTokenSerializer` and `ApiTokenAuthentication` (a new opener for personal-token-only actions);
  - `Api::ProjectsController#create`, `Api::AgentsController#index`, `Api::Projects::AgentMembershipsController#create`;
  - `ApiErrors` (`personal_token_only`).
- **API document and MCP:** `docs/openapi.yaml` (three operations, `x-mcp: false`, wording on token reach), its contract examples, and `mcp/lib/goalner_mcp/tool_builder.rb`.
- **Frontend:** `ApiTokensSettingsPage.vue`, `api/apiTokens.ts`, and i18n `en` and `ru`.
- **Command-line tools:**
  - new `bin/gira` and `lib/gira/`, which reuse `GoalnerWorker::Api`, `Git` and `Config`;
  - `lib/goalner_sync/` (`--project`, and the address check shared with `gira`).
- **Tests:** token, MCP, OpenAPI contract, sync and the new `test/gira/`.
- **README:** API tokens, the MCP personal-token section, Syncing from a working copy, and Set up a machine.
- **Security:** a leaked read-write personal token now reaches every project of its owner, and can create projects and add the owner's agents to them. Agents and MCP clients cannot do either.
