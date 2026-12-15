<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from "vue"
import { storeToRefs } from "pinia"
import AppIcon from "../components/ui/AppIcon.vue"
import AppMenu from "../components/ui/AppMenu.vue"
import TaskRow from "../components/board/TaskRow.vue"
import ArchiveChangeDialog from "../components/changes/ArchiveChangeDialog.vue"
import NewChangeDialog from "../components/changes/NewChangeDialog.vue"
import PhasePill, { phaseName } from "../components/changes/PhasePill.vue"
import WaitingMarker from "../components/changes/WaitingMarker.vue"
import WorkingMarker from "../components/changes/WorkingMarker.vue"
import type { Change, ChangePhase, Id, TaskCard } from "../api/types.ts"
import { agentAtWork, countsProgress, phaseGroups, refresher, unfinished } from "../composables/changes.ts"
import { boardLocation, changeLocation } from "../router/routes.ts"
import { OTHER_TAB, useBoardStore } from "../stores/board.ts"
import { useChangesStore } from "../stores/changes.ts"
import { useUiStore } from "../stores/ui.ts"
import { language, t, tc } from "../i18n/index.ts"
import { formatDate } from "../i18n/format.ts"

// The changes screen (spec web-client, "Changes screen"): each open change is
// a section listing its tasks, which can be added and moved between changes
// and out of them; archived changes are listed below, collapsed. Each name
// links to the change's page, and each header shows the change's phase,
// whether it is waiting for people, and a spinner while an agent works on it
// ("Agent at work on the changes screen"). Open changes are grouped by phase
// under a heading with their count ("Changes grouped by phase"). While it is
// shown, the screen follows what happens to the changes elsewhere ("Changes
// screen kept up to date").
const props = defineProps<{ projectId: number }>()
const store = useChangesStore()
const { open, archived } = storeToRefs(store)
const groups = computed(() => phaseGroups(open.value))
const board = useBoardStore()
const ui = useUiStore()
const loaded = ref(false)

// Sections the viewer closed or opened again; open changes start open,
// archived ones closed.
const toggled = ref(new Map<number, boolean>())
const isOpen = (change: Change) => toggled.value.get(change.id) ?? change.archived_at === null

// Phase groups the viewer collapsed ("Collapsible phase groups"): every group
// starts open, and collapsing one leaves its sections as they were.
const collapsed = ref(new Set<ChangePhase>())
const isGroupOpen = (phase: ChangePhase) => !collapsed.value.has(phase)

function toggleGroup(phase: ChangePhase) {
  if (collapsed.value.has(phase)) collapsed.value.delete(phase)
  else collapsed.value.add(phase)
}

// The board store has the columns, members and labels rows show.
watch(() => props.projectId, async (id) => {
  loaded.value = false
  toggled.value = new Map()
  collapsed.value = new Set()
  await ui.load(Promise.all([store.load(id), board.projectId === id ? Promise.resolve() : board.load(id, OTHER_TAB)]))
  loaded.value = store.projectId === id
}, { immediate: true })

// What agents and other people do shows up without reloading the page. A
// failed refresh says nothing: the next one tries again
// (spinner-on-changes-page-for-active-specs design.md, decision 5).
const autoRefresh = refresher(() => store.refresh(props.projectId).catch(() => {}))
watch(loaded, (shown) => autoRefresh.set(shown), { immediate: true })
onBeforeUnmount(() => autoRefresh.set(false))

// A section's tasks load the first time it is open, also after changes come
// and go.
watch([loaded, open], () => {
  if (loaded.value) for (const change of open.value) if (isOpen(change)) loadTasks(change)
})

async function loadTasks(change: Change) {
  try {
    await store.loadTasks(props.projectId, change.id)
  } catch (error) {
    ui.fail(error)
  }
}

function toggle(change: Change) {
  const opened = !isOpen(change)
  toggled.value.set(change.id, opened)
  if (opened) loadTasks(change)
}

