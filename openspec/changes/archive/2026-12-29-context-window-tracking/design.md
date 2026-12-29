## Context

See proposal.md for why. The answers to the explore questions are in the change's thread: keep the whole history, keep provider, model and effort with each reading so another provider can reuse the same parts, and do without the `/context` breakdown.

- **What a run prints.** The worker runs `claude -p --output-format stream-json --verbose`. Every `assistant` message carries `message.id`, `message.model`, `message.usage` (`input_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens`, `output_tokens`) and `parent_tool_use_id`, which is set for a subagent's messages. One turn comes as several messages that share `message.id` and `usage`: request 128 had 16 assistant messages for 7 turns. The `system`/`init` message names the `model` and an `effort`, which was `null` in every run measured. The `result` message carries `modelUsage[<model>].contextWindow`, which was 1,000,000 for `claude-opus-5-5`. Its `usage` is summed over the whole run, so it says nothing about the context now.
- **Measured.** At the end of request 128 the last turn read 2 + 281 + 276,528 = 276,811 tokens. That matches what Claude Code would show for the session.
- **How output reaches Goalner.** `Worker#watch` hands each line to `Console#run_line`, which prints it and passes lines and results to `OutputSender`. The sender posts one batch per request every 2 seconds to `POST /api/runner/requests/:id/output`, as `{ stream, lines, results }`. `ChangeRequest#add_output!` stores the batch under a row lock, and re-sent lines are skipped through the unique `(change_request_id, stream, seq)` index.
- **Stints.** `changes.agent_taken_at` is when the agent's current stint began. A restart of exploring sets it again, along with a new `agent_session_id`. A release clears it.
- **Pages.** The change page reloads the change every 10 seconds (`REFRESH_MS`) while a request is open. The changes screen refreshes its list every 10 seconds while it is shown. Both read `agent` from `ChangeSerializer`.
- **Specs.** Strict validation refuses a MODIFIED copy of "Send the output to Goalner" because it is over 500 characters. So that requirement stays as it is, and the new "Send context readings" requirement names itself as an addition to it.

## Goals / Non-Goals

**Goals:**
- A reading for every model turn of the agent's own conversation, at no extra cost to the run: no extra calls to the model, no extra posts.
- One provider-neutral shape from the worker to the screen, so that a second provider needs only a new reader in the worker.
- Current context and per-request context cost one query each in lists and in the detail.

**Non-Goals:**
- Exact agreement with Claude Code's own percentage. Claude Code may count a reserved buffer or output tokens differently, and the share here is tokens over window.
- Readings for agents that do not run through `bin/goalner-worker`.
- Pushing readings to the browser. The pages pick them up on their existing refresh.

## Decisions

### 1. A reading per turn, from the input side of `usage`

The tokens in context are `input_tokens + cache_creation_input_tokens + cache_read_input_tokens` of the turn: what the model was given on that call. `output_tokens` are left out. They join the context on the next turn, which counts them then, and Claude Code's status line counts the same way.

- One reading per `message.id`. Later messages with an id already read are skipped.
- Messages with `parent_tool_use_id` are skipped. A subagent's context is its own, and its turns would make the meter jump up and down.
- The time is the message's `timestamp` when it has one, or the time the worker read the line.
- A compaction, if Claude Code ever runs one (Goalner did not block it), simply shows up as a lower next reading.

Alternatives considered:
- *One reading per run, at its end.* The page would show nothing during a long implement run, which is exactly when the meter matters. Rejected.
- *Asking Claude Code for `/context` after each run.* That gives the breakdown, but costs a resumed call per run, adds lines to the session, and only works with Claude Code. The thread agreed to go without the breakdown. Rejected.

### 2. Provider-neutral reading, provider-specific reader

A reading has the fields `seq`, `at`, `provider`, `model`, `effort`, `tokens` and `window`. Goalner validates them as plain strings and integers and never interprets provider or model.

In the worker, `GoalnerWorker::ContextReaders::ClaudeCode` turns parsed stream-json messages into readings. Its interface is `read(message) -> reading or nil` for every message, plus `windows` learned from `result` messages. The worker builds the reader for its client. There is only Claude Code today, so the choice is a constant, not a setting. A reader for another CLI implements the same two methods, and nothing after it changes.

