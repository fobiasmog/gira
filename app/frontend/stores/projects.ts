import { defineStore } from "pinia"
import { computed, ref } from "vue"
import { projectsApi, type ProjectFields } from "../api/projects.ts"
import type { Id, Project } from "../api/types.ts"

// The user's projects and the project the current route is in.
export const useProjectsStore = defineStore("projects", () => {
  const list = ref<Project[]>([])
  const loaded = ref(false)
  const currentId = ref<Id | null>(null)
  const current = computed(() => list.value.find((project) => project.id === currentId.value) ?? null)

  // How many times the list was loaded or changed: a refresh that one of
  // these overtook is dropped.
  let edits = 0
  let refreshing = false

  function sort() {
    list.value.sort((a, b) => a.title.localeCompare(b.title))
  }

  function upsert(project: Project) {
    edits++
    const index = list.value.findIndex((p) => p.id === project.id)
    if (index === -1) list.value.push(project)
    else list.value[index] = project
    sort()
  }

  async function load() {
    edits++
    list.value = await projectsApi.list()
    loaded.value = true
  }

  // The list again, for the shell to call while the page is visible, so the
  // marks of changes missing a clone follow (spec web-client, "Project marked
  // for a missing clone"; agents-can-switch-between-changes design.md,
  // decision 10). One at a time; one that fails changes nothing.
  async function refresh() {
    if (refreshing) return
    refreshing = true
    const started = edits
    try {
      const projects = await projectsApi.list()
      if (edits !== started) return
      list.value = projects
      loaded.value = true
    } finally {
      refreshing = false
    }
  }

  async function create(fields: ProjectFields): Promise<Project> {
    const project = await projectsApi.create(fields)
    upsert(project)
    return project
  }

  async function update(id: Id, fields: ProjectFields) {
    upsert(await projectsApi.update(id, fields))
  }

  function forget(id: Id) {
    edits++
    list.value = list.value.filter((project) => project.id !== id)
  }

  async function archive(id: Id) {
    await projectsApi.archive(id)
    forget(id)
  }

  async function leave(id: Id) {
    await projectsApi.leave(id)
    forget(id)
  }

  return { list, loaded, currentId, current, load, refresh, upsert, create, update, archive, leave }
})
