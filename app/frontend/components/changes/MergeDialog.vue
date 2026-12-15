<script setup lang="ts">
import { computed, ref, watch } from "vue"
import AppDialog from "../ui/AppDialog.vue"
import AppField from "../ui/AppField.vue"
import { ApiError } from "../../api/client.ts"
import type { Change, FieldErrors, MergeStrategy } from "../../api/types.ts"
import { mergeStrategy, type MergeChoice } from "../../composables/changes.ts"
import { useMeStore } from "../../stores/me.ts"
import { useUiStore } from "../../stores/ui.ts"
import { t } from "../../i18n/index.ts"

// Asks into which branch to merge a change's branch, and whether to squash it
// (spec web-client, "Merge dialog" and "Squash checkbox"), and says what will
// happen. For an open change, an agent archives it first. The squash checkbox
// starts as the member last chose, and a rebase has none. Refusals are shown
// here, and the dialog stays open.
const props = defineProps<{
  change: Change
  choice: MergeChoice
  // Whether the comment field holds text, which goes with the archive request.
  withComment: boolean
  onConfirm: (merge: { target_branch: string; strategy: MergeStrategy }) => Promise<unknown>
}>()
const open = defineModel<boolean>("open", { required: true })

const me = useMeStore()
const ui = useUiStore()
const target = ref("")
const squash = ref(true)
const errors = ref<FieldErrors>({})
const busy = ref(false)

const archiving = computed(() => props.change.archived_at === null)
const label = computed(() => t(`changePage.${archiving.value ? "archiveAnd" : "mergeOnly"}.${props.choice}`))
// Those that belong to no field of the dialog.
const otherErrors = computed(() => Object.entries(errors.value).filter(([field]) => field !== "target_branch").flatMap(([, messages]) => messages ?? []))

watch(open, (value) => {
  if (!value) return
  target.value = props.change.base_branch
  squash.value = me.profile?.squash_merges ?? true
  errors.value = {}
}, { immediate: true })

async function submit() {
  if (busy.value) return
  busy.value = true
  errors.value = {}
  try {
    await props.onConfirm({ target_branch: target.value.trim(), strategy: mergeStrategy(props.choice, squash.value) })
    open.value = false
  } catch (error) {
    if (error instanceof ApiError && error.status === 422) errors.value = error.fields
    else ui.fail(error)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <AppDialog v-model:open="open" :title="t('changePage.mergeDialogTitle', { choice: label, name: change.name })">
    <form id="merge-change" class="stack" novalidate @submit.prevent="submit">
      <div class="merge-steps">
        <p v-if="archiving">{{ t("changePage.mergeSteps.archiveFirst") }}</p>
        <p>{{ t(`changePage.mergeSteps.${choice}`, { branch: change.workspace?.branch ?? "" }) }}</p>
        <p>{{ t("changePage.mergeSteps.where", { runner: change.workspace?.runner.name ?? "" }) }}</p>
        <p v-if="archiving && withComment">{{ t("changePage.mergeSteps.comment") }}</p>
      </div>
      <AppField :label="t('changePage.mergeTarget')" :hint="t('changePage.mergeTargetHint')" :errors="errors.target_branch">
        <template #default="{ control }">
          <input v-model="target" v-bind="control" class="input" maxlength="255" required autocomplete="off" autocapitalize="none" spellcheck="false">
        </template>
      </AppField>
      <div v-if="choice !== 'rebase'">
        <label class="merge-squash">
          <input v-model="squash" type="checkbox" aria-describedby="merge-squash-hint">
          {{ t("changePage.mergeSquash") }}
        </label>
        <p id="merge-squash-hint" class="small muted">{{ t("changePage.mergeSquashHint") }}</p>
      </div>
      <p v-if="otherErrors.length" class="field__error" role="alert">{{ otherErrors.join(" ") }}</p>
    </form>
    <template #actions>
      <button type="button" class="button button--text" @click="open = false">{{ t("common.cancel") }}</button>
      <button type="submit" form="merge-change" class="button" :disabled="busy">{{ label }}</button>
    </template>
  </AppDialog>
</template>

<style scoped>
.merge-steps { display: grid; gap: var(--space-2); }
.merge-steps p { margin: 0; overflow-wrap: anywhere; }

.merge-squash {
  display: flex;
  align-items: center;
  gap: var(--space-2);
  min-block-size: var(--target-size);
}

.merge-squash input { flex: none; inline-size: 18px; block-size: 18px; margin: 0; }
</style>
