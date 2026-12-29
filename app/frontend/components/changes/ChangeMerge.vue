<script setup lang="ts">
import { computed, ref } from "vue"
import AppIcon from "../ui/AppIcon.vue"
import SplitButton from "../ui/SplitButton.vue"
import WorkingRing from "../ui/WorkingRing.vue"
import type { ChangeDetail } from "../../api/types.ts"
import { canMerge, canResolve, MERGE_CHOICES, mergeStatus, type MergeChoice, type WorkAtHand } from "../../composables/changes.ts"
import { t } from "../../i18n/index.ts"
import { mergeFailureText, mergeText } from "./requestTexts.ts"

// The latest merge of a change's branch (spec web-client, "State of a merge
// on the change page", "Follow and cancel a merge on the change page" and
// "Merge a change"): where it stands, why it failed with the files that
// conflict and what git said, and its actions: cancelling one that waits, and
// on an open change whose specs are archived asking for one, or asking the
// agent to resolve the conflicts of the last one (spec web-client, "Resolve
// conflicts from the change page"). A spinner turns while the agent resolves
// them and while the merge runs (spec web-client, "Progress of a merge on the
// change page"). resolving: resolving is being asked for; work: the agent at
// work on the change.
const props = defineProps<{ change: ChangeDetail; resolving: boolean; work: WorkAtHand | null }>()
const emit = defineEmits<{ merge: [choice: MergeChoice]; cancel: []; resolve: [] }>()

const underWay = computed(() => {
  const status = mergeStatus(props.change)
  return status === "running" || (status === "resolving" && props.work !== null)
})

const choice = ref<MergeChoice>("merge")
const choices = computed(() => MERGE_CHOICES.map((value) => ({ value, label: t(`changePage.mergeOnly.${value}`) })))
</script>

<template>
  <section class="change-merge panel" aria-labelledby="change-merge">
    <h2 id="change-merge" class="visually-hidden">{{ t("changePage.mergeTitle") }}</h2>
    <div class="change-merge__line">
      <p class="change-merge__status grow" role="status">
        <WorkingRing v-if="underWay" />
        <AppIcon v-else name="link" :size="20" />
        <span>{{ mergeText(change) }}</span>
      </p>
      <button v-if="change.merge?.state === 'waiting'" type="button" class="button button--secondary" @click="emit('cancel')">
        {{ t("changePage.cancelMerge") }}
      </button>
      <button v-if="canResolve(change)" type="button" class="button button--secondary" :disabled="resolving" @click="emit('resolve')">
        {{ t("changePage.resolveConflicts") }}
      </button>
      <SplitButton v-if="canMerge(change)" v-model="choice" :choices="choices" :menu-label="t('changePage.mergeWays')" @press="emit('merge', choice)" />
    </div>
    <div v-if="change.merge?.failure" class="change-merge__failure">
      <p>{{ mergeFailureText(change) }}</p>
      <ul v-if="change.merge.failure.files.length" :aria-label="t('changePage.mergeFiles')">
        <li v-for="file in change.merge.failure.files" :key="file"><code>{{ file }}</code></li>
      </ul>
      <pre v-if="change.merge.failure.detail" tabindex="0">{{ change.merge.failure.detail }}</pre>
    </div>
  </section>
</template>

<style scoped>
.change-merge {
  display: grid;
  grid-column: 1 / -1;
  gap: var(--space-3);
  min-inline-size: 0;
  padding: var(--space-3) var(--space-5);
}

.change-merge__line { display: flex; flex-wrap: wrap; align-items: center; gap: var(--space-2) var(--space-4); }

.change-merge__status {
  display: flex;
  align-items: center;
  gap: var(--space-2);
  min-inline-size: 12rem;
  margin: 0;
  overflow-wrap: anywhere;
}

.change-merge__failure {
  display: grid;
  gap: var(--space-2);
  min-inline-size: 0;
  padding: var(--space-3);
  border-radius: var(--radius);
  background: var(--tone-3-bg);
  color: var(--tone-3-text);
}

.change-merge__failure p { margin: 0; }
.change-merge__failure ul { margin: 0; padding-inline-start: var(--space-5); overflow-wrap: anywhere; }
.change-merge__failure pre { margin: 0; overflow-x: auto; white-space: pre-wrap; overflow-wrap: anywhere; font-size: var(--text-sm); }
</style>
