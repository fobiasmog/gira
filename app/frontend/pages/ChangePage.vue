<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, ref, shallowRef, watch } from "vue"
import { storeToRefs } from "pinia"
import { useRoute, useRouter } from "vue-router"
import AppField from "../components/ui/AppField.vue"
import AppIcon, { type IconName } from "../components/ui/AppIcon.vue"
import AppTextarea from "../components/ui/AppTextarea.vue"
import ConfirmDialog from "../components/ui/ConfirmDialog.vue"
import MarkdownView from "../components/MarkdownView.vue"
import CommentItem from "../components/task/CommentItem.vue"
import CommentForm from "../components/task/CommentForm.vue"
import ArchiveChangeDialog from "../components/changes/ArchiveChangeDialog.vue"
import ResetChangeDialog from "../components/changes/ResetChangeDialog.vue"
import { phaseName } from "../components/changes/PhasePill.vue"
import WaitingMarker from "../components/changes/WaitingMarker.vue"
import WorkingMarker from "../components/changes/WorkingMarker.vue"
import ChangeWorkspace from "../components/changes/ChangeWorkspace.vue"
import ChangeLog from "../components/changes/ChangeLog.vue"
import ChangeMerge from "../components/changes/ChangeMerge.vue"
import MergeDialog from "../components/changes/MergeDialog.vue"
import ContextMeter from "../components/changes/ContextMeter.vue"
import EffortSlider from "../components/changes/EffortSlider.vue"
import { effortDifference, effortName } from "../components/changes/effort.ts"
import { agentOption, historyText, resolveComment, statusText } from "../components/changes/requestTexts.ts"
import { changesApi, type ChangeFields } from "../api/changes.ts"
import { activeAgents, agentsApi } from "../api/agents.ts"
import { tasksApi } from "../api/tasks.ts"
import { ApiError } from "../api/client.ts"
import { type ChangeDetail, type ChangeEvent, type Comment, type Effort, type MergeStrategy, type ProjectAgent } from "../api/types.ts"
import {
  agentAtWork, asksForReply, boardProgress, canAskStep, changeSteps, discarding, mergeOpen, nextStep, refresher, sessionRunning, statusLine, threadEntries, unfinished,
  type MergeChoice, type StepView, type ThreadOrder,
} from "../composables/changes.ts"
import { boardLocation, changeLocation } from "../router/routes.ts"
import { OTHER_TAB, useBoardStore } from "../stores/board.ts"
import { useMeStore } from "../stores/me.ts"
import { useUiStore } from "../stores/ui.ts"
import { language, t } from "../i18n/index.ts"
import { personName } from "../i18n/people.ts"
import { formatDate, formatDateTime } from "../i18n/format.ts"

// A change's page (spec web-client, "Change page" and "Requests on the
// change page"): its steps from Idea to Archived, the current one carrying a
// spinner while an agent works on the change ("Steps on the change page" and
// "Steps under way on the change page"), its open request and agent with
// their actions, the button for the next step, and one panel with three
// tabs: Thread (its idea, and its thread with its history), OpenSpec (the
// files of its last import) and Log (the output of its requests). Phases
// move with the steps agents take, and through the API; the page offers no
// phase menu. While a request is open the page reloads the change, its
// thread and the agents. An archived change's page is read-only, but may
// offer to reopen it.
const props = defineProps<{ projectId: number; changeRef: string }>()
const route = useRoute()
const router = useRouter()
const ui = useUiStore()
const board = useBoardStore()
const me = useMeStore()
const { profile } = storeToRefs(me)

const TASKS_MD = "tasks.md"

const change = ref<ChangeDetail | null>(null)
const comments = ref<Comment[]>([])
// The project's active agents with their states.
const agents = ref<ProjectAgent[]>([])
const missing = ref(false)
const loaded = ref(false)
const editingIdea = ref(false)
// Whether the page's dialogs are open: restarting exploring, archiving, and
// resetting.
const confirmingRestart = ref(false)
const archiving = ref(false)
const resetting = ref(false)
// How many times the change was reset from this page: an answer asked for
// before a reset would bring back what it deleted, so it is dropped.
const resets = ref(0)
// How many times the page saved the effort or restarted a step with it: an
// answer asked for before that is out of date, and is asked for again.
let effortSaves = 0
// An effort chosen on the slider that is not saved yet.
const chosenEffort = shallowRef<{ effort: Effort | null } | null>(null)
// The texts of the files shown so far, by path, and whether the file is
// shown as its source.
const fileTexts = ref(new Map<string, string>())
const source = ref(false)
// The merge dialog: whether it is open, and for which way to merge.
const mergeChoice = ref<MergeChoice>("merge")
const mergeDialog = ref(false)

watch(() => [props.projectId, props.changeRef] as const, load, { immediate: true })

// Shows the change the address names, with nothing left of the one before.
async function load([projectId, changeRef]: readonly [number, string]) {
  loaded.value = false
  missing.value = false
  change.value = null
  editingIdea.value = false
  // This takes the dialogs off the page, and then they can no longer say that
  // they closed (double-archive-dialog design.md, decision 1).
  confirmingRestart.value = false
  archiving.value = false
  resetting.value = false
  fileTexts.value = new Map()
  source.value = false
  mergeDialog.value = false
  chosenEffort.value = null
  // The board store has the columns that tell which cards are done.
  const ready = await ui.load(board.projectId === projectId ? Promise.resolve(true) : board.load(projectId, OTHER_TAB).then(() => true))
  if (!ready) return
  try {
    const [detail, thread, listed] = await Promise.all([
      changesApi.show(projectId, changeRef), changesApi.comments(projectId, changeRef), agentsApi.inProject(projectId),
    ])
    if (projectId !== props.projectId || changeRef !== props.changeRef) return
    change.value = detail
    comments.value = thread
    agents.value = activeAgents(listed)
  } catch (error) {
    if (error instanceof ApiError && error.status === 404) missing.value = true
    else ui.fail(error)
  }
  loaded.value = true
}

