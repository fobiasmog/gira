import { mock, test } from "node:test"
import assert from "node:assert/strict"
import {
  agentAtWork, agentState, asksForReply, boardProgress, canAskStep, canMerge, mergeOpen, mergeStatus, mergeStrategy, nextStep, nothingLeftToMerge, PHASE_GROUP_ORDER, phaseGroups, refresher, sessionRunning,
  statusLine, threadEntries, typedChangeName, unfinished,
} from "./changes.ts"
import type { ChangeAgent, ChangeEvent, ChangePhase, ChangeRequest, Comment, Merge, MergeFailureReason, MergeState, ProjectAgent, UserCard, Workspace } from "../api/types.ts"

const columns = [{ id: 1, done: false }, { id: 2, done: false }, { id: 3, done: true }]

test("board progress: cards in the done column of all cards on the board", () => {
  const tasks = [{ status_id: 1 }, { status_id: 2 }, { status_id: 3 }, { status_id: 1 }]

  assert.deepEqual(boardProgress(columns, tasks), { done: 1, total: 4 })
  assert.deepEqual(boardProgress(columns, []), { done: 0, total: 0 })
})

test("unfinished cards: those not in the done column", () => {
  assert.equal(unfinished({ done: 1, total: 4 }), 3)
  assert.equal(unfinished({ done: 2, total: 2 }), 0)
})

// Changes as the list gives them, newest first; ideas with their place.
const inList = (phase: ChangePhase, name: string, waiting = false, position: number | null = null) =>
  ({ name, phase, waiting_for_people: waiting, position })
const grouped = (groups: { phase: ChangePhase; changes: { name: string }[] }[]) =>
  groups.map((group) => [group.phase, group.changes.map((change) => change.name)])

test("phase groups: Done, Implementing, Proposed, Exploring, Idea, leaving out the phases with no change", () => {
  assert.deepEqual(PHASE_GROUP_ORDER, ["done", "implementing", "proposed", "exploring", "idea"])
  const changes = [inList("idea", "fix-login"), inList("implementing", "export-csv"), inList("proposed", "add-labels"), inList("done", "old-work")]

  assert.deepEqual(grouped(phaseGroups(changes)), [
    ["done", ["old-work"]], ["implementing", ["export-csv"]], ["proposed", ["add-labels"]], ["idea", ["fix-login"]],
  ])
})

test("phase groups: in a group other than Idea, the changes waiting for people first, each part in the list's order", () => {
  const changes = [
    inList("proposed", "newest"), inList("proposed", "waiting-new", true), inList("exploring", "dark-mode"),
    inList("proposed", "older"), inList("proposed", "waiting-old", true), inList("exploring", "fix-login"),
  ]

  assert.deepEqual(grouped(phaseGroups(changes)), [
    ["proposed", ["waiting-new", "waiting-old", "newest", "older"]], ["exploring", ["dark-mode", "fix-login"]],
  ])
})

test("phase groups: ideas in the order people set, whether or not they are waiting, whatever the list's order", () => {
  const changes = [
    inList("idea", "dark-mode", false, 2), inList("proposed", "export-csv"), inList("idea", "add-tags", true, 1), inList("idea", "fix-login", false, 0),
  ]

  assert.deepEqual(grouped(phaseGroups(changes)), [["proposed", ["export-csv"]], ["idea", ["fix-login", "add-tags", "dark-mode"]]])
})

test("phase groups: an idea with no place yet comes after the others, in the list's order", () => {
  const changes = [inList("idea", "unplaced-a"), inList("idea", "dark-mode", false, 1), inList("idea", "unplaced-b"), inList("idea", "fix-login", false, 0)]

  assert.deepEqual(grouped(phaseGroups(changes)), [["idea", ["fix-login", "dark-mode", "unplaced-a", "unplaced-b"]]])
})

test("phase groups: none for no change", () => {
  assert.deepEqual(phaseGroups([]), [])
})

test("a typed name: capitals to lowercase and spaces to hyphens, one character for one", () => {
  assert.equal(typedChangeName("Export CSV"), "export-csv")
  assert.equal(typedChangeName("add-labels"), "add-labels")
  assert.equal(typedChangeName("Fix  2FA"), "fix--2fa")
  assert.equal(typedChangeName("Fix_Login!").length, "Fix_Login!".length)
})

