## Context

`bin/goalner-worker` runs each request as `claude -p --output-format stream-json`. `Child` reads the run's output a line at a time and writes it to `log/agents/<agent id>/<request id>.jsonl`. `Worker#watch` hands each line to `Console#run_line`, which prints the run's text, one line per tool call and the run's end. The worker's own events go through `Console#event`, and the attach hook's output is printed as events too. The terminal is the only place where this is visible.

The worker is a single thread: it pumps the run's output every second, and takes a request every heartbeat as the run's liveness check. `Api` calls are synchronous, with a 5-second open timeout and a 30-second read timeout.

On the server, runner endpoints live under `/api/runner` (`Api::Runners::BaseController`): runner secret only, 300 requests a minute per runner, left out of the OpenAPI document. A runner reaches what its live leases allow: `Current.runner.leases.live` names the agents (users) it runs, and `change_requests.taken_by_id` names the agent of a request. Endpoints are session-only unless opened with `allow_token_access`. The web client polls with `refresher` (`REFRESH_MS`, 10 seconds) while a change has an open request. ActionCable is not loaded.

The change page (`ChangePage.vue`) is a grid: header, request bar, workspace panel, then two columns above 1100px, with idea and thread on the left and the OpenSpec files on the right. The file tabs already form a `role="tablist"` with arrow-key handling.

The run logs measured on 2026-11-28: the largest request (`log/agents/11/17.jsonl`) is 1.56 MB, and 83% of that is tool inputs and results. What the terminal shows of it is about 60 KB.

## Goals / Non-Goals

**Goals:**
- What a member sees in the Log tab is what the worker's terminal shows for that request, line for line.
- Sending output never slows down or stops a run.
- No new infrastructure: no ActionCable, no SSE, no background jobs.

**Non-Goals:**
- Changing what the terminal shows. If the short form needs more or less, `Console` changes, and the Log tab follows.
- Live push to the browser. Polling every 2 seconds while the Log tab shows a live run is enough at this scale, and the data model allows push later.
- The worker's output outside requests. Nothing would show it yet.

## Decisions

### 1. The worker sends the lines it prints, nothing else

`Console` is where each terminal line is written. It gets an output sink. Each line it writes, split on newlines, is printed as today and also handed to the sink with the id of the current request, when there is one. Everything the terminal shows for a request reaches Goalner, and nothing else does: no stream-json, no tool results, no thinking.

Alternatives considered:
- *Structured entries* (kind, tool, detail, event codes the page translates). They would allow styling and translation, but they create a second output format to keep in step with the terminal. Rejected: the point is to see the terminal in the app.
- *Sending the `.jsonl` from a byte offset.* That is durable across worker restarts, but it is 25 times the data, holds file contents and command output, and the server would have to shorten it the same way `Console` does. Rejected.

### 2. The current request is set by `Worker#work`

The worker tells the console which request it works on. It sets it at the start of every pass of the `work` loop (which covers attaching, the hook, the run, stopping, checkpoints, retry waits and failing the request), sets it again when the loop moves on to another request, and clears it when `work` returns. Lines printed while it is cleared, such as leasing, "Waiting for requests" and removing workspaces, stay terminal-only.

The run's last line (duration and cost) comes after the agent called `finishRequest` inside the run. It still belongs to the request, because the request stays current until the run has ended and `work` moves on.

### 3. A sender thread with a queue

The console puts each line on a `Queue` as `[request id, text]`. One sender thread takes lines off the queue, groups them by request, and posts a batch per request at most every 2 seconds. It retries a batch with backoff (2 s doubling to 30 s) until Goalner takes it or answers 404, and only then moves on, so lines stay in order. It keeps at most 5,000 unsent lines and drops the oldest beyond that. When the worker stops, the main thread tells the sender to send what is waiting once, waits up to 5 seconds, and exits.

Why a thread when the worker is otherwise single-threaded: a POST to a Goalner that hangs would block the pump loop for up to 35 seconds. The run's pipe would fill, and `claude` would stall on its writes. The thread shares only the queue with the main thread. It uses its own `Api` instance, and Net::HTTP releases the GVL while it waits.

Alternative: posting from the pump loop with short timeouts and a send-next-at time. That stays single-threaded, but every slow answer still costs the run its pump turn. Rejected.

### 4. Numbering and duplicates

Each worker process picks a random stream id (a UUID) when it starts, and numbers its lines from 1 per request. A batch is `{stream:, lines: [{seq:, text:}]}`. Goalner keeps a unique key on (request, stream, seq) and skips lines it already has, so a batch sent again after a lost answer adds nothing. Lines are read back by Goalner's own increasing row id, which is the order they were received. That is the order they were printed, because one stream sends its batches in order and only one worker runs an agent at a time.

### 5. Storage

A new table, `request_output_lines`: `id` (bigint), `change_request_id` (foreign key, deleted with the request), `stream` (uuid), `seq` (integer), `text` (text, at most 4,000 characters), `created_at`. Unique index on (`change_request_id`, `stream`, `seq`), and an index on (`change_request_id`, `id`) for reading after a line.

`change_requests` gets `output_lines_count` (integer, default 0), `output_cut` (boolean, default false) and `output_at` (datetime, null until the first line). They serve the list of requests with output without counting rows, and let the cap be checked cheaply. A batch is inserted under a row lock on the request: insert only the lines that fit under 20,000, then update the three columns, and set `output_cut` when lines were dropped. Requests with output are those with `output_at` set.

### 6. Endpoints

