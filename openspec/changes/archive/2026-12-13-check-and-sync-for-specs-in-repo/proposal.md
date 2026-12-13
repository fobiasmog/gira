# Proposal

## Why

OpenSpec changes are also written outside Goalner: in a terminal with `openspec` or `/opsx:propose`, or in another harness. Goalner sees a change only when something calls its import, so these changes never appear in the app unless someone runs the `jq`/`curl` recipe from the README for each one by hand. People want to push the changes in their working copy into Goalner with one command, whether Goalner runs on their machine or is hosted elsewhere.

## What Changes

- **New command `bin/sync-specs [<name>...] [--dry-run]`**, in the Goalner checkout. Run from inside a project's repository, it reads the OpenSpec changes in that repository's working copy and imports into Goalner those it doesn't have yet.
- **It reads the working copy as it is**, uncommitted files included. It reads the nearest `openspec/changes/` folder at or above the current directory and doesn't use git.
- **Without a name**, it takes every change folder directly under `openspec/changes/`, leaving out `archive/`. **With names**, it takes only those folders. A name with no folder ends the command with exit status 1 before anything is imported.
- **Credential and project.** It reads Goalner's address from `GOALNER_URL` and a personal read-write API token from `GOALNER_TOKEN`. The token's one project is the project it syncs. Nothing else is needed, so it works the same against a local or a hosted Goalner.
- **The token never travels unencrypted.** The address must use `https://`, or `http://` to `localhost` or a loopback address. Any other address stops the command with an error before anything is sent.
- **What is "already in Goalner".** A folder is skipped, with a message saying why, when either:
  - the project has an open change of that name, even when the folder is named on the command line; or
  - its `tasks.md` already carries Goalner marks, which means it was imported before into a change that is no longer open.
- **Every other folder is imported** through the existing import (`POST /api/projects/{id}/openspec_changes`). The import sends the folder's `proposal.md`, `design.md`, each `specs/<capability>/spec.md` and `tasks.md`. The marked `tasks.md` that Goalner returns is then written into the working copy, for the person to commit. A folder without `tasks.md` is imported with no cards, and no `tasks.md` is written for it.
- **A refused import** is reported with Goalner's reason, and the command goes on with the next folder. Examples are an invalid folder name or a file over the limits.
- **Problems that would fail every import stop the command at once**: Goalner can't be reached, rejects the token, or the token is read-only.
- **Exit status.** The command ends with exit status 0 when nothing was refused and nothing failed, and 1 otherwise. Skipped folders don't count as failures.
- **`--dry-run`** lists what would be imported and what would be skipped, and changes nothing in Goalner or in the working copy.
- **Out of scope:**
  - archived change folders (`openspec/changes/archive/`);
  - the main specs (`openspec/specs/`);
  - updating a change Goalner already has;
  - running automatically from the worker.
- **No server change.** The command uses only endpoints that personal tokens already reach.

## Capabilities

### New Capabilities
- `openspec-sync`: `bin/sync-specs`, the command that brings the OpenSpec changes of a working copy into a Goalner project. It covers which folders it takes, which it skips, how it imports them, what it writes back, and what it reports.

### Modified Capabilities
None. The import (`openspec-changes`), changes (`changes`) and personal tokens (`api-tokens`) are used as they are specified.

## Impact

- **New code:**
  - `bin/sync-specs`, which uses Ruby's standard library only, like `bin/goalner-worker`, so that it runs without the app's bundle;
  - its code under `lib/goalner_sync/`;
  - the HTTP client `lib/goalner_worker/api.rb` is reused, with the user agent made a parameter.
- **Tests:** `test/sync/`, which runs `bin/sync-specs` as a process against this test's application served by Puma (as `test/mcp/http_transport_test.rb` does), with temporary working copies.
- **Documentation:** the README's "OpenSpec changes" section gets a "Syncing from a working copy" part next to the `jq`/`curl` recipe.
- **Unchanged:** the API, the MCP tools and the web client.