const isOpen = computed(() => change.value?.archived_at === null)
const progress = computed(() => boardProgress(board.columns, change.value?.cards ?? []))

// The board's tabs follow the phase, the waiting marker, the request and the agent.
function syncBoard(detail: ChangeDetail) {
  if (board.projectId !== props.projectId) return
  board.changes = board.changes.map((listed) => listed.id === detail.id
    ? { ...listed, phase: detail.phase, waiting_for_people: detail.waiting_for_people, request: detail.request, agent: detail.agent }
    : listed)
}

async function update(fields: ChangeFields): Promise<ChangeDetail> {
  const updated = await changesApi.update(props.projectId, change.value!.id, fields)
  change.value = updated
  syncBoard(updated)
  return updated
}

async function refresh(): Promise<void> {
  const before = resets.value
  const saves = effortSaves
  try {
    const detail = await changesApi.show(props.projectId, change.value!.id)
    if (resets.value !== before) return
    if (effortSaves !== saves) return refresh()
    change.value = detail
    syncBoard(detail)
  } catch (error) {
    ui.fail(error)
  }
}

// Requests and the agent (spec web-client, "Requests on the change page")

const agentsById = computed(() => new Map(agents.value.map((agent) => [agent.id, agent])))
const status = computed(() => (change.value ? statusLine(change.value, agentsById.value) : null))
const askable = computed(() => (change.value && canAskStep(change.value) ? nextStep(change.value) : null))
// In Done, with nothing more to ask an agent for as a step.
const specsArchived = computed(() => change.value?.phase === "done" && change.value.specs_archived)
const agentOn = computed(() => (change.value?.agent?.on ? change.value.agent.user : null))
// The agent's current context, shown beside the request and agent (spec
// web-client, "Context meter on the change page").
const context = computed(() => (change.value?.agent?.on ? change.value.agent.context : null))

// The agent whose worker runs the change's session now, for the workspace's
// note (spec web-client, "Note on a running session").
const sessionRunBy = computed(() => {
  const current = change.value
  return current?.agent && sessionRunning(current) ? current.agent.user.name : null
})

// Idea to Done, then Archived: the current one, those passed, and the
// spinner while an agent works on the change, by the changes screen's rule
// (more-verbose-working-status design.md, decisions 2 and 3).
const work = computed(() => (change.value ? agentAtWork(change.value, agentsById.value) : null))
const steps = computed(() => (change.value ? changeSteps(change.value, work.value) : []))

function stepLabel({ step, underWay }: StepView): string {
  if (underWay) return t(`changes.underWay.${underWay}`)
  return step === "archived" ? t("changePage.archivedStep") : phaseName(step)
}

const replyNote = computed(() => {
  const detail = change.value
  if (!detail || !asksForReply(detail)) return null
  return detail.agent ? t("changePage.replyNote", { name: detail.agent.user.name }) : t("changePage.replyNoteAny")
})

// The comment field's text goes with the request as its comment.
// The comment field's text, which the button for the next step sends along.
const draft = ref("")
const asking = ref(false)

async function askStep() {
  const next = askable.value
  if (!next || asking.value) return
  const label = t(`changePage.steps.${next.label}`)
  asking.value = true
  try {
    await changesApi.askStep(props.projectId, change.value!.id, next.kind, draft.value)
    draft.value = ""
    ui.toast(t("changePage.stepAsked", { step: label }))
    await reload()
  } catch (error) {
    ui.fail(error)
  } finally {
    asking.value = false
  }
}

// The change, its thread and the agents' states, as they are now.
async function reload(): Promise<void> {
  const current = change.value
  if (!current) return
  const before = resets.value
  const saves = effortSaves
  try {
    const [detail, thread, listed] = await Promise.all([
      changesApi.show(props.projectId, current.id), changesApi.comments(props.projectId, current.id), agentsApi.inProject(props.projectId),
    ])
    if (change.value?.id !== current.id || resets.value !== before) return
    if (effortSaves !== saves) return reload()
    change.value = detail
    comments.value = thread
    agents.value = activeAgents(listed)
    syncBoard(detail)
  } catch (error) {
    ui.fail(error)
  }
}

// While the change has an open request or an open merge, or its workspace is
// being discarded, so that their state, the agent's comments and the phase
// show up without reloading the page.
const autoRefresh = refresher(reload)
watch(() => Boolean(change.value && ((isOpen.value && change.value.request) || mergeOpen(change.value) || discarding(change.value))), (open) => autoRefresh.set(open), { immediate: true })
onBeforeUnmount(() => autoRefresh.set(false))

async function cancelRequest() {
  const request = change.value?.request
  if (!request) return
  try {
    await changesApi.cancelRequest(props.projectId, request.id)
    ui.toast(t("changePage.requestCancelled"))
    await reload()
  } catch (error) {
    ui.fail(error)
  }
}

async function release() {
  const agent = agentOn.value
  if (!agent) return
  try {
    const detail = await changesApi.releaseAgent(props.projectId, change.value!.id)
    change.value = detail
    syncBoard(detail)
    ui.toast(t("changePage.released", { name: agent.name }))
    await reload()
  } catch (error) {
    ui.fail(error)
  }
}