const fish: UserCard = { id: 9, name: "Fish", email_address: "fish@agents.example", avatar_url: null, agent: true, deleted: false }
const comment = (id: number, created_at: string): Comment =>
  ({ id, body: `Comment ${id}`, author: fish, created_at, updated_at: created_at, attachments: [] })
const event = (phase: ChangeEvent["phase"], created_at: string): ChangeEvent =>
  ({ kind: phase ? "phase" : "import", actor: fish, phase, paths: phase ? null : ["tasks.md"], agent: null, step: null, state: null, created_at })

test("the thread: comments and history lines by time, oldest first", () => {
  const entries = threadEntries(
    [comment(2, "2026-11-17T10:48:00.000Z"), comment(3, "2026-11-17T11:02:00.000Z")],
    [event("exploring", "2026-11-17T10:42:00.000Z"), event(null, "2026-11-17T14:05:00.000Z"), event("proposed", "2026-11-17T14:05:00.000Z")],
  )

  assert.deepEqual(
    entries.map((entry) => (entry.kind === "comment" ? `comment ${entry.comment.id}` : `event ${entry.event.kind} ${entry.event.phase}`)),
    ["event phase exploring", "comment 2", "comment 3", "event import null", "event phase proposed"],
  )
})

test("the thread: a history line comes before a comment of the same time, and order is kept within each", () => {
  const at = "2026-11-17T10:42:00.123Z"
  const entries = threadEntries([comment(1, at), comment(2, at)], [event("exploring", at)])

  assert.deepEqual(entries.map((entry) => entry.kind), ["event", "comment", "comment"])
  assert.deepEqual(entries.flatMap((entry) => (entry.kind === "comment" ? [entry.comment.id] : [])), [1, 2])
  assert.deepEqual(threadEntries([], []), [])
})

const entryNames = (entries: ReturnType<typeof threadEntries>) =>
  entries.map((entry) => (entry.kind === "comment" ? `comment ${entry.comment.id}` : `event ${entry.event.kind} ${entry.event.phase}`))

test("the thread in both orders: oldest first by default, and newest first the same entries reversed", () => {
  const comments = [comment(2, "2026-11-17T10:48:00.000Z"), comment(3, "2026-11-17T11:02:00.000Z")]
  const history = [event("exploring", "2026-11-17T10:42:00.000Z"), event(null, "2026-11-17T14:05:00.000Z"), event("proposed", "2026-11-17T14:05:00.000Z")]
  const oldest = ["event phase exploring", "comment 2", "comment 3", "event import null", "event phase proposed"]

  assert.deepEqual(entryNames(threadEntries(comments, history)), oldest)
  assert.deepEqual(entryNames(threadEntries(comments, history, "oldest")), oldest)
  assert.deepEqual(entryNames(threadEntries(comments, history, "newest")), [...oldest].reverse())
  assert.deepEqual(threadEntries([], [], "newest"), [])
})

test("the thread newest first: a comment comes before a history line of the same time, and order is reversed within each", () => {
  const at = "2026-11-17T10:42:00.123Z"
  const entries = threadEntries([comment(1, at), comment(2, at)], [event("exploring", at)], "newest")

  assert.deepEqual(entries.map((entry) => entry.kind), ["comment", "comment", "event"])
  assert.deepEqual(entries.flatMap((entry) => (entry.kind === "comment" ? [entry.comment.id] : [])), [2, 1])
})


// Requests and agents

test("the next step for each phase: explore, propose, implement twice, then archive", () => {
  assert.deepEqual(
    (["idea", "exploring", "proposed", "implementing", "done"] as const).map((phase) => nextStep(phase)),
    [
      { kind: "explore", label: "startExploring" },
      { kind: "propose", label: "writeProposal" },
      { kind: "implement", label: "implement" },
      { kind: "implement", label: "continueImplementing" },
      { kind: "archive", label: "archiveAndSync" },
    ],
  )
})