// Who is working on each open change, by change id, for those being worked on.
const workAtHand = computed(() => new Map(open.value.flatMap((change) => {
  const work = agentAtWork(change, store.agents)
  return work ? [[change.id, work] as const] : []
})))

// Task counts per column, in board order.
function counts(change: Change): { label: string; count: number }[] {
  const byStatus = change.task_counts.by_status
  return board.columns.map((column) => ({ label: column.title, count: byStatus[String(column.id)] ?? 0 })).filter((row) => row.count > 0)
}

const columnById = computed(() => new Map(board.columns.map((column) => [column.id, column])))
const isDone = (task: TaskCard) => columnById.value.get(task.status_id)?.done ?? false
const otherChanges = (change: Change) => open.value.filter((other) => other.id !== change.id)

// A done task shows a "Done" chip in place of its column.
const rowProps = (task: TaskCard) => ({
  task,
  projectId: props.projectId,
  column: isDone(task) ? null : columnById.value.get(task.status_id) ?? null,
  assignee: task.assignee_id ? board.memberById.get(task.assignee_id) ?? null : null,
  label: task.label_id ? board.labelById.get(task.label_id) ?? null : null,
})

// Changes answer with the task's card; a board of this project follows along.
function syncBoard(card: TaskCard) {
  if (board.projectId === props.projectId) board.upsertCard(card)
}


// Into another open change, or out of its change (null).
async function moveTask(task: TaskCard, target: Change | null) {
  try {
    syncBoard(await store.moveTask(props.projectId, task.id, target?.id ?? null))
    ui.toast(target ? t("changes.movedTo", { key: task.key, name: target.name }) : t("changes.movedToOther", { key: task.key }))
  } catch (error) {
    ui.fail(error)
  }
}

const creating = ref(false)
const createChange = (name: string, idea: string, agent: Id | null) => store.create(props.projectId, name, idea, agent)

// Archive dialog.
const archiving = ref<Change | null>(null)
const archiveOpen = computed({ get: () => archiving.value !== null, set: (value) => { if (!value) archiving.value = null } })
const unfinishedCards = computed(() => archiving.value ? unfinished(countsProgress(board.columns, archiving.value.task_counts)) : 0)

async function archive() {
  const change = archiving.value
  if (!change) return
  await store.archive(props.projectId, change.id)
  ui.toast(t("changes.archived", { name: change.name }))
}
</script>

