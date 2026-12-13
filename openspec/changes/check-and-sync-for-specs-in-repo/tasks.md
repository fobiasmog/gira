# Tasks

## 1. Command, environment and project <!-- goalner:TEST-6 -->

- [x] 1.1 Give `GoalnerWorker::Api.new` a `user_agent:` keyword defaulting to `goalner-worker`, and verify the worker's tests in `test/worker/` still pass <!-- goalner:TEST-7 -->
- [ ] 1.2 Add `bin/sync-specs` (executable, standard library only) and `lib/goalner_sync/cli.rb`: parse `[<name>...] [--dry-run]`, reject unknown options with the usage, read `GOALNER_URL` and `GOALNER_TOKEN`, explain a missing one, and refuse before any request an address that is not `https://` or `http://` to `localhost`, `127.0.0.0/8` or `::1`; verify with tests in `test/sync/sync_specs_test.rb` that run the command as a process ("Run the command", "Goalner address and token", "Only encrypted or local addresses") <!-- goalner:TEST-8 -->
- [ ] 1.3 Add the test harness in `test/sync/`: serve the application with Puma as `test/mcp/http_transport_test.rb` does, build temporary working copies with `openspec/changes/<name>/` folders, run `bin/sync-specs` with the fixture tokens, and return exit status and output; verify one smoke test passes <!-- goalner:TEST-9 -->
- [ ] 1.4 Resolve the token's project with `GET /api/projects`: exactly one project or exit 1 asking for a personal token, and exit 1 when the token is rejected; verify the "Personal token", "Rejected token" and "Token of several projects" scenarios <!-- goalner:TEST-10 -->

## 2. Working copy <!-- goalner:TEST-11 -->

- [ ] 2.1 Add `lib/goalner_sync/repository.rb`: find the nearest `openspec/changes/` at or above the current directory, list change folders in name order without `archive` and dot folders, and read a folder's `proposal.md`, `design.md`, `tasks.md` and `specs/**/spec.md` keyed by capability path; verify with the "Run inside a repository", "Uncommitted change", "No OpenSpec folder" and "Every folder" scenarios <!-- goalner:TEST-12 -->
- [ ] 2.2 Check named folders before anything is sent: unknown names and `archive` end with exit 1, naming them and listing the folders found, and repeated names are taken once; verify the "Named folder" and "Unknown name" scenarios <!-- goalner:TEST-13 -->
- [ ] 2.3 Refuse files that are not valid UTF-8 locally, naming the file, and skip folders with no OpenSpec file; verify the "Not UTF-8" and "No OpenSpec files" scenarios <!-- goalner:TEST-14 -->

## 3. Sync <!-- goalner:TEST-15 -->

- [ ] 3.1 Add `lib/goalner_sync/sync.rb`: list the project's open changes once and skip folders whose name is open in Goalner or whose `tasks.md` carries a Goalner mark, with the reason; verify the "Open change of that name", "Named and already open", "Marked tasks.md" and "Name of an archived change" scenarios <!-- goalner:TEST-16 -->
- [ ] 3.2 Import each remaining folder with `POST /api/projects/{id}/openspec_changes`, sending only the files that exist and an empty `tasks` text when `tasks.md` is missing; verify the "Every file" and "No tasks.md" scenarios against the database <!-- goalner:TEST-17 -->
- [ ] 3.3 Write the returned `tasks_text` into `tasks.md` through a temporary file and a rename, only when the folder had `tasks.md`, and report a failed write as a failure of that folder; verify the "Marked", "Synced again" and "Not committed" scenarios, the last in a git working copy whose status shows only `tasks.md` modified <!-- goalner:TEST-18 -->
- [ ] 3.4 Report 422, 409 and 404 as refusals with Goalner's message and fields and go on; stop with exit 1 on 401, 403, 429, 5xx and an unreachable Goalner, naming the folders imported so far; verify the "Invalid name", "Over a limit", "Read-only token" and "Goalner goes away" scenarios, the last with a stand-in server <!-- goalner:TEST-19 -->
- [ ] 3.5 Print one line per folder with the change's page address for imported ones, the summary `<PROJECT>: N imported, N skipped, N refused`, and exit 0 only when nothing was refused or failed; verify the "Mixed run" and "Nothing to do" scenarios and that the token never appears in the output <!-- goalner:TEST-20 -->
- [ ] 3.6 Add `--dry-run`: same checks and GET requests, `would import` lines with the files, no import and no file written; verify the "Dry run" scenario <!-- goalner:TEST-21 -->

## 4. Documentation and checks <!-- goalner:TEST-22 -->

- [ ] 4.1 Add "Syncing from a working copy" to the README's "OpenSpec changes" section: creating a read-write personal token, `GOALNER_URL` and `GOALNER_TOKEN`, the `https://`-or-localhost rule with an SSH tunnel for an instance on another machine, running `bin/sync-specs` from another project's clone, `--dry-run`, committing the marked `tasks.md`, and merging the folder into `main` before asking Goalner's agents for its next step; verify the documented commands run as written against the development instance <!-- goalner:TEST-23 -->
- [ ] 4.2 Run `bin/sync-specs --dry-run` and then `bin/sync-specs` in a scratch working copy against the development instance, and check that the change appears on its page with its files and cards; then run `bin/rubocop` and `bin/rails test` and verify both pass <!-- goalner:TEST-24 -->
