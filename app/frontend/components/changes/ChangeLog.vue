<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, reactive, ref, watch } from "vue"
import AppIcon from "../ui/AppIcon.vue"
import { changesApi } from "../../api/changes.ts"
import type { ChangeDetail, Id, OutputLine, RequestWithOutput } from "../../api/types.ts"
import { atEnd, LOG_POLL_MS, logPolling } from "../../composables/changeLog.ts"
import { refresher } from "../../composables/changes.ts"
import { useUiStore } from "../../stores/ui.ts"
import { language, t } from "../../i18n/index.ts"
import { formatDateTime } from "../../i18n/format.ts"
import { personName } from "../../i18n/people.ts"

// The Log tab of the change page (spec web-client, "Log tab"; spec
// run-logs; add-change-run-log design.md, decision 7): the change's requests
// that have output, newest first, each with the lines its worker printed,
// shown as text exactly as printed. The newest request is open, and the
// others load their lines when first opened. While a run may still print,
// the tab asks for new lines every 2 seconds, and an output whose reader is
// at its end follows them.
const props = defineProps<{ projectId: number; change: ChangeDetail; shown: boolean }>()
const ui = useUiStore()

interface Output {
  lines: OutputLine[]
  cut: boolean
  loading: boolean
}

const requests = ref<RequestWithOutput[]>([])
const loaded = ref(false)
const outputs = reactive(new Map<Id, Output>())
const open = reactive(new Set<Id>())
// Requests whose output got lines below where their reader is.
const behind = reactive(new Set<Id>())
const boxes = new Map<Id, HTMLElement>()

const newest = computed(() => requests.value[0] ?? null)
const taken = computed(() => props.change.request?.state === "taken")

function setBox(id: Id, element: unknown) {
  if (element instanceof HTMLElement) boxes.set(id, element)
  else boxes.delete(id)
}

function outputOf(id: Id): Output {
  if (!outputs.has(id)) outputs.set(id, { lines: [], cut: false, loading: false })
  return outputs.get(id)!
}

// The list of requests with output; a request newer than those known is
// opened, as the newest always is.
async function loadList() {
  const known = new Set(requests.value.map((request) => request.id))
  const listed = await changesApi.requestsWithOutput(props.projectId, props.change.id)
  const first = listed[0]
  if (first && (!loaded.value || !known.has(first.id))) open.add(first.id)
  requests.value = listed
  loaded.value = true
}

// The lines after those shown, page by page, added at the end. An output
// whose box was at its end follows them; one read further up stays where it
// is, and offers a way back to the end.
async function loadLines(id: Id) {
  const output = outputOf(id)
  if (output.loading) return
  output.loading = true
  try {
    let more = true
    while (more) {
      const page = await changesApi.output(props.projectId, props.change.id, id, output.lines.at(-1)?.id ?? null)
      const box = boxes.get(id)
      const following = !box || atEnd(box)
      output.lines.push(...page.lines)
      output.cut = page.cut
      more = page.more
      if (!page.lines.length) continue
      await nextTick()
      if (following) {
        if (box) box.scrollTop = box.scrollHeight
        behind.delete(id)
      } else {
        behind.add(id)
      }
    }
  } finally {
    output.loading = false
  }
}

function onScroll(id: Id) {
  const box = boxes.get(id)
  if (box && atEnd(box)) behind.delete(id)
}

function jumpToEnd(id: Id) {
  const box = boxes.get(id)
  if (!box) return
  box.scrollTop = box.scrollHeight
  behind.delete(id)
  box.focus()
}

// The open requests whose lines are not all shown yet.
async function loadOpenLines() {
  const pending = requests.value.filter((request) => open.has(request.id) && (outputs.get(request.id)?.lines.length ?? 0) < request.output.lines_count)
  await Promise.all(pending.map((request) => loadLines(request.id)))
}

async function toggle(request: RequestWithOutput) {
  if (open.has(request.id)) {
    open.delete(request.id)
    return
  }
  open.add(request.id)
  try {
    await loadOpenLines()
  } catch (error) {
    ui.fail(error)
  }
}

// Polling, while the tab is shown and a run may still print.

let busy = false
async function poll() {
  if (busy) return
  busy = true
  try {
    await loadList()
    await loadOpenLines()
  } catch {
    // The next turn tries again.
  } finally {
    busy = false
    updatePolling()
  }
}

const poller = refresher(poll, LOG_POLL_MS)

function updatePolling() {
  poller.set(logPolling(props.shown, taken.value, newest.value?.output.last_at ?? null, Date.now()))
}

watch(() => props.shown, async (shown) => {
  if (shown && !loaded.value) {
    try {
      await loadList()
      await loadOpenLines()
    } catch (error) {
      ui.fail(error)
    }
  }
  updatePolling()
}, { immediate: true })