<template>
  <section v-if="loaded" class="page changes-page">
    <header class="page__header">
      <h1 class="grow">{{ t("changes.title") }}</h1>
      <button type="button" class="button" @click="creating = true"><AppIcon name="add" />{{ t("changes.new") }}</button>
    </header>
    <p class="muted">{{ t("changes.info") }}</p>

    <ul v-if="open.length" role="list" class="phase-groups">
      <li v-for="group in groups" :key="group.phase" class="phase-group">
        <h2 class="phase-group__title">
          <button
            type="button"
            class="phase-group__toggle"
            :aria-expanded="isGroupOpen(group.phase)"
            :aria-controls="`phase-${group.phase}`"
            @click="toggleGroup(group.phase)"
          >
            <AppIcon name="chevron_right" :size="20" class="change__chevron" />
            <span class="phase-group__name">{{ phaseName(group.phase) }}</span>
            <span class="badge">
              <span aria-hidden="true">{{ group.changes.length }}</span><span class="visually-hidden">{{ tc("changes.changeCount", group.changes.length) }}</span>
            </span>
          </button>
        </h2>
        <ul v-show="isGroupOpen(group.phase)" :id="`phase-${group.phase}`" role="list" class="changes">
          <li v-for="change in group.changes" :key="change.id" class="change panel">
            <header class="change__header">
              <div class="row row--wrap">
                <h3 class="change__title">
                  <button
                    type="button"
                    class="icon-button change__toggle"
                    :aria-expanded="isOpen(change)"
                    :aria-controls="`change-${change.id}-tasks`"
                    :aria-label="t('changes.tasksOf', { name: change.name })"
                    @click="toggle(change)"
                  >
                    <AppIcon name="chevron_right" :size="20" class="change__chevron" />
                  </button>
                  <RouterLink :to="changeLocation(projectId, change)" class="change__name">{{ change.name }}</RouterLink>
                </h3>
                <WorkingMarker v-if="workAtHand.has(change.id)" :work="workAtHand.get(change.id)!" />
                <PhasePill :phase="change.phase" />
                <WaitingMarker v-if="change.waiting_for_people" />
                <span class="grow" />
                <RouterLink :to="boardLocation(projectId, 'kanban', { kind: 'change', name: change.name })" class="button button--secondary">
                  <AppIcon name="view_kanban" :size="20" />{{ t("navigation.board") }}
                </RouterLink>
                <button type="button" class="button button--text" :aria-label="t('changes.archiveChange', { name: change.name })" @click="archiving = change">
                  <AppIcon name="archive" :size="20" />{{ t("changes.archive") }}
                </button>
              </div>
              <p class="small muted">{{ tc("changes.total", change.task_counts.total) }}</p>
              <ul v-if="counts(change).length" role="list" class="change__counts small">
                <li v-for="row in counts(change)" :key="row.label"><span class="muted">{{ row.label }}</span> <strong>{{ row.count }}</strong></li>
              </ul>
            </header>

            <div v-show="isOpen(change)" :id="`change-${change.id}-tasks`" class="change__body">
              <template v-if="store.tasks.get(change.id)">
                <ol v-if="store.tasks.get(change.id)!.length" role="list" class="row-list">
                  <li v-for="task in store.tasks.get(change.id)" :key="task.id" :class="{ 'change-task--done': isDone(task) }">
                    <TaskRow v-bind="rowProps(task)">
                      <template #actions>
                        <span v-if="isDone(task)" class="chip">{{ t("changes.done") }}</span>
                        <!-- tasks.md keeps its cards in their change (spec changes, "Tasks in a change"). -->
                        <span v-if="task.in_tasks_md" class="chip" :title="t('task.changeFixed')">tasks.md</span>
                        <AppMenu v-else :label="t('changes.moveTask', { key: task.key })" align="end">
                          <template #trigger="{ id, expanded }">
                            <button
                              type="button"
                              class="button button--secondary move-button"
                              :popovertarget="id"
                              :aria-expanded="expanded"
                              :aria-label="t('changes.moveTask', { key: task.key })"
                            >
                              {{ t("changes.move") }}<AppIcon name="expand_more" :size="18" />
                            </button>
                          </template>
                          <template #default="{ close }">
                            <template v-if="otherChanges(change).length">
                              <p :id="`move-${task.id}-changes`" class="menu__heading">{{ t("changes.toChange") }}</p>
                              <div role="group" :aria-labelledby="`move-${task.id}-changes`">
                                <button v-for="target in otherChanges(change)" :key="target.id" type="button" class="menu__item" @click="close(); moveTask(task, target)">
                                  <AppIcon name="flag" />{{ target.name }}
                                </button>
                              </div>
                              <hr class="menu__separator">
                            </template>
                            <button type="button" class="menu__item" @click="close(); moveTask(task, null)">
                              <AppIcon name="view_kanban" />{{ t("changes.toOther") }}
                            </button>
                          </template>
                        </AppMenu>
                      </template>
                    </TaskRow>
                  </li>
                </ol>
                <p v-else class="small muted">{{ t("changes.noTasks") }}</p>
              </template>
              <p v-else class="small muted">{{ t("common.loading") }}</p>

            </div>
          </li>
        </ul>
      </li>
    </ul>
    <p v-else class="empty-state panel">{{ t("changes.noChanges") }}</p>

    <details v-if="archived.length" class="archived">
      <summary>{{ t("changes.archivedChanges") }} ({{ archived.length }})</summary>
      <ul role="list" class="stack archived__list">
        <li v-for="change in archived" :key="change.id" class="archived-change">
          <div class="row row--wrap">
            <h3 class="change__title">
              <button
                type="button"
                class="icon-button change__toggle"
                :aria-expanded="isOpen(change)"
                :aria-controls="`change-${change.id}-tasks`"
                :aria-label="t('changes.tasksOf', { name: change.name })"
                @click="toggle(change)"
              >
                <AppIcon name="chevron_right" :size="20" class="change__chevron" />
              </button>
              <RouterLink :to="changeLocation(projectId, change)" class="change__name">{{ change.name }}</RouterLink>
            </h3>
            <PhasePill :phase="change.phase" />
            <span class="small muted">
              {{ t("changes.archivedOn", { date: formatDate(language, change.archived_at!) }) }} · {{ tc("changes.total", change.task_counts.total) }}
            </span>
          </div>
          <div v-show="isOpen(change)" :id="`change-${change.id}-tasks`">
            <template v-if="store.tasks.get(change.id)">
              <ol v-if="store.tasks.get(change.id)!.length" role="list" class="row-list">
                <li v-for="task in store.tasks.get(change.id)" :key="task.id" :class="{ 'change-task--done': isDone(task) }">
                  <TaskRow v-bind="rowProps(task)">
                    <template #actions>
                      <span v-if="isDone(task)" class="chip">{{ t("changes.done") }}</span>
                    </template>
                  </TaskRow>
                </li>
              </ol>
              <p v-else class="small muted">{{ t("changes.noTasks") }}</p>
            </template>
            <p v-else class="small muted">{{ t("common.loading") }}</p>
          </div>
        </li>
      </ul>
    </details>

    <NewChangeDialog v-model:open="creating" :project-id="projectId" :create="createChange" @created="(change) => ui.toast(t('changes.created', { name: change.name }))" />
    <ArchiveChangeDialog v-model:open="archiveOpen" :change="archiving" :unfinished="unfinishedCards" :on-confirm="archive" />
  </section>
