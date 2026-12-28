<script setup lang="ts">
import { ref } from "vue"
import AppDialog from "../ui/AppDialog.vue"
import type { ChangeDetail } from "../../api/types.ts"
import { useUiStore } from "../../stores/ui.ts"
import { t, tc } from "../../i18n/index.ts"

// Confirms archiving a change in Goalner only (spec web-client, "Archiving a
// change"). It warns when root tasks are not in the done column, saying how
// many and what happens to them, and when the branch has work that is not
// merged; and until the specs are archived, it says that no agent is asked, so
// that the OpenSpec change is not archived. Archiving stays possible either
// way.
const props = defineProps<{ change: ChangeDetail | null; unfinished: number; onConfirm: () => Promise<unknown> }>()
const open = defineModel<boolean>("open", { required: true })
const ui = useUiStore()
const busy = ref(false)

// The dialog stays open when archiving fails.
async function confirm() {
  busy.value = true
  try {
    await props.onConfirm()
    open.value = false
  } catch (error) {
    ui.fail(error)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <AppDialog v-model:open="open" :title="t('changes.archiveTitle', { name: change?.name ?? '' })">
    <div class="stack">
      <div v-if="change?.left_to_merge" class="archive-warning" role="note">
        <p><strong>{{ t("changes.notMerged", { branch: change.workspace?.branch ?? "" }) }}</strong></p>
        <p>{{ t("changes.notMergedNote", { runner: change.workspace?.runner.name ?? "" }) }}</p>
      </div>
      <div v-if="unfinished > 0" class="archive-warning" role="note">
        <p><strong>{{ tc("changes.unfinished", unfinished) }}</strong></p>
        <p>{{ t("changes.unfinishedNote") }}</p>
      </div>
      <p>{{ t("changes.archiveConfirm", { name: change?.name ?? "" }) }}</p>
      <p v-if="!change?.specs_archived">{{ t("changes.archiveOnlyHere") }}</p>
    </div>
    <template #actions>
      <button type="button" class="button button--text" @click="open = false">{{ t("common.cancel") }}</button>
      <button type="button" class="button" :disabled="busy" @click="confirm">{{ t("changes.archive") }}</button>
    </template>
  </AppDialog>
</template>

<style scoped>
.archive-warning {
  display: grid;
  gap: var(--space-1);
  padding: var(--space-3);
  border-radius: var(--radius);
  background: var(--tone-3-bg);
  color: var(--tone-3-text);
}

.archive-warning p { margin: 0; }
</style>
