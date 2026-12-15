## Context

See proposal.md for why. This builds on `add-change-run-log` (archived 2026-11-30), whose decisions 1 to 7 still hold except where this design says otherwise.

- **Worker.** `Console#run_line` prints `assistant` messages (text, and one line per `tool_use` from `tool_summary`, which keeps the first line of the command, path or pattern and cuts it at 100 characters) and the `result` line. It ignores `user` messages, which carry each call's `tool_result` blocks (`tool_use_id`, `content` as a string or a list of text and image blocks, `is_error`). Every printed line, split on newlines, goes to the sink `OutputSender#call(request_id, text)`. The sender queues at most 5,000 lines and posts one batch per request every 2 seconds from its own thread.
- **Server.** `POST /api/runner/requests/:id/output` validates `{ stream, lines: [{ seq, text }] }` and calls `ChangeRequest#add_output!`, which inserts lines under a row lock on the request. Lines are read with `GET .../requests/:id/output?after=`, 1,000 at a time.
- **Log tab.** `ChangeLog.vue` renders each request's lines as text nodes in one `<pre>` scroll box, polls every 2 seconds while a run may still print, and follows the end only while the reader is at it.
- **Storage.** Production runs on one host. `/rails/storage` is the persistent `goalner_storage` volume, used today by Active Storage's `local` service. A change's requests are deleted only with the change (`has_many :requests, dependent: :delete_all`), and a change only with its project (`dependent: :destroy`, so the change's callbacks run).
- **Sizes.** The largest request measured for `add-change-run-log` had 1.56 MB of stream-json, 83% of it tool inputs and results. A 2-minute explore run on this machine (`log/agents/2/4.jsonl`) printed 38 lines, while its Bash results came to 492 lines (34 KB).
- **Logs.** `filter_parameters` does not cover `text`, so the text of output lines already reaches the Rails request log today.

## Goals / Non-Goals

**Goals:**
- A member can see what every tool call did, in full, without access to the runner's machine.
- The terminal stays readable: full calls, no results.
- Results never slow a run, never crowd out output lines, and never grow the database by more than an index row per call.

**Non-Goals:**
- Structured rendering of results (diff colouring, syntax highlighting, collapsing long results). They are text, as the agent got them.
- Pushing results to the browser. They are fetched when opened.
- Hiding secrets other than those the worker knows.
- More than one app host. Result files are as local as Active Storage files already are.

## Decisions

### 1. A result travels with its call's id, in the existing batches

Each `tool_use` block carries an `id`, and its `tool_result` names the same `tool_use_id`. That id is the call id everywhere: on the lines of the call, on its result, in the index, and in the Log tab.

- The console tags each line of a tool call with the call id: `sink.call(request_id, text, call_id)`.
- When a `user` message arrives, the console turns each `tool_result` block into a result. String content is kept as is. In list content, text blocks are joined with newlines and image blocks become `[image]`. The result goes to `sink.result(request_id, call_id, text, error:, cut:)`. Nothing is printed.
- Calls of subagents (messages with `parent_tool_use_id`) are handled the same way. Their lines are already printed today.
- The sender puts results in the same batch as their request's lines. A batch may carry results and no lines.

Alternatives considered:
- *A separate endpoint for results.* This doubles the posts against the runner's 300-a-minute limit, for no gain. Rejected.
- *Sending `tool_use_result` instead of the `tool_result` content.* That field holds per-tool structures (Bash's `stdout` and `stderr`, Edit's whole original file), whose shapes Claude Code may change. The `tool_result` content is uniform, and it is what the agent actually read. Rejected.
- *Sending the result as a run of output lines.* That puts results back on the line cap, and in the terminal. Rejected.

### 2. Tool call lines

`tool_summary` gives way to a detail per tool, never cut:

| Tool | Line |
|---|---|
| Bash | `→ Bash: <command>` |
| Read, Edit, MultiEdit, Write | `→ <tool>: <file_path>` |
| NotebookEdit | `→ NotebookEdit: <notebook_path>` |
| Grep | `→ Grep: <pattern>`, plus ` in <path>` and ` (<glob>)` when given |
| Glob | `→ Glob: <pattern>`, plus ` in <path>` when given |
| other tools | `→ <tool>`, plus `: ` and the first of `command`, `file_path`, `path`, `pattern`, `url`, `query`, `skill`, `description` that the input has |

A detail of several lines prints its first line after the prefix. Every later line is indented by the prefix's width, so it starts under the detail's first character. A trailing newline is dropped. All of the call's lines carry its call id.

A single line over 4,000 characters is still cut by the server's line cap (spec `run-logs`, "Send output"). This is rare: heredocs and long scripts split into short lines.

### 3. Edit and Write send their change

An Edit result says only that the file was updated, so the console keeps the `tool_use` input of Edit, MultiEdit, Write and NotebookEdit calls, keyed by call id, until their result arrives. It then sends:
- Edit: each line of `old_string` prefixed with `- `, then each line of `new_string` prefixed with `+ `.
- MultiEdit: the same for each of its edits, separated by a blank line.
- Write: the `content` as is.
- NotebookEdit: `new_source` prefixed with `+ `.
- When the call failed: a blank line, then the result.

The kept inputs are cleared when their result arrives, and when the run ends.

### 4. Hiding the secrets the worker knows

`Console` gets a list of secrets to hide. The worker adds each run token when it leases (`lease!` and `lease_again!`) and keeps the old ones, since a run started under an earlier token still has it in its environment. It also adds the runner's secret. Before printing a line and before handing a result to the sender, the console replaces each secret with `[run token]` or `[runner secret]`. Hiding happens before printing, so the terminal and the Log tab still show the same lines.

A secret split by a line break, or by the cut at 100,000 characters, is not hidden. Nothing else is hidden. That was decided on purpose: results may hold repository and machine secrets, and every project member can read them.

### 5. The sender: results apart from lines

`OutputSender` keeps results in a queue of their own. Each holds `[request_id, call_id, text, error, cut]`, and the worker has already cut the text to 100,000 characters.
- The results queue holds at most 5,000,000 characters and drops its oldest results beyond that. It never drops lines, and the 5,000 lines never count against it.
- Each round takes, per request, up to 1,000 lines and up to 100 results, stopping once the results reach 1,000,000 characters. A single result always fits, since it is at most 100,000. This keeps every post at a few MB at most.
- Retries, backoff, the 404 drop and the last send on stop work as today, and cover the whole batch.

### 6. Storage: one append-only file per request, indexed in the database

This was chosen in exploration over rows in Postgres, Active Storage blobs per batch, object storage, results kept on the worker and fetched on demand, and compressed batches in Postgres. It costs one index row per call, and database backups stay small.

- **Files.** `<root>/<change id>/<request id>.gz`, where root is `config.x.tool_results_root`: `storage/tool_results` in development and production, and `tmp/storage/tool_results/<test process>` in tests, so that parallel test databases with the same request ids don't share files. Each result is written as its own gzip member, appended to the file, so one result can be read and inflated without the rest.
- **Index.** A new table `request_tool_results`: `change_request_id` (foreign key, cascade delete), `call_id` (string, at most 100 characters), `offset` (bigint), `length` (integer, compressed bytes), `size` (integer, characters), `error` (boolean), `cut` (boolean), `created_at`. Unique on (`change_request_id`, `call_id`).
- **Lines.** `request_output_lines` gets `call_id` (string, null when the line shows no call).
- **Requests.** `change_requests` gets `results_size` (bigint, default 0) and `results_cut` (boolean, default false).
- **Writing.** `add_output!(stream:, lines:, results:)` works under the row lock it already takes:
  1. Lines are handled as today, now with their call ids.
  2. Results whose call id is already indexed are skipped.
  3. Each result is cut to 100,000 characters. Results that would take `results_size` past 5,000,000 are dropped, and `results_cut` is set.
  4. The kept results are appended to the file in one open, and the file is flushed and fsynced.
  5. Their index rows are inserted, and the two columns updated.
  
  Because the file is written before the index, a crash or a rolled-back transaction leaves unused bytes in the file, never an index row pointing at nothing. The row lock also serialises two workers writing to one request.
- **Reading.** Read `length` bytes at `offset`, inflate them, and force UTF-8 with `scrub`. A failed read, from a missing file or bad bytes, is reported to Sentry and answered as a missing result.
- **Deleting.** `Change` gets an `after_destroy_commit` that removes `<root>/<change id>/`. No other path deletes requests.

### 7. Endpoints

- `POST /api/runner/requests/:id/output`:
  - Each line may have `call_id`.
  - The batch may hold `results: [{ call_id, text, error, cut }]`, at most 100.
  - A call id matches `/\A[A-Za-z0-9_-]{1,100}\z/`.
  - A malformed line or result is a 422 for the whole batch.
  - The answer adds `results_received` and `results_cut` to `received` and `cut`.
- `GET /api/projects/:project_id/changes/:change_id/requests`: each request's `output` adds `results_cut`, and `failed_calls`: the ids of its calls whose result says they failed, in the order their results arrived. The tab lists requests on every poll, so a call that fails after its lines were shown is marked on the next poll.
- `GET .../requests/:id/output?after=`: each line is `{ id, text, call_id }`.
- `GET .../requests/:request_id/output/calls/:call_id`: `{ text, error, cut }`, or 404 when the call has no result. Session only, members only, and left out of the API document and the MCP tools, like the other output reads.

### 8. Request logs

`:text` joins `filter_parameters`. This keeps the text of lines and results out of the Rails log, as `security-baseline` requires for free text. Filters match parts of names, so any other parameter whose name contains `text` is filtered in logs too. That is harmless, because only logs are affected.

### 9. The Log tab

- **Markup.** The output box becomes a `<div>` with the same font, `white-space: pre-wrap` and scroll behaviour, since a `<pre>` cannot hold result blocks. Consecutive lines with the same call id form one `<button type="button">` showing the lines as text, with `aria-expanded` and `aria-controls`. It is styled as text (block, left aligned, font inherited), with hover and focus marks. Lines without a call id stay text.
- **Grouping.** Groups are computed over all of a request's loaded lines, so a call whose lines straddle two pages is still one group.
- **Results.** Opening a call fetches its result once and caches it per request and call id. The result is shown below the call in a nested box: a `<pre>` of text nodes, with a height limit (about 24rem) and its own scroll. A failed call says "Failed" in text above the result, and a cut one says it was cut at 100,000 characters.
- **No result.** While the request is taken, a missing result says that it has not arrived yet, and each poll asks again for the open calls still missing one. Otherwise it says that no result was kept.
- **Following.** Opening or closing a result never scrolls the box. Following the end works as before, on new lines only.
- **Failed calls.** A call whose id is in its request's `failed_calls` is marked before it is opened: its lines are shown in the danger colour (`--color-danger`, at least 4.5:1 against the output box), and, since colour alone tells nothing to a screen reader or to someone who does not see red, the button says it failed in text as well: a visually hidden "Failed" after the call's text, part of its accessible name. Added after review: a member asked for failed commands to stand out in the output.
- **Texts.** English and Russian texts for failed, cut, loading, not yet and not kept. The button's accessible name is the call's text, followed by "Failed" for a failed call.

### 10. Docs

- **DEPLOYMENT.md:** the `goalner_storage` volume now holds tool results, and needs a backup of its own alongside the database.
- **README, "Running agents":** the Log tab opens a tool call to show its result.

## Risks / Trade-offs

- [Secrets of the repository or the runner's machine are readable by project members] → Decided. The run tokens and the runner's secret are hidden. Spec `agent-worker`, "Hidden secrets", says plainly that nothing else is.
- [Disk use grows with every run] → At most 5,000,000 characters per request, which compress to a fraction of that. Results are deleted with their project. No expiry yet (see Open Questions).
- [The database is restored without the volume, or the other way round] → Index rows without bytes read as "no result kept". Bytes without index rows are unused. DEPLOYMENT.md asks for both backups.
- [A second app host would not see the files] → Same constraint as Active Storage `local` today. Moving to object storage would change only the read and write of decision 6.
- [Partly hidden secrets] → A token split across lines, or cut at the 100,000th character, shows in part. Accepted.
- [Bigger posts] → At most 1,000 lines and about 1,000,000 characters of results per batch. Results are cut to 100,000 characters on the worker before they are queued.
- [Rendering cost] → Up to 20,000 lines were already text nodes. Calls add a button per group, a few hundred per run, and results render only when opened.
- [Mixed versions] → An older Goalner ignores `results` and `call_id`: its validation checks only `seq` and `text`, so lines still arrive. An older worker sends no call ids, and its calls stay plain lines.

## Migration Plan

1. Deploy Goalner: the migrations, the endpoints, the Log tab and the log filter. Existing outputs are unchanged, and their calls are plain lines.
2. Add the `goalner_storage` volume to the server's backups.
3. Restart workers on the new checkout (Fish and Heron run from this repository's checkout).

Rollback: drop `request_tool_results`, the `call_id` column and the two request columns, and remove `storage/tool_results/`. Workers are unaffected: an older Goalner ignores what it doesn't know.

## End-to-end check

Run on 2026-12-13 by a member, with Fish's worker on this branch and the Log tab open; the data was then checked read-only in the development database and the result files.

- **Tool calls and results (5.1).** Throwaway change `test`, explore request 31, which ran the steps of the check: 10 tool calls, 10 results.
  - The heredoc `cat > tmp/log-check.txt <<'EOF'` is one call of 5 lines, shown as one control.
  - `ls /no/such/directory` has its result marked as failed.
  - `env`'s result holds `GOALNER_TOKEN=[run token]`, and no run token anywhere.
  - The Edit's result is its change, `- two` then `+ TWO`.
  - None of the 28 lines outside calls holds a result; the one that names `GOALNER_TOKEN` is the agent's own text.
  - The member saw the commands whole in the terminal and the tab, and the results open by a click in the tab only. An earlier run, explore request 27 of `test-spec` (13 calls, all on one line), showed the same.
- **Found.** `env`'s result also shows the other secrets of the worker's environment, such as `CLAUDE_CODE_MESSAGING_TOKEN` when the worker is started from a Claude Code terminal. That is as decision 4 says (only the run tokens and the runner's secret are hidden), but members can read them; see Open Questions.
- **Sizes (5.2).** Request 31: `results_size` 8,526 characters in a result file of 3,809 bytes (45%). Request 27: 18,497 characters in 7,628 bytes (41%). Both files are exactly the sum of their index rows' lengths: no unused bytes.

## Open Questions

- Should the worker keep known secrets of its own environment out of runs, or hide them too, such as `CLAUDE_CODE_MESSAGING_TOKEN`, which the end-to-end check found in an `env` result? Decision 4 hides only the run tokens and the runner's secret.
- Should results expire before their request does, for example after 90 days, to bound disk use? This can be added later as a cleanup job without changing this design.
