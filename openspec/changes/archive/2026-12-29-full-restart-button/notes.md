# Notes

## The flow end to end (2026-12-28)

Rails (`RAILS_ENV=test bin/rails server`), and two real `bin/goalner-worker` processes of one runner, Fish's and Heron's, with their default intervals, against a temporary git repository. Claude Code was the stand-in of the tests (`test/support/bin/claude`), told to ignore the interrupt, so that the run took 8 seconds to stop. Driven by a script over HTTP.

| Step | Result |
|---|---|
| Fish's worker runs the implement request of `export-csv`; its worktree gets a commit and an uncommitted file; Heron's worker waits | running |
| A member resets `export-csv` with a session | 200: Idea, no history, files, cards or request, the workspace discarding |
| The run imports into the change and comments on it, with its run token | 422 and 422 |
| The member asks to explore again | 201, and the request waits |
| Fish's worker finds its request gone | it starts stopping the run 5.0 s after the reset |
| The run ends 8 s later | the worktree was there until then, though Heron's worker was idle |
| Fish's worker discards the workspace | the detach hook ran once; the worktree and the branch are gone |
| Fish's worker takes the explore request at once | a new workspace at the same path, on a new branch at `main`, without the commit or the file |
| Claude Code starts | `--session-id` with a new session, and no notes |
| The change afterwards | one comment, the explore answer, and one request |

## Checks

| Check | Result |
|---|---|
| `bin/rails test` | 1,693 runs, 1 failure (below) |
| `bin/rails test:system`, on a test build of the frontend | 342 runs, 1 error (below) |
| `bin/openapi-verify` | 86 runs, 0 failures |
| `pnpm test`, `pnpm typecheck`, `pnpm policy` | pass |
| `bin/rubocop`, `bin/brakeman` | no offenses, no warnings |

Two tests fail on this machine because of the date and the hour, not this change. Both fail the same way on the commit before it (`492f3a7`), and both pass with `TZ=UTC`:

- `test/jobs/purge_mcp_connections_job_test.rb:25`, "unused: a connection not used for 90 days ends";
- `test/system/dashboard_test.rb:55`, "deadlines show date tiles with today highlighted".