async function pickAgent(event: Event) {
  const select = event.target as HTMLSelectElement
  const agent = select.value ? Number(select.value) : null
  try {
    const updated = await update({ agent })
    ui.toast(updated.agent ? t("changePage.agentPicked", { name: updated.agent.user.name }) : t("changePage.anyAgentPicked"))
  } catch (error) {
    select.value = String(change.value?.agent?.user.id ?? "")
    ui.fail(error)
  }
}

// Effort (spec web-client, "Effort on the change page" and "Restart a step
// from the change page"; model-effort design.md, decision 6)

const shownEffort = computed(() => (chosenEffort.value ? chosenEffort.value.effort : change.value?.effort ?? null))
const effortNote = computed(() => (change.value ? effortDifference(change.value) : null))
let savingEffort = false
const restartingStep = ref(false)

// One update at a time, and then the latest choice, so that answers out of
// order cannot leave an older one. A failure puts the slider back to the
// saved effort.
async function chooseEffort(effort: Effort | null) {
  chosenEffort.value = { effort }
  if (savingEffort) return
  savingEffort = true
  try {
    while (chosenEffort.value && change.value) {
      const choice: { effort: Effort | null } = chosenEffort.value
      const { id } = change.value
      const before = resets.value
      const updated: ChangeDetail = await changesApi.update(props.projectId, id, { effort: choice.effort })
      // The page shows another change by now, or the change was reset.
      if (change.value?.id !== id) continue
      effortSaves++
      if (resets.value === before) {
        change.value = updated
        syncBoard(updated)
      } else {
        change.value = { ...change.value, effort: updated.effort }
      }
      if (chosenEffort.value === choice) chosenEffort.value = null
    }
  } catch (error) {
    chosenEffort.value = null
    ui.fail(error)
  } finally {
    savingEffort = false
  }
}

// The worker then stops the run and continues the same request.
async function restartStep() {
  const request = change.value?.request
  if (!request || restartingStep.value) return
  restartingStep.value = true
  try {
    const restarted = await changesApi.restartStep(props.projectId, request.id)
    effortSaves++
    ui.toast(t("changePage.effortRestarted", { effort: effortName(restarted.effort) }))
  } catch (error) {
    // A refusal says why, such as that the step ended meanwhile.
    const refusal = error instanceof ApiError && error.status === 422 ? error.fields.base?.[0] : undefined
    if (refusal) ui.toast(refusal, "error")
    else ui.fail(error)
  } finally {
    await reload()
    restartingStep.value = false
  }
}

// Idea, editable while the change is in Idea or Exploring. In Exploring,
// saving a changed idea restarts exploring, so the page asks first, naming
// the agent whose work stops while it has taken the request
// (restart-exploring-on-idea-edit design.md, decision 7).

const ideaDraft = ref("")
const ideaErrors = ref<string[]>([])
const savingIdea = ref(false)
const ideaEditable = computed(() => isOpen.value && (change.value?.phase === "idea" || change.value?.phase === "exploring"))
// The idea as the server stores it: no text is no idea.
const draftIdea = () => (ideaDraft.value.trim() ? ideaDraft.value : null)

const restartMessage = computed(() => {
  const request = change.value?.request
  return request?.state === "taken" && request.taken_by
    ? t("changePage.restartWorking", { name: request.taken_by.name })
    : t("changePage.restartMessage")
})

function editIdea() {
  ideaDraft.value = change.value?.idea ?? ""
  ideaErrors.value = []
  editingIdea.value = true
}

function saveIdea() {
  if (change.value?.phase === "exploring" && draftIdea() !== change.value.idea) {
    confirmingRestart.value = true
    return
  }
  return storeIdea()
}

async function storeIdea() {
  savingIdea.value = true
  ideaErrors.value = []
  try {
    await update({ idea: draftIdea() })
    editingIdea.value = false
  } catch (error) {
    if (error instanceof ApiError && error.status === 422) ideaErrors.value = Object.values(error.fields).flat()
    else ui.fail(error)
  } finally {
    savingIdea.value = false
  }
}

// Thread, in the order the member chose (spec web-client, "Thread order"
// and "Remembered thread order"). The comment field and the list are two
// keyed blocks that swap places, so that switching moves the field with its
// attached files instead of creating it again (change-spec-thread-order
// design.md, decision 4).

const THREAD_ORDERS: ThreadOrder[] = ["oldest", "newest"]
const entries = computed(() => threadEntries(comments.value, change.value?.history ?? [], ui.threadOrder))
const threadParts = computed(() => {
  if (!isOpen.value) return ["list"] as const
  return ui.threadOrder === "newest" ? (["form", "list"] as const) : (["list", "form"] as const)
})

// "Jump to newest", offered while the thread is oldest first: it scrolls the
// newest entry to the top of the window and focuses it, and leaves the
// comment field below it alone (spec web-client, "Jump to newest";
// change-spec-thread-order design.md, decision 5).
const NEWEST_ENTRY_ID = "change-thread-newest"
const isNewest = (index: number) => index === (ui.threadOrder === "newest" ? 0 : entries.value.length - 1)
const canJump = computed(() => ui.threadOrder === "oldest" && entries.value.length > 0)

function jumpToNewest() {
  const newest = document.getElementById(NEWEST_ENTRY_ID)
  if (!newest) return
  newest.scrollIntoView({ block: "start" })
  newest.focus({ preventScroll: true })
}

const EVENT_ICONS: Record<ChangeEvent["kind"], IconName> = {
  phase: "flag", import: "description", request: "robot", release: "logout", block: "close", restart: "undo", reopen: "restore_from_trash", merge: "link",
}

const eventKey = (at: number, event: ChangeEvent) => `event-${at}-${event.kind}-${event.phase}-${event.step}-${event.state}`

// A reply can end the wait for people.
async function postComment(body: string, files: File[]) {
  const comment = await changesApi.addComment(props.projectId, change.value!.id, body, files)
  comments.value = [...comments.value, comment]
  await refresh()
}

