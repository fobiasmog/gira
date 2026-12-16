import { test } from "node:test"
import assert from "node:assert/strict"
import { createMemoryHistory, createRouter, type RouteRecordRaw } from "vue-router"
import { boardLocation, changeLocation, parseId, routes } from "./routes.ts"
import { projectSections, sectionOf } from "./sections.ts"

// The routes without their page components, which Node cannot load, to follow
// redirects.
const withoutPages = (records: RouteRecordRaw[]) =>
  records.map((record) => ("redirect" in record && record.redirect ? record : { ...record, component: {} }) as RouteRecordRaw)

test("parseId accepts positive integers only", () => {
  assert.equal(parseId("7"), 7)
  assert.equal(parseId(["12"]), 12)
  for (const value of ["0", "-1", "07", "1.5", "abc", "", undefined, null, ["x"]]) {
    assert.equal(parseId(value), null, String(value))
  }
})

test("every project section and the routes inside it exist, and each route belongs to one section", () => {
  const names = new Set(routes.map((route) => route.name))
  const inside = projectSections.flatMap((section) => [section.name, ...(section.also ?? [])])
  for (const name of inside) assert.ok(names.has(name), name)
  assert.equal(new Set(inside).size, inside.length)
})

test("the sections: Changes, Members, Agents and Settings, without a board, archive, backlog, sprints or milestones", () => {
  assert.deepEqual(projectSections.map((section) => section.name), ["changes", "members", "agents", "project-settings"])
  const names = routes.map((route) => String(route.name))
  assert.deepEqual(names.filter((name) => /backlog|sprint|milestone/.test(name)), [])
})

test("a route's section", () => {
  for (const name of ["changes", "change", "task", "board", "board-list", "board-change", "board-list-change"]) {
    assert.equal(sectionOf(name)?.name, "changes", name)
  }
  assert.equal(sectionOf("dashboard"), null)
  assert.equal(sectionOf(undefined), null)
})

test("a project's address, and those of the former board of other tasks, lead to its changes", async () => {
  const router = createRouter({ history: createMemoryHistory(), routes: withoutPages(routes) })
  for (const path of ["/projects/3", "/projects/3/board/other", "/projects/3/list/other"]) {
    await router.push("/")
    await router.push(path)
    assert.equal(router.currentRoute.value.fullPath, "/projects/3/changes", path)
  }
})

test("the former addresses of the archive show the not-found screen", () => {
  const router = createRouter({ history: createMemoryHistory(), routes })
  for (const path of ["/projects/3/archive", "/projects/3/archive/12"]) assert.equal(router.resolve(path).name, "not-found", path)
})

test("each board tab has an address in both layouts, and a change named other keeps its own", () => {
  const router = createRouter({ history: createMemoryHistory(), routes })
  const href = (location: Parameters<typeof router.resolve>[0]) => router.resolve(location).href

  assert.equal(href(boardLocation(3, "kanban", { kind: "default" })), "/projects/3/board")
  assert.equal(href(boardLocation(3, "kanban", { kind: "change", name: "add-labels" })), "/projects/3/board/changes/add-labels")
  assert.equal(href(boardLocation(3, "kanban", { kind: "change", name: "other" })), "/projects/3/board/changes/other")
  assert.equal(href(boardLocation(3, "list", { kind: "default" })), "/projects/3/list")
  assert.equal(href(boardLocation(3, "list", { kind: "change", name: "add-labels" })), "/projects/3/list/changes/add-labels")
})

test("a board address gives the page its layout and tab", () => {
  const router = createRouter({ history: createMemoryHistory(), routes })
  const props = (path: string) => {
    const route = router.resolve(path)
    const record = route.matched.at(-1)!
    return (record.props.default as (route: unknown) => Record<string, unknown>)(route)
  }

  assert.deepEqual(props("/projects/3/board"), { projectId: 3, layout: "kanban", tab: { kind: "default" } })
  assert.deepEqual(props("/projects/3/list"), { projectId: 3, layout: "list", tab: { kind: "default" } })
  assert.deepEqual(props("/projects/3/board/changes/other"), { projectId: 3, layout: "kanban", tab: { kind: "change", name: "other" } })
  assert.deepEqual(props("/projects/3/board/changes/export-csv"), { projectId: 3, layout: "kanban", tab: { kind: "change", name: "export-csv" } })
})

test("a change's page: an open change by name, an archived one by id, and the page gets the project and the change", () => {
  const router = createRouter({ history: createMemoryHistory(), routes })
  const href = (location: Parameters<typeof router.resolve>[0]) => router.resolve(location).href
  const props = (path: string) => {
    const route = router.resolve(path)
    const record = route.matched.at(-1)!
    return { name: route.name, props: (record.props.default as (route: unknown) => Record<string, unknown>)(route) }
  }

  assert.equal(href(changeLocation(3, { id: 12, name: "export-csv", archived_at: null })), "/projects/3/changes/export-csv")
  assert.equal(href(changeLocation(3, { id: 12, name: "export-csv", archived_at: "2026-11-17T10:00:00Z" })), "/projects/3/changes/12")
  assert.equal(href(changeLocation(3, { id: 12, name: "2026", archived_at: null })), "/projects/3/changes/12")
  assert.deepEqual(props("/projects/3/changes/export-csv"), { name: "change", props: { projectId: 3, changeRef: "export-csv" } })
  assert.deepEqual(props("/projects/3/changes/12"), { name: "change", props: { projectId: 3, changeRef: "12" } })
  assert.equal(router.resolve("/projects/3/changes").name, "changes")
})
