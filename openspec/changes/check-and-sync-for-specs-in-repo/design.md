# Design

## Context

- **The import exists and takes tokens.** `POST /api/projects/{project_id}/openspec_changes` (`Api::Projects::OpenspecChangesController`, `Change::Import`) creates the project's open change of that name or fills it. It answers 201 or 200 with the change's detail, whose `tasks_text` is the marked text. It refuses with 422 and the error envelope `{ error: { code, message, fields } }`, and with 409 `keys_missing`. Personal read-write tokens may call it, and `GET /api/projects` and `GET /api/projects/{id}/changes` answer read-only tokens too (spec `api-tokens`, "Endpoints available to tokens").
- **A personal token reaches one project.** With one, `GET /api/projects` lists only that project (spec `api-tokens`, "Token reach is limited to its project"). Each token can make 300 requests a minute.
- **An empty `tasks` text is accepted.** `Change::Import#validate_input!` requires a String, and a text with no section creates no card.
- **The README already shows the manual way**: a `jq`/`curl` recipe for one folder in "OpenSpec changes". `bin/sync-specs` does the same for every folder, with checks around it.
- **`bin/goalner-worker` uses Ruby's standard library only**, so that it runs without the app's bundle. Its HTTP client `GoalnerWorker::Api` (`lib/goalner_worker/api.rb`) returns every answer as a `Response` and raises `Unreachable` only when Goalner can't be reached. It hard-codes the user agent `goalner-worker`.
- **Tests of the worker** run it as a process against `StandInGoalner`. `test/mcp/http_transport_test.rb` serves this test's application with Puma (`Capybara::Server`) and calls it over real HTTP, with the fixture tokens such as `glnr_two_goal_read_write`.

## Goals / Non-Goals

**Goals:**
- **One command, no setup beyond a token.** It needs no runner registration, no configuration file and no git.
- **It never makes a change worse.** It never imports into a change Goalner already holds, and never loses the marks Goalner returns.
- **The output can be read at a glance**, and the exit status can be used in scripts.

**Non-Goals:**
- No server, API, MCP or web-client change.
- No sync back from Goalner to the repository beyond writing the marks of a fresh import.
- No concurrency. Folders are imported one after another.

## Decisions

### 1. A standalone script beside the worker, sharing its HTTP client

`bin/sync-specs` is a Ruby script that requires `lib/goalner_sync/cli.rb`. The code lives in `lib/goalner_sync/`:
- `cli.rb`: parses the arguments and the environment, checks the address (decision 8), and maps problems to exit statuses;
- `repository.rb`: finds the `openspec/changes/` root and the change folders, and reads a folder's files;
- `sync.rb`: works through the folders against Goalner and prints the report.

It reuses `GoalnerWorker::Api`, whose constructor gets a `user_agent:` keyword that defaults to `goalner-worker`. The sync passes `goalner-sync-specs`.

Alternatives:
- *A subcommand, `bin/goalner-worker sync`.* It would reuse the runner configuration. However, runner secrets only reach runner endpoints, so it would need a new server endpoint. People also asked for `bin/sync-specs` with a personal token.
- *A shell script around `jq` and `curl`, as in the README.* That adds two dependencies, and the error handling, dry run and per-folder report become fragile.
- *A copy of the HTTP client.* Two copies would drift apart. The client is small and already handles timeouts, TLS and unreachable hosts.

### 2. The working copy, found like `openspec` finds it

The root is the nearest directory at or above the current directory that holds `openspec/changes/`. Files are read from disk with `File.binread` and then checked as UTF-8. Git isn't involved: it isn't needed to read uncommitted files, and it isn't wanted for writing the marks back.

Change folders are the directories directly under `openspec/changes/`, except `archive` and names that start with `.`, sorted by name. A folder's files are:
- `proposal.md`, `design.md` and `tasks.md` when they exist;
- every `specs/**/spec.md`, keyed by the directory path between `specs/` and `/spec.md`.

Keys that aren't valid capability paths are sent as they are, and Goalner refuses them with a 422 that names them (spec `openspec-changes`). The command doesn't repeat Goalner's validations, such as the name rules or the limits. That keeps one source of truth, and Goalner's messages already name the field and the line.

### 3. What counts as "already in Goalner"

Before anything is imported, the command lists the project's open changes once (`GET /api/projects/{id}/changes`) and keeps their names. A folder is skipped when:
1. its name is among them; or
2. its `tasks.md` matches Goalner's mark pattern `<!--\s*goalner:[A-Z][A-Z0-9]*-\d+\s*-->`.

Rule 2 matters for a folder imported earlier, whose change was then archived in Goalner while the folder stayed open in the repository. Without the rule, Goalner would refuse it with a 422 about a mark of another change, which says nothing about the real cause. It also covers a folder imported into another Goalner instance or project. An unmarked folder whose name belongs only to an archived change is imported as a new change, since names of archived changes may be taken again (spec `changes`).