async function saveComment(comment: Comment, body: string) {
  try {
    const updated = await tasksApi.updateComment(comment.id, body)
    comments.value = comments.value.map((c) => (c.id === updated.id ? updated : c))
  } catch (error) {
    ui.fail(error)
    throw error
  }
}

async function removeComment(comment: Comment) {
  try {
    await tasksApi.deleteComment(comment.id)
    comments.value = comments.value.filter((c) => c.id !== comment.id)
    await refresh()
  } catch (error) {
    ui.fail(error)
  }
}

// Files: one tab per file of the last import, and tasks.md. A file is
// loaded when its tab is first shown.

const fileTabs = computed(() => {
  const detail = change.value
  if (!detail) return []
  return [...detail.files.map((file) => file.path), ...(detail.tasks_text === null ? [] : [TASKS_MD])]
})
const selectedFile = ref<string | null>(null)

watch(fileTabs, (paths) => {
  if (!selectedFile.value || !paths.includes(selectedFile.value)) selectedFile.value = paths[0] ?? null
}, { immediate: true })

watch(selectedFile, async (path) => {
  const detail = change.value
  if (!detail || !path || path === TASKS_MD || fileTexts.value.has(path)) return
  const before = resets.value
  try {
    const file = await changesApi.file(props.projectId, detail.id, path)
    if (resets.value !== before) return
    fileTexts.value = new Map(fileTexts.value).set(path, file.text)
  } catch (error) {
    ui.fail(error)
  }
})

const selectedText = computed(() => {
  const path = selectedFile.value
  if (!path) return null
  return path === TASKS_MD ? change.value?.tasks_text ?? null : fileTexts.value.get(path) ?? null
})

const fileTabId = (path: string) => `change-file-tab-${path.replace(/[^a-z0-9]+/gi, "-")}`

function onFileKey(event: KeyboardEvent) {
  const index = fileTabs.value.indexOf(selectedFile.value ?? "")
  const last = fileTabs.value.length - 1
  const target = ({ ArrowRight: index + 1, ArrowLeft: index - 1, Home: 0, End: last } as Record<string, number>)[event.key]
  if (target === undefined || index === -1) return
  event.preventDefault()
  const path = fileTabs.value[(target + fileTabs.value.length) % fileTabs.value.length]!
  selectedFile.value = path
  document.getElementById(fileTabId(path))?.focus()
}

// Tabs (add-change-run-log design.md, decision 7): the address names the
// tab other than Thread, and choosing one replaces the address. Hidden tabs
// keep their state, such as the comment draft and the selected file.

const PAGE_TABS = ["thread", "openspec", "log"] as const
type PageTab = (typeof PAGE_TABS)[number]

const tab = computed<PageTab>(() => {
  const asked = route.query.tab
  return PAGE_TABS.find((each) => each !== "thread" && each === asked) ?? "thread"
})

const pageTabId = (each: PageTab) => `change-tab-${each}`
const pagePanelId = (each: PageTab) => `change-panel-${each}`

function showTab(each: PageTab) {
  if (each === tab.value) return
  const query = { ...route.query }
  if (each === "thread") delete query.tab
  else query.tab = each
  void router.replace({ query })
}

function onTabKey(event: KeyboardEvent) {
  const index = PAGE_TABS.indexOf(tab.value)
  const last = PAGE_TABS.length - 1
  const target = ({ ArrowRight: index + 1, ArrowLeft: index - 1, Home: 0, End: last } as Record<string, number>)[event.key]
  if (target === undefined) return
  event.preventDefault()
  const next = PAGE_TABS[(target + PAGE_TABS.length) % PAGE_TABS.length]!
  showTab(next)
  document.getElementById(pageTabId(next))?.focus()
}

// While an agent works on a request, its output may grow.
const live = computed(() => change.value?.request?.state === "taken")

// Archive and reopen (spec web-client, "Changes screen after archiving" and
// "Reopen from the change page"; merge-conflict-agent-communications
// design.md, decision 8)

// The changes screen takes the page's place in the browser's history, so
// that going back does not lead to the page of the open change.
async function archive() {
  const current = change.value!
  if (board.projectId === props.projectId) await board.archiveChange(current.id)
  else await changesApi.archive(props.projectId, current.id)
  ui.toast(t("changes.archived", { name: current.name }))
  await router.replace({ name: "changes", params: { pid: props.projectId } })
}

const reopening = ref(false)

async function reopen() {
  const current = change.value!
  if (reopening.value) return
  reopening.value = true
  try {
    const reopened = board.projectId === props.projectId
      ? await board.reopenChange(current.id)
      : await changesApi.reopen(props.projectId, current.id)
    ui.toast(t("changePage.reopened", { name: reopened.name }))
    const address = changeLocation(props.projectId, reopened)
    // A change whose name is all digits keeps its address, by its id.
    if (router.resolve(address).params.change === props.changeRef) await load([props.projectId, props.changeRef])
    else await router.replace(address)
  } catch (error) {
    // A refusal says why: nothing is left to merge, or the name is taken.
    const refusal = error instanceof ApiError && error.status === 422 ? error.fields.base?.[0] : undefined
    if (refusal) ui.toast(refusal, "error")
    else ui.fail(error)
  } finally {
    reopening.value = false
  }
}

// Reset to idea (spec web-client, "Reset button on the change page" to
// "Change page after a reset"; full-restart-button design.md, decision 10)

const title = ref<HTMLElement>()
const resettable = computed(() => isOpen.value && change.value?.phase !== "idea")