// A request taken, finished or handed on: the list changes too.
watch(() => [props.change.request?.id, props.change.request?.state], () => {
  if (props.shown && loaded.value) void poll()
  else updatePolling()
})

onBeforeUnmount(() => poller.set(false))

// Texts

const stepName = (request: RequestWithOutput) => t(`changeLog.steps.${request.kind}`)

function details(request: RequestWithOutput): string {
  const parts = request.taken_by ? [personName(request.taken_by)] : []
  if (request.taken_at) parts.push(t("changeLog.started", { time: formatDateTime(language.value, request.taken_at) }))
  if (request.finished_at) parts.push(t("changeLog.finished", { time: formatDateTime(language.value, request.finished_at) }))
  parts.push(t(`changeLog.states.${request.state}`))
  return parts.join(" · ")
}

const outputId = (id: Id) => `change-log-output-${id}`
</script>

<template>
  <section class="change-log" aria-labelledby="change-log-title">
    <h2 id="change-log-title" class="visually-hidden">{{ t("changePage.tabs.log") }}</h2>
    <p v-if="!loaded" class="muted small">{{ t("common.loading") }}</p>
    <p v-else-if="!requests.length" class="muted small">{{ t("changeLog.empty") }}</p>
    <ol v-else role="list" class="change-log__requests">
      <li v-for="request in requests" :key="request.id" class="change-log__request">
        <h3 class="change-log__title">
          <button
            type="button"
            class="change-log__toggle"
            :aria-expanded="open.has(request.id) ? 'true' : 'false'"
            :aria-controls="outputId(request.id)"
            @click="toggle(request)"
          >
            <AppIcon :name="open.has(request.id) ? 'expand_more' : 'chevron_right'" :size="20" />
            {{ stepName(request) }}
          </button>
        </h3>
        <p class="small muted change-log__details">{{ details(request) }}</p>
        <div v-show="open.has(request.id)" :id="outputId(request.id)" class="change-log__body">
          <div class="change-log__box">
            <!-- Text nodes only: what the worker printed is never markup. -->
            <pre
              :ref="(element) => setBox(request.id, element)"
              class="change-log__output"
              tabindex="0"
              :aria-label="t('changeLog.output', { step: stepName(request) })"
              @scroll.passive="onScroll(request.id)"
            ><template v-for="line in outputs.get(request.id)?.lines ?? []" :key="line.id">{{ line.text + "\n" }}</template></pre>
            <button v-if="behind.has(request.id)" type="button" class="button button--secondary change-log__jump" @click="jumpToEnd(request.id)">
              <AppIcon name="expand_more" :size="18" />{{ t("changeLog.jumpToEnd") }}
            </button>
          </div>
          <p v-if="outputs.get(request.id)?.cut ?? request.output.cut" class="small change-log__cut">{{ t("changeLog.cut") }}</p>
        </div>
      </li>
    </ol>
  </section>
</template>

<style scoped>
.change-log { display: grid; gap: var(--space-3); min-inline-size: 0; }
.change-log__requests { display: grid; gap: var(--space-4); }
.change-log__request { display: grid; gap: var(--space-1); min-inline-size: 0; }
.change-log__title { margin: 0; font-size: var(--text-base); }

.change-log__toggle {
  display: inline-flex;
  align-items: center;
  gap: var(--space-1);
  min-block-size: var(--target-size);
  padding: 0 var(--space-2) 0 0;
  border: none;
  background: none;
  color: var(--color-text);
  font: inherit;
  font-weight: 600;
  cursor: pointer;

  &:hover { color: var(--color-main-darker); }
}

.change-log__details { padding-inline-start: 24px; }
.change-log__body { display: grid; gap: var(--space-2); min-inline-size: 0; margin-block-start: var(--space-1); }
.change-log__box { position: relative; min-inline-size: 0; }

/* A fixed height, so that following the end has a clear meaning. */
.change-log__output {
  block-size: 70vh;
  min-block-size: 12rem;
  margin: 0;
  padding: var(--space-3) var(--space-4);
  overflow: auto;
  border: 1px solid var(--color-border);
  border-radius: var(--radius-card);
  background: var(--color-surface-raised);
  font-size: var(--text-xs);
  line-height: 1.5;
  white-space: pre-wrap;
  overflow-wrap: anywhere;
}

.change-log__jump {
  position: absolute;
  inset-block-end: var(--space-3);
  inset-inline-end: var(--space-5);
}

.change-log__cut { padding: var(--space-2) var(--space-3); border-radius: var(--radius); background: var(--color-main-lighter); color: var(--color-main-darker); }
</style>
