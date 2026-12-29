import { beforeEach, test } from "node:test"
import assert from "node:assert/strict"
import { createPinia, setActivePinia } from "pinia"
import type { Change, Id } from "../api/types.ts"
import { onBoard, resolveTab, useBoardStore } from "./board.ts"

const card = (change_id: number | null, extra: { parent_id?: number | null; archived_at?: string | null } = {}) =>
  ({ change_id, parent_id: null, archived_at: null, ...extra })

// Open changes, newest first, as the board lists them.
const changes = [{ id: 9, name: "fix-login" }, { id: 7, name: "add-labels" }]

test("a change's board holds that change's tasks only", () => {
  assert.equal(onBoard(card(7), 7), true)
  assert.equal(onBoard(card(null), 7), false)
  assert.equal(onBoard(card(8), 7), false)
})

test("the board of other tasks holds the tasks in no change", () => {
  assert.equal(onBoard(card(null), null), true)
  assert.equal(onBoard(card(7), null), false)
})

test("subtasks and archived tasks are never on a board", () => {
  assert.equal(onBoard(card(7, { parent_id: 1 }), 7), false)
  assert.equal(onBoard(card(null, { archived_at: "2026-10-20T10:00:00Z" }), null), false)
})

test("without a tab, the newest open change is shown", () => {
  assert.deepEqual(resolveTab({ kind: "default" }, changes), { change: changes[0], missing: null })
})

test("without an open change, the tasks in no change are shown", () => {
  assert.deepEqual(resolveTab({ kind: "default" }, []), { change: null, missing: null })
  assert.deepEqual(resolveTab({ kind: "change", name: "add-labels" }, []), { change: null, missing: "add-labels" })
})

test("a named open change is shown, and the other tasks when asked for", () => {
  assert.deepEqual(resolveTab({ kind: "change", name: "add-labels" }, changes), { change: changes[1], missing: null })
  assert.deepEqual(resolveTab({ kind: "other" }, changes), { change: null, missing: null })
})

test("a change that is not open shows the default tab and names the missing change", () => {
  assert.deepEqual(resolveTab({ kind: "change", name: "old-work" }, changes), { change: changes[0], missing: "old-work" })
})

// The store against a server (more-verbose-working-status design.md,
// decision 5). What the server holds, by path and query, and the GETs it
// got. While held is a list, its answers wait there (holding).
let server: Record<string, unknown>
let calls: string[]
let down: boolean
let held: (() => void)[] | null

const OPEN = "/projects/1/changes?view=open"
const AGENTS = "/projects/1/agents"
const boardOf = (change: Id | string) => `/projects/1/board?change_id=${change}`

const change = (id: Id, name: string, fields: Partial<Change> = {}) =>
  ({ id, name, archived_at: null, phase: "proposed", position: null, waiting_for_people: false, request: null, agent: null, ...fields })

const board = (shown: { id: Id; name: string }, open: unknown[], project = 1) =>
  ({ project: { id: project, title: `Project ${project}`, short_name: `P${project}` }, columns: [], tasks: [], members: [], labels: [], change: shown, changes: open })

beforeEach(() => {
  setActivePinia(createPinia())
  calls = []
  down = false
  held = null
  const open = [change(9, "fix-login"), change(7, "add-labels", { phase: "implementing" })]
  server = {
    [boardOf("add-labels")]: board({ id: 7, name: "add-labels" }, open),
    [AGENTS]: [{ id: 5, name: "Fish", online: true, deleted: false }, { id: 6, name: "Old", online: false, deleted: true }],
    [OPEN]: open,
    "/projects/2/board?change_id=sync-docs": board({ id: 20, name: "sync-docs" }, [change(20, "sync-docs")], 2),
    "/projects/2/agents": [],
    "/projects/2/changes?view=open": [change(20, "sync-docs")],
  }
  globalThis.fetch = async (input) => {
    const path = String(input).replace(/^\/api/, "")
    calls.push(path)
    if (down) throw new TypeError("Failed to fetch")
    const body = JSON.stringify(server[path])
    if (held) await new Promise<void>((resolve) => held!.push(resolve))
    return new Response(body, { status: 200, headers: { "Content-Type": "application/json" } })
  }
})

// Starts run, whose first requests the server answers only on release, with
// what it holds now; later requests are answered at once.
function holding(run: () => Promise<unknown>) {
  const answers: (() => void)[] = held = []
  const done = run()
  held = null
  return { done, release: () => answers.forEach((answer) => answer()) }
}

