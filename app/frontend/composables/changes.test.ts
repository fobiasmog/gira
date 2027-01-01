import { mock, test } from "node:test"
import assert from "node:assert/strict"
import {
  agentAtWork, agentState, asksForReply, boardProgress, canAskStep, canMerge, canResolve, changeSteps, discarding, mergeOpen, mergeStatus, mergeStrategy, nextStep, PAGE_STEPS,
  PHASE_GROUP_ORDER, phaseGroups, refresher, sessionRunning, statusLine, stepUnderWay, taskCountText, threadEntries, typedChangeName, unfinished, type StepView,
} from "./changes.ts"
import type { ChangeAgent, ChangeEvent, ChangePhase, ChangeRequest, Comment, Merge, MergeFailureReason, MergeState, ProjectAgent, UserCard } from "../api/types.ts"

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

// A change with its tasks per column id; 3 is the done column.
const counted = (phase: ChangePhase, by_status: Record<string, number> = {}, archived_at: string | null = null) =>
  ({ phase, archived_at, task_counts: { by_status, total: Object.values(by_status).reduce((sum, n) => sum + n, 0) } })

test("task count: none in Idea and Exploring, also with tasks", () => {
  for (const phase of ["idea", "exploring"] as const) {
    assert.equal(taskCountText(counted(phase), columns), null, phase)
    assert.equal(taskCountText(counted(phase, { 1: 1, 3: 1 }), columns), null, `${phase} with tasks`)
  }
})

test("task count: the total in Proposed, done of the total in Implementing, and all as done in Done", () => {
  const tasks = { 1: 3, 2: 2, 3: 5 }

  assert.deepEqual(taskCountText(counted("proposed", tasks), columns), { key: "changes.total", count: 10, done: 5 })
  assert.deepEqual(taskCountText(counted("proposed"), columns), { key: "changes.total", count: 0, done: 0 })
  assert.deepEqual(taskCountText(counted("implementing", tasks), columns), { key: "changes.someDone", count: 10, done: 5 })
  assert.deepEqual(taskCountText(counted("done", { 3: 10 }), columns), { key: "changes.allDone", count: 10, done: 10 })
})

test("task count: Implementing with no tasks shows the total, as Proposed does", () => {
  assert.deepEqual(taskCountText(counted("implementing"), columns), { key: "changes.total", count: 0, done: 0 })
})

test("task count: a done column with no key in by_status counts as none done", () => {
  assert.deepEqual(taskCountText(counted("implementing", { 1: 2 }), columns), { key: "changes.someDone", count: 2, done: 0 })
})

test("task count: every done column counts", () => {
  const twoDone = [{ id: 1, done: false }, { id: 3, done: true }, { id: 4, done: true }]

  assert.deepEqual(taskCountText(counted("implementing", { 1: 1, 3: 2, 4: 3 }), twoDone), { key: "changes.someDone", count: 6, done: 5 })
})

test("task count of an archived change: all as done, done of the total, or none without tasks, whatever its phase was", () => {
  const archived = (phase: ChangePhase, by_status: Record<string, number> = {}) => taskCountText(counted(phase, by_status, "2026-05-01T00:00:00Z"), columns)

  assert.deepEqual(archived("done", { 3: 10 }), { key: "changes.allDone", count: 10, done: 10 })
  assert.deepEqual(archived("implementing", { 1: 5, 3: 5 }), { key: "changes.someDone", count: 10, done: 5 })
  assert.deepEqual(archived("proposed", { 1: 2 }), { key: "changes.someDone", count: 2, done: 0 })
  assert.deepEqual(archived("exploring", { 1: 1, 3: 1 }), { key: "changes.someDone", count: 2, done: 1 })
  assert.deepEqual(archived("exploring", { 3: 2 }), { key: "changes.allDone", count: 2, done: 2 })
  for (const phase of ["idea", "exploring", "proposed", "implementing", "done"] as const) assert.equal(archived(phase), null, phase)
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
    (["idea", "exploring", "proposed", "implementing", "done"] as const).map((phase) => nextStep({ phase, specs_archived: false })),
    [
      { kind: "explore", label: "startExploring" },
      { kind: "propose", label: "writeProposal" },
      { kind: "implement", label: "implement" },
      { kind: "implement", label: "continueImplementing" },
      { kind: "archive", label: "archiveAndSync" },
    ],
  )
})