Alternative: *skip a name that also belongs to an archived change.* Rejected: a change written in a terminal could never reuse an old name through the command, and the marks already catch a folder that came from Goalner.

### 4. One request per folder, then the write-back

For each folder that isn't skipped, the command sends:

```
POST /api/projects/{id}/openspec_changes
{ "name": <folder name>, "artifacts": { "tasks": <tasks.md or "">, "proposal": ..., "design": ..., "specs": { ... } } }
```

`proposal`, `design` and `specs` are only present when the folder has them.

On 200 or 201, when the folder has `tasks.md`, the command writes the response's `tasks_text` byte for byte. It writes to a temporary file in the same folder and renames it over `tasks.md`, so an interruption never leaves a half-written file. The report line then gives the number of cards and the change's page, `<GOALNER_URL>/app/projects/<id>/changes/<change id>`, and says to commit `tasks.md`. A 200 can only come from a race, when someone created the change between the listing and the import. It is reported as imported like a 201. When that change already has cards from `tasks.md`, the import gets 409 `keys_missing` instead, and the folder is reported as refused.

When the write fails, the folder is reported as failed, and the line says where to recover the marks. Opening the change returns them, and an agent's next import would get them back through 409 `keys_missing`.

### 5. Refusals for one folder versus problems for every folder

| Answer | Meaning | Handling |
|---|---|---|
| 200, 201 | imported | write the marks, next folder |
| 422, 409, 404 | refused for this folder | print the message and the `fields`, next folder |
| 401 | token rejected | stop |
| 403 | read-only token | stop, asking for a read-write token |
| 429 | rate limit | stop, asking to try again later |
| 5xx, unreachable | Goalner down | stop |

A stop prints why and names the folders already imported, so the person knows which `tasks.md` files changed. The exit status is 1 when any folder was refused or failed, or when the command stopped, and 0 otherwise.

A file that isn't valid UTF-8 is refused by the command, naming the file, because JSON can't carry it. Local refusals are checked before anything is sent, so the dry run reports them too.

### 6. Dry run

`--dry-run` makes the same checks: the address, the token, the project, the names and the open changes. All of these are GET requests. It then prints each folder as `would import` with its file list, or as skipped or refused locally, with the reason. It never sends the import and never writes a file.

### 7. Output

There is one line per folder, starting with the folder's name and its outcome: `imported`, `skipped`, `refused`, `failed`, `would import`. The reason follows on the same line, and a validation error's fields follow on indented lines. A summary line ends the run: `TEST: 1 imported, 2 skipped, 0 refused`. The command never prints the token.

### 8. Only `https://`, or `http://` to this machine

The address is checked before any request, so the token is never sent over an unencrypted connection to another machine. `URI(GOALNER_URL)` must have the scheme `https`, or the scheme `http` with the host `localhost`, an IPv4 address in `127.0.0.0/8` or `::1`. Anything else ends the command with exit status 1. That includes another scheme, no scheme, no host, or `http://` to any other host, even on the local network. The check uses `IPAddr#loopback?` for literal addresses and compares the name `localhost` as it is. It doesn't resolve names, so a host name that happens to point at `127.0.0.1` is still refused.

Alternatives:
- *Warn and go on.* This was proposed first. People decided that a token must not leave the machine unencrypted.
- *Resolve the host and accept any name that resolves to a loopback address.* That adds DNS to the check, and a name can resolve differently later, when the request is made.

### 9. Tests

`test/sync/sync_specs_test.rb` serves the application with Puma, as `http_transport_test.rb` does. It runs `bin/sync-specs` as a process with `GOALNER_URL` and `GOALNER_TOKEN`, in a temporary directory holding `openspec/changes/<name>/` folders. It then asserts on the exit status, the output, the database and the files. A stand-in server is used only for answers the application can't easily be made to give: unreachable, 5xx and 429.

## Risks / Trade-offs

- **[The change folder lives only on a feature branch]** → After a sync, people may ask Goalner's agents for the change's next step, but the worker cuts the agent's branch from `main`. The README says to merge the folder with its marked `tasks.md` into `main` before asking for an implement step.
- **[The marks are written but never committed]** → A later import by an agent from another working copy would then get 409 `keys_missing`, which carries the marked text to save, so nothing is duplicated. The report line says to commit `tasks.md`.
- **[A folder without `tasks.md` is recorded as importing `tasks.md`]** → The change's history lists `tasks.md` among the import's paths (spec `changes`, "Change history"), although the folder had none. This is accepted as harmless, and avoids a server change.
- **[Two people sync the same folder at once]** → The second import finds the open change. When the first created cards, the second's unmarked text is refused with 409 `keys_missing`, so no card is created twice. When the folder has no `tasks.md`, both imports land, and the change's history shows both.
- **[A development instance on another machine, served over plain `http://`, can't be synced to]** → The README shows two ways round it: an SSH tunnel to `localhost` (`ssh -L 3000:localhost:3000 <host>`, then `GOALNER_URL=http://localhost:3000`), or serving that instance over `https://`. This is the price of never sending the token unencrypted.
