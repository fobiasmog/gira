## Context

See proposal.md, Why. The relevant current state:

- **Token reach.** A personal token stores the one project it reaches (`api_tokens.project_id`). The `api_tokens_kind` check constraint requires that column for personal tokens, and `Current#projects` narrows to it. `Project#archive!` and `Project#remove_member!` delete the tokens of that project.
- **Session-only actions.** Creating a project (`Api::ProjectsController#create`), listing the agents a user can see (`Api::AgentsController#index`) and adding an agent to a project (`Api::Projects::AgentMembershipsController#create`) are session-only: `ApiTokenAuthentication` answers any token 403 `token_not_allowed`.
- **Telling MCP calls apart.** The MCP server sends `X-Goalner-Service-Key` with every API request. This is how the API already tells MCP calls from direct ones for agent tokens.
- **MCP tools.** `GoalnerMcp::ToolBuilder` makes one tool per JSON operation of `docs/openapi.yaml`.
- **Command-line tools.** `bin/goalner-worker` and `bin/sync-specs` use only Ruby's standard library, and share `GoalnerWorker::Api`, `GoalnerWorker::Git` and `GoalnerWorker::Config`. `bin/sync-specs` holds the `GOALNER_URL` check, and its tests run it as a process against the test application or a scripted Goalner (`test/support/sync_specs_harness.rb`).

## Goals / Non-Goals

**Goals:**
- One command, `bin/gira project init`, that leaves a repository and a Goalner project ready for agents.
- A `gira` layout that later groups (`runner`, `worker`, `specs`, `login`) join without rework.
- Personal tokens that act for their owner across all of the owner's projects. Agents and MCP clients can still neither create projects nor move agents.

**Non-Goals:**
- `gira login`, or any configuration file for `gira`. The tool reads `GOALNER_URL` and `GOALNER_TOKEN` only.
- Moving `bin/goalner-worker` or `bin/sync-specs` under `gira`. Both stay as they are.
- Running workers picking up a new project without a restart.
- Creating agents, or runners, from the command line.
- A limit on projects created per hour.

## Decisions

### 1. Widen tokens by dropping `api_tokens.project_id`

A migration removes the column and its index, and rewrites `api_tokens_kind`. A personal token becomes the row whose `oauth_access_token_id`, `issuer_id`, `channels` and `agent_lease_id` are all null.

In the code:
- `Current#projects` gives personal tokens the same branch as connection tokens: `user.projects.kept`.
- `ApiToken` loses `belongs_to :project` and its validation, and `Project` loses `has_many :api_tokens`.
- `archive!` and `remove_member!` no longer delete tokens.
- `ApiTokenSerializer` drops `project`, and the tokens controller ignores `project_id`.

The migration's `down` cannot give tokens their project back. It deletes the personal tokens, re-adds the column and its index, and restores the old constraint.

*Alternative:* keep the column for old tokens, or add a token kind. You chose to widen existing tokens, and one kind keeps reach rules in one place.

### 2. `allow_personal_token_access only:` in `ApiTokenAuthentication`

A second opener marks actions that accept personal tokens only, and adds them to `token_actions` as well. After the existing `token_not_allowed` check and before the read-only check, an action in that set refuses with 403 `personal_token_only` (new in `ApiErrors`):
- an agent token, a connection token or a run token;
- any request that carries `X-Goalner-Service-Key`, whatever its value.

The order makes an agent's read-only token get `personal_token_only` rather than `insufficient_scope`. The opener is applied to `Api::ProjectsController#create`, `Api::AgentsController#index` and `Api::Projects::AgentMembershipsController#create`. Their bodies and responses do not change. `AgentsController#index` already scopes by `Current.projects`, which is now every project of the owner.

*Alternative:* checks inside each controller. One opener keeps the rule declarative, as `allow_token_access` is, and the contract parity test can read it.

### 3. `x-mcp: false` in the API document, honoured by `ToolBuilder`

`docs/openapi.yaml` documents `createProject`, `listAgents` and `addAgentToProject` with `x-mcp: false` and their 403 `personal_token_only` response. `ToolBuilder#operations` skips operations so marked.

The parity contract (`test/openapi/parity_contract.rb`) also asserts that this mark matches the personal-token set of each controller. The API refuses service-keyed requests anyway (Decision 2), so a missing mark cannot open the endpoints through MCP; it would only list a tool that always fails.

*Alternative:* a hard-coded list of excluded tools in the MCP server. The document is already the MCP server's single source, so the mark belongs there.

### 4. `gira` layout: groups of command classes

- `bin/gira` requires `lib/gira/cli.rb`. `Gira::Cli` holds a table of groups, each mapping command names to classes (`"project" => { "init" => Gira::Project::Init }`).
- Each command class has a one-line summary and a usage text, and is built with `argv`, `env`, `stdin`, `out`, `err` and `dir`, so that tests run it in-process or as a process.
- `Cli` handles listing, `help` and `--help`, and unknown names. A command handles its own options with `OptionParser`.
- Errors raise `Gira::Error`, which prints its message and exits 1, as the worker's CLI does.

