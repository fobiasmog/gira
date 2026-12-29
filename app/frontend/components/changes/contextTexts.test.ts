import { test } from "node:test"
import assert from "node:assert/strict"
import { contextCompact, contextDetails, contextHistory, contextUsage } from "./contextTexts.ts"
import { historyText } from "./requestTexts.ts"
import type { ChangeEvent, ContextReading } from "../../api/types.ts"

// Spec web-client, "Context meter on the change page", "Details of the
// context meter", "Context meter states", "Context on the changes screen"
// and "Context in the history lines", in English.

const reading = (tokens: number, window: number | null = 1_000_000, effort: string | null = null): ContextReading =>
  ({ provider: "anthropic", model: "claude-opus-5-5", effort, tokens, window, read_at: "2026-12-28T20:58:00Z" })
const now = new Date("2026-12-28T21:00:00Z")

test("usage: tokens, window and share; full while blocked; tokens alone without a window", () => {
  assert.equal(contextUsage(reading(277_113), false), "277k / 1M · 28%")
  assert.equal(contextUsage(reading(830_000), false), "830k / 1M · 83%")
  assert.equal(contextUsage(reading(900_000), true), "900k / 1M · full")
  assert.equal(contextUsage(reading(41_200, null), false), "41k tokens")
})

test("compact: the share, full while blocked, or the tokens without a window", () => {
  assert.equal(contextCompact(reading(280_000), false), "28%")
  assert.equal(contextCompact(reading(280_000), true), "full")
  assert.equal(contextCompact(reading(41_200, null), false), "41k tokens")
})

test("details: provider, model, effort or that none was reported, exact tokens and window, and when", () => {
  assert.equal(contextDetails(reading(277_113), now), "anthropic · claude-opus-5-5 · effort: not reported · 277,113 of 1,000,000 tokens · 2 minutes ago")
  assert.equal(contextDetails(reading(41_200, null, "high"), now), "anthropic · claude-opus-5-5 · effort: high · 41,200 tokens, window not known yet · 2 minutes ago")
})

const finished = (context: ContextReading | null, state: ChangeEvent["state"] = "done"): ChangeEvent => ({
  kind: "request", actor: { id: 3, name: "Fish", email_address: "fish@agents.goalner.com", avatar_url: null, agent: true, deleted: false },
  phase: null, paths: null, agent: null, step: "explore", state, merge: null, context, created_at: "2026-12-28T20:59:00Z",
} as ChangeEvent)

test("history lines: a finished request ends with its context, with or without a window; one without keeps its line", () => {
  assert.equal(contextHistory(reading(96_400)), "96k / 1M (10%)")
  assert.equal(historyText(finished(reading(96_400))), "Fish (agent) finished exploring · 96k / 1M (10%)")
  assert.equal(historyText(finished(reading(412_000), "failed")), "Fish (agent) could not finish exploring · 412k / 1M (41%)")
  assert.equal(historyText(finished(reading(41_200, null))), "Fish (agent) finished exploring · 41k tokens")
  assert.equal(historyText(finished(null)), "Fish (agent) finished exploring")
})
