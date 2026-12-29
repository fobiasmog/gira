import { test } from "node:test"
import assert from "node:assert/strict"
import { contextLevel, contextShare, WARNING_SHARE } from "./context.ts"
import { formatTimeAgo, formatTokens } from "../i18n/format.ts"

// Spec web-client, "Context meter on the change page", "Details of the
// context meter" and "Context meter states"; context-window-tracking
// design.md, decision 7.

test("tokens, short: 277k, 1M and 41k in English, as Claude Code writes them; тыс. and млн in Russian", () => {
  assert.deepEqual([277_113, 1_000_000, 41_200, 96_400, 830_000, 1_250_000, 999].map((value) => formatTokens("en", value)),
    ["277k", "1M", "41k", "96k", "830k", "1.3M", "999"])
  assert.deepEqual([277_113, 1_000_000].map((value) => formatTokens("ru", value)), ["277\u00a0тыс.", "1\u00a0млн"])
})

test("share: the nearest whole percent of the window, 99 at most below the window, 100 from it, and none without a window", () => {
  assert.equal(contextShare({ tokens: 277_113, window: 1_000_000 }), 28)
  assert.equal(contextShare({ tokens: 96_400, window: 1_000_000 }), 10)
  assert.equal(contextShare({ tokens: 994_000, window: 1_000_000 }), 99)
  assert.equal(contextShare({ tokens: 999_999, window: 1_000_000 }), 99)
  assert.equal(contextShare({ tokens: 1_000_000, window: 1_000_000 }), 100)
  assert.equal(contextShare({ tokens: 1_200_000, window: 1_000_000 }), 100)
  assert.equal(contextShare({ tokens: 41_200, window: null }), null)
})

test("level: warning from a shown 80%, full while blocked whatever the reading, normal without a window", () => {
  assert.equal(WARNING_SHARE, 80)
  assert.equal(contextLevel({ tokens: 794_000, window: 1_000_000 }, false), "normal")
  assert.equal(contextLevel({ tokens: 800_000, window: 1_000_000 }, false), "warning")
  assert.equal(contextLevel({ tokens: 100_000, window: 1_000_000 }, true), "full")
  assert.equal(contextLevel({ tokens: 900_000, window: null }, false), "normal")
  assert.equal(contextLevel({ tokens: 900_000, window: null }, true), "full")
})

test("time ago: now, minutes and hours within a day, then the date and time", () => {
  const now = new Date("2026-12-28T21:00:00Z")
  assert.equal(formatTimeAgo("en", "2026-12-28T20:59:30Z", now), "now")
  assert.equal(formatTimeAgo("en", "2026-12-28T20:58:00Z", now), "2 minutes ago")
  assert.equal(formatTimeAgo("en", "2026-12-28T18:00:00Z", now), "3 hours ago")
  assert.match(formatTimeAgo("en", "2026-12-26T21:00:00Z", now), /Dec 26, 2026/)
})