- `POST /api/runner/requests/:id/output`, runner secret. 404 unless `Current.runner.leases.live.exists?(agent_id: request.taken_by_id)`. Any request state and any change state are accepted (spec `run-logs`, "Send output"). 422 for a malformed batch or more than 1,000 lines. 200 with `{ received:, cut: }`.
- `GET /api/projects/:project_id/changes/:change_id/requests`, session only: the change's requests with output, newest first, with step, state, agent, `taken_at`, `finished_at`, `output_lines_count`, `output_cut` and `output_at`. This adds `index` to the existing nested `requests` resource, which only has `create`.
- `GET /api/projects/:project_id/changes/:change_id/requests/:id/output?after=<line id>`, session only: up to 1,000 lines `{ id, text }` after the given id, with `more` and `cut`.

Neither read endpoint is opened to tokens. Agents read the thread, and people read the log.

### 7. The change page

- **Tabs.** One panel below the workspace replaces the two columns, with tabs Thread, OpenSpec and Log, built like the file tabs: a `role="tablist"` with arrow keys. The tab is in the query (`?tab=openspec`, `?tab=log`, no query for Thread), set with `router.replace`. Each tab keeps its state while hidden (`v-show`), so the comment draft, the selected file and the log's scroll position survive switching. The draft already lives in the page.
- **Log tab** (a `ChangeLog` component). It loads the list of requests with output when first shown. The newest request is open, and the others open on demand, each loading its lines on first open. The output is a `<pre>` in a scroll box of fixed height (about 70% of the viewport), so that following the end has a clear meaning. Lines are rendered as text nodes, never as `v-html`.
- **Polling.** While the Log tab is shown, the page is visible, and either a request is taken or the newest output got a line in the last 30 seconds, the tab asks for lines after its last one every 2 seconds, with `refresher(…, 2_000)`. It also refreshes the list when the open request's state changes. The 30-second tail picks up the lines the worker prints after the request was finished, such as the run's duration and cost.
- **Following.** If the box is scrolled to within a few pixels of the end before lines are added, it scrolls to the new end afterwards. Otherwise it stays where it is, and a "Jump to the end" button appears.
- **Live marker.** While `change.request?.state === "taken"`, the Log tab's label carries a dot and the visually hidden text "live".

## Risks / Trade-offs

- [Lines printed but not sent when a worker is killed] → They stay in the terminal and the `.jsonl`. A clean stop tries one last send. Accepted for a convenience view.
- [Event times are the runner's clock and time zone] → The worker prints `[HH:MM:SS]` in its local time, and the Log tab shows it unchanged. The request list shows taken and finished times in the viewer's zone, which anchors the lines. Accepted.
- [Runner rate limit shared by its agents] → One batch per 2 seconds per busy agent is 30 requests a minute. Five busy agents on one runner, plus leases and checkpoints, stay well under 300 a minute. A 429 is handled like any failed batch, with backoff.
- [A runaway run fills the table] → 20,000 lines (about 2 MB at most) per request, and the worker's queue is capped at 5,000 lines.
- [Secrets in the output] → `Console` already prints no secrets (spec `agent-worker`, "Run a request"), and nothing outside what it prints is sent. Tool results, where an echoed token would show up, are not sent.
- [Mixed versions] → An older worker sends nothing, and its Log tab stays empty. A newer worker against an older Goalner gets the JSON 404 of unknown API paths and drops its batches without retrying.
- [Polling load] → Only while someone has a Log tab open on a live run, and each poll is an indexed read of the lines after an id.

## Migration Plan

1. Archive `add-runners-and-workspaces` first: `agent-worker` and `agent-runners` exist only in that change until then.
2. Deploy Goalner (migration, endpoints, page). Existing requests have no output, and their Log tab says so.
3. Restart workers on the new checkout. Fish and Heron are run from this repository's checkout, so pulling and restarting `bin/goalner-worker` is enough.

Rollback: workers ignore 404s on the output endpoint, so Goalner can be rolled back on its own. The table and the three columns can be dropped.

## End-to-end run

On 2026-11-30, Fish ran through `bin/goalner-worker Fish` from this change's checkout, against the development instance, on the throwaway change `try-run-log` of TEST (change 19). The Log tab was open in headless Chrome. Each terminal line was stamped when the worker printed it, and compared with the time Goalner received it and the time it showed on the page.

- **Explore request 35** (a 14-second run, 11 lines): each line reached Goalner within 2.0 seconds of the terminal printing it, which is the send interval. The lease and "Waiting for requests" lines before it were not sent. Fish called `finishRequest` at 10:19:18.7 and Goalner finished the request at 10:19:18.9. The run's last line, "The run ended after 0m 14s, $0.24 for the session so far", was printed at 10:19:20.4 and received at 10:19:20.7.
- **Reply request 36** (a 45-second run, 9 lines), asked by posting a comment on the page with the Log tab open: the tab was marked live from 10:20:24, three seconds after Fish took the request, at the page's 10-second reload of the change. Each line showed on the page 0.6 to 2.8 seconds after the terminal printed it. The run's last line was printed at 10:21:07.2, after the request was finished at 10:21:05.7, and showed at 10:21:08.3. The live mark went at 10:21:14, at the page's next reload.
- The explore request was asked from the Rails console while the page was open, and the page did not show it until it was reloaded. As before this change, the change page reloads the change only while it has an open request. Asking through the page's button or a comment starts that reload.
- After the change was archived, the next start of the worker removed its workspace. Both requests keep their output.