// The page shows the change as it is then, with nothing left of the texts of
// before; the log starts anew by its key.
async function reset() {
  const current = change.value!
  const detail = await changesApi.reset(props.projectId, current.id)
  ui.toast(t("changePage.resetDone", { name: current.name }))
  if (change.value?.id === current.id) {
    resets.value++
    change.value = detail
    comments.value = []
    editingIdea.value = false
    ideaDraft.value = ""
    fileTexts.value = new Map()
    source.value = false
  }
  // The deleted cards leave the board, and its tabs follow the change.
  if (board.projectId === props.projectId) {
    void ui.load(board.load(props.projectId, board.change ? { kind: "change", name: board.change.name } : OTHER_TAB))
  }
}

// The button that opened the dialog is gone after a reset, so the focus goes
// to the change's name.
async function onResetClosed() {
  await nextTick()
  if (!resettable.value) title.value?.focus()
}

// Merging the change's branch (spec web-client, "Merge dialog" and "Merge a
// change"; merge-to-main-button design.md, decision 9): once its specs are
// archived, from the merge panel. Archiving the change comes last
// (merge-conflict-agent-communications design.md, decisions 2 and 8).

function openMergeDialog(choice: MergeChoice) {
  mergeChoice.value = choice
  mergeDialog.value = true
}

// The squash choice is saved once the merge is asked for, from either dialog:
// only a ticked box gives the strategy squash (change-final-step-buttons
// design.md, decision 5).
async function askMerge(fields: { target_branch: string; strategy: MergeStrategy }) {
  await changesApi.merge(props.projectId, change.value!.id, fields)
  ui.toast(t("changePage.mergeAsked", { target: fields.target_branch }))
  void saveSquash(fields.strategy === "squash")
  await reload()
}

async function saveSquash(squash: boolean) {
  if (me.profile?.squash_merges === squash) return
  try {
    await me.update({ squash_merges: squash })
  } catch (error) {
    ui.fail(error)
  }
}

// Asks the change's agent to resolve the conflicts of the latest merge, which
// continues after that, with a comment of its own: the comment field keeps its
// text (bug-with-conflicts-resolving design.md, decisions 2 and 6).
const resolving = ref(false)

async function resolveConflicts() {
  const merge = change.value?.merge
  if (!merge || resolving.value) return
  resolving.value = true
  try {
    await changesApi.resolveMerge(props.projectId, merge.id, resolveComment(merge))
    ui.toast(t("changePage.resolveAsked"))
    await reload()
  } catch (error) {
    ui.fail(error)
  } finally {
    resolving.value = false
  }
}

async function cancelMerge() {
  const merge = change.value?.merge
  if (!merge) return
  try {
    await changesApi.cancelMerge(props.projectId, merge.id)
    ui.toast(t("changePage.mergeCancelled"))
    await reload()
  } catch (error) {
    ui.fail(error)
  }
}
</script>

