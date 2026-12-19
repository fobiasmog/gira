import { beforeEach, test } from "node:test"
import assert from "node:assert/strict"
import { createPinia, setActivePinia } from "pinia"
import { ApiError } from "../api/client.ts"
import type { Id, Project } from "../api/types.ts"
import { useProjectsStore } from "./projects.ts"

// The projects the server lists, and the GETs it got. While held is a list,
// its answers wait there (holding).
let server: Project[]
let calls: string[]
let down: boolean
let held: (() => void)[] | null

const project = (id: Id, title: string, fields: Partial<Project> = {}): Project =>
  ({ id, title, short_name: title.toUpperCase(), owner_id: 1, owned_by_me: true, changes_missing_clone: 0, ...fields })

const missing = (projects: Project[]) => projects.map(({ short_name, changes_missing_clone }) => [short_name, changes_missing_clone])

// Starts run, whose first request the server answers only on release, with
// what it lists now; later requests are answered at once.
function holding(run: () => Promise<void>) {
  const answers: (() => void)[] = held = []
  const done = run()
  held = null
  return { done, release: () => answers.forEach((answer) => answer()) }
}

beforeEach(() => {
  setActivePinia(createPinia())
  calls = []
  down = false
  held = null
  server = [project(1, "Goal"), project(2, "Ops")]
  globalThis.fetch = async (input) => {
    calls.push(String(input).replace(/^\/api/, ""))
    if (down) throw new TypeError("Failed to fetch")
    // The answer is what the server lists when it gets the request.
    const body = JSON.stringify(server)
    if (held) await new Promise<void>((resolve) => held!.push(resolve))
    return new Response(body, { status: 200, headers: { "Content-Type": "application/json" } })
  }
})

async function loaded() {
  const store = useProjectsStore()
  await store.load()
  calls = []
  return store
}

// Spec web-client, "Project marked for a missing clone".

test("refresh: the list again, with the changes missing a clone of each project", async () => {
  const store = await loaded()
  server = [project(1, "Goal"), project(2, "Ops", { changes_missing_clone: 1 })]

  await store.refresh()

  assert.deepEqual(calls, ["/projects"])
  assert.deepEqual(missing(store.list), [["GOAL", 0], ["OPS", 1]])

  server = [project(1, "Goal"), project(2, "Ops")]
  await store.refresh()
  assert.deepEqual(missing(store.list), [["GOAL", 0], ["OPS", 0]], "the mark goes away")
})

test("refresh: one at a time", async () => {
  const store = await loaded()
  const first = holding(() => store.refresh())
  await store.refresh()
  assert.equal(calls.length, 1, "the second call asks for nothing")
  first.release()
  await first.done

  await store.refresh()
  assert.equal(calls.length, 2, "a later one runs")
})

test("refresh: dropped when a load or a change of the list came meanwhile, so old data never replaces it", async () => {
  const store = await loaded()
  const overtaken = holding(() => store.refresh())
  server = [project(1, "Goal"), project(2, "Ops", { changes_missing_clone: 2 })]
  await store.load()
  overtaken.release()
  await overtaken.done
  assert.deepEqual(missing(store.list), [["GOAL", 0], ["OPS", 2]])

  const before = holding(() => store.refresh())
  store.upsert(project(3, "New"))
  before.release()
  await before.done
  assert.deepEqual(store.list.map(({ id }) => id), [1, 3, 2], "the project just added stays")
})

test("refresh: a failed one rejects and changes nothing, and the next one catches up", async () => {
  const store = await loaded()
  server = [project(1, "Goal"), project(2, "Ops", { changes_missing_clone: 1 })]
  down = true
  await assert.rejects(store.refresh(), ApiError)
  assert.deepEqual(missing(store.list), [["GOAL", 0], ["OPS", 0]])

  down = false
  await store.refresh()
  assert.deepEqual(missing(store.list), [["GOAL", 0], ["OPS", 1]])
})
