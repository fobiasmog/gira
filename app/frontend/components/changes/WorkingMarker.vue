<script setup lang="ts">
import { computed } from "vue"
import type { WorkAtHand } from "../../composables/changes.ts"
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
  <span class="working-marker" :class="{ 'working-marker--inverse': inverse }" :title="text">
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

/* On the primary colour: a white arc on a translucent white track. */
.working-marker--inverse .working-marker__ring {
  inline-size: 12px;
  block-size: 12px;
  border-color: rgb(255 255 255 / 40%);
  border-block-start-color: #fff;
}

@keyframes working-marker-turn {
  to { rotate: 1turn; }
}

@media (prefers-reduced-motion: reduce) {
  .working-marker__ring { animation: none; }
}
</style>
