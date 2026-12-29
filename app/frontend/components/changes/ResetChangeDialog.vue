<script setup lang="ts">
import { computed, ref } from "vue"
import AppDialog from "../ui/AppDialog.vue"
import type { ChangeDetail } from "../../api/types.ts"
import { useUiStore } from "../../stores/ui.ts"
import { t, tc } from "../../i18n/index.ts"

// Confirms resetting a change to its idea (spec web-client, "Confirm a
// reset"; full-restart-button design.md, decision 10): what stays, and what
// is deleted for good, with the number of cards, the branch of its workspace
// and the agent whose work stops.
const props = defineProps<{ change: ChangeDetail; onConfirm: () => Promise<unknown> }>()
const open = defineModel<boolean>("open", { required: true })
const emit = defineEmits<{ closed: [] }>()
const ui = useUiStore()
const busy = ref(false)

const working = computed(() => (props.change.request?.state === "taken" ? props.change.request.taken_by : null))

// The dialog stays open when the reset fails.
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
  <AppDialog v-model:open="open" :title="t('changePage.resetTitle', { name: change.name })" @closed="emit('closed')">
    <div class="stack">
      <p>{{ t("changePage.resetKeeps") }}</p>
      <div>
        <p>{{ t("changePage.resetDeletes") }}</p>
        <ul class="reset-losses">
          <li>{{ t("changePage.resetTexts") }}</li>
          <li v-if="change.cards.length">{{ tc("changePage.resetCards", change.cards.length) }}</li>
          <li v-if="change.workspace">{{ t("changePage.resetBranch", { branch: change.workspace.branch, runner: change.workspace.runner.name }) }}</li>
        </ul>
      </div>
      <p v-if="working">{{ t("changePage.resetWorking", { name: working.name }) }}</p>
      <p><strong>{{ t("changePage.resetFinal") }}</strong></p>
    </div>
    <template #actions>
      <button type="button" class="button button--text" @click="open = false">{{ t("common.cancel") }}</button>
      <button type="button" class="button button--danger" :disabled="busy" @click="confirm">{{ t("changePage.reset") }}</button>
    </template>
  </AppDialog>
</template>

<style scoped>
.reset-losses {
  margin-block-start: var(--space-1);
  padding-inline-start: var(--space-5);
  list-style: disc;
  overflow-wrap: anywhere;
}
</style>