`provider` is `anthropic` for the Claude Code reader. `effort` is the `effort` of the `init` message, or `null`. Agents have no effort setting today, so readings will mostly say none until one exists.

Alternatives considered:
- *Storing Claude Code's `usage` object as JSON.* Every later reader would have to know Claude Code's fields, which is the opposite of what the thread asked for. Rejected.
- *A `client` field naming the CLI and its version.* Not asked for, and `provider` plus `model` already tell readings apart. It can be added later without breaking anything.

### 3. The window, learned from the run's end

Claude Code reports the window only in `result.modelUsage`. The worker keeps a `model -> window` map in memory, filled from every `result`, and sets `window` on each reading whose model is in the map. When a run ends and its last reading had no window, the worker sends that reading again under a new `seq`, with the window and the result's time. The meter then fills in once the first run of a model ends, instead of staying unknown.

The map is not written to disk: the worker's local state holds only locks and the run's pid, on purpose. After a worker restart, the first run's readings have no window until that run ends.

Alternatives considered:
- *A table of known windows per model in the worker.* It would go stale with every new model and with 1M-context variants. Rejected.
- *Goalner filling a missing window from earlier readings of the same model.* That stores a value nobody reported, and a model can run with different windows. Rejected.

### 4. Readings travel in the output batches

`OutputSender` gets a third queue, `reading(request_id, reading)`, numbered per request like lines. Each round takes up to 100 readings per request into that request's batch, and a batch may hold only readings. The queue keeps at most 1,000 readings and drops the oldest, independently of lines and results. Retries, the 404 drop and the last send on stop cover readings as they cover the rest of the batch.

Readings sit in the request's batches, so a reading taken while the worker works on request A goes to A, even if the run is stopped and the worker moves to B.

Alternatives considered:
- *A runner endpoint of its own.* That means more posts against the runner's rate limit and a second retry loop, for no gain. The output batch is already per request, retried, and leased-agent-checked. Rejected.
- *Piggybacking on the take every heartbeat.* Takes are per project, not per request, and carry no batch semantics. Rejected.

### 5. Storage

A `context_readings` table:

| column | type |
|---|---|
| `change_request_id` | bigint, not null, FK, `on_delete: :cascade` |
| `change_id` | bigint, not null, FK, `on_delete: :cascade` (denormalised for per-change queries) |
| `stream` | uuid, not null |
| `seq` | integer, not null, > 0 |
| `read_at` | datetime, not null |
| `provider` | string(50), not null |
| `model` | string(200), not null |
| `effort` | string(50), null |
| `tokens` | integer, not null, ≥ 0 |
| `window_tokens` | integer, null, > 0 (`window` in JSON; `WINDOW` is reserved in PostgreSQL) |
| `created_at` | datetime |

The unique index `(change_request_id, stream, seq)` skips readings that were sent again, as for lines. The index `(change_request_id, read_at, id)` serves the last reading per request, and `(change_id, read_at, id)` the current context of a change. The agent is the request's `taken_by`, so it is not stored again. `add_output!` gains `readings:` and inserts them under the same row lock. It drops those beyond 5,000 per request by counting first, as the line cap does. The cap needs no flag: at about 7 turns for a short request, 5,000 is far past any real run.

The table is not deleted with archiving. Requests go only with their change, and changes only with their project. The cascades remove the readings then.

### 6. Current context and context per request

- **Current context of a change:** the latest reading, by `read_at` then `id`, of the change's requests whose `taken_by_id` is the change's `agent_id` and whose `taken_at >= changes.agent_taken_at`. It is `nil` when the agent is not on the change. For lists, one `DISTINCT ON (change_requests.change_id)` query over the listed changes, joined to `changes` for the stint condition. For the detail, the same query for one change.
- **Context at the end of a request:** the latest reading of each request, from one `DISTINCT ON (change_request_id)` query over the change's requests. It is attached to the history entry whose state is `done` or `failed`. Other entries carry `context: null`.
- JSON: `{ provider, model, effort, tokens, window, read_at }`, as `ChangeAgent.context` and `ChangeEvent.context`, each nullable, in `docs/openapi.yaml` as a `ContextReading` schema. The MCP tools pick it up from the document.

Using the stint rather than the session keeps readings free of any Claude Code notion, and still resets the meter on a restart or a release.