<template>
  <p v-if="loaded && missing" class="page notice" role="status">{{ t("changePage.missing", { name: changeRef }) }}</p>

  <article v-else-if="loaded && change" class="page page--full change-page">
    <header class="change-header panel">
      <div class="change-header__title">
        <p class="small">
          <RouterLink :to="{ name: 'changes', params: { pid: projectId } }" class="row"><AppIcon name="chevron_left" :size="18" />{{ t("changes.title") }}</RouterLink>
        </p>
        <h1 ref="title" class="break-word" tabindex="-1">{{ change.name }}</h1>
        <ol role="list" class="phase-steps" :aria-label="t('changePage.phases')">
          <li
            v-for="step in steps"
            :key="step.step"
            class="phase-steps__step"
            :class="{ 'phase-steps__step--passed': step.mark === 'passed', 'phase-steps__step--current': step.mark === 'current' }"
            :aria-current="step.mark === 'current' ? 'step' : undefined"
          >
            <AppIcon v-if="step.mark === 'passed'" name="check_circle" :size="14" />
            {{ stepLabel(step) }}
            <span v-if="step.mark === 'passed'" class="visually-hidden">({{ t("changePage.passed") }})</span>
            <span v-if="step.mark === 'current'" class="visually-hidden">({{ t("changePage.current") }})</span>
            <WorkingMarker v-if="step.working && work" :work="work" inverse />
          </li>
        </ol>
        <p class="small muted change-header__meta">
          <span>{{ t("changePage.progress", { done: progress.done, total: progress.total }) }}</span>
          <span>{{ t("changePage.baseBranch", { branch: change.base_branch }) }}</span>
          <span v-if="!isOpen">{{ t("changePage.effort", { effort: effortName(change.effort) }) }}</span>
          <RouterLink v-if="isOpen" :to="boardLocation(projectId, 'kanban', { kind: 'change', name: change.name })">{{ t("changePage.openBoard") }}</RouterLink>
        </p>
      </div>

      <div v-if="isOpen" class="change-header__actions">
        <span v-if="change.waiting_for_people" class="waiting-status"><WaitingMarker />{{ t("changes.waiting") }}</span>
        <button v-if="resettable" type="button" class="button button--text" @click="resetting = true">
          <AppIcon name="undo" :size="20" />{{ t("changePage.reset") }}
        </button>
        <button type="button" class="button button--text" @click="archiving = true">
          <AppIcon name="archive" :size="20" />{{ t("changes.archive") }}
        </button>
      </div>
      <div v-else class="change-header__actions">
        <p class="notice row change-header__archived">
          <AppIcon name="archive" :size="20" />{{ t("changePage.archivedNotice", { date: formatDate(language, change.archived_at!) }) }}
        </p>
        <button v-if="change.left_to_merge" type="button" class="button button--secondary" :disabled="reopening" @click="reopen">
          {{ t("changePage.reopen") }}
        </button>
      </div>
    </header>

    <section v-if="isOpen" class="change-request panel" aria-labelledby="change-request">
      <h2 id="change-request" class="visually-hidden">{{ t("changePage.request") }}</h2>
      <div class="change-request__status grow">
        <AppIcon name="robot" :size="20" />
        <p v-if="status" role="status">{{ statusText(status) }}</p>
        <!-- While no agent is on the change: who will take its next request. -->
        <p v-else class="change-request__pick">
          <label>
            <span class="visually-hidden">{{ t("changes.agent") }}</span>
            <select class="input" :value="String(change.agent?.user.id ?? '')" @change="pickAgent">
              <option value="">{{ t("changes.anyAgent") }}</option>
              <option v-for="candidate in agents" :key="candidate.id" :value="String(candidate.id)">{{ agentOption(candidate) }}</option>
            </select>
          </label>
          {{ t("changePage.willTakeIt") }}
        </p>
        <ContextMeter v-if="context" :reading="context" :blocked="Boolean(change.agent?.blocked_at)" class="change-request__context" />
        <p v-if="specsArchived" class="change-request__specs"><AppIcon name="check_circle" :size="18" />{{ t("changePage.specsArchived") }}</p>
      </div>
      <div class="change-request__actions">
        <template v-if="askable">
          <button type="button" class="button" :disabled="asking" @click="askStep">{{ t(`changePage.steps.${askable.label}`) }}</button>
          <span v-if="draft.trim()" class="small muted">{{ t("changePage.stepWithComment") }}</span>
        </template>
        <button v-if="change.request" type="button" class="button button--secondary" @click="cancelRequest">{{ t("changePage.cancelRequest") }}</button>
        <button v-if="agentOn" type="button" class="button button--secondary" @click="release">{{ t("changePage.release", { name: agentOn.name }) }}</button>
      </div>
      <div class="change-request__effort">
        <label for="change-effort" class="small change-request__effort-label">{{ t("changes.effort") }}</label>
        <EffortSlider id="change-effort" :effort="shownEffort" @choose="chooseEffort" />
        <div v-if="effortNote" class="change-request__effort-note">
          <p class="small muted" role="status">{{ t("changePage.effortNote", { step: effortName(effortNote.step), next: effortName(effortNote.next) }) }}</p>
          <template v-if="effortNote.restartable">
            <button
              type="button"
              class="button button--secondary"
              :disabled="restartingStep || chosenEffort !== null"
              aria-describedby="change-effort-restart"
              @click="restartStep"
            >
              {{ t("changePage.effortRestart") }}
            </button>
            <p id="change-effort-restart" class="small muted">{{ t("changePage.effortRestartNote") }}</p>
          </template>
        </div>
      </div>
    </section>

    <ChangeMerge
      v-if="change.merge || (isOpen && change.specs_archived && change.workspace)"
      :change="change"
      :resolving="resolving"
      :work="work"
      @merge="openMergeDialog"
      @cancel="cancelMerge"
      @resolve="resolveConflicts"
    />

    <ChangeWorkspace v-if="change.workspace" :workspace="change.workspace" :session="change.agent?.session_id" :running-by="sessionRunBy" />

    <div class="change-page__content panel">
      <div role="tablist" :aria-label="t('changePage.tabs.label')" class="change-page__tabs" @keydown="onTabKey">
        <button
          v-for="each in PAGE_TABS"
          :id="pageTabId(each)"
          :key="each"
          type="button"
          role="tab"
          class="change-page__tab"
          :aria-selected="tab === each ? 'true' : 'false'"
          :aria-controls="pagePanelId(each)"
          :tabindex="tab === each ? 0 : -1"
          @click="showTab(each)"
        >
          {{ t(`changePage.tabs.${each}`) }}
          <template v-if="each === 'log' && live">
            <span class="live-dot" aria-hidden="true"></span>
            <span class="visually-hidden">({{ t("changePage.tabs.live") }})</span>
          </template>
        </button>
      </div>

      <div v-show="tab === 'thread'" :id="pagePanelId('thread')" role="tabpanel" :aria-labelledby="pageTabId('thread')" class="change-page__panel">
        <section class="change-section" aria-labelledby="change-idea">
          <div class="row">
            <h2 id="change-idea" class="section-title grow">{{ t("changePage.idea") }}</h2>
            <button v-if="ideaEditable && !editingIdea" type="button" class="icon-button" :aria-label="t('changePage.editIdea')" @click="editIdea">
              <AppIcon name="edit" :size="20" />
            </button>
          </div>
          <form v-if="editingIdea" class="stack" @submit.prevent="saveIdea">
            <AppField :label="t('changePage.idea')" :hint="t('changes.ideaHint')" :errors="ideaErrors" hide-label>
              <template #default="{ control }">
                <AppTextarea v-model="ideaDraft" v-bind="control" />
              </template>
            </AppField>
            <div class="row">
              <button type="submit" class="button" :disabled="savingIdea">{{ t("common.save") }}</button>
              <button type="button" class="button button--text" @click="editingIdea = false">{{ t("common.cancel") }}</button>
            </div>
          </form>
          <MarkdownView v-else-if="change.idea" :source="change.idea" class="change-idea" />
          <p v-else class="muted small">{{ t("changePage.noIdea") }}</p>
        </section>

        <section class="change-section" aria-labelledby="change-thread">
          <div class="row row--wrap thread-heading">
            <h2 id="change-thread" class="section-title grow">
              {{ t("changePage.thread") }} <span v-if="comments.length" class="badge">{{ comments.length }}</span>
            </h2>
            <button v-if="canJump" type="button" class="button button--text thread-heading__jump" @click="jumpToNewest">
              <AppIcon name="expand_more" :size="18" />{{ t("changePage.jumpToNewest") }}
            </button>
            <div role="group" class="segmented" :aria-label="t('changePage.threadOrder')">
              <button
                v-for="each in THREAD_ORDERS"
                :key="each"
                type="button"
                :aria-pressed="ui.threadOrder === each ? 'true' : 'false'"
                @click="ui.setThreadOrder(each)"
              >
                {{ t(`changePage.${each}First`) }}
              </button>
            </div>
          </div>
          <template v-for="part in threadParts" :key="part">
            <CommentForm v-if="part === 'form'" v-model:body="draft" :post="postComment" :note="replyNote" />
            <ol v-else-if="entries.length" role="list" class="thread">
              <template v-for="(entry, index) in entries" :key="entry.kind === 'comment' ? `comment-${entry.comment.id}` : eventKey(entry.at, entry.event)">
                <CommentItem
                  v-if="entry.kind === 'comment'"
                  :id="isNewest(index) ? NEWEST_ENTRY_ID : undefined"
                  :tabindex="isNewest(index) ? -1 : undefined"
                  :comment="entry.comment"
                  :editable="isOpen && entry.comment.author.id === profile?.id"
                  :save="(body: string) => saveComment(entry.comment, body)"
                  :remove="() => removeComment(entry.comment)"
                />
                <li v-else :id="isNewest(index) ? NEWEST_ENTRY_ID : undefined" :tabindex="isNewest(index) ? -1 : undefined" class="thread-event">
                  <AppIcon :name="EVENT_ICONS[entry.event.kind]" :size="16" />
                  <span>
                    {{ historyText(entry.event) }}
                    <time :datetime="entry.event.created_at" class="thread-event__time">· {{ formatDateTime(language, entry.event.created_at) }}</time>
                  </span>
                </li>
              </template>
            </ol>
            <p v-else class="muted small">{{ t("changePage.noComments") }}</p>
          </template>
        </section>
      </div>

      <div v-show="tab === 'openspec'" :id="pagePanelId('openspec')" role="tabpanel" :aria-labelledby="pageTabId('openspec')" class="change-page__panel">
        <section class="change-files" aria-labelledby="change-files">
          <h2 id="change-files" class="section-title">{{ t("changePage.files") }}</h2>
          <template v-if="fileTabs.length">
            <div class="row row--wrap change-files__bar">
              <div role="tablist" :aria-label="t('changePage.files')" class="change-files__tabs grow" @keydown="onFileKey">
                <button
                  v-for="path in fileTabs"
                  :id="fileTabId(path)"
                  :key="path"
                  type="button"
                  role="tab"
                  class="change-files__tab"
                  :aria-selected="selectedFile === path ? 'true' : 'false'"
                  aria-controls="change-file-panel"
                  :tabindex="selectedFile === path ? 0 : -1"
                  @click="selectedFile = path"
                >
                  {{ path }}
                </button>
              </div>
              <button type="button" class="button button--text change-files__source" :aria-pressed="source ? 'true' : 'false'" @click="source = !source">
                <AppIcon name="code" :size="18" />{{ t("changePage.source") }}
              </button>
            </div>
            <div
              id="change-file-panel"
              role="tabpanel"
              class="change-file"
              :aria-labelledby="selectedFile ? fileTabId(selectedFile) : undefined"
              tabindex="0"
            >
              <template v-if="selectedText !== null">
                <pre v-if="source" class="change-file__source">{{ selectedText }}</pre>
                <MarkdownView v-else :source="selectedText" />
              </template>
              <p v-else class="muted small">{{ t("common.loading") }}</p>
            </div>
            <p v-if="change.imported_by && change.imported_at" class="small muted">
              {{ t("changePage.imported", { name: personName(change.imported_by), date: formatDateTime(language, change.imported_at) }) }}
            </p>
          </template>
          <p v-else class="muted small">{{ t("changePage.noFiles") }}</p>
        </section>
      </div>

      <div v-show="tab === 'log'" :id="pagePanelId('log')" role="tabpanel" :aria-labelledby="pageTabId('log')" class="change-page__panel">
        <ChangeLog :key="resets" :project-id="projectId" :change="change" :shown="tab === 'log'" />
      </div>
    </div>

    <MergeDialog v-model:open="mergeDialog" :change="change" :choice="mergeChoice" :on-confirm="askMerge" />
    <ArchiveChangeDialog v-model:open="archiving" :change="change" :unfinished="unfinished(progress)" :on-confirm="archive" />
    <ResetChangeDialog v-model:open="resetting" :change="change" :on-confirm="reset" @closed="onResetClosed" />
    <ConfirmDialog
      v-model:open="confirmingRestart"
      :title="t('changePage.restartTitle')"
      :message="restartMessage"
      :confirm-label="t('changePage.restartConfirm')"
      :on-confirm="storeIdea"
    />
  </article>
