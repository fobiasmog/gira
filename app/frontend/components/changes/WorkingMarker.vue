<script setup lang="ts">
import { computed } from "vue"
import type { WorkAtHand } from "../../composables/changes.ts"
import WorkingRing from "../ui/WorkingRing.vue"
import { workingText } from "./requestTexts.ts"

// An agent working on a change now (spec web-client, "Agent at work on the
// changes screen", "Steps under way on the change page" and "Steps under way
// on the board tabs"): a turning ring, named "Fish is working: implementing"
// for assistive technology and in its tooltip. With reduced motion the ring
// stays and does not turn. Inverse draws it in white, for the filled
// current step of the change page (more-verbose-working-status design.md,
// decision 4).
const props = defineProps<{ work: WorkAtHand; inverse?: boolean }>()
const text = computed(() => workingText(props.work))
</script>

<template>
  <span class="working-marker" :title="text">
    <WorkingRing :inverse="inverse" />
    <span class="visually-hidden">{{ text }}</span>
  </span>
</template>

<style scoped>
.working-marker { display: inline-flex; flex: none; align-items: center; }
</style>