async function loaded() {
  const store = useBoardStore()
  assert.equal(await store.load(1, { kind: "change", name: "add-labels" }), true)
  calls = []
  return store
}

test("load: the board and the project's active agents, by id", async () => {
  const store = useBoardStore()

  await store.load(1, { kind: "change", name: "add-labels" })

  assert.deepEqual(calls.sort(), [AGENTS, boardOf("add-labels")].sort())
  assert.deepEqual([...store.agents.keys()], [5])
  assert.equal(store.agents.get(5)?.online, true)
  assert.deepEqual(store.changes.map(({ name }) => name), ["fix-login", "add-labels"])
})

const fishTaken = { id: 4, kind: "propose", state: "taken", taken_by: { id: 5, name: "Fish" }, taken_at: "2026-12-27T10:00:00Z" }
const fishOn = { user: { id: 5, name: "Fish" }, on: true, since: "2026-12-27T10:00:00Z", blocked_at: null, missing_clone: null }

test("refresh: each tab gets its change's new phase, request and agent, and only the open changes and the agents are fetched", async () => {
  const store = await loaded()
  server[OPEN] = [change(9, "fix-login", { phase: "exploring", request: fishTaken as never, agent: fishOn as never }), change(7, "add-labels", { phase: "done" })]
  server[AGENTS] = [{ id: 5, name: "Fish", online: false, deleted: false }]

  await store.refreshTabs(1)

  assert.deepEqual(calls.sort(), [AGENTS, OPEN].sort())
  assert.deepEqual(store.changes.map(({ name, phase }) => [name, phase]), [["fix-login", "exploring"], ["add-labels", "done"]])
  assert.equal(store.changes[0]!.request?.kind, "propose")
  assert.equal(store.changes[0]!.agent?.user.id, 5)
  assert.equal(store.agents.get(5)?.online, false, "the agents are replaced")
})

test("refresh: the tabs keep their order, a change no longer listed keeps its tab, and a new change gets none", async () => {
  const store = await loaded()
  server[OPEN] = [change(12, "new-one"), change(7, "add-labels", { phase: "done" })]

  await store.refreshTabs(1)

  assert.deepEqual(store.changes.map(({ id, phase }) => [id, phase]), [[9, "proposed"], [7, "done"]])
  assert.equal(store.change?.id, 7, "the board shown stays")
})

test("refresh: dropped when a load started after it, so old data never replaces a newer board", async () => {
  const store = await loaded()
  const refresh = holding(() => store.refreshTabs(1))
  server[boardOf("add-labels")] = board({ id: 7, name: "add-labels" }, [change(9, "fix-login"), change(7, "add-labels", { phase: "done" })])
  await store.load(1, { kind: "change", name: "add-labels" })
  refresh.release()
  await refresh.done

  assert.equal(store.changes[1]!.phase, "done")
})

test("refresh: nothing for a project that is not loaded, and dropped when another project is loaded meanwhile", async () => {
  const store = await loaded()
  await store.refreshTabs(2)
  assert.deepEqual(calls, [])

  const refresh = holding(() => store.refreshTabs(1))
  await store.load(2, { kind: "change", name: "sync-docs" })
  refresh.release()
  await refresh.done

  assert.equal(store.projectId, 2)
  assert.deepEqual(store.changes.map(({ name }) => name), ["sync-docs"])
})

test("refresh: a second call does nothing while one is running", async () => {
  const store = await loaded()
  const first = holding(() => store.refreshTabs(1))
  await store.refreshTabs(1)
  first.release()
  await first.done

  assert.deepEqual(calls.sort(), [AGENTS, OPEN].sort())
})

test("refresh: a failure changes nothing, and the next refresh updates the tabs", async () => {
  const store = await loaded()
  server[OPEN] = [change(9, "fix-login", { phase: "exploring" }), change(7, "add-labels")]
  down = true

  await assert.rejects(store.refreshTabs(1))
  assert.deepEqual(store.changes.map(({ phase }) => phase), ["proposed", "implementing"])
  assert.equal(store.agents.get(5)?.online, true)

  down = false
  await store.refreshTabs(1)
  assert.deepEqual(store.changes.map(({ phase }) => phase), ["exploring", "proposed"])
})