</template>

<style scoped>
.change-page {
  grid-template-columns: minmax(0, 1fr);
  align-items: start;
  gap: var(--space-4);
  max-inline-size: 1240px;
}

.change-header,
.change-request { grid-column: 1 / -1; }

.change-request {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--space-2) var(--space-4);
  padding: var(--space-3) var(--space-5);
}

.change-request__status { display: flex; flex-wrap: wrap; align-items: center; gap: var(--space-2); min-inline-size: 12rem; }
/* The context meter keeps its own line on narrow screens rather than squeezing the status. */
.change-request__context { margin-inline-start: var(--space-2); }
.change-request__actions { display: flex; flex-wrap: wrap; align-items: center; gap: var(--space-2) var(--space-3); }
.change-request__pick { display: flex; flex-wrap: wrap; align-items: center; gap: var(--space-2); }
.change-request__specs { display: flex; align-items: center; gap: var(--space-1); margin: 0; }
/* On a line of its own below the status and the actions, with the note under the slider. */
.change-request__effort { display: flex; flex: 1 1 100%; flex-wrap: wrap; align-items: center; gap: var(--space-1) var(--space-3); min-inline-size: 0; }
.change-request__effort-label { font-weight: 500; }
.change-request__effort-note { display: flex; flex: 1 1 100%; flex-wrap: wrap; align-items: center; gap: var(--space-2) var(--space-3); }
.change-request__effort-note [role="status"] { flex: 1 1 100%; }
.change-request__pick select { inline-size: auto; max-inline-size: 20rem; }