test("the next step once the specs are archived: none in Done, and implementing again when a card is not done", () => {
  assert.equal(nextStep({ phase: "done", specs_archived: true }), null)
  assert.deepEqual(nextStep({ phase: "implementing", specs_archived: true }), { kind: "implement", label: "continueImplementing" })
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

// Steps of a change (spec web-client, "Steps on the change page" and "Steps
// under way on the change page").

const working = (step: ChangeRequest["kind"]) => ({ agent: fish, step })
const marks = (steps: StepView[]) => steps.map((each) => `${each.step}:${each.mark}`)
const shown = (steps: StepView[]) => steps.filter((each) => each.underWay || each.working).map((each) => ({ step: each.step, underWay: each.underWay, working: each.working }))
const open = (phase: ChangePhase) => ({ phase, archived_at: null })
const archived = (phase: ChangePhase) => ({ phase, archived_at: "2026-12-20T12:00:00Z" })

test("the steps: the phases, then Archived", () => {
  assert.deepEqual(PAGE_STEPS, ["idea", "exploring", "proposed", "implementing", "done", "archived"])
})

test("the steps of an open change: those before its phase passed, its phase current, the rest neither, and no spinner", () => {
  const steps = changeSteps(open("exploring"), null)

  assert.deepEqual(marks(steps), ["idea:passed", "exploring:current", "proposed:none", "implementing:none", "done:none", "archived:none"])
  assert.deepEqual(shown(steps), [])
})

test("the steps of an archived change: Archived current, and the steps it never reached neither", () => {
  assert.deepEqual(marks(changeSteps(archived("done"), null)),
    ["idea:passed", "exploring:passed", "proposed:passed", "implementing:passed", "done:passed", "archived:current"], "archived in Done")
  assert.deepEqual(marks(changeSteps(archived("proposed"), null)),
    ["idea:passed", "exploring:passed", "proposed:passed", "implementing:none", "done:none", "archived:current"], "archived in Proposed")
  assert.deepEqual(shown(changeSteps(archived("done"), working("archive"))), [], "no spinner on an archived change")
})

test("writing the proposal of a change in Exploring or Idea: Proposed current, read as Proposing, with the spinner", () => {
  const exploring = changeSteps(open("exploring"), working("propose"))
  assert.deepEqual(marks(exploring), ["idea:passed", "exploring:passed", "proposed:current", "implementing:none", "done:none", "archived:none"])
  assert.deepEqual(shown(exploring), [{ step: "proposed", underWay: "proposing", working: true }])

  const idea = changeSteps(open("idea"), working("propose"))
  assert.deepEqual(marks(idea), ["idea:passed", "exploring:none", "proposed:current", "implementing:none", "done:none", "archived:none"])
  assert.deepEqual(shown(idea), [{ step: "proposed", underWay: "proposing", working: true }])
})

test("writing the proposal again in Proposed: Proposed current, read as Proposed, with the spinner", () => {
  const steps = changeSteps(open("proposed"), working("propose"))

  assert.equal(stepUnderWay(open("proposed"), working("propose")), null)
  assert.deepEqual(marks(steps), ["idea:passed", "exploring:passed", "proposed:current", "implementing:none", "done:none", "archived:none"])
  assert.deepEqual(shown(steps), [{ step: "proposed", underWay: null, working: true }])
})

test("archiving: Archived current, read as Archiving, with the spinner, and the steps the change skipped neither", () => {
  const done = changeSteps(open("done"), working("archive"))
  assert.deepEqual(marks(done), ["idea:passed", "exploring:passed", "proposed:passed", "implementing:passed", "done:passed", "archived:current"])
  assert.deepEqual(shown(done), [{ step: "archived", underWay: "archiving", working: true }])

  const proposed = changeSteps(open("proposed"), working("archive"))
  assert.deepEqual(marks(proposed), ["idea:passed", "exploring:passed", "proposed:passed", "implementing:none", "done:none", "archived:current"])
  assert.deepEqual(shown(proposed), [{ step: "archived", underWay: "archiving", working: true }])
})

test("exploring, implementing and replying: the phase current, with its own name and the spinner", () => {
  assert.deepEqual(shown(changeSteps(open("exploring"), working("explore"))), [{ step: "exploring", underWay: null, working: true }])
  assert.deepEqual(shown(changeSteps(open("implementing"), working("implement"))), [{ step: "implementing", underWay: null, working: true }])
  assert.deepEqual(marks(changeSteps(open("implementing"), working("implement"))),
    ["idea:passed", "exploring:passed", "proposed:passed", "implementing:current", "done:none", "archived:none"])
  assert.deepEqual(shown(changeSteps(open("proposed"), working("reply"))), [{ step: "proposed", underWay: null, working: true }])
})

test("no agent at work, as for a waiting request, an offline agent or a blocked change: the phase current, and no step under way or spinner", () => {
  const on = agentOf({ on: true })
  const online = new Map([[fish.id, listed({ online: true })]])
  const offline = new Map([[fish.id, listed({ online: false })]])
  const propose = request({ kind: "propose", change: { id: 3, name: "export-csv", phase: "exploring" } })
  const taken = { ...propose, state: "taken" as const, taken_by: fish, taken_at: "2026-12-20T12:00:00Z" }
  const blocked = agentOf({ on: true, blocked_at: "2026-12-20T12:05:00Z" })
  const nobody = [
    agentAtWork({ id: 3, request: propose, agent: on }, online),
    agentAtWork({ id: 3, request: taken, agent: on }, offline),
    agentAtWork({ id: 3, request: taken, agent: blocked }, online),
  ]

  for (const work of nobody) {
    assert.equal(stepUnderWay(open("exploring"), work), null)
    assert.deepEqual(marks(changeSteps(open("exploring"), work)), marks(changeSteps(open("exploring"), null)))
    assert.deepEqual(shown(changeSteps(open("exploring"), work)), [])
  }
  assert.deepEqual(shown(changeSteps(open("exploring"), agentAtWork({ id: 3, request: taken, agent: on }, online))),
    [{ step: "proposed", underWay: "proposing", working: true }], "the same request, taken by an online agent")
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
const ARCHIVED = "2026-12-16T09:00:00Z"

test("merge strategy: squash for a ticked box from either choice, and otherwise the choice", () => {
  assert.deepEqual([mergeStrategy("merge", true), mergeStrategy("merge", false)], ["squash", "merge"])
  assert.deepEqual([mergeStrategy("rebase", true), mergeStrategy("rebase", false)], ["squash", "rebase"])
})

test("a merge can be asked for on an open change with archived specs, no open request or merge, and something left", () => {
  const ready = { archived_at: null, specs_archived: true, left_to_merge: true, request: null, merge: null }
  assert.equal(canMerge(ready), true)
  for (const state of ["done", "failed", "cancelled"] as const) assert.equal(canMerge({ ...ready, merge: mergeIn(state) }), true, state)

  assert.equal(canMerge({ ...ready, archived_at: ARCHIVED }), false)
  assert.equal(canMerge({ ...ready, specs_archived: false }), false)
  assert.equal(canMerge({ ...ready, left_to_merge: false }), false)
  assert.equal(canMerge({ ...ready, request: request({ kind: "reply" }) }), false)
  for (const state of ["waiting", "running"] as const) {
    assert.equal(mergeOpen({ merge: mergeIn(state) }), true)
    assert.equal(canMerge({ ...ready, merge: mergeIn(state) }), false)
  }
})

test("discarding: only while the workspace of a reset change is still on its runner", () => {
  const workspace = { state: "active" } as Workspace
  assert.equal(discarding({ workspace: { ...workspace, state: "discarding" } }), true)
  assert.equal(discarding({ workspace: { ...workspace, state: "active" } }), false)
  assert.equal(discarding({ workspace: null }), false)
})

test("conflicts can be resolved on an open change whose latest merge failed with one, while no request is open", () => {
  const failed = (reason: MergeFailureReason) => ({ ...mergeIn("failed"), failure: { reason, files: [], detail: null } })
  const conflict = { archived_at: null, request: null, merge: failed("conflict") }

  assert.equal(canResolve(conflict), true)
  assert.equal(canResolve({ ...conflict, archived_at: ARCHIVED }), false)
  assert.equal(canResolve({ ...conflict, request: request({ kind: "reply" }) }), false)
  for (const merge of [null, mergeIn("waiting"), mergeIn("done", "a1b2c3d"), failed("uncommitted")]) assert.equal(canResolve({ ...conflict, merge }), false)
})

test("merge status: the merge's state, nothing for one done without a commit, and none without a merge", () => {
  for (const state of ["waiting", "running", "failed", "cancelled"] as const) assert.equal(mergeStatus({ merge: mergeIn(state), request: null }), state)
  assert.equal(mergeStatus({ merge: mergeIn("done", "a1b2c3d"), request: null }), "done")
  assert.equal(mergeStatus({ merge: mergeIn("done"), request: null }), "nothing")
  assert.equal(mergeStatus({ merge: null, request: null }), "none")
})

test("merge status: resolving only while a waiting merge is linked to the open reply request", () => {
  const reply = request({ kind: "reply" })
  const linked = { ...mergeIn("waiting"), request_id: reply.id }

  for (const state of ["waiting", "taken"] as const) assert.equal(mergeStatus({ merge: linked, request: { ...reply, state } }), "resolving", state)

  assert.equal(mergeStatus({ merge: { ...linked, request_id: null }, request: reply }), "waiting", "asked for by itself")
  assert.equal(mergeStatus({ merge: linked, request: null }), "waiting", "its request has ended")
  assert.equal(mergeStatus({ merge: { ...linked, request_id: reply.id + 1 }, request: reply }), "waiting", "another request is open")
  assert.equal(mergeStatus({ merge: linked, request: { ...reply, kind: "archive" } }), "waiting", "an archive request")
  assert.equal(mergeStatus({ merge: { ...linked, state: "running" }, request: reply }), "running")
  assert.equal(mergeStatus({ merge: { ...linked, state: "cancelled" }, request: reply }), "cancelled")
})