const member: UserCard = { id: 1, name: "Ann", email_address: "ann@example.com", avatar_url: null, agent: false, deleted: false }
const request = (fields: Partial<ChangeRequest>): ChangeRequest => ({
  id: 5, kind: "explore", state: "waiting", change: { id: 3, name: "export-csv", phase: "idea" }, requested_by: member,
  taken_by: null, finished_by: null, created_at: "2026-11-18T14:00:00Z", taken_at: null, finished_at: null, ...fields,
})
const agentOf = (fields: Partial<ChangeAgent> = {}): ChangeAgent =>
  ({ user: fish, on: false, since: null, blocked_at: null, session_id: null, missing_clone: null, ...fields })
const listed = (fields: Partial<ProjectAgent>): ProjectAgent => ({
  ...fish, created_by: member, created_at: "2026-11-01T00:00:00Z", deleted_at: null, token_count: 1, removable: false,
  checked_in_at: null, online: false, working_on: null, changes: [], lease: null, ...fields,
})

test("asking for a step: with no open request, or over a waiting reply request, and never on an archived change", () => {
  assert.equal(canAskStep({ archived_at: null, request: null }), true)
  assert.equal(canAskStep({ archived_at: null, request: request({ kind: "reply" }) }), true)
  assert.equal(canAskStep({ archived_at: null, request: request({ kind: "reply", state: "taken" }) }), false)
  assert.equal(canAskStep({ archived_at: null, request: request({}) }), false)
  assert.equal(canAskStep({ archived_at: "2026-11-18T00:00:00Z", request: null }), false)
})

test("agent states: offline first, then working on a change, then free", () => {
  const onChanges = [{ id: 1, name: "export-csv" }, { id: 2, name: "add-tags" }]
  assert.deepEqual(agentState(listed({ online: false, working_on: { id: 1, name: "export-csv", project_id: 1 } })), { kind: "offline" })
  assert.deepEqual(agentState(listed({ online: true, working_on: { id: 2, name: "add-tags", project_id: 1 }, changes: onChanges })), { kind: "busy", change: "add-tags" })
  assert.deepEqual(agentState(listed({ online: true, working_on: { id: null, name: null, project_id: null } })), { kind: "busy", change: null })
  assert.deepEqual(agentState(listed({ online: true })), { kind: "free" })
})

test("agent states: an online agent whose changes all wait for people works on nothing, and is free", () => {
  assert.deepEqual(agentState(listed({ online: true, working_on: null, changes: [{ id: 1, name: "export-csv" }] })), { kind: "free" })
  assert.deepEqual(agentState(listed({ online: false, working_on: null, changes: [{ id: 1, name: "export-csv" }] })), { kind: "offline" })
})

test("the status line: blocked, working, queued, or on the change while an agent is on it, and nothing otherwise", () => {
  const agents = new Map([[fish.id, listed({ online: true, working_on: { id: 3, name: "export-csv", project_id: 1 } })]])
  const taken = request({ state: "taken", taken_by: fish, taken_at: "2026-11-18T14:05:00Z" })

  assert.deepEqual(statusLine({ id: 3, request: taken, agent: agentOf({ on: true, blocked_at: "2026-11-18T15:00:00Z" }) }, agents), { key: "blocked", agent: fish })
  assert.deepEqual(statusLine({ id: 3, request: taken, agent: agentOf({ on: true }) }, agents), { key: "working", agent: fish, since: "2026-11-18T14:05:00Z" })
  assert.deepEqual(statusLine({ id: 3, request: request({ kind: "reply" }), agent: agentOf({ on: true }) }, agents), { key: "queued", agent: fish, offline: false, elsewhere: null })
  assert.deepEqual(statusLine({ id: 3, request: request({ kind: "reply" }), agent: agentOf({ on: true }) }, new Map([[fish.id, listed({ online: false })]])),
    { key: "queued", agent: fish, offline: true, elsewhere: null })
  assert.deepEqual(statusLine({ id: 3, request: null, agent: agentOf({ on: true }) }, agents), { key: "onChange", agent: fish })

  assert.equal(statusLine({ id: 3, request: request({}), agent: null }, agents), null, "the agent menu: any free agent will take it")
  assert.equal(statusLine({ id: 3, request: request({}), agent: agentOf() }, agents), null, "the agent menu: the picked agent will take it")
  assert.equal(statusLine({ id: 3, request: null, agent: null }, agents), null)
})

