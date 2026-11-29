## Why

While an agent works on a change, the change page says only that it is working. What it is doing shows in the terminal of `bin/goalner-worker`, on the runner's machine, so following a run means switching to that terminal. The page also splits its width between the idea and thread on one side and the OpenSpec files on the other, which leaves both too narrow to read.

## What Changes

- **The worker sends its terminal output to Goalner.** Each line the worker prints while it works on a request goes to Goalner as it is: the worker's own events with their times, the run's text, the short line for each tool call, the output of the attach hook, and the run's duration and cost at its end. The worker shortens nothing beyond what the terminal already shows. Lines printed while it works on no request (leasing, waiting, removing workspaces) stay in the terminal.
- **Goalner keeps the lines by request.** A runner endpoint takes them in numbered batches, from a runner that holds the lease of the agent who took the request. Members of the change's project can read them. They stay with the request, archived changes included, up to a cap per request.
- **The change page gets tabs.** Below the header, the request bar and the workspace, the page shows one full-width panel with three tabs: Thread (the idea and the thread), OpenSpec (the files of the last import), and Log. The address names the tab.
- **The Log tab shows the output of the change's requests**, newest first, as the terminal shows it. While a request is taken, its output follows the end as lines arrive, and the tab is marked as live.

Not included:
- the run's full stream-json output, tool results or thinking in Goalner: the full output stays in `log/agents/` on the runner;
- the worker's output outside requests, on any page;
- talking to a run while it runs, or stopping it from the Log tab (cancelling the request stays the way to stop it);
- translating the worker's lines: they are shown as the worker printed them, in English;
- pushing lines to the browser: the page asks for new lines while it shows a live run.

## Capabilities

### New Capabilities

- `run-logs`: the worker's output of each request in Goalner: receiving it from runners, keeping it, its cap, and reading it.

### Modified Capabilities

- `agent-worker`: the worker sends the lines it prints while it works on a request to Goalner. This capability is added by the change `add-runners-and-workspaces`, which has to be archived first; this change only adds a requirement to it.
- `agent-runners`: the endpoint for sending output is a runner endpoint ("Runner authentication" names `run-logs` among the specs whose runner endpoints it covers). Also added by `add-runners-and-workspaces`.
- `web-client`: the change page's tabs (Thread, OpenSpec, Log) in place of its two columns, and the Log tab.

## Impact

- Database: a new table for output lines, by request.
- API: a runner endpoint for sending lines, authenticated by runner secrets and left out of the OpenAPI document and the MCP tools; session endpoints for listing a change's requests with output and reading a request's lines after a given one, also left out of the document.
- Worker: `Console` keeps the lines it prints for the current request, and the worker sends them from its loop.
- Web client: the change page.
- Order: `add-runners-and-workspaces` is archived before this change, since `agent-worker` exists only there until then.
