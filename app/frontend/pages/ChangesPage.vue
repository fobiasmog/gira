<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from "vue"
import { storeToRefs } from "pinia"
import AppIcon from "../components/ui/AppIcon.vue"
import AppMenu from "../components/ui/AppMenu.vue"
import TaskRow from "../components/board/TaskRow.vue"
import NewChangeDialog from "../components/changes/NewChangeDialog.vue"
import PhasePill, { phaseName } from "../components/changes/PhasePill.vue"
import WaitingMarker from "../components/changes/WaitingMarker.vue"
import WorkingMarker from "../components/changes/WorkingMarker.vue"
import type { Change, ChangePhase, Id, TaskCard } from "../api/types.ts"
import { agentAtWork, phaseGroups, refresher } from "../composables/changes.ts"
import { changeLocation } from "../router/routes.ts"
import { OTHER_TAB, useBoardStore } from "../stores/board.ts"
import { useChangesStore } from "../stores/changes.ts"
import { useUiStore } from "../stores/ui.ts"
import { language, t, tc } from "../i18n/index.ts"
import { formatDate } from "../i18n/format.ts"

// The changes screen (spec web-client, "Changes screen"): each open change is
// a section whose tasks show on request and can be moved between changes
// and out of them; archived changes are listed below, collapsed. Each name
// links to the change's page. An open change's header is one line ("Compact
// change headers"), with a spinner while an agent works on the change ("Agent
// at work on the changes screen"). Open changes are grouped by phase under a
// heading with their count ("Changes grouped by phase"). While it is shown,
// the screen follows what happens to the changes elsewhere ("Changes screen
// kept up to date").
const props = defineProps<{ projectId: number }>()
const store = useChangesStore()
const { open, archived } = storeToRefs(store)
const groups = computed(() => phaseGroups(open.value))
const board = useBoardStore()
const ui = useUiStore()
const loaded = ref(false)

// Changes whose tasks the viewer chose to show ("Showing a change's tasks on
// the changes screen"): none at first. A change without tasks shows no list,
// also when its last task was just moved away.
const shown = ref(new Set<Id>())
const hasTasks = (change: Change) => change.task_counts.total > 0
const isShown = (change: Change) => shown.value.has(change.id) && hasTasks(change)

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
  shown.value = new Set()
  collapsed.value = new Set()
  await ui.load(Promise.all([store.load(id), board.projectId === id ? Promise.resolve() : board.load(id, OTHER_TAB)]))
  loaded.value = store.projectId === id
}, { immediate: true })

// What agents and other people do shows up without reloading the page. A
// failed refresh says nothing: the next one tries again
// (spinner-on-changes-page-for-active-specs design.md, decision 5).
const autoRefresh = refresher(() => store.refresh(props.projectId).catch(() => {}))
watch(loaded, (isLoaded) => autoRefresh.set(isLoaded), { immediate: true })
onBeforeUnmount(() => autoRefresh.set(false))

// A change's tasks load the first time they are shown.
async function toggle(change: Change) {
  if (shown.value.delete(change.id)) return
  shown.value.add(change.id)
  try {
    await store.loadTasks(props.projectId, change.id)
  } catch (error) {
    ui.fail(error)
  }
}

