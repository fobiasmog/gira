import { test } from "node:test"
import assert from "node:assert/strict"
import { atEnd, LOG_TAIL_MS, logPolling } from "./changeLog.ts"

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