### 7. The meter

`ContextMeter.vue` takes a reading and the change's `blocked_at`, and has a `compact` variant.
- Full variant: a bar (6px high, like `ProgressBar`) with "277k / 1M · 28%" and the model in small muted text. The numbers use `Intl.NumberFormat(locale, { notation: "compact" })`, with English's "K" written "k" as Claude Code writes it, so English reads "277k" and Russian "277 тыс.". The share is rounded to the nearest whole percent, as the spec's examples read (277,113 of 1,000,000 is 28%), but stays at 99% at most while the tokens are below the window, so 99.6% shows as 99% rather than 100%.
- Compact variant: a 40px bar and the share, in the changes screen header next to the working marker.
- `role="meter"` with `aria-valuemin=0`, `aria-valuemax=window`, `aria-valuenow=tokens` (the window while blocked), `aria-valuetext` set to the text shown, and `aria-label` and `title` set to the tooltip. Without a window there is no `role="meter"` and no bar, only the text "41k tokens", with the tooltip as hidden text. The meter wraps on narrow screens, breaking a long model name rather than widening the page.
- Colours: the primary colour below 80%, a new `--color-warning` (#8a5300, checked for contrast in `tokens.test.ts`) from 80%, and the danger token with a full bar and "full" while `blocked_at` is set. 80% is a constant in the component. Nobody asked to configure it.
- Tooltip: "anthropic · claude-opus-5-5 · effort: not reported · 277,113 of 1,000,000 tokens · 2 minutes ago", with the relative time from the existing date helpers.

The history line appends " · " and the short "used / window (share)", or "used tokens", to the done and failed lines that `ChangeLog`/the thread already render.

## Risks / Trade-offs

- [Claude Code changes the shape of `usage` or `modelUsage`] → The reader returns no reading when the fields are missing or not integers, so the meter just disappears and nothing fails. Reader tests pin the fields with a recorded run.
- [The share differs from Claude Code's own display] → The tooltip shows exact tokens and window, and the change is still blocked by the hook, not by the meter. Non-goal.
- [The window is unknown on the first run after a worker restart] → That run's last reading is resent with the window at its end. Only that run's live view shows tokens without a bar.
- [Row growth] → About one row per turn, 100 bytes each. A busy change with 2,000 turns is about 200 KB. The per-request cap bounds runaway runs.
- [Late batches after a restart of exploring] → They belong to the old request, which was taken before the new stint began, so they never show as the current context.
- [Main moved] → `show-session-id` is on `main` and touches the same files. Merge `main` into this branch before implementing.

## Migration Plan

1. Deploy Goalner with the migration. Older workers send no readings, and the meter and the history simply show nothing.
2. Update the worker checkout. Its readings start with the next run.
3. Rollback: an older worker sends none. An older Goalner ignores `readings` in the batch, since the controller reads only the keys it knows. The table can be dropped with the migration's rollback.

## End-to-end run

`test/system/context_end_to_end_test.rb` sends a recorded run of Claude Code (request 128, kept without its content in `test/fixtures/files/worker/claude_code_run.jsonl`) through the worker's `ClaudeCode` reader and `OutputSender`, over HTTP with a runner's secret and a live lease, to Goalner, while a member watches the change page and the changes screen:

- after the run's first turn, the change page shows "270k tokens" (2 + 1,041 + 268,569 = 269,612), with no bar: the window is not known yet;
- after its last turn, "277k tokens" (276,811), as the last turn of `log/agents/3/128.jsonl` reads;
- at the run's end, its result names the window of `claude-opus-5-5`, 1,000,000, and the last reading comes again with it: the meter reads "277k / 1M · 28%", and the changes screen "28%". The request holds 8 readings: one per turn of the run's 7, and the one sent again;
- once the request is finished, its line in the thread reads "Fish (agent) finished implementing · 277k / 1M (28%)".

A live run, with `bin/goalner-worker` starting Claude Code against a Goalner that runs this branch, is still to be done by a person (tasks.md, "Workflow follow-up"): from inside a worker, it would take a new runner and agent in the shared database, and a live model run.

## Open Questions

- Whether agents should get an effort setting that the worker passes to Claude Code. Until then, the effort recorded is whatever the run reports, mostly none.