test("a running session: while the request is taken and the agent has a session, and not otherwise", () => {
  const withSession = agentOf({ on: true, session_id: "0b7e5f2a-1c3d-4e5f-8a9b-0c1d2e3f4a5b" })
  const taken = request({ state: "taken", taken_by: fish, taken_at: "2026-11-18T14:05:00Z" })

  assert.equal(sessionRunning({ request: taken, agent: withSession }), true, "taken, with a session")
  assert.equal(sessionRunning({ request: request({ kind: "reply" }), agent: withSession }), false, "waiting")
  assert.equal(sessionRunning({ request: null, agent: withSession }), false, "no request")
  assert.equal(sessionRunning({ request: taken, agent: agentOf({ on: true }) }), false, "taken, without a session")
  assert.equal(sessionRunning({ request: taken, agent: null }), false, "no agent")
})

test("the queued line: the other change the agent works on, named, unnamed in an unshared project, or none", () => {
  const reply = request({ kind: "reply" })
  const on = agentOf({ on: true })
  const queued = (fields: Partial<ProjectAgent>) => statusLine({ id: 3, request: reply, agent: on }, new Map([[fish.id, listed(fields)]]))
  const tags = { id: 4, name: "add-tags", project_id: 1 }

  assert.deepEqual(queued({ online: true, working_on: tags }), { key: "queued", agent: fish, offline: false, elsewhere: "add-tags" }, "working on another change")
  assert.deepEqual(queued({ online: true, working_on: { id: null, name: null, project_id: null } }), { key: "queued", agent: fish, offline: false, elsewhere: "" },
    "on a change of a project the viewer does not share")
  assert.deepEqual(queued({ online: true, working_on: { id: 3, name: "export-csv", project_id: 1 } }), { key: "queued", agent: fish, offline: false, elsewhere: null },
    "on this change")
  assert.deepEqual(queued({ online: false }), { key: "queued", agent: fish, offline: true, elsewhere: null }, "offline")
  assert.deepEqual(queued({ online: true, changes: [{ id: 3, name: "export-csv" }, { id: 4, name: "add-tags" }] }),
    { key: "queued", agent: fish, offline: false, elsewhere: null }, "working on nothing, its changes waiting for people")
})

test("an agent at work: on a request of any kind it took, while it is online", () => {
  const agents = new Map([[fish.id, listed({ online: true })]])

  for (const kind of ["explore", "propose", "implement", "archive", "reply"] as const) {
    const taken = request({ kind, state: "taken", taken_by: fish, taken_at: "2026-11-18T14:05:00Z" })
    assert.deepEqual(agentAtWork({ id: 3, request: taken, agent: agentOf({ on: true }) }, agents), { agent: fish, step: kind })
  }
})

test("no agent at work: offline, not listed, blocked, or with no request it took", () => {
  const online = new Map([[fish.id, listed({ online: true })]])
  const taken = request({ kind: "implement", state: "taken", taken_by: fish, taken_at: "2026-11-18T14:05:00Z" })
  const on = agentOf({ on: true })

  assert.equal(agentAtWork({ id: 3, request: taken, agent: on }, new Map([[fish.id, listed({ online: false })]])), null, "offline")
  assert.equal(agentAtWork({ id: 3, request: taken, agent: on }, new Map()), null, "not listed")
  assert.equal(agentAtWork({ id: 3, request: taken, agent: agentOf({ on: true, blocked_at: "2026-11-18T15:00:00Z" }) }, online), null, "blocked")
  assert.equal(agentAtWork({ id: 3, request: request({}), agent: on }, online), null, "its request is waiting")
  assert.equal(agentAtWork({ id: 3, request: request({}), agent: null }, online), null, "waiting for any free agent")
  assert.equal(agentAtWork({ id: 3, request: null, agent: on }, online), null, "on the change with no request")
})

test("a comment asks for a reply on an open change past Idea with no open request", () => {
  assert.equal(asksForReply({ archived_at: null, phase: "exploring", request: null }), true)
  assert.equal(asksForReply({ archived_at: null, phase: "idea", request: null }), false)
  assert.equal(asksForReply({ archived_at: null, phase: "done", request: request({}) }), false)
  assert.equal(asksForReply({ archived_at: "2026-11-18T00:00:00Z", phase: "proposed", request: null }), false)
})