.change-header {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
  gap: var(--space-4) var(--space-5);
  padding: var(--space-5);
}

.change-header__title { display: grid; flex: 1 1 20rem; gap: var(--space-3); min-inline-size: 0; }
.change-header__meta { display: flex; flex-wrap: wrap; gap: var(--space-1) var(--space-3); }

.change-header__actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: flex-end;
  gap: var(--space-2) var(--space-3);
}

.change-header__archived { flex: 1 1 20rem; }

.waiting-status {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 2px var(--space-2);
  border-radius: 999px;
  background: var(--tone-3-bg);
  color: var(--tone-3-text);
  font-size: var(--text-xs);
  font-weight: 500;
  white-space: nowrap;
}

/* The phases in order; passed ones carry a check, the current one is filled. */
.phase-steps { display: flex; flex-wrap: wrap; gap: 6px; }

.phase-steps__step {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 2px var(--space-3);
  border: 1px solid var(--color-border);
  border-radius: 999px;
  color: var(--color-muted);
  font-size: var(--text-xs);
}

.phase-steps__step--passed { border-color: transparent; background: var(--color-main-lighter); color: var(--color-main-darker); }
.phase-steps__step--current { border-color: transparent; background: var(--color-primary); color: #fff; font-weight: 500; }

/* One panel the width of the page, with its tabs along its top. */
.change-page__content { display: grid; gap: var(--space-5); min-inline-size: 0; padding: var(--space-2) var(--space-5) var(--space-5); }

.change-page__tabs {
  display: flex;
  gap: var(--space-1);
  min-inline-size: 0;
  border-block-end: 1px solid var(--color-border);
  overflow-x: auto;
  scrollbar-width: none;

  &::-webkit-scrollbar { display: none; }
}

.change-page__tab {
  display: inline-flex;
  flex: none;
  align-items: center;
  gap: var(--space-2);
  min-block-size: var(--target-size);
  margin-block-end: -1px;
  padding: var(--space-1) var(--space-3);
  border: none;
  border-block-end: 2px solid transparent;
  border-radius: var(--radius) var(--radius) 0 0;
  background: none;
  color: var(--color-muted);
  font: inherit;
  font-size: var(--text-sm);
  font-weight: 500;
  cursor: pointer;

  &:hover { background: var(--color-main-tint); color: var(--color-text); }
  &[aria-selected="true"] { border-block-end-color: var(--color-primary); color: var(--color-text); }
}

/* Next to the Log tab's name while an agent works on a request. */
.live-dot {
  inline-size: 8px;
  block-size: 8px;
  border-radius: 50%;
  background: var(--color-success);
}

.change-page__panel { display: grid; gap: var(--space-6); min-inline-size: 0; }
.change-files { display: grid; gap: var(--space-3); min-inline-size: 0; }

@media (max-width: 600px) {
  .change-header { padding: var(--space-4); }
  .change-page__content { padding: var(--space-2) var(--space-4) var(--space-4); }
}

.change-section { display: grid; gap: var(--space-3); }

.change-idea {
  padding: var(--space-3) var(--space-4);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-card);
  background: var(--color-surface-raised);
}

.thread { display: grid; gap: var(--space-4); }
.thread-heading { gap: var(--space-2) var(--space-3); }
.thread-heading__jump { --target-size: 32px; padding-inline: var(--space-2); }

.thread-event {
  display: flex;
  align-items: baseline;
  gap: var(--space-2);
  padding-inline-start: var(--space-2);
  color: var(--color-muted);
  font-size: var(--text-sm);

  .icon { align-self: center; }
}

.thread-event__time { white-space: nowrap; }

.change-files__bar { align-items: flex-end; }
.change-files__tabs { display: flex; flex-wrap: wrap; gap: var(--space-1); min-inline-size: 0; }

.change-files__tab {
  min-block-size: 32px;
  padding: var(--space-1) var(--space-2);
  border: 1px solid transparent;
  border-radius: var(--radius-sm);
  background: none;
  color: var(--color-muted);
  font-family: var(--font-mono);
  font-size: var(--text-xs);
  overflow-wrap: anywhere;
  text-align: start;

  &:hover { color: var(--color-text); background: var(--color-main-tint); }
  &[aria-selected="true"] { background: var(--color-main-lighter); color: var(--color-main-darker); font-weight: 500; }
}

.change-files__source { --target-size: 32px; padding-inline: var(--space-2); }
.change-files__source[aria-pressed="true"] { background: var(--color-main-lighter); color: var(--color-main-darker); }

.change-file {
  min-inline-size: 0;
  padding: var(--space-3) var(--space-4);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-card);
  background: var(--color-surface-raised);
  overflow-wrap: anywhere;
}

.change-file__source {
  margin: 0;
  font-size: var(--text-xs);
  white-space: pre-wrap;
  overflow-wrap: anywhere;
}

.notice { padding: var(--space-2) var(--space-3); border-radius: var(--radius); background: var(--color-main-lighter); color: var(--color-main-darker); }
</style>
