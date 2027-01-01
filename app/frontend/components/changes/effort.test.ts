import { test } from "node:test"
import assert from "node:assert/strict"
import { effortAt, effortDifference, effortName, effortPosition, EFFORT_POSITIONS } from "./effort.ts"
import type { Change, ChangeAgent, ChangeRequest, Effort, RequestState } from "../../api/types.ts"

// Spec web-client, "Effort slider" and "Restart a step from the change page".

test("positions: Auto, then the levels from low to max, each there and back", () => {
  assert.deepEqual(EFFORT_POSITIONS, [null, "low", "medium", "high", "xhigh", "max"])
  EFFORT_POSITIONS.forEach((effort, position) => {
    assert.equal(effortPosition(effort), position)
    assert.equal(effortAt(position), effort)
  })
  assert.equal(effortAt(6), null)
})

test("names: Auto, and the levels as Claude Code names them", () => {
  assert.deepEqual(EFFORT_POSITIONS.map(effortName), ["Auto", "low", "medium", "high", "xhigh", "max"])
})

const change = (effort: Effort | null, step: { state: RequestState; effort: Effort | null } | null, { blocked = false, archived = false } = {}) => ({
  effort,
  archived_at: archived ? "2027-01-01T12:00:00Z" : null,
  request: step as ChangeRequest | null,
  agent: { on: true, blocked_at: blocked ? "2027-01-01T12:00:00Z" : null } as ChangeAgent,
}) satisfies Pick<Change, "archived_at" | "effort" | "request" | "agent">

test("a taken step with another effort than the change's: both efforts, and a restart is offered", () => {
  assert.deepEqual(effortDifference(change("max", { state: "taken", effort: "medium" })), { step: "medium", next: "max", restartable: true })
  assert.deepEqual(effortDifference(change(null, { state: "taken", effort: "low" })), { step: "low", next: null, restartable: true })
  assert.deepEqual(effortDifference(change("low", { state: "taken", effort: null })), { step: null, next: "low", restartable: true })
})

test("blocked: the difference without a restart", () => {
  assert.deepEqual(effortDifference(change("max", { state: "taken", effort: "medium" }, { blocked: true })), { step: "medium", next: "max", restartable: false })
})

test("nothing to say: the same effort, a waiting request, no request, or an archived change", () => {
  assert.equal(effortDifference(change("medium", { state: "taken", effort: "medium" })), null)
  assert.equal(effortDifference(change(null, { state: "taken", effort: null })), null)
  assert.equal(effortDifference(change("max", { state: "waiting", effort: null })), null)
  assert.equal(effortDifference(change("max", null)), null)
  assert.equal(effortDifference(change("max", { state: "taken", effort: "low" }, { archived: true })), null)
})
