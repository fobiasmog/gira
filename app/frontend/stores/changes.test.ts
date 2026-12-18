import { beforeEach, test } from "node:test"
import assert from "node:assert/strict"
import { createPinia, setActivePinia } from "pinia"
import { ApiError } from "../api/client.ts"
import type { Change, Id, TaskCounts } from "../api/types.ts"
import { useChangesStore } from "./changes.ts"

// What the server holds, by path and query, and the GETs it got. While held
// is a list, its answers wait there (holding).
let server: Record<string, unknown>
let calls: string[]
let down: boolean
let held: (() => void)[] | null
// The writes it got, as "METHOD path" with their bodies, and whether it
// refuses them.
let writes: [string, unknown][]
let refusing: boolean

const OPEN = "/projects/1/changes?view=open"
const ARCHIVED = "/projects/1/changes?view=archived"
const AGENTS = "/projects/1/agents"
const tasksOf = (id: Id) => `/projects/1/changes/${id}/tasks`

const counts = (by_status: Record<string, number>): TaskCounts => ({ by_status, total: Object.values(by_status).reduce((sum, count) => sum + count, 0) })

const change = (id: Id, fields: Partial<Change> = {}) =>
  ({ id, name: `change-${id}`, archived_at: null, phase: "proposed", position: null, task_counts: counts({ "1": 1 }), request: null, agent: null, ...fields })

const ids = (changes: { id: Id }[]) => changes.map(({ id }) => id)

// Starts run, whose first requests the server answers only on release, with
// what it holds now; later requests are answered at once.
function holding(run: () => Promise<void>) {
  const answers: (() => void)[] = held = []
  const done = run()
  held = null
  return { done, release: () => answers.forEach((answer) => answer()) }
}

beforeEach(() => {
  setActivePinia(createPinia())
  calls = []
  writes = []
  down = false
  refusing = false
  held = null
  Object.assign(globalThis, { document: { querySelector: () => null } })
  server = {
    [OPEN]: [change(9), change(7)],
    [ARCHIVED]: [change(3, { archived_at: "2026-12-01T10:00:00Z" })],
    [AGENTS]: [{ id: 5, name: "Fish", online: false, deleted: false }],
    [tasksOf(9)]: [{ id: 91, status_id: 1 }],
    [tasksOf(7)]: [{ id: 71, status_id: 1 }],
    "/projects/2/changes?view=open": [change(20)],
    "/projects/2/changes?view=archived": [],
    "/projects/2/agents": [],
  }
  globalThis.fetch = async (input, init) => {
    const path = String(input).replace(/^\/api/, "")
    if (init?.method && init.method !== "GET") {
      writes.push([`${init.method} ${path}`, JSON.parse(String(init.body))])
      if (down) throw new TypeError("Failed to fetch")
      const status = refusing ? 422 : 200
      return new Response(JSON.stringify(refusing ? { error: { code: "validation_failed", fields: {} } } : {}), { status, headers: { "Content-Type": "application/json" } })
    }
    calls.push(path)
    if (down) throw new TypeError("Failed to fetch")
    // The answer is what the server holds when it gets the request.
    const body = JSON.stringify(server[path])
    if (held) await new Promise<void>((resolve) => held!.push(resolve))
    return new Response(body, { status: 200, headers: { "Content-Type": "application/json" } })
  }
})

// The screen with the sections of both open changes opened.
async function loaded() {
  const store = useChangesStore()
  await store.load(1)
  await store.loadTasks(1, 9)
  await store.loadTasks(1, 7)
  calls = []
  return store
}

test("refresh: the open changes and the agents only, when no counts changed and no change is gone", async () => {
  const store = await loaded()
  server[OPEN] = [change(12), change(9, { phase: "implementing" }), change(7)]
  server[AGENTS] = [{ id: 5, name: "Fish", online: true, deleted: false }]

  await store.refresh(1)

  assert.deepEqual(calls.sort(), [AGENTS, OPEN].sort())
  assert.deepEqual(store.open.map(({ id, phase }) => [id, phase]), [[12, "proposed"], [9, "implementing"], [7, "proposed"]])
  assert.equal(store.agents.get(5)?.online, true)
  assert.deepEqual(ids(store.tasks.get(9)!), [91])
})

test("refresh: the tasks of a shown change again when its counts changed, and of no other", async () => {
  const store = await loaded()
  store.tasks.delete(7)
  server[OPEN] = [change(9, { task_counts: counts({ "3": 1 }) }), change(7, { task_counts: counts({ "3": 1 }) })]
  server[tasksOf(9)] = [{ id: 91, status_id: 3 }]

  await store.refresh(1)

  assert.deepEqual(calls.filter((path) => path.endsWith("/tasks")), [tasksOf(9)])
  assert.equal(store.tasks.get(9)![0]!.status_id, 3)
  assert.equal(store.tasks.has(7), false, "a section never opened loads its tasks when it opens")
})

test("refresh: the archived changes when an open change is gone", async () => {
  const store = await loaded()
  server[OPEN] = [change(9)]
  server[ARCHIVED] = [change(7, { archived_at: "2026-12-15T10:00:00Z" }), change(3, { archived_at: "2026-12-01T10:00:00Z" })]

  await store.refresh(1)

  assert.deepEqual(calls.sort(), [AGENTS, ARCHIVED, OPEN].sort())
  assert.deepEqual(ids(store.open), [9])
  assert.deepEqual(ids(store.archived), [7, 3])
  assert.deepEqual(ids(store.tasks.get(7)!), [71], "its tasks stay as they were")
})

