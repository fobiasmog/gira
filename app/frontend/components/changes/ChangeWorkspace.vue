<script setup lang="ts">
import { computed, ref } from "vue"
import CopyField from "../ui/CopyField.vue"
import type { Workspace } from "../../api/types.ts"
import { useUiStore } from "../../stores/ui.ts"
import { language, t } from "../../i18n/index.ts"
import { formatDateTime } from "../../i18n/format.ts"

// The workspace of a change (spec web-client, "Workspace on the change
// page"): the runner whose machine holds it, its path to copy, its branch,
// its state and its latest checkpoint. Below them, while the change's agent
// has a session, the command that resumes it, to copy, with a note while
// runningBy's worker runs it (spec web-client, "Session on the change page"
// and "Note on a running session"; show-session-id design.md, decisions 2,
// 3 and 5). While it is being discarded after a reset, it says that its
// runner still has to remove it instead of its state, checkpoint and session
// (spec web-client, "Workspace being discarded on the change page").
const props = defineProps<{ workspace: Workspace; session?: string | null; runningBy?: string | null }>()
const ui = useUiStore()

const state = computed(() => t(`changePage.workspaceStates.${props.workspace.state}`))
const checkpoint = computed(() => {
  const latest = props.workspace.checkpoint
  if (!latest) return t("changePage.noCheckpoint")
  return t(latest.uncommitted ? "changePage.checkpointUncommitted" : "changePage.checkpointClean", {
    commit: latest.head_commit.slice(0, 7), date: formatDateTime(language.value, latest.at),
  })
})

const command = computed(() => (props.session ? `claude --resume ${props.session}` : null))
const commandText = ref<HTMLElement>()

// As CopyField does: when the clipboard is refused, the command is selected
// for the person to copy.
async function copyCommand() {
  if (!command.value) return
  try {
    await navigator.clipboard.writeText(command.value)
    ui.toast(t("common.copied"))
  } catch {
    selectCommand()
    ui.toast(t("common.copyFailed"), "error")
  }
}

function selectCommand() {
  const selection = window.getSelection()
  if (!commandText.value || !selection) return
  const range = document.createRange()
  range.selectNodeContents(commandText.value)
  selection.removeAllRanges()
  selection.addRange(range)
}
</script>

<template>
  <section class="change-workspace panel" aria-labelledby="change-workspace">
    <h2 id="change-workspace" class="change-workspace__title">{{ t("changePage.workspace", { runner: workspace.runner.name }) }}</h2>
    <p v-if="workspace.state === 'discarding'" class="small" role="status">
      {{ t("changePage.workspaceDiscarding", { runner: workspace.runner.name, branch: workspace.branch }) }}
    </p>
    <p v-else class="small change-workspace__facts">
      <span>{{ t("changePage.workspaceBranch", { branch: workspace.branch }) }}</span>
      <span class="change-workspace__state" :class="`change-workspace__state--${workspace.state}`">{{ state }}</span>
      <span>{{ checkpoint }}</span>
    </p>
    <p v-if="command && workspace.state !== 'discarding'" class="small change-workspace__session">
      <span>{{ t("changePage.sessionId") }}</span>
      <code ref="commandText" class="change-workspace__command">{{ command }}</code>
      <button type="button" class="button button--text" @click="copyCommand">{{ t("changePage.copyCommand") }}</button>
      <span v-if="runningBy" class="muted">{{ t("changePage.sessionRunning", { name: runningBy }) }}</span>
    </p>
    <CopyField :label="t('changePage.workspacePath')" :value="workspace.path" :copy-label="t('changePage.copyPath')" />
  </section>
</template>

<style scoped>
.change-workspace {
  grid-column: 1 / -1;
  display: grid;
  gap: var(--space-2);
  padding: var(--space-3) var(--space-5);
}

.change-workspace__title { font-size: var(--text-md, 1rem); }
.change-workspace__facts { display: flex; flex-wrap: wrap; gap: var(--space-1) var(--space-3); }
.change-workspace__state { font-weight: 500; }
.change-workspace__state--kept { color: var(--tone-3-text); }

.change-workspace__session { display: flex; flex-wrap: wrap; align-items: center; gap: var(--space-1) var(--space-3); }
.change-workspace__command {
  padding: 0.1em 0.3em;
  border-radius: var(--radius-sm);
  background: var(--color-main-lighter);
  font-family: var(--font-mono);
  overflow-wrap: anywhere;
}
</style>
