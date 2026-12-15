## Why

The worker's terminal and the change page's Log tab show each tool call as one short line: the first line of the command or path, cut to 100 characters. Bash commands end mid-word at the same column, so a member can't tell what the agent ran. What a call returned (a command's output, a file's text, an MCP answer) is never shown at all, even though it is often what explains the agent's next step. The full stream is only in `log/agents/` on the runner's machine.

## What Changes

- **Full tool calls in the terminal and the Log tab.** Each tool call's line shows its whole command, path or pattern, uncut. A command of several lines, such as a heredoc, is printed whole, with its later lines indented under the first.
- **Tool results in the Log tab, behind a click.** The worker sends Goalner the result of each tool call as well, tied to the call's lines. In the Log tab, a member opens a call to see its result, and closes it again. For Edit and Write, opening the call shows the change it made (the replaced and the new text, or the written content), since their results only say that the file was updated. The terminal still shows no results.
- **BREAKING (spec):** the worker no longer sends only what its terminal shows. Results leave the runner's machine and every member of the project can read them. They can hold anything the agent read or printed, including files outside the repository. Only the run tokens and the runner's secret are hidden, in the terminal and in everything sent. This reverses a decision of `add-change-run-log`, on purpose.
- **Results are kept on Goalner's disk, not in the database.** One append-only file per request, with an index of the calls in the database. They are kept as long as the request is, have their own size limits (per result and per request), and never count toward the 20,000-line output cap.
- **Request logs stop holding output.** The text of output lines and results is filtered from the Rails request log, as other free text already is.

Not included:
- results in the terminal;
- results of runs from before this change: those were never sent, and their tool calls stay plain lines;
- searching or downloading results;
- hiding secrets other than the run tokens and the runner's secret;
- storing results anywhere but the server's own disk (no object storage).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `agent-worker`: tool call lines hold the whole command, path or pattern; the worker sends the results of tool calls, which its terminal does not show; it hides the run tokens and the runner's secret in what it prints and sends.
- `run-logs`: lines can name the tool call they show; Goalner takes, keeps and serves the results of a request's tool calls, with their own limits.
- `web-client`: the Log tab opens a tool call to show its result.

## Impact

- Worker: `Console` (tool call lines, results, hiding secrets), `OutputSender` (results in batches, their own queue limit), `Worker` (handing the console the secrets to hide).
- Database: a table indexing the results of each request's tool calls, a column for the call on output lines, and the results' size and cut mark on requests.
- Server disk: result files under `storage/` (the `goalner_storage` volume in production), which now needs its own backup, as `config/deploy.yml` already advises for Active Storage files.
- API: the runner output endpoint takes results too; a session endpoint reads one call's result. Neither is in the API document or the MCP tools.
- Web client: the Log tab.
- Logs: `filter_parameters` gains the text of lines and results.
- Rollout: Goalner and workers can be deployed in either order. An older Goalner ignores results, and an older worker sends none.
