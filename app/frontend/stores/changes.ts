import { defineStore } from "pinia"
import { ref } from "vue"
import { activeAgents, agentsApi } from "../api/agents.ts"
import { changesApi, type IdeaNeighbour } from "../api/changes.ts"
import { tasksApi } from "../api/tasks.ts"
import type { Change, Effort, Id, ProjectAgent, TaskCard, TaskCounts } from "../api/types.ts"
import { inOrderOfIdeas } from "../composables/changes.ts"

const agentsById = (agents: ProjectAgent[]) => new Map(activeAgents(agents).map((agent) => [agent.id, agent]))

// Whether a change's tasks are as many in each column as before.
function sameCounts(a: TaskCounts, b: TaskCounts): boolean {
  const columns = new Set([...Object.keys(a.by_status), ...Object.keys(b.by_status)])
  return a.total === b.total && [...columns].every((id) => (a.by_status[id] ?? 0) === (b.by_status[id] ?? 0))
}

// The changes screen (spec web-client, "Changes screen"): open changes newest
// first, archived ones most recently archived first, the tasks of each change
// whose tasks were shown, and the project's agents with their states.
export const useChangesStore = defineStore("changes", () => {
  const projectId = ref<Id | null>(null)
  const open = ref<Change[]>([])
  const archived = ref<Change[]>([])
  // The project's active agents with their states, by id: whether one is
  // online tells whether it is working on a change.
  const agents = ref(new Map<Id, ProjectAgent>())
  // The tasks of each change whose tasks have been shown, by change id.
  const tasks = ref(new Map<Id, TaskCard[]>())

  // How many loads have started: a refresh that a load overtook is dropped.
  let loads = 0
  let refreshing = false

  // Also loads again the task lists already shown, so counts and lists agree
  // after a change.
  async function load(id: Id) {
    loads++
    const [current, past, listedAgents] = await Promise.all([changesApi.list(id, "open"), changesApi.list(id, "archived"), agentsApi.inProject(id)])
    const listed = new Set([...current, ...past].map((change) => change.id))
    const shown = projectId.value === id ? [...tasks.value.keys()].filter((changeId) => listed.has(changeId)) : []
    const lists = await Promise.all(shown.map((changeId) => changesApi.tasks(id, changeId)))
    projectId.value = id
    open.value = current
    archived.value = past
    agents.value = agentsById(listedAgents)
    tasks.value = new Map(shown.map((changeId, index) => [changeId, lists[index]!]))
  }

  // What changed since the last load, for the screen to call while it is
  // shown (spec web-client, "Changes screen kept up to date"): the open
  // changes and the agents, then only what these show to be stale, which is
  // the archived changes when an open one is gone, and the shown task lists
  // of the changes whose counts differ
  // (spinner-on-changes-page-for-active-specs design.md, decision 4). One at
  // a time. Everything is put in place at once at the end, so a refresh that
  // fails changes nothing; nor does one that a load, after an action on the
  // screen or of another project, overtook.
  async function refresh(id: Id) {
    if (refreshing || projectId.value !== id) return
    refreshing = true
    const started = loads
    try {
      const [current, listedAgents] = await Promise.all([changesApi.list(id, "open"), agentsApi.inProject(id)])
      if (loads !== started) return
      const listed = new Set(current.map((change) => change.id))
      const past = open.value.every((change) => listed.has(change.id)) ? archived.value : await changesApi.list(id, "archived")
      const counts = new Map([...open.value, ...archived.value].map((change) => [change.id, change.task_counts]))
      const stale = [...current, ...past].filter((change) => {
        const before = counts.get(change.id)
        return tasks.value.has(change.id) && !(before && sameCounts(before, change.task_counts))
      })
      const lists = await Promise.all(stale.map((change) => changesApi.tasks(id, change.id)))
      if (loads !== started) return
      open.value = current
      archived.value = past
      agents.value = agentsById(listedAgents)
      stale.forEach((change, index) => tasks.value.set(change.id, lists[index]!))
    } finally {
      refreshing = false
    }
  }

  // A change's tasks, fetched the first time they are shown.
  async function loadTasks(id: Id, changeId: Id) {
    if (tasks.value.has(changeId)) return
    tasks.value.set(changeId, await changesApi.tasks(id, changeId))
  }

  async function create(id: Id, name: string, idea = "", agent: Id | null = null, effort: Effort | null = null): Promise<Change> {
    const change = await changesApi.create(id, name, idea, agent, effort)
    await load(id)
    return change
  }

  // Moves an open idea to toIndex among the other ideas (spec changes, "Move
  // an idea in the order"; sorting-ideas-on-changes-page design.md, decision
  // 5). The ideas take their new places at once. The server is told the idea
  // it goes just before, or the last other idea it goes after. A refresh
  // under way while it saves is dropped, so that it cannot bring the old
  // order back. A failed save puts every place back and rejects. Moving to
  // where it is, or a single idea, sends nothing.
  async function moveChange(id: Id, changeId: Id, toIndex: number) {
    const ideas = inOrderOfIdeas(open.value.filter((change) => change.phase === "idea"))
    const moved = ideas.find((change) => change.id === changeId)
    if (!moved || ideas.indexOf(moved) === toIndex) return
    const others = ideas.filter((change) => change !== moved)
    if (others.length === 0) return
    const next = others[toIndex]
    const neighbour: IdeaNeighbour = next ? { before: next.id } : { after: others.at(-1)!.id }
    const saved = ideas.map((change) => [change, change.position] as const)
    others.splice(Math.min(toIndex, others.length), 0, moved)
    others.forEach((change, place) => { change.position = place })
    loads++
    try {
      await changesApi.place(id, changeId, neighbour)
    } catch (error) {
      saved.forEach(([change, position]) => { change.position = position })
      throw error
    } finally {
      loads++
    }
  }

  // Into another open change; the task keeps its column.
  async function moveTask(id: Id, taskId: Id, changeId: Id): Promise<TaskCard> {
    const card = await tasksApi.setChange(id, taskId, changeId)
    await load(id)
    return card
  }

  return { projectId, open, archived, agents, tasks, load, refresh, loadTasks, create, moveChange, moveTask }
})
