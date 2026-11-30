import type { Timestamp } from "../api/types.ts"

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