test("refresh: dropped when a load started after it, so old data never replaces an action's result", async () => {
  const store = await loaded()
  const refresh = holding(() => store.refresh(1))
  server[OPEN] = [change(9, { phase: "done" }), change(7)]
  await store.load(1)
  refresh.release()
  await refresh.done

  assert.equal(store.open[0]!.phase, "done")
})

test("refresh: nothing for a project that is not loaded, and dropped when another project is loaded meanwhile", async () => {
  const store = await loaded()
  await store.refresh(2)
  assert.deepEqual(calls, [])

  const refresh = holding(() => store.refresh(1))
  await store.load(2)
  refresh.release()
  await refresh.done

  assert.equal(store.projectId, 2)
  assert.deepEqual(ids(store.open), [20])
})

test("refresh: one at a time", async () => {
  const store = await loaded()
  const first = holding(() => store.refresh(1))
  await store.refresh(1)
  assert.equal(calls.length, 2, "the second call asks for nothing")
  first.release()
  await first.done

  await store.refresh(1)
  assert.equal(calls.length, 4, "a later one runs")
})

test("refresh: a failed one rejects and changes nothing, and the next one catches up", async () => {
  const store = await loaded()
  server[OPEN] = [change(9, { phase: "implementing" }), change(7)]
  down = true
  await assert.rejects(store.refresh(1), ApiError)
  assert.deepEqual(store.open.map(({ phase }) => phase), ["proposed", "proposed"])
  assert.deepEqual(ids(store.archived), [3])

  down = false
  await store.refresh(1)
  assert.deepEqual(store.open.map(({ phase }) => phase), ["implementing", "proposed"])
})

test("refresh: failing on a task list changes nothing either, so the next one loads it", async () => {
  const store = await loaded()
  server[OPEN] = [change(9, { task_counts: counts({ "3": 1 }) }), change(7)]
  const tasks = server[tasksOf(9)]
  const answer = globalThis.fetch
  globalThis.fetch = async (input, init) => (String(input).endsWith("/9/tasks") ? Promise.reject(new TypeError("Failed to fetch")) : answer(input, init))
  await assert.rejects(store.refresh(1), ApiError)
  assert.deepEqual(store.open[0]!.task_counts, counts({ "1": 1 }))

  globalThis.fetch = answer
  server[tasksOf(9)] = [{ ...(tasks as object[])[0], status_id: 3 }]
  await store.refresh(1)
  assert.equal(store.tasks.get(9)![0]!.status_id, 3)
})

// Moving ideas (spec changes, "Move an idea in the order";
// sorting-ideas-on-changes-page design.md, decision 5): ideas 9, 7 and 5 in
// that order, and 3 at work.
async function ideasLoaded() {
  server[OPEN] = [change(9, { phase: "idea", position: 0 }), change(7, { phase: "idea", position: 1 }), change(3), change(5, { phase: "idea", position: 2 })]
  const store = useChangesStore()
  await store.load(1)
  calls = []
  return store
}

const places = (store: ReturnType<typeof useChangesStore>) => store.open.map(({ id, position }) => [id, position])

test("move an idea: before the idea at its new place, every idea in its new place at once", async () => {
  const store = await ideasLoaded()

  const moving = store.moveChange(1, 5, 0)
  assert.deepEqual(places(store), [[9, 1], [7, 2], [3, null], [5, 0]], "in place before the server answers")
  await moving

  assert.deepEqual(writes, [["PUT /projects/1/changes/5/placement", { before: 9 }]])
  assert.deepEqual(places(store), [[9, 1], [7, 2], [3, null], [5, 0]])
})

test("move an idea to the end: after the last other idea", async () => {
  const store = await ideasLoaded()

  await store.moveChange(1, 9, 2)

  assert.deepEqual(writes, [["PUT /projects/1/changes/9/placement", { after: 5 }]])
  assert.deepEqual(places(store), [[9, 2], [7, 0], [3, null], [5, 1]])
})

test("move an idea: nothing is sent for a single idea, or to where it already is", async () => {
  const store = await ideasLoaded()
  await store.moveChange(1, 7, 1)
  server[OPEN] = [change(9, { phase: "idea", position: 0 }), change(3)]
  await store.load(1)
  await store.moveChange(1, 9, 0)
  await store.moveChange(1, 9, 1)

  assert.deepEqual(writes, [])
})

test("move an idea: a refused or failed save puts every idea back, and rejects", async () => {
  const store = await ideasLoaded()
  refusing = true
  await assert.rejects(store.moveChange(1, 5, 0), (error) => error instanceof ApiError && error.status === 422)
  assert.deepEqual(places(store), [[9, 0], [7, 1], [3, null], [5, 2]])

  refusing = false
  down = true
  await assert.rejects(store.moveChange(1, 9, 2), (error) => error instanceof ApiError && error.code === "network")
  assert.deepEqual(places(store), [[9, 0], [7, 1], [3, null], [5, 2]])
})

test("move an idea: a refresh under way is dropped, so the old order does not come back", async () => {
  const store = await ideasLoaded()
  const refresh = holding(() => store.refresh(1))

  await store.moveChange(1, 5, 0)
  refresh.release()
  await refresh.done

  assert.deepEqual(places(store), [[9, 1], [7, 2], [3, null], [5, 0]])
})
