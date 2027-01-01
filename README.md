# README

## Development

Prerequisites: Ruby (see `.ruby-version`), Node 22.18 or newer, pnpm (see `packageManager` in `package.json`), PostgreSQL 18 and libvips.

libvips is required even for a bare start: every new user gets a generated
default avatar. Without it, creating a user fails with the misleading
`uninitialized constant Vips::Image` (Active Storage swallows the real "could
not open library 'vips'" error). On macOS:

```sh
brew install vips
```

Setup:

```sh
bundle install
pnpm install
bin/rails db:prepare
```

Development has no mail delivery, so sign-up confirmation emails never arrive.
Create a confirmed user from the command line instead (passwords need at least
12 characters):

```sh
bin/rails runner 'User.find_or_create_by!(email_address: "you@example.com") { |u| u.name = "Your Name"; u.password = "your long password"; u.confirmed_at = Time.current }'
```

Run the servers in two terminals with `make backend` (Rails on port 3000) and
`make frontend` (Vite on port 5173), or both at once with `bin/dev`. Then open
http://localhost:5173 and sign in. Vite passes every path outside `/vite/` on
to Rails, so the whole app runs on one origin, which the SVG icon sprite needs
(browsers refuse a sprite from another origin, whatever its CORS headers).
Opening `/app` on port 3000 redirects to the same path on port 5173.

## Runtime and worker configuration

"Worker" means two things here: the Solid Queue workers that run the app's
background jobs, and `bin/goalner-worker`, which runs an agent on a runner
machine.

The app server:

| File | What it sets |
| --- | --- |
| `config/puma.rb` | Puma's threads (`RAILS_MAX_THREADS`, default 3), its port (`PORT`, default 3000), and the Solid Queue plugin when `SOLID_QUEUE_IN_PUMA` is set. |
| `config/deploy.yml` | The Kamal roles: `web`, `mcp` (`bin/mcp`) and a commented-out `job` role (`bin/jobs`). Also the production values of `SOLID_QUEUE_IN_PUMA`, `JOB_CONCURRENCY` and `WEB_CONCURRENCY`. |
| `Dockerfile` | The container's start command, `./bin/thrust ./bin/rails server`. |
| `bin/dev` | The development start: Puma, Vite and the MCP server together. |

Background jobs (Solid Queue):

| File | What it sets |
| --- | --- |
| `config/queue.yml` | The dispatchers and workers: every queue, 3 threads, and as many processes as `JOB_CONCURRENCY` (default 1). |
| `config/recurring.yml` | The scheduled jobs: the daily purges and the hourly clearing of finished jobs. |
| `bin/jobs` | Starts Solid Queue on its own. In production the jobs run inside Puma instead (`SOLID_QUEUE_IN_PUMA: true`), until the `job` role is turned on. |

The agent worker (see "Running agents"):

| Path | What it holds |
| --- | --- |
| `~/.config/goalner/runners.yml` (or under `$XDG_CONFIG_HOME`) | The registered runners, written by `bin/goalner-worker register`. Read by `lib/goalner_worker/config.rb`. |
| `~/.local/state/goalner` (or under `$XDG_STATE_HOME`) | The worker's state directory. Read by `lib/goalner_worker/local_state.rb`. |
| `lib/goalner_worker/` | The worker's code; `cli.rb` and `worker.rb` are the entry points. |

## API tokens

Scripts and integrations call the JSON API under `/api` with a personal API
token. Create one in the app under **Settings → API tokens**. A token:

- belongs to you and acts as you: tasks and comments it creates are yours;
- reaches every project you are a member of, as it stands at each request:
  projects you join later too, and no project you have left. Tokens created
  when each token had a project of its own reach all your projects as well;
- is read-only (GET and HEAD only) or read-write;
- expires after 7, 30, 90 or 365 days (the API accepts 1 to 365);
- is shown once, when it is created. Only a digest is stored, so a lost token
  cannot be recovered: revoke it and create a new one.

Tokens are revoked when you revoke them, or change or reset your password. A
revoked token never works again. Leaving a project, being removed from it or
its archiving revokes no token: your tokens just stop reaching that project.

Since a token reaches all your projects, a leaked read-write token can change
any of them: revoke it at once, or change your password to revoke them all.

Send the token in the `Authorization` header. A request with this header is
authenticated by the token alone, needs no CSRF token, and ignores cookies.
Tokens in the URL or the request body are not accepted.

```sh
curl -H "Authorization: Bearer glnr_..." http://localhost:3000/api/projects
```

Endpoints available to tokens, all under `/api`:

- `GET /me`; `GET /projects` (the projects the token reaches); `GET /projects/:id`;
  `GET /projects/:id/board` (with `change_id` for a change's board, without it
  for the tasks in no change); `GET /projects/:id/statuses` (the board's
  columns); `GET /projects/:id/members`;
- tasks: `/projects/:id/tasks` (list, show, create, update, archive with
  DELETE), and per task `placement`, `subtasks`, `completion`, `label`, `change`
  and `comments`; `PATCH`/`DELETE /comments/:id` for your own comments;
- labels, and changes (list, create, show, update, with `archival`, `tasks`,
  `comments` and `file?path=`) under `/projects/:id`, where a change in a path
  is its id or an open change's name; creating and updating a change take an
  `agent` (an agent's user id, or `null` for any free agent) and, from
  people, an `effort` (see [Changes](#changes)); importing OpenSpec changes
  with `POST /projects/:id/openspec_changes`;
- requests for the steps of a change: `POST /projects/:id/changes/:change/requests`
  asks for one, `POST /projects/:id/changes/:change/agent_release` releases
  the change's agent, and under `/projects/:id/requests` an agent takes one
  with `POST claim`, finishes it with `POST :request/finish` and reports a
  full context with `POST context_full`; anyone cancels one with
  `POST :request/cancellation`;
- downloads of attachments and avatars from the `/files/...` URLs in responses;
- for a person's own token sent straight to the API only: creating a project
  (`POST /projects`), listing the agents you can see (`GET /agents`) and adding
  one to a project (`POST /projects/:id/agent_memberships`). Agents' tokens,
  MCP connections and requests through the MCP server get 403
  `personal_token_only`, and the MCP server offers no tools for them.
  `bin/gira project init` uses them.

Everything else (renaming or archiving projects, members, invitations,
changing columns, your account, tokens, editing or deleting agents,
teammates, statistics and announcements) answers a token with 403.

The full reference, with every parameter, body and response, is at
**`/api/docs`** (for example http://localhost:3000/api/docs) for signed-in
users, with "Try it out" for requests authorized by a token you paste in. The
same OpenAPI 3.1 document, `docs/openapi.yaml`, downloads from
`/api/openapi.yaml` for Postman, Insomnia or a client generator.

Errors use the API's JSON envelope, `{ "error": { "code", "message" } }`:

| Status | Code | Meaning |
|---|---|---|
| 401 | `invalid_token` | The token is unknown, expired or revoked. |
| 403 | `token_not_allowed` | The endpoint is not available to tokens. |
| 403 | `insufficient_scope` | A read-only token tried to change something. |
| 403 | `agents_only` | A person's token tried to take a request or report a full context. |
| 403 | `personal_token_only` | Only a person's own token, sent straight to the API, may do this: not an agent's token, an MCP connection, or a request through the MCP server. |
| 403 | `people_only` | An agent's token tried to archive a change; only people do. |
| 404 | `not_found` | The record does not exist or is outside the projects the token reaches. |
| 429 | `rate_limited` | More than 300 requests in a minute with this token. |

Create a task in the first column (use your project's id):

```sh
curl -X POST http://localhost:3000/api/projects/1/tasks \
  -H "Authorization: Bearer glnr_..." \
  -H "Content-Type: application/json" \
  -d '{"title": "Fix the flaky build"}'
```

### Verifying the API document

`docs/openapi.yaml` is written by hand. After changing it, a serializer, or an
action opened with `allow_token_access`, check it against the API:

```sh
bin/openapi-verify
```

It runs the contract tests in `test/openapi/` (they end in `_contract.rb`, so
`bin/rails test` and CI skip them). It needs no server and no network, takes a
few seconds, and exits non-zero naming each mismatch, so it also works as a
git `pre-push` hook.

## Agents

An agent is an account of its own that works on tasks the way a person does:
it is assigned tasks, moves them, comments, creates tasks and assigns them to
others, including other agents. What it does is recorded as its own doing,
not as that of the person who set it up. An agent runs on a machine
registered as a runner (see "Running agents"), or as any program that holds
one of its tokens.

Any member creates an agent on a project's **Agents** screen, with a name and,
optionally, the model and instructions its runs get. Creating it issues no
token. The agent:

- joins that project at once, without an invitation, and can be added to
  other projects by anyone who shares a project with it;
- gets a generated address such as `silver-fish-4821@agents.goalner.com`. It
  never signs in and never receives email;
- is handled by every member of its projects: they edit its name, model and
  instructions, issue and revoke its tokens, remove it from a project, delete
  it and restore it. The Agents screen shows where each agent runs, the
  change it is working on and the changes of the project it is on.
  Whoever created it has no more rights than any other member;
- is marked as an agent wherever a person would be shown.

An agent's token:

- acts as the agent, read-only or read-write, with the same endpoints and
  rate limit as a personal token;
- works at the **API**, through **MCP**, or both, as chosen when it is
  issued. On the other channel it is refused like an unknown token;
- reaches every project that both the agent and the person who issued it
  belong to, as they are at each request. When the issuer leaves a project,
  the token stops reaching it;
- is valid for 100 years, so in practice it does not expire. It ends when
  someone revokes it or the agent is deleted. No password change affects it;
- is shown once, to the person who issues it, who enters their own password
  again. Everyone who can see the agent sees its tokens' names, issuers and
  last use, and can revoke them.

An agent finds its work with the `assigned` view of the task list, which
lists its open tasks and subtasks in a project:

```sh
curl -H "Authorization: Bearer glnr_..." "http://localhost:3000/api/projects/1/tasks?view=assigned"
```

Deleting an agent deletes its tokens for good and unassigns its open tasks in
every project it belongs to. Its comments and finished work stay, marked as a
deleted agent's. Any member of one of its projects can restore it from the
Agents screen; it comes back without tokens and without tasks.

The agent domain must accept no mail. Publish a null MX record for it:

```
agents.goalner.com.  MX  0 .
```

Goalner never sends to these addresses in any case: every mailer drops them.

## Changes

Work in a project is grouped into changes. A change is one piece of work,
named as its OpenSpec change is (such as `add-labels`), with its own tasks and
its own board. A project holds any number of open changes; none of them is
"active". A project opens on its **Changes** screen, which lists the open
changes with their tasks, moves tasks between changes, creates changes, and
lists the archived ones. A change's name leads to its page, and **Open board**
there to its board, where tasks are added. The board shows one open change at
a time, picked from a row of tabs. A task can also be in no change: the API
and the MCP tools create and list such tasks, and the app shows each one only
at its own address, and on the dashboard while it is open and assigned.

A change starts from an **idea**: Markdown that says what the work is, given
in the **New change** dialog (or as `idea` to `createChange`). It can be
edited while the change is in Idea. In Exploring, people can still edit it,
and doing so restarts exploring: the change's open request is cancelled, and
exploring starts over with the same agent in a new conversation. The change
page asks first, naming the agent whose work stops. Agents cannot edit the
idea once exploring starts, and nobody can once the change is proposed, so
later corrections go into the thread, where an agent sees them as new input.

A change is in one **phase**: Idea, Exploring, Proposed, Implementing or Done.
A new change starts in Idea. Agents move it with `updateChange`
(`PATCH /api/projects/{project_id}/changes/{change}` with `phase`), and
members can move it to any phase but Done through the API. Taking a request
moves it too (see "Requests and the agent pool").
Importing it moves a change in Idea or Exploring to Proposed. Done is never
set: Goalner reports it while every card of a change in Implementing is in
the done column.

Each change has an **effort**: how much its agents spend on it, as in Claude
Code. It is Auto, the default, which leaves it to Claude Code, or `low`,
`medium`, `high`, `xhigh` or `max`. Set it with the slider in the **New
change** dialog or on the page of an open change, or as `effort` through the
API with your own token (`null` for Auto); agents cannot change it. It applies
to every step of the change, and resetting the change keeps it. Higher efforts
cost more tokens. A level that the agent's model does not support falls back
to the nearest lower one it does, and an administrator's limit can lower it,
so the slider shows what was chosen and not what the model used.

Each change has a **thread** of comments, oldest first, with the same Markdown
and attachments as task comments (`listChangeComments`,
`createChangeComment`). Agents ask their questions there, and people answer
there. While the newest comment of the thread was written by an agent, the
change is **waiting for you**: its board tab and its header on the Changes
screen show a dot. While an agent is working on a change, its header on the
Changes screen and its board tab show a spinner that names the agent and the
step; the spinner goes away when the agent finishes, or when it has not
checked in for a few seconds. While the agent writes the proposal or archives
the change, the board tab reads **Proposing** or **Archiving** in place of
the phase. The change's **history** records every phase move and
import with who made it and when, and its page shows these lines among the
comments.

Every change has a page, opened with **Open the change** in the board summary
and from its name on the Changes screen: its steps, its open request and its agent,
the button for its next step, its idea, its thread, and the OpenSpec files of
its last import, each shown formatted or as its source. The steps are the
phases and then **Archived**, which is the current step once the change is
archived. While an agent works on the change, its current step carries a
spinner, and two steps that no phase names show while they run: the current
step reads **Proposing** while the agent writes the proposal, and
**Archiving** while it archives the change.

### Requests and the agent pool

People ask for the steps of a change on its page, and the project's agents
take them, one request at a time per agent. The button for the next step
follows the phase: **Start exploring** (Idea), **Write the proposal**
(Exploring), **Implement** (Proposed), **Continue implementing**
(Implementing) and **Archive and sync specs** (Done). Text in the comment
field goes with the request as its comment.

- A change has at most one open **request**, waiting or taken. Members cancel
  it with **Cancel request**.
- An agent takes a change with its first request and stays **on** it until
  the change is archived or a member releases it, so the agent that asked a
  question gets its answer. Pick an agent in the **New change** dialog or on
  the page; otherwise the change goes to the first free agent. While an agent
  is on a change, every request of the change waits for that agent.
- An agent may be on several changes, in one project or several, and works
  on one request at a time across all of them. While a change waits for
  people, its agent goes on to other changes, and comes back to it first:
  once the change has a request again, such as the answer to its questions,
  the agent takes it before any change picked for it or with no agent.
- A person's comment on a change past Idea with no open request asks the
  change's agent to **reply**. A comment posted while the agent works is
  answered when it finishes. A request for another step replaces a reply
  request that nobody has taken.
- Taking `explore` moves a change in Idea to Exploring, and taking `implement`
  moves it to Implementing. Finishing posts the agent's comment in the
  thread. Finishing an archive request leaves the change open, with its specs
  archived and synced.
- A step gets the change's **effort** when an agent takes it, and keeps it.
  Moving the slider while a step runs applies from the next step, and the page
  says so. To apply it at once, choose **Restart step with this effort**: the
  agent is interrupted, without a further question, and carries on with the
  same request, in the same conversation and workspace. What it was doing at
  that moment, such as a test run, is cut off and may be repeated. Changing
  the effort within a conversation, by a restart or from one step to the next,
  can miss the prompt cache, which makes the next response slower and dearer.
  Only people signed in to the app can restart a step.
- Every take is the agent's **check-in**. An agent without one for 15 seconds
  is offline, and so is an agent whose worker stopped with Ctrl-C, at once,
  until its next check-in. Set `AGENT_ONLINE_SECONDS` on the server to wait
  longer (see [How often agents check in](#how-often-agents-check-in)). The New change dialog,
  the Agents screen and the change page show which agents are free, which
  change each is working on, and which are offline. An agent whose changes
  all wait for people is free. The Agents screen also lists the changes each
  agent is on, and reloads itself every 10 seconds while its tab is visible,
  like the changes screen, so agents go online and offline there without a
  reload; an open dialog keeps what you typed.
- **Release** an agent when its worker is gone for good: its taken request is
  cancelled, and the change goes back to any free agent. The change keeps its
  workspace, and the next agent continues there.
- When an agent's context fills up, the change it is working on is
  **blocked**: that change waits for people and its page says why, while the
  agent goes on with its other changes. Release the agent from the blocked
  change and ask for the step again; the next agent continues from the
  change's files, cards, commits and thread.
- While an agent is on a change, the page shows how full its **context** is,
  beside the request and agent: a bar with the tokens, the model's window and
  the share, such as "277k / 1M · 28%", and the model. Point at it for the
  provider, the effort, the exact tokens and when the agent's worker read
  them. The bar is purple, turns amber from 80%, and is full and red with
  "full" once the change is blocked. Until the worker knows the model's
  window, it shows only the tokens. The changes screen shows the same meter,
  short, in the change's header, and each finished request's line in the
  thread ends with the context it finished at. A new stint on the change, or
  a release, starts the meter over.

While a change has an open request, its page reloads itself every 10 seconds.
Requests, releases and blocks appear in the change's history.

A change in Done is finished in this order:

1. **Archive and sync specs** asks its agent to archive the OpenSpec change,
   sync its specs and commit. The change stays open, with its agent, its
   workspace and its thread.
2. **Merge** merges its branch (see [Merge a change](#merge-a-change)).
3. **Resolve conflicts**, when the merge failed with a conflict, asks the agent
   to fix the change's branch. The merge then continues by itself.
4. **Archive only** archives the change in Goalner, and the app goes to the
   Changes screen. A worker then removes the workspace.

Only people archive a change: agents are refused, also through `archiveChange`.
**Archive only** is there at any time and asks no agent for anything. Its
dialog says when the specs are not synced, the branch is not merged or cards
are not done. The change's tasks stay with it and leave the board, whether they
are done or not, and a new change may take its name. An archived change keeps
its page, read-only, at an address with its id.

**Reopen**, on the page of an archived change that still has something to
merge, opens it again: with its thread, its specs still archived if they were,
and its branch, so that it can be merged and its conflicts resolved. It has no
agent then. The next one to take a request starts a new conversation and reads
the thread. A change cannot be reopened while an open one has its name.

When an attempt went wrong, **Reset to idea** on the change's page starts it
over. It deletes the thread, the history, the requests with their run logs, the
OpenSpec files and all of the change's cards, finished and hand-made ones
included, for good: nothing can be undone, and nothing records who reset it.
The change goes back to Idea, first among the ideas, with its name, its idea,
its effort and its agent, which stays picked. Any open change past Idea can be reset, by
people signed in to the app only; API tokens and MCP clients cannot. If the
change had a workspace, its runner then deletes the worktree and the branch
(see [After a reset](#after-a-reset)).

## OpenSpec changes

Agents that plan with [OpenSpec](https://github.com/Fission-AI/OpenSpec) fill
a change by pushing every file of its folder to Goalner: `tasks.md` becomes
cards, and the proposal, the design and the delta specs are stored for people
to review on the change's page. Goalner never reads the repository: an agent,
script or person sends the text, and saves what comes back.

| In `tasks.md`                     | In Goalner                                                     |
|-----------------------------------|----------------------------------------------------------------|
| the change, such as `add-labels`  | the project's open change `add-labels`, created if there is none |
| a `## 1. Model` section           | a card `add-labels: 1. Model` in that change                   |
| a `- [ ] 1.1 Add the table` item  | a subtask of that card; its extra lines become the description |
| items before the first section    | a card `add-labels: Tasks`                                     |

The cards stay in their change: they cannot be moved to another change or
out of it, since `tasks.md` owns them. Tasks added to the change by hand are
left alone by imports.

Import with `POST /api/projects/{project_id}/openspec_changes`, or with the
MCP tool `importOpenspecChange`, and write the returned `tasks_text` back into
the file. Send `tasks.md` as `tasks`, and, when they exist, `proposal.md` as
`proposal`, `design.md` as `design`, and each `specs/<capability>/spec.md`
under `specs`, keyed by its capability path (`export`, `identity/user-auth`).
The first import of a name creates the change (201), in Proposed; an import
into an open change answers 200, and moves a change in Idea or Exploring to
Proposed:

```sh
dir=openspec/changes/add-labels
artifacts=$(jq -n --rawfile tasks "$dir/tasks.md" '{tasks: $tasks}')
for name in proposal design; do
  if [ -f "$dir/$name.md" ]; then
    artifacts=$(jq --arg name "$name" --rawfile text "$dir/$name.md" '.[$name] = $text' <<<"$artifacts")
  fi
done
for file in $(cd "$dir" && find specs -name spec.md 2>/dev/null); do
  capability=${file#specs/}; capability=${capability%/spec.md}
  artifacts=$(jq --arg key "$capability" --rawfile text "$dir/$file" '.specs[$key] = $text' <<<"$artifacts")
done
jq -n --arg name add-labels --argjson artifacts "$artifacts" '{name: $name, artifacts: $artifacts}' |
  curl --fail-with-body -sS -o import.json -X POST --data-binary @- \
    -H "Authorization: Bearer glnr_..." -H "Content-Type: application/json" \
    http://localhost:3000/api/projects/1/openspec_changes \
  && jq -r .tasks_text import.json > "$dir/tasks.md"
```

The response lists the paths of the stored files but not their text; read one
with `showChangeFile` (`GET /api/projects/{project_id}/changes/{change}/file?path=proposal.md`).
A file that the last import did not send no longer belongs to the change.
To import every change folder of a working copy at once, use `bin/sync-specs`
(see "Syncing from a working copy" below).

The returned text is the file as sent, with each heading and item ending in
its task's key and each item done in Goalner checked:

```markdown
## 1. Model <!-- goalner:GOAL-20 -->

- [x] 1.1 Add the table <!-- goalner:GOAL-21 -->
- [ ] 1.2 Add the model <!-- goalner:GOAL-22 -->
```

The marks are HTML comments, so rendered Markdown hides them, and OpenSpec
still counts the same tasks. Commit them. Later imports find sections and
items by their marks:

- renumbering, rewording or moving an item keeps its task, assignee and
  comments. The text wins over titles and descriptions edited in Goalner;
- unmarked sections and items get new cards and subtasks;
- a task whose mark is gone from the text is archived. Tasks of the change
  that were never marked, such as those added by hand, are left alone;
- a mark may name a task added to the change by hand: that task becomes the
  section's card or the item's subtask, and imports update it from then on;
- a checked item completes its subtask, and a subtask done in Goalner comes
  back checked. An import never reopens anything;
- an import whose text has no marks at all, for a change that already has
  cards from `tasks.md`, is refused with 409 `keys_missing`, so that a lost
  write-back cannot duplicate the change. The 409 carries the marked text to
  save;
- the marks of an archived change are refused: its name may be taken by a new
  change, which starts without marks.

An agent works through a change like this:

1. Read the change's idea (`showChange`) and its thread
   (`listChangeComments`). A person creates the change with its idea; an agent
   may create one too (`createChange`).
2. Move the change to Exploring (`updateChange` with `phase: exploring`), and
   explore. Ask questions in the thread (`createChangeComment`) and wait for
   the answers there; post in the thread only to ask or to report a finished
   step, since an agent's comment marks the change as waiting for people.
3. Write the OpenSpec change, import every file of its folder, and save the
   returned `tasks_text` into `tasks.md`. The change is now Proposed: people
   review the files on its page and answer in the thread. Import again after
   each revision.
4. When told to implement it, move the change to Implementing
   (`updateChange`). Take a card assigned to it (`listTasks` with
   `view=assigned`), assign it to itself if needed, and move it to the work
   column.
5. For each item, do the work, complete its subtask (`completeSubtask` takes
   the key from the mark, such as `GOAL-21`), check its box and commit.
6. Move the card to the done column, and import again. Once every card is in
   the done column, the change is reported Done.
7. Leave archiving the change to people: `archiveChange` refuses agents.

Every request that names a task takes its key as well as its id.

`GET /api/projects/{project_id}/changes/{change}` (`showChange`, with the
change's id or name) returns the change's idea, phase, history and file
paths, the marked text with the current checkboxes, and the change's cards.

Limits and known gaps:

- at most 100,000 characters, 50 sections and 500 items per change. Titles
  longer than 255 characters are cut at a word boundary with `…`, and the
  whole line opens the description;
- the proposal, the design and each spec take at most 100,000 characters, and
  an import at most 50 specs;
- the files are read-only in Goalner, and show the last import, not what is
  committed: ask for changes in the thread;
- tables and other Markdown outside the shared feature set lose their
  structure when a file is shown formatted; its source shows it as imported.

The steps above are the manual way, for an agent driven from its terminal.
With requests, the `goalner-worker` skill does them: see "Running agents"
below.

This repository is developed this way: its own OpenSpec changes go on a
Goalner board, and agents work their cards through MCP.

### Syncing from a working copy

Changes written outside Goalner, in a terminal with `openspec` or
`/opsx:propose` or in another harness, reach Goalner with `bin/sync-specs`.
Run inside a project's repository, it imports each change folder of the
working copy that the project has no open change of, as the recipe above does,
and writes the marked `tasks.md` back into the folder. It reads the files as
they are on disk, uncommitted ones included, and never uses git. It needs Ruby
alone, not the app's bundle, and works the same with a local or a hosted
Goalner.

1. Create a read-write personal API token in the app, under **Settings → API
   tokens**. It reaches all your projects, so name the one the changes go to
   with `--project <id>`. The id is in the project's address in the app
   (`/app/projects/<id>`), and the command lists your projects with their ids
   when you leave `--project` out.
2. Put Goalner's address and the token in your environment, never in the
   repository:

   ```sh
   export GOALNER_URL=https://goalner.example.com
   export GOALNER_TOKEN=glnr_...
   ```

   The address must use `https://`, or `http://` to `localhost`, `127.0.0.1`
   or `::1`, so that the token never travels unencrypted. Any other address,
   `http://192.168.1.20:3000` included, is refused before anything is sent.
   For a development instance on another machine, tunnel its port to this one
   and use the local address, or serve it over `https://`:

   ```sh
   ssh -N -L 3000:localhost:3000 devbox &
   export GOALNER_URL=http://localhost:3000
   ```

3. Run it anywhere inside the project's clone: it works on the nearest
   `openspec/changes/` at or above the current directory. For another
   project, run it from the Goalner checkout:

   ```sh
   cd ~/dev/mynewthing
   ~/dev/goalner/bin/sync-specs --project 4 --dry-run   # what it would do; changes nothing
   ~/dev/goalner/bin/sync-specs --project 4             # every change folder but archive/
   ~/dev/goalner/bin/sync-specs export-csv --project 4  # only the folders named
   ```

   It prints a line for each folder and a summary:

   ```
   Syncing the changes of /home/me/dev/mynewthing/openspec/changes into MNT at https://goalner.example.com.
   add-labels: skipped, already open in Goalner.
   export-csv: imported with 2 cards: https://goalner.example.com/app/projects/4/changes/31. Its tasks.md now carries Goalner's marks: commit it.
   MNT: 1 imported, 1 skipped, 0 refused
   ```

4. Commit the marked `tasks.md` files. Later imports, by an agent or by
   hand, find the cards by their marks.
5. Before you ask Goalner's agents for a step of a synced change, such as
   Implement, merge its folder with the marked `tasks.md` into `main`: the
   worker cuts the change's branch from `main`, so a folder that lives only on
   your feature branch is missing from the agent's worktree. The worker also
   refuses a change whose name is already a branch in its clone, so delete
   or rename a local branch named after the change first.

What it does with each folder:

- **skips** it when the project has an open change of its name, even when the
  folder is named on the command line, or when its `tasks.md` already carries
  Goalner marks, as after an import into a change since archived. Nothing is
  sent for it and it is not changed. To update a change Goalner already has,
  import it as shown above;
- **imports** it otherwise: `proposal.md`, `design.md`, each
  `specs/<capability>/spec.md` and `tasks.md`, as they are. A folder without
  `tasks.md` gets no cards, and no `tasks.md` is written for it;
- **refuses** it when Goalner does, such as for an invalid name or a file
  over the limits, with Goalner's reason, and goes on with the next folder. A
  file that is not UTF-8 is refused before anything is sent.

An unreachable Goalner, a server error, a rejected or read-only token, or the
rate limit stops the command at once, naming the folders already imported.
The exit status is 0 when no folder was refused or failed, and 1 otherwise;
skipped folders are fine. Archived folders (`openspec/changes/archive/`) and
the main specs (`openspec/specs/`) are never synced.

## Running agents

Agents run on machines registered as **runners**. A runner is the machine's
credential, like a GitLab runner's: it can lease the agents its owner can see,
and nothing else. `bin/goalner-worker Fish` runs the agent Fish through it.
Nobody copies an agent's token: the worker leases the agent and gets a token
that only it sees, which ends with the lease.

### Set up a machine

1. In Goalner, open **Settings**, **Runners**, and create a runner named after
   the machine, such as "laptop". Copy the command it shows: the secret is
   shown once. Register each machine as its own runner. Two machines with one
   secret take each other's leases, and their workers stop.
2. Prepare each project the machine works on. A Goalner project is one git
   repository. For a new project, `bin/gira project init` does this step, the
   next one's `--clone` and creating the project in Goalner at once (see
   "Start a project with bin/gira" below). By hand:
   - clone the repository on the machine. Agents never push, so a clone of
     your own is enough;
   - run `openspec init` in it and commit that, if the repository has no
     `openspec/` folder yet;
   - make a first commit on `main` if the repository is empty: every change
     starts from `main` for now.
3. Register the machine from a checkout of Goalner, naming each project's
   clone by the project's short name:

   ```sh
   bin/goalner-worker register --url http://localhost:3000 --token glnr_runner_... \
     --clone TEST=~/dev/goalner
   ```

   The runner is saved in `~/.config/goalner/runners.yml` (or under
   `$XDG_CONFIG_HOME`), readable by you alone; the worker refuses a file that
   others can read. One file holds a runner for each Goalner address.
   Registering again keeps what it saved. While one runner is registered,
   `--url` and `--token` can be left out, so adding a project later is:

   ```sh
   bin/goalner-worker register --clone MNT=~/dev/mynewthing
   ```

   `bin/gira project init` adds the clone of the project it starts by itself
   once the machine's runner is registered.

   A change whose agent runs on a machine with no clone of its project can
   never get a step. The project's **Changes** screen then names the change,
   its agent and the runner, with this command to copy, and the project's
   icon in the sidebar carries a "!" mark. Register the clone and start the
   agent's worker again, or release the agent or pick another one on the
   change's page.

   `--workspaces <dir>` moves the workspaces, by default
   `~/goalner/workspaces`.

### Start a project with bin/gira

`bin/gira project init` starts a project in one go: the repository, OpenSpec,
the project in Goalner, its agents and this machine's clone. Run it from a
checkout of Goalner, with a read-write personal API token (**Settings → API
tokens**), which reaches all your projects:

```sh
export GOALNER_URL=http://localhost:3000   # https://... for a Goalner on another machine
export GOALNER_TOKEN=glnr_...
bin/gira project init MNT ~/dev/mynewthing --agent Fish
```

It first checks the token, the agents' names, the folder and its `main`
branch, the `openspec` command and the runner file, and changes nothing when
one of them is wrong. Then it:

1. creates the folder if needed, runs `git init -b main` in it when it has no
   repository, and makes an empty first commit when it has none;
2. runs `openspec init --tools claude --scope project` when `main` has no
   `openspec/` folder, and commits to `main` only the files it created. Your
   own uncommitted work stays as it was, and is named if `openspec init`
   touched it;
3. creates the project MNT, titled after the folder (`--title` names it
   otherwise), or reuses yours with that short name;
4. adds each agent named with `--agent` (by name in any letter case, or by
   id; repeat it for several). Agents are created on a project's Agents
   screen first;
5. adds the folder as the clone of MNT to this machine's runner for
   `GOALNER_URL`, or prints the `bin/goalner-worker register` command to run
   when there is none;
6. prints the command that starts each agent. A worker of theirs that is
   already running must be restarted to see the new project.

It prints a line for each step, saying whether it was done or already done,
so running it again is safe and finishes what an earlier run left undone.
Without PATH it asks before working on the current folder; `--yes` answers
for a script. `bin/gira` lists its commands, and `bin/gira project init
--help` shows the options. Like the worker, it needs Ruby alone, not the
app's bundle.

### Start agents

Create agents on a project's **Agents** screen, with a name and, optionally,
a model (such as `opus`) and instructions that every run gets. Creating an
agent issues no token. Start an agent by its name, in any letter case:

```sh
bin/goalner-worker Fish
```

Without an argument, the worker lists the agents the runner can run, with
their projects, where each runs now and the command that starts it. When two
agents share a name, name the project too (`bin/goalner-worker TEST/Fish`) or
use the agent's id; an agent of a project with a clone here wins over one
without. The Agents screen shows each agent's command under **How to start**,
with the command that registers a clone of the project. An agent none of
whose projects has a clone here is refused before it is leased, with the
commands to register one and start it again.

Run it from a checkout of `main`: the worker's instructions and settings come
from its own checkout, so switching that checkout's branch changes the next
run. Run one worker per agent; a second one for the same agent on the machine
refuses to start. With runners for several Goalners, pick one with `--url`.
Restart running workers after registering a new project, and register a clone
again after its project's short name changes.

The worker waits without running Claude Code, taking a request in each
project with a clone every 5 seconds; each take is the agent's check-in (see
[How often agents check in](#how-often-agents-check-in)). When a request
comes, it:

1. settles the change's **workspace**: a git worktree at
   `<workspaces>/<PROJECT>/<change>` on a branch named after the change, cut
   from `main`. Goalner records it, and every later request of the change,
   whichever agent takes it, runs there. It refuses a branch of that name that
   already exists, so as not to continue someone else's work;
2. runs the repository's `bin/goalner-attach` in it, when there is one.
   Goalner's own installs gems and packages and prepares test databases of
   the change's own (`GOALNER_TEST_DB_SUFFIX=c<change id>`), leaving the
   development database alone. The worker keeps taking the request every 5
   seconds while the hook runs, so the agent stays online, and stops the hook
   when the request is cancelled or another one comes;
3. runs the request as one headless `claude -p` in the workspace, with
   `.claude/goalner-worker.mcp.json` and `.claude/goalner-worker.settings.json`
   (auto mode, the `PreCompact` hook, and a rule against reading the runner
   file). The first run of an agent's stint on a change creates its Claude
   Code session; later runs continue it with `--resume`, so the agent keeps
   the change's questions and answers. An implement request starts a new
   session instead, so that implementing begins with an empty context: its
   first prompt is `/openspec-apply-change <change>`, followed by the worker's
   instructions and the request, and the agent works from the change's
   OpenSpec files and thread. Asking for implementing again starts a new
   session again; replies and archiving after it continue the implementing
   one. A step with an effort runs with `--effort <level>`, which wins over
   a `CLAUDE_CODE_EFFORT_LEVEL` in the worker's environment; with Auto the
   worker names no effort, and that variable applies. The run finishes the
   request itself.
   The change page shows `claude --resume <session id>` in the workspace
   panel, below the branch, with **Copy command**: run it in the workspace
   to read or continue the agent's conversation yourself, once no request is
   taken (while one is, the page says the worker is running the session, and
   resuming it would split the conversation). Releasing the agent or
   archiving the change ends the session, and the page shows none;
4. reports a checkpoint: the commit the branch is at, and whether files are
   uncommitted. The change page shows it with the workspace.

The terminal shows each run's text, each tool call whole (a command of several
lines on as many lines), and the run's duration and cost. The full output goes
to `log/agents/<agent id>/<request id>.jsonl`.

What the terminal shows for a request also goes to Goalner, line for line:
the change page's **Log** tab shows the output of each of the change's
requests, newest first, and follows a running request's output as its lines
arrive. Lines printed while the worker works on no request, such as leasing
and waiting, stay in the terminal. While Goalner cannot be reached, the worker
keeps up to 5,000 lines and sends them once it answers; a request keeps at
most 20,000 lines.

The worker also sends what each tool call returned, which the terminal never
shows. In the **Log** tab, click a tool call (or press Enter on it) to open its
result below it, and again to close it. An Edit or Write shows the change it
made. A result is kept as the agent got it, up to 100,000 characters, and up
to 5,000,000 characters of results per request; a call still running says that
its result has not arrived yet. Every member of the project can read results,
which may hold anything the agent read or printed: only the run tokens and the
runner's secret are hidden, as `[run token]` and `[runner secret]`. Results
live on Goalner's disk under `storage/tool_results/` (see DEPLOYMENT.md for
backing it up). Runs from before tool results show their calls as plain lines.

The worker also reads how full the agent's context is after every turn of the
run, and sends it with the request's output, never printing it. From Claude
Code's stream-json it takes, for each turn of the run's own conversation (not
of its subagents), the model and the turn's input, cache-creation and
cache-read tokens; the effort comes from the run's `init` message, when it
names one. Claude Code names a model's context window only when a run ends, so
the worker remembers it for later runs, and sends the run's last reading again
with it when it was not known yet. Each reading names its provider
(`anthropic`), model and effort, so Goalner keeps readings of any provider
alike, up to 5,000 per request. The change page and the changes screen show
the latest one of the agent's current stint as a meter (see "Requests and
the agent pool").

Whatever interrupts a run, the same request continues in the same session, an
implement request in the one it started:

- **Ctrl-C** stops the run and releases the agent; its request stays taken.
  `bin/goalner-worker Fish` later continues it. A worker that was killed can be
  started again at once, and stops a run it left behind first.
- A run that ends without finishing its request, such as after a dropped
  connection, is continued after 1, 5 and 15 minutes. When the run after the
  15-minute wait leaves it unfinished too, the worker finishes the request as
  failed, quoting what the run reported.
- Cancelling the request, releasing the agent or a full context stops the run
  within 5 seconds. While Goalner cannot be reached, the worker waits and
  tries again; a lease that lapsed meanwhile, after 5 minutes without a take
  (`AGENT_LEASE_SECONDS` on the server), is leased again.

**Restart step with this effort** on the change's page also stops the run
within 5 seconds. The worker then continues the same request at once, in the
same session and workspace, with the new effort and a note that says so. While
it waits to continue a run that ended unfinished, it goes on without waiting
any longer. Update the worker's checkout and restart workers that were started
before efforts existed: they ignore them, and a restart of the step has no
effect on their runs.

Editing a change's idea in Exploring is the exception: it restarts exploring.
The worker stops the run within 5 seconds, as after a cancel, and the same
agent starts over on the edited idea in a new Claude Code session, with a note
that the idea changed, that the thread before the restart is about the earlier
idea, and that files of the abandoned attempt may be left in the workspace.

When a change is **blocked**, its agent's context filled up: the `PreCompact`
hook (`bin/goalner-context-full`) told Goalner and stopped the compaction, and
the worker stopped the run. The block holds only that change: the worker goes
on with the agent's next request, on another change. Release the agent on the
blocked change's page and ask for the step again: the next agent continues in
the same workspace, in a new session.

After a person archives a change, a worker of its runner removes its workspace:
while it waits for requests, within seconds, or when it starts. It runs the
repository's `bin/goalner-detach` (Goalner's drops the change's test
databases) and removes the worktree without forcing. The branch stays. A
workspace that a run still uses is left until the run has stopped. A worktree
with uncommitted changes is kept, and the change page says so; workers try it
again when they start. When the change is reopened, the worker creates the
worktree again from the branch for the next request.

Restart running workers after updating Goalner to this order of steps (specs
archived, merged, then archived by a person). An older worker removes
workspaces only when it starts or after an archive request, and its agents do
not know how to resolve conflicts.

### After a reset

**Reset to idea** stops a run of the change within 5 seconds, as a cancel does.
Then a worker of the runner that holds the workspace discards it: it runs
`bin/goalner-detach`, whose failure it prints and ignores, removes the worktree
with its uncommitted files, and deletes the local branch with its commits.
Branches you pushed stay on the remote. The next step starts on a new branch
from `main`, in a new Claude Code session that knows nothing of the old one.

Until that is done, the change is **held**: its page names the runner, a step
you ask for waits, and agents cannot change it, so that a run that is still
stopping leaves nothing behind. You can edit the idea and comment meanwhile.
When a change stays held:

- no worker of that runner is running: start any of its agents there;
- the worker prints that it could not discard the workspace, and why, once:
  something else is at the worktree's path, or the branch is checked out in
  another working copy. Move it away or check out another branch; the worker
  tries again every 5 seconds while it waits for requests;
- the machine is gone for good: revoke its runner on the Runners screen, which
  lets go of the change at once. Files on that machine stay as they are;
- the worker is older than this feature. Workers started before the server was
  updated never discard anything: update their checkout and restart them.

### How often agents check in

Every take of a request is the agent's check-in, and Goalner shows an agent as
online until its last check-in is older than its **online window**. A worker
takes every 5 seconds: while it waits, while a run goes on (its heartbeat) and
while `bin/goalner-attach` runs. So an agent whose worker crashed, whose
machine slept or whose network dropped shows as offline about 15 seconds
later. Ctrl-C releases the agent's lease, which shows it as offline at once,
until its next check-in.

| Variable | Where | Default | What it sets |
| --- | --- | --- | --- |
| `AGENT_ONLINE_SECONDS` | server | `15` | the online window |
| `GOALNER_WORKER_POLL_SECONDS` | worker | `5` | how often a waiting worker takes, in each project with a clone |
| `GOALNER_WORKER_HEARTBEAT_SECONDS` | worker | `5` | how often a worker takes during a run or the attach hook |

Keep the online window well above both worker intervals, three of them or
more: with a window shorter than the gap between two takes, working agents
flicker offline. Raise all three together on a slow or unsteady network.

Workers from before this setting took every 10 seconds while waiting and every
30 during a run, which the 15-second window would show as offline mid-run.
After upgrading the server, pull `main` into each worker's checkout and restart
its workers, or set `AGENT_ONLINE_SECONDS=180` on the server until you have.
The lease window (`AGENT_LEASE_SECONDS`, 5 minutes) is separate: it decides
when another runner may lease an agent whose worker vanished, not what people
see.

### Merge a change

A change's branch exists only in the clone on its runner's machine, so a
worker of that runner merges it, when you ask for it on the change's page.
Archive the specs first, then merge, and archive the change last:

- in Done, **Archive and sync specs** asks an agent to archive the OpenSpec
  change and sync its specs. It does nothing else;
- once that is done, **Merge** merges the branch, then or later, or again after
  a failure. Its arrow offers **Rebase and merge**;
- when the change is merged, or need not be, **Archive only** archives it.

Goalner refuses to merge a change whose specs are not archived, one that is
archived, and one whose agent is working on a request. An archived change that
is not merged can be reopened with **Reopen**.

When a merge fails with a conflict, **Resolve conflicts** posts a comment that
names the target branch, the way of merging and the files, and so asks the
change's agent to reply. The agent works on the change's branch only: it merges
the target into it, or rebases it onto the target after **Rebase and merge**,
which rewrites the branch. It says in the thread how it resolved each file, and
asks when it cannot tell which side is right.

The same merge, into the same branch and in the same way, waits for the agent
and then runs by itself. Meanwhile the page says that the conflicts are being
resolved, with a spinner while the agent works and while the merge runs:

- when the conflicts are gone, the branch is merged;
- when some are left, as when the agent only had questions, the merge fails
  again and changes nothing, and the page names the files that conflict now.
  Answer in the thread, then choose **Resolve conflicts** again;
- when the agent fails, as when the tests do not pass, or its request is
  cancelled, the merge is cancelled, and you can choose **Merge** again;
- **Cancel merge** stops the merge and leaves the agent working;
- a comment you post while the agent resolves holds the merge back until the
  agent has replied to it as well.

Only **Resolve conflicts** does this. Any other comment gets a reply, and
neither resolves nor merges anything. Restart running workers after updating
Goalner to this, so that their agents get the new instructions.

**Merge** goes away once nothing is left to merge: the change was merged into
its base branch, `main`, or there was nothing to merge there, or the clone no
longer has its branch. It stays after a merge into another branch, so that
`main` can follow, and comes back when an agent has taken another request of
the change since the merge. Goalner does not see what you do in git yourself:

- a branch you merged by hand shows **Merge** until someone chooses it and the
  worker finds nothing to merge;
- when you take a merge back out of `main`, or restore a deleted branch,
  **Merge** does not come back by itself. Merge by hand then.

The dialog asks for the target branch, `main` unless you type another one that
exists in the clone, and whether to squash the change into one commit, for
**Merge** and **Rebase and merge** alike. Your last choice about squashing, in
either dialog, is kept in your account.

| | What the target branch gets |
| --- | --- |
| Squashed, either way | One commit on top of the target, named after the change, that lists its commits, and no merge commit. A change with a single commit keeps that commit's message |
| Merge, not squashed | The change's commits, with a merge commit when the target has moved on since |
| Rebase and merge, not squashed | The change's commits on top of the target, with their authors and messages, and no merge commit |

The worker merges with git alone, without running Claude Code, between two
requests: while every worker on the machine is busy or stopped, the merge
waits, and you can cancel it. Good to know:

- it changes your clone. When the target branch is checked out there, its
  files follow, as if you had merged by hand. Your uncommitted changes to
  other files stay. When the merge would overwrite uncommitted work, it fails;
- it first checks whether the branch would change anything in the target. When
  it would not, as when you have already merged it by hand, it adds no commit,
  whichever way you merge;
- a merge that fails, as on a conflict, changes nothing: it adds no commit, not
  even those that would fit, and leaves no unfinished merge or rebase to abort.
  The page says why and names the files that conflict;
- it pushes nothing, and runs no tests on the result. Check it, then push;
- the commits it makes are not signed, even with `commit.gpgsign`, because
  signing may ask for a passphrase that nobody sees;
- after a squash or a rebase, `git branch -d` does not count the change's
  branch as merged; delete it with `-D`;
- when you merge a change to Goalner itself, restart the workers that run from
  that checkout, so that they use the new code;
- it needs a recent git, whose `git merge-tree` has the `--merge-base` option
  (`git merge-tree -h` lists it). With an older one, merges fail and say so.

Only people can ask for a merge, or to resolve its conflicts, signed in to the
app. API tokens and MCP clients cannot, so agents never merge their own work.

Workers use your own `claude` login, so runs count toward your plan's limits.
Set `ANTHROPIC_API_KEY` in the worker's environment to bill runs to the API
instead.

Changing your password leaves runners as they are. If a runner's secret may
have leaked, **Rotate secret** on the Runners screen: the old secret and the
runner's leases stop at once, and its workspaces stay. Register the machine
again with the new `--token`, and start its agents again. Revoke a runner
whose machine is gone for good; reset changes that waited for it go on.

Manual agent tokens still work for interactive sessions, but they get no
request of a change whose workspace is active: only the worker of that
workspace's runner does.

### Moving from the `/loop` worker

1. Stop the Claude Code sessions that ran the old skill in a loop. Commit or
   discard their work, then release their agents or let their changes
   finish. Remove their worktrees (`git worktree remove ../goalner-fish`), so
   that the changes' branches are free for workspaces.
2. Deploy and migrate. Every change gets the base branch `main`.
3. Create a runner, register the machine, and start each agent with
   `bin/goalner-worker <name>` from a checkout of `main`.

## MCP server

AI assistants such as Claude can work with Goalner through the Model Context
Protocol at `https://goalner.com/mcp`. The MCP server offers the token API as
tools, one per JSON operation of `docs/openapi.yaml` (41 of them), named by
their `operationId`: `listProjects`,
`showBoard`, `createTask` and so on. Read tools are marked read-only and
deleting tools destructive, so clients can ask before using them. File
downloads are left out, and so are the operations the document marks
`x-mcp: false`: creating a project, listing your agents and adding one to a
project, which only your own API token sent straight to the API may do.

A client connects in one of three ways:

- **Sign in (OAuth).** The client sends you to Goalner to sign in and approve
  it. The connection reaches **all of your projects**, including ones you join
  later, read-only or read-write as you choose. This is how claude.ai, Claude
  Desktop and mobile, and Claude Code connect.
- **A personal API token** in the `Authorization` header, as below. It reaches
  all of your projects too. Clients that cannot sign in use this.
- **An agent's token** in the same header, issued for MCP on a project's
  Agents screen (see [Agents](#agents)). The client then acts as the agent.

Whichever way, the server acts exactly as a token would against `/api`: the same
reach, access level, endpoints, rate limit and attribution. Each tool call is
one API request.

### claude.ai

In claude.ai, open **Settings → Connectors → Add custom connector**, name it
Goalner and enter `https://goalner.com/mcp`, with no OAuth client ID or
secret. Choose **Connect**: Goalner asks you to sign in if needed, then shows
the consent page. It names the app and, more prominently, where it will send
you back (`claude.ai`). Keep **Read only** unless the assistant should
create and change tasks, then **Approve**. The connector then works in Claude
Desktop and mobile too.

### Claude Code

```sh
claude mcp add --transport http goalner https://goalner.com/mcp
```

Then run `/mcp` in Claude Code and choose **Authenticate**: your browser opens
Goalner's consent page. Claude Code receives the code on `localhost`, so the
page warns that only an app on this device will get access.

Give an assistant **read-only access** when it only needs to read. Task
descriptions and comments written by other members reach the assistant too,
and read-only access bounds what any instruction hidden in them can do: a
read-only connection does not even list the tools that change data.

### With a personal API token

Clients that cannot sign in send a token from **Settings → API tokens**. It
reaches all your projects, as a sign-in connection does, but it cannot create
projects or add agents through MCP: those are not tools.

```sh
export GOALNER_TOKEN=glnr_...
claude mcp add --transport http goalner https://goalner.com/mcp --header "Authorization: Bearer ${GOALNER_TOKEN}"
```

The shell puts the token itself into the configuration. That is fine in the
default `local` scope (`~/.claude.json`), but **never commit a token**: with
`--scope project` the header lands in `.mcp.json`. There, single-quote the
header (`'Authorization: Bearer ${GOALNER_TOKEN}'`) so the file keeps the
variable, which Claude Code expands at startup. A read-only token makes tools
that change data answer with the `insufficient_scope` error.

### With an agent's token

Issue a token for the agent on the project's **Agents** screen, with **MCP
only** or **API and MCP**. The screen shows the command to copy, with the
token in it:

```sh
claude mcp add --transport http goalner https://goalner.com/mcp --header "Authorization: Bearer glnr_..."
```

Tool calls are then the agent's: a task it creates has the agent as its
creator. `listTasks` with the view `assigned` lists the agent's own work.

Claude Code keeps a server added this way for the repository it was added
in, git worktrees included, so every working copy of the repository acts as
that one agent. To run agents unattended, start them with
`bin/goalner-worker` as in "Running agents" above.

### Connected apps

**Settings → Connected apps** lists every app you connected by signing in:
its name, where it redirects, its access, when it connected and when it was
last active. **Disconnect** ends a connection at once: its next tool call
answers 401 and its refresh fails, so it has to ask you again. A connection
also ends when you change or reset your password, and after 90 days unused.
Leaving a project only takes that project out of its reach.

### Development

`bin/dev` starts the MCP server at `http://localhost:3100/mcp` next to Rails
and Vite. Rails is the authorization server at `http://localhost:3000`, and
`bin/dev` hands the MCP server the public key that verifies its access tokens
(without `mcp.jwt_private_key` in the development credentials, Rails keeps a
key in `tmp/development_mcp_jwt_key.pem`).

```sh
claude mcp add --transport http goalner-dev http://localhost:3100/mcp   # then /mcp → Authenticate
claude mcp add --transport http goalner-dev http://localhost:3100/mcp --header "Authorization: Bearer glnr_..."
npx @modelcontextprotocol/inspector   # or try it in the MCP Inspector (Streamable HTTP)
```

### How sign-in works

Goalner is an OAuth 2.1 authorization server (Doorkeeper), and the MCP server
a resource server:

1. A request to `/mcp` without a token gets 401 with
   `WWW-Authenticate: Bearer scope="read write", resource_metadata="https://goalner.com/.well-known/oauth-protected-resource/mcp"`.
2. The client reads that metadata, then `https://goalner.com/.well-known/oauth-authorization-server`.
3. It registers at `/oauth/register` (dynamic client registration). Client ID
   metadata documents, client IDs that are HTTPS URLs Goalner would fetch,
   are paused: the metadata does not offer them, and such a client ID gets an
   error page (`config.x.oauth.client_metadata_documents`).
   Redirect URIs use HTTPS, or HTTP on `localhost` or an IPv4 loopback
   address such as `127.0.0.1`, on any port. IPv6 loopback addresses such as
   `[::1]` are not supported: the consent page's Content Security Policy
   cannot name them, so the browser would block the redirect, and
   registration refuses them.
4. It sends you to `/oauth/authorize` with an S256 PKCE challenge; you
   approve, and it exchanges the code at `/oauth/token`.
5. Access tokens are JWTs signed with ES256, valid for an hour, for
   `https://goalner.com/mcp` only: `/api` refuses them. Refresh tokens
   rotate: the one a refresh replaced stops working once the new access token
   reaches the MCP server, with any request, or the new refresh token is used.
6. The first time the MCP server sees an access token, whatever the request,
   it exchanges it for a short-lived connection token at
   `/internal/mcp_token_exchange`, with its service key. Tool calls then call `/api`
   with that. It caches connection tokens in Redis, encrypted with a key
   derived from the access token. If the exchange cannot be reached, or
   refuses the service key, the client gets 503 and keeps its tokens.

### Running it

The MCP server is a separate process from the same image, started by `bin/mcp`
(the `mcp` role in `config/deploy.yml`). It never boots Rails and has no
database credentials: it reaches Goalner only through the API, over the
private network. Its environment:

| Variable | Meaning |
|---|---|
| `GOALNER_API_URL` | The web role's private address, never the public URL (development: `http://localhost:3000`). Requests carry `X-Forwarded-Proto: https`, so the web role must see the MCP container as a trusted proxy (private networks are). |
| `MCP_PUBLIC_URL` | The public origin, `https://goalner.com` (development: `http://localhost:3100`). Requests with another `Host`, or from a browser page on another origin, are refused with 403. |
| `MCP_RESOURCE_URL` | The MCP endpoint, `https://goalner.com/mcp`: the audience of access tokens (development: `http://localhost:3100/mcp`). |
| `MCP_ISSUER` | Goalner's origin, `https://goalner.com`, as its authorization server metadata names it (development: `http://localhost:3000`). The web role reads it too, as the issuer of the tokens it signs. |
| `MCP_JWT_PUBLIC_KEYS` | The PEM public key of the web role's `mcp.jwt_private_key`; several keys, one after another, while rotating. |
| `MCP_SERVICE_KEY` | Secret. The same as the web role's. The key for the connection token exchange. It is also sent with every API request, so the API can tell requests made through MCP from direct ones, which matters for agent tokens issued for one channel only. By itself it authenticates nothing. |
| `REDIS_URL` | Secret. The connection token cache, the Valkey accessory: `redis://:<password>@goalner-redis:6379/0`. Without it outside production, an in-memory cache is used. |
| `MCP_PORT` | The port to listen on, 3100 by default. |
| `SENTRY_DSN` | Optional. Unexpected errors are reported there, without request data, headers or arguments. |

All but `MCP_PORT` and `SENTRY_DSN` are required in production: the process
refuses to start without them. The web role needs `MCP_SERVICE_KEY`,
`MCP_RESOURCE_URL` and `MCP_ISSUER` in its environment, and refuses to boot
without them, and `mcp.jwt_private_key` in its credentials
(`config/credentials.example.yml`). `config/deploy.yml` defines `MCP_ISSUER`
and `MCP_RESOURCE_URL` once, in the top-level `env`, so both roles read the
same values. The log has one line per
request with the method, tool, API status, result and duration, and never
tokens, arguments or results.

Deploy in this order: the web role (migrations, new secrets), then the Valkey
accessory (`bundle exec kamal accessory boot redis`), then the mcp role, then nginx.

nginx sends `/mcp` and the protected resource metadata to the MCP server,
refuses `/internal/` from outside, and sends everything else to the web role,
as before. Keep the original `Host`, turn buffering off, and limit requests
per IP (random tokens make the MCP server ask the API):

```nginx
# In the http block.
limit_req_zone $binary_remote_addr zone=mcp:10m rate=10r/s;

# In the server block of goalner.com.
location = /mcp {
    limit_req zone=mcp burst=40 nodelay;
    proxy_pass http://127.0.0.1:3100;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Request-Id $request_id;
    proxy_buffering off;
}

location = /.well-known/oauth-protected-resource {
    proxy_pass http://127.0.0.1:3100;
    proxy_set_header Host $host;
}

location ^~ /.well-known/oauth-protected-resource/ {
    proxy_pass http://127.0.0.1:3100;
    proxy_set_header Host $host;
}

# The connection token exchange is for the MCP server alone, which reaches
# the web role over the private network.
location ^~ /internal/ {
    return 404;
}
```

The location that sends everything else to the web role must also drop the
`X-Goalner-Service-Key` header: see [DEPLOYMENT.md](DEPLOYMENT.md).

To roll back sign-in, remove the two protected resource locations: clients
then get a 401 without a metadata pointer, and personal tokens keep working.

### Rotating keys

The signing key:

1. Generate a key (`config/credentials.example.yml` has the command) and add
   its public key after the current one in `MCP_JWT_PUBLIC_KEYS`. Deploy the
   mcp role.
2. Put the new private key into `mcp.jwt_private_key` and deploy the web role.
3. After an hour, when every token signed by the old key has expired, remove
   the old public key and deploy the mcp role.

No client has to refresh or sign in again: the exchange recognizes Goalner's
own tokens by their stored digest, whichever key signed them.

The service key: set a new `MCP_SERVICE_KEY` and redeploy both roles. Until
both run with the same key, requests with an access token the MCP server has
not exchanged yet get 503 "Goalner is unavailable". Clients keep their tokens
and stay signed in; personal tokens are not affected. Agent tokens issued for
one channel only (MCP only, or API only) get the same 503 through MCP, and
"unavailable" tool errors, until the keys match again. Agent tokens for both
channels are not affected.

Для дат всегда юзать ```.current``` ибо он возвращает с учётом ```Time.zone```


Дамп с базы
```pg_dump -O -U deadline -b -Ft -c --if-exists  > deadline.tar```
