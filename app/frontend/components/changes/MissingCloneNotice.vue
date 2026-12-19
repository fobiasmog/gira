<script setup lang="ts">
import { computed } from "vue"
import CopyField from "../ui/CopyField.vue"
import { registerCloneCommand } from "../../api/agents.ts"
import type { Id } from "../../api/types.ts"
import { changeLocation } from "../../router/routes.ts"
import { useChangesStore } from "../../stores/changes.ts"
import { useProjectsStore } from "../../stores/projects.ts"
import { t } from "../../i18n/index.ts"

// The open changes of the project that are missing a clone, each with its
// agent and the runner it runs on, the command that registers a clone of the
// project, and what to do then (spec web-client, "Missing clone on the
// changes screen"; agents-can-switch-between-changes design.md, decision 10).
// It reads the changes store, so it follows the screen's refresh.
const props = defineProps<{ projectId: Id }>()
const store = useChangesStore()
const projects = useProjectsStore()
const project = computed(() => projects.list.find((p) => p.id === props.projectId) ?? null)
const missing = computed(() => store.open.flatMap((change) =>
  change.agent?.missing_clone ? [{ change, agent: change.agent.user.name, runner: change.agent.missing_clone.runner }] : []))
</script>

<template>
  <section v-if="project && missing.length" class="missing-clone panel" aria-labelledby="missing-clone-title">
    <h2 id="missing-clone-title" class="missing-clone__title">{{ t("changes.missingClone.title") }}</h2>
    <ul role="list" class="missing-clone__changes">
      <li v-for="{ change, agent, runner } in missing" :key="change.id">
        <RouterLink :to="changeLocation(projectId, change)" class="missing-clone__name">{{ change.name }}</RouterLink>:
        {{ t("changes.missingClone.change", { agent, runner, project: project.short_name }) }}
      </li>
    </ul>
    <p>{{ t("changes.missingClone.register") }}</p>
    <CopyField
      :label="t('agents.registerClone', { project: project.short_name })"
      :value="registerCloneCommand(project.short_name)"
      :copy-label="t('agents.copyCommand')"
    />
    <p>{{ t("changes.missingClone.after") }}</p>
  </section>
</template>

<style scoped>
/* An error: the danger edge goes with the title that says so. */
.missing-clone {
  display: grid;
  gap: var(--space-3);
  padding: var(--space-4);
  border-inline-start: 4px solid var(--color-danger);
}

.missing-clone__title { color: var(--color-danger); font-size: var(--text-md); font-weight: 500; }
.missing-clone__changes { display: grid; gap: var(--space-1); }
.missing-clone__name { font-weight: 500; overflow-wrap: anywhere; }
</style>