*Alternative:* one flat `OptionParser` with subcommand strings. That does not scale to groups and gives poor per-command help.

### 5. Shared client code stays in `lib/goalner_worker/`

`gira` reuses `GoalnerWorker::Api` (with the user agent `gira`), `Git`, `Config` and `Runner`. The `GOALNER_URL` check moves out of `GoalnerSync::Cli#address` into `GoalnerWorker::Address.check!(value)`, used by both tools with unchanged messages. `Git` gains the few helpers `project init` needs: whether a ref has a path (`git cat-file -e main:openspec`), the current branch, the porcelain status, init and commit.

*Alternative:* a new shared library folder. That means more churn for the same code; the move can happen when the worker itself becomes `gira worker`.

### 6. `project init` checks everything, then acts in a fixed order

**Plan (reads only; any failure exits 1 with nothing changed):**
1. Parse the arguments and validate KEY.
2. Without PATH, ask for confirmation (or require `--yes`).
3. Check the address and token, then `GET /api/me`.
4. `GET /api/projects`, to find projects with KEY.
5. `GET /api/agents`, only when `--agent` is given, and match by name (case-insensitive) or id.
6. Inspect the folder: its repository top level, whether it has commits, `main`, the current branch, and whether `main` has `openspec/`.
7. Check `openspec --version` when OpenSpec is to be set up.
8. Load `runners.yml`, which already refuses unsafe permissions, and find the runner for the normalized URL and any clone conflict.

**Act (each step prints "done" or "already done"):**
1. Folder: `mkdir -p`, then `git init -b main` when it has no repository. In an existing repository with no commits whose unborn HEAD is not `main`, point HEAD at `refs/heads/main`, which loses nothing. Then `git commit --allow-empty -m "Initial commit"`.
2. OpenSpec: snapshot `git status --porcelain=v1 -z --untracked-files=all`, run `openspec init --tools claude --scope project .`, and snapshot again. Paths that were clean before and dirty after are added, then committed with `git commit --only -m "Set up OpenSpec" -- <paths>`, which leaves other staged work staged. A path that was already dirty before is left uncommitted, and the command names it.
3. Project: `POST /api/projects`, unless one was found.
4. Agents: `POST /api/projects/:id/agent_memberships` for each agent, after reading the project's members (`GET /api/projects/:id/members`) to say "already a member".
5. Clone: put KEY at the folder's real path into the runner and write the configuration. When there is no runner, print the register command.
6. Report: the start command for each agent and the restart reminder. The start commands use the path of the `bin/goalner-worker` beside `bin/gira`, and add `--url` when several runners are registered.

Repository steps come first because they are the likeliest to fail (git identity, `openspec` errors). The project is created only once they succeed, since a Goalner project can be archived but not deleted. Every step finds its own "already done" state, so running again finishes an interrupted run.

### 7. `bin/sync-specs --project <id>`

`GoalnerSync::Cli` parses `--project` as a positive integer. `Sync#project` picks the listed project with that id, or the single one. Otherwise it stops, listing `id  KEY  title` lines. The message about "a personal token for one project" is replaced, since every personal token now reaches all of its owner's projects.

### 8. API tokens screen

`ApiTokensSettingsPage.vue` drops the project select and the project column, and `api/apiTokens.ts` drops `project_id` and `project`. A short line says that a token reaches all your projects, in `en` and `ru`.

## Risks / Trade-offs

- **A leaked personal token reaches every project of its owner, and can create projects and add the owner's agents to them.** → This was accepted in the thread. Tokens still expire within 365 days, are revoked by a password change, and show their last use. The README's token section says so plainly.
- **Scripts that relied on `GET /api/projects` returning one project** (such as `bin/sync-specs`) change behaviour. → `bin/sync-specs` gets `--project`, and the README's API tokens section states the new reach.
- **`openspec init` output differs between versions**, for example writing outside `openspec/` and `.claude/`. → The command commits by before-and-after status, not by fixed paths.
- **`openspec init --scope project` writes skills into the repository** that the user's global skills might duplicate. → This is wanted: workers run in worktrees of the repository, and the skills must come with it.
- **A project name taken from the folder may be longer than 100 characters.** → Goalner's validation error is shown, and `--title` fixes it.
- **Workers already running do not see the project** until they are restarted. → The command says so. Removing the restart is a later change.

## Migration Plan

1. Deploy with the migration. Every personal token reaches all its owner's projects from the first request after.
2. Restart the MCP server, so that it rebuilds its tool list without the `x-mcp: false` operations. It never had them, so nothing changes for clients.
3. Rollback: roll back the migration, which deletes every personal token (Decision 1), then revert the code. Users create new tokens.