test("the refresh: runs every interval while set running and the page is visible, and stops when set off", () => {
  mock.timers.enable({ apis: ["setInterval"] })
  try {
    let visible = true
    let calls = 0
    const refresh = refresher(() => { calls++ }, 10_000, () => visible)

    refresh.set(true)
    refresh.set(true)
    assert.equal(refresh.running, true)
    mock.timers.tick(10_000)
    mock.timers.tick(10_000)
    assert.equal(calls, 2, "one timer, however often it is set running")

    visible = false
    mock.timers.tick(10_000)
    assert.equal(calls, 2, "not while the page is hidden")

    visible = true
    refresh.set(false)
    assert.equal(refresh.running, false)
    mock.timers.tick(30_000)
    assert.equal(calls, 2, "stopped")
  } finally {
    mock.timers.reset()
  }
})

const mergeIn = (state: MergeState, commit: string | null = null) => ({ state, commit }) as Merge
const workspace = { branch: "export-csv" } as Workspace
const ARCHIVED = "2026-12-16T09:00:00Z"

test("merge strategy: squash for a ticked box from either choice, and otherwise the choice", () => {
  assert.deepEqual([mergeStrategy("merge", true), mergeStrategy("merge", false)], ["squash", "merge"])
  assert.deepEqual([mergeStrategy("rebase", true), mergeStrategy("rebase", false)], ["squash", "rebase"])
})

test("a merge can be asked for on an archived change with a workspace and no open merge", () => {
  const archived = { archived_at: ARCHIVED, base_branch: "main", workspace }
  assert.equal(canMerge({ ...archived, merge: null }), true)
  assert.equal(canMerge({ ...archived, merge: mergeIn("cancelled") }), true)

  assert.equal(canMerge({ ...archived, archived_at: null, merge: null }), false)
  assert.equal(canMerge({ ...archived, workspace: null, merge: null }), false)
  for (const state of ["waiting", "running"] as const) {
    assert.equal(mergeOpen({ merge: mergeIn(state) }), true)
    assert.equal(canMerge({ ...archived, merge: mergeIn(state) }), false)
  }
})

test("nothing is left to merge once the branch is in the base branch, or gone; then no merge can be asked for", () => {
  const archived = { archived_at: ARCHIVED, base_branch: "main", workspace }
  const done = (target_branch: string, commit: string | null) => ({ ...mergeIn("done", commit), target_branch })
  const failed = (reason: MergeFailureReason, target_branch = "main") => ({ ...mergeIn("failed"), target_branch, failure: { reason, files: [], detail: null } })

  for (const merge of [done("main", "a1b2c3d"), done("main", null), failed("branch_missing"), failed("branch_missing", "release")]) {
    assert.equal(nothingLeftToMerge({ base_branch: "main", merge }), true)
    assert.equal(canMerge({ ...archived, merge }), false)
  }

  const others = (["conflict", "target_missing", "uncommitted", "target_in_use", "error"] as const).map((reason) => failed(reason))
  for (const merge of [null, mergeIn("cancelled"), done("release", "a1b2c3d"), done("release", null), ...others]) {
    assert.equal(nothingLeftToMerge({ base_branch: "main", merge }), false)
    assert.equal(canMerge({ ...archived, merge }), true)
  }
})

test("merge status: waiting for archiving before the change is archived, and nothing for a merge done without a commit", () => {
  assert.equal(mergeStatus({ archived_at: null, merge: mergeIn("waiting") }), "archiving")
  assert.equal(mergeStatus({ archived_at: ARCHIVED, merge: mergeIn("waiting") }), "waiting")
  assert.equal(mergeStatus({ archived_at: ARCHIVED, merge: mergeIn("done", "a1b2c3d") }), "done")
  assert.equal(mergeStatus({ archived_at: ARCHIVED, merge: mergeIn("done") }), "nothing")
  assert.equal(mergeStatus({ archived_at: null, merge: mergeIn("cancelled") }), "cancelled")
  assert.equal(mergeStatus({ archived_at: ARCHIVED, merge: null }), "none")
})
