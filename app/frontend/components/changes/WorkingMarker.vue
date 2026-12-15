<script setup lang="ts">
import { computed } from "vue"
import type { WorkAtHand } from "../../composables/changes.ts"
import { workingText } from "./requestTexts.ts"

// An agent working on a change now (spec web-client, "Agent at work on the
// changes screen"): a turning ring, named "Fish is working: implementing"
// for assistive technology and in its tooltip. With reduced motion the ring
// stays and does not turn.
const props = defineProps<{ work: WorkAtHand }>()
const text = computed(() => workingText(props.work))
</script>

<template>
  <span class="working-marker" :title="text">
    <span class="working-marker__ring" aria-hidden="true" />
    <span class="visually-hidden">{{ text }}</span>
  </span>
</template>

<style scoped>
.working-marker { display: inline-flex; flex: none; align-items: center; }

/* The coloured arc carries the meaning; the rest of the ring is its track. */
.working-marker__ring {
  inline-size: 14px;
  block-size: 14px;
  border: 2px solid var(--color-border);
  border-block-start-color: var(--color-primary);
  border-radius: 50%;
  animation: working-marker-turn 1s linear infinite;
}

@keyframes working-marker-turn {
  to { rotate: 1turn; }
}

@media (prefers-reduced-motion: reduce) {
  .working-marker__ring { animation: none; }
}
</style>
