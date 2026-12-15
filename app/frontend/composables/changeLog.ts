import type { OutputLine, Timestamp } from "../api/types.ts"

// The Log tab of the change page (spec web-client, "Log tab";
// add-change-run-log design.md, decision 7).

// How often the tab asks for new lines while a run may still print.
export const LOG_POLL_MS = 2_000
// After the newest output's last line, how long the tab keeps asking: the
// worker prints the run's duration and cost after the request was finished.
export const LOG_TAIL_MS = 30_000
// How close to its end an output counts as at its end.
export const END_SLACK_PX = 4

// Whether the tab asks for new lines: while it is shown, and a request of
// the change is taken or the newest output got a line in the last 30
// seconds. Whether the page is visible is checked at each turn.
export function logPolling(shown: boolean, requestTaken: boolean, newestLineAt: Timestamp | null, now: number): boolean {
  if (!shown) return false
  if (requestTaken) return true
  return newestLineAt !== null && now - Date.parse(newestLineAt) < LOG_TAIL_MS
}

// Whether a scroll box shows the end of what it holds, so that new lines
// follow; a box that holds nothing to scroll is at its end.
export function atEnd(box: { scrollTop: number; scrollHeight: number; clientHeight: number }): boolean {
  return box.scrollHeight - box.scrollTop - box.clientHeight <= END_SLACK_PX
}

// A piece of a request's output (add-tool-results-to-run-log design.md,
// decision 9): a line that shows no tool call, or the consecutive lines of
// one call, which open its result. key is the id of its first line.
export type LogPiece =
  | { kind: "line"; key: number; line: OutputLine }
  | { kind: "call"; key: number; callId: string; lines: OutputLine[] }

// Groups a request's loaded lines, all of its pages together, so that a
// call whose lines straddle two pages is still one piece.
export function logPieces(lines: readonly OutputLine[]): LogPiece[] {
  const pieces: LogPiece[] = []
  for (const line of lines) {
    const last = pieces.at(-1)
    if (!line.call_id) pieces.push({ kind: "line", key: line.id, line })
    else if (last?.kind === "call" && last.callId === line.call_id) last.lines.push(line)
    else pieces.push({ kind: "call", key: line.id, callId: line.call_id, lines: [ line ] })
  }
  return pieces
}