</template>

<style scoped>
.changes-page { max-inline-size: 1040px; }
.phase-groups { display: grid; gap: var(--space-5); }
.phase-group { display: grid; gap: var(--space-3); }
.phase-group__title { font-size: var(--text-md); }

/* The whole heading is the disclosure button: chevron, phase, count. */
.phase-group__toggle {
  display: inline-flex;
  align-items: center;
  gap: var(--space-2);
  min-block-size: var(--target-size);
  padding: 0 var(--space-2) 0 0;
  border: none;
  border-radius: var(--radius);
  background: none;
  color: var(--color-text);
  font: inherit;
  cursor: pointer;

  &:hover .phase-group__name { color: var(--color-primary); }
}
.changes { display: grid; gap: var(--space-3); }

.change {
  display: grid;
  gap: var(--space-3);
  padding: var(--space-4);
}

.change__header { display: grid; gap: var(--space-2); }

/* The disclosure button, then the name linking to the change's page. */
.change__title { display: inline-flex; align-items: center; gap: var(--space-1); min-inline-size: 0; font-size: var(--text-lg); overflow-wrap: anywhere; }
.change__toggle { flex: none; }

.change__name {
  color: var(--color-text);
  text-decoration: none;

  &:hover { color: var(--color-primary); text-decoration: underline; }
}

.change__chevron { color: var(--color-muted); transition: rotate 0.15s; }
.change__toggle[aria-expanded="true"] .change__chevron,
.phase-group__toggle[aria-expanded="true"] .change__chevron { rotate: 90deg; }
.change__counts { display: flex; flex-wrap: wrap; gap: var(--space-1) var(--space-4); }
.change__body { display: grid; gap: var(--space-3); }
.change-task--done :deep(.task-row__title) { color: var(--color-muted); }
.move-button { --target-size: 32px; padding: var(--space-1) var(--space-2); gap: var(--space-1); }

@media (prefers-reduced-motion: reduce) {
  .change__chevron { transition: none; }
}

.archived summary { cursor: pointer; font-weight: 500; }
.archived__list { margin-block-start: var(--space-3); }
.archived-change .change__title { font-size: var(--text-md); font-weight: 500; }
.archived-change .row-list { margin-block-start: var(--space-2); }
</style>