// Who is working on each open change, by change id, for those being worked on.
const workAtHand = computed(() => new Map(open.value.flatMap((change) => {
  const work = agentAtWork(change, store.agents)
  return work ? [[change.id, work] as const] : []
})))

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
            <AppIcon name="chevron_right" :size="20" class="phase-group__chevron" />
            <span class="phase-group__name">{{ phaseName(group.phase) }}</span>
            <span class="badge">
              <span aria-hidden="true">{{ group.changes.length }}</span><span class="visually-hidden">{{ tc("changes.changeCount", group.changes.length) }}</span>
            </span>
          </button>
        </h2>
        <ul v-show="isGroupOpen(group.phase)" :id="`phase-${group.phase}`" role="list" class="changes">
          <li v-for="change in group.changes" :key="change.id" class="change panel">
            <header class="change__header row row--wrap">
              <h3 class="change__title">
                <RouterLink :to="changeLocation(projectId, change)" class="change__name">{{ change.name }}</RouterLink>
              </h3>
              <WorkingMarker v-if="workAtHand.has(change.id)" :work="workAtHand.get(change.id)!" />
              <WaitingMarker v-if="change.waiting_for_people" />
              <span class="small muted">{{ tc("changes.total", change.task_counts.total) }}</span>
              <button
                v-if="hasTasks(change)"
                type="button"
                class="button button--text change__toggle"
                :aria-expanded="isShown(change)"
                :aria-controls="`change-${change.id}-tasks`"
                :aria-label="t(isShown(change) ? 'changes.hideTasksOf' : 'changes.showTasksOf', { name: change.name })"
                @click="toggle(change)"
              >
                {{ t(isShown(change) ? "changes.hideTasks" : "changes.showTasks") }}
              </button>
            </header>

            <div v-show="isShown(change)" :id="`change-${change.id}-tasks`" class="change__body">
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
              <RouterLink :to="changeLocation(projectId, change)" class="change__name">{{ change.name }}</RouterLink>
            </h3>
            <PhasePill :phase="change.phase" />
            <span class="small muted">
              {{ t("changes.archivedOn", { date: formatDate(language, change.archived_at!) }) }} · {{ tc("changes.total", change.task_counts.total) }}
            </span>
            <span
              v-if="change.merge && change.merge.state !== 'cancelled'"
              class="small"
              :class="change.merge.state === 'failed' ? 'archived-change__failed' : 'muted'"
            >{{ t(`changes.merges.${change.merge.state}`, { target: change.merge.target_branch }) }}</span>
            <button
              v-if="hasTasks(change)"
              type="button"
              class="button button--text change__toggle"
              :aria-expanded="isShown(change)"
              :aria-controls="`change-${change.id}-tasks`"
              :aria-label="t(isShown(change) ? 'changes.hideTasksOf' : 'changes.showTasksOf', { name: change.name })"
              @click="toggle(change)"
            >
              {{ t(isShown(change) ? "changes.hideTasks" : "changes.showTasks") }}
            </button>
          </div>
          <div v-show="isShown(change)" :id="`change-${change.id}-tasks`">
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
  gap: var(--space-2);
  padding: var(--space-2) var(--space-4);
}

/* As high as "Show tasks", which a change without tasks does not have. */
.change__header { min-block-size: 32px; }
.change__title { min-inline-size: 0; font-size: var(--text-lg); overflow-wrap: anywhere; }

/* "Show tasks", at the end of the line. */
.change__toggle { --target-size: 32px; flex: none; margin-inline-start: auto; padding-block: var(--space-1); }

.change__name {
  color: var(--color-text);
  text-decoration: none;

  &:hover { color: var(--color-primary); text-decoration: underline; }
}

.phase-group__chevron { color: var(--color-muted); transition: rotate 0.15s; }
.phase-group__toggle[aria-expanded="true"] .phase-group__chevron { rotate: 90deg; }
.change__body { display: grid; gap: var(--space-3); margin-block-end: var(--space-2); }
.change-task--done :deep(.task-row__title) { color: var(--color-muted); }
.move-button { --target-size: 32px; padding: var(--space-1) var(--space-2); gap: var(--space-1); }

@media (prefers-reduced-motion: reduce) {
  .phase-group__chevron { transition: none; }
}

.archived summary { cursor: pointer; font-weight: 500; }
.archived__list { margin-block-start: var(--space-3); }
.archived-change .change__title { font-size: var(--text-md); font-weight: 500; }
.archived-change__failed { color: var(--color-danger); font-weight: 500; }
.archived-change .row-list { margin-block-start: var(--space-2); }
</style>
