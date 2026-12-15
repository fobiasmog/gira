import { test } from "node:test"
import assert from "node:assert/strict"
import { atEnd, LOG_TAIL_MS, logPieces, logPolling } from "./changeLog.ts"
import type { OutputLine } from "../api/types.ts"

const now = Date.parse("2026-11-29T12:00:00Z")
const ago = (ms: number) => new Date(now - ms).toISOString()

test("polling: while shown, and a request is taken or the newest output got a line in the last 30 seconds", () => {
  assert.equal(logPolling(true, true, null, now), true, "a taken request with no output yet")
  assert.equal(logPolling(true, true, ago(60 * 60_000), now), true)
  assert.equal(logPolling(true, false, ago(5_000), now), true, "the run's last lines after the request was finished")
  assert.equal(logPolling(true, false, ago(LOG_TAIL_MS - 1), now), true)
  assert.equal(logPolling(true, false, ago(LOG_TAIL_MS), now), false)
  assert.equal(logPolling(true, false, null, now), false, "no output")
})

test("polling: never while the tab is not shown", () => {
  assert.equal(logPolling(false, true, ago(1_000), now), false)
  assert.equal(logPolling(false, false, ago(1_000), now), false)
})

test("at the end: within a few pixels of the end, or with nothing to scroll", () => {
  assert.equal(atEnd({ scrollTop: 600, scrollHeight: 1_000, clientHeight: 400 }), true)
  assert.equal(atEnd({ scrollTop: 597, scrollHeight: 1_000, clientHeight: 400 }), true)
  assert.equal(atEnd({ scrollTop: 590, scrollHeight: 1_000, clientHeight: 400 }), false)
  assert.equal(atEnd({ scrollTop: 0, scrollHeight: 1_000, clientHeight: 400 }), false)
  assert.equal(atEnd({ scrollTop: 0, scrollHeight: 300, clientHeight: 400 }), true)
  assert.equal(atEnd({ scrollTop: 0, scrollHeight: 0, clientHeight: 0 }), true, "a hidden box")
})

let nextId = 1
const line = (text: string, call_id: string | null = null): OutputLine => ({ id: nextId++, text, call_id })
const shape = (lines: OutputLine[]) =>
  logPieces(lines).map((piece) => piece.kind === "line" ? piece.line.text : `${piece.callId}: ${piece.lines.map((each) => each.text).join(" | ")}`)

test("pieces: the consecutive lines of one call form one piece, keyed by its first line", () => {
  const lines = [ line("→ Bash: cat <<EOF", "toolu_1"), line("  one", "toolu_1"), line("  EOF", "toolu_1") ]

  const pieces = logPieces(lines)

  assert.equal(pieces.length, 1)
  assert.deepEqual(pieces[0], { kind: "call", key: lines[0].id, callId: "toolu_1", lines })
})

test("pieces: two calls in a row are two pieces, and plain lines stay lines between them", () => {
  assert.deepEqual(shape([ line("Reading."), line("→ Read: a.rb", "toolu_1"), line("→ Read: b.rb", "toolu_2"), line("Done.") ]),
    [ "Reading.", "toolu_1: → Read: a.rb", "toolu_2: → Read: b.rb", "Done." ])
})

test("pieces: a call whose lines straddle two pages is one piece over the lines of both", () => {
  const first = [ line("Starting"), line("→ Bash: one", "toolu_1") ]
  const second = [ line("        two", "toolu_1"), line("Ended") ]

  assert.deepEqual(shape([ ...first, ...second ]), [ "Starting", "toolu_1: → Bash: one |         two", "Ended" ])
})

test("pieces: lines with no call id, as from a worker before tool results, are all plain lines", () => {
  const lines = [ line("→ Bash: ls"), line("→ Read: a.rb"), { id: nextId++, text: "old", call_id: undefined } as unknown as OutputLine ]

  assert.deepEqual(logPieces(lines).map((piece) => piece.kind), [ "line", "line", "line" ])
  assert.deepEqual(logPieces([]), [])
})
