<script setup lang="ts">
// A turning ring for work that goes on now. It is decoration: the text
// beside it, or that of WorkingMarker, says what goes on. With reduced
// motion the ring stays and does not turn. Inverse draws it in white, for
// a filled background.
defineProps<{ inverse?: boolean }>()
</script>

<template>
  <span class="working-ring" :class="{ 'working-ring--inverse': inverse }" aria-hidden="true" />
</template>

<style scoped>
/* The coloured arc carries the meaning; the rest of the ring is its track. */
.working-ring {
  flex: none;
  inline-size: 14px;
  block-size: 14px;
  border: 2px solid var(--color-border);
  border-block-start-color: var(--color-primary);
  border-radius: 50%;
  animation: working-ring-turn 1s linear infinite;
}

/* On the primary colour: a white arc on a translucent white track. */
.working-ring--inverse {
  inline-size: 12px;
  block-size: 12px;
  border-color: rgb(255 255 255 / 40%);
  border-block-start-color: #fff;
}

@keyframes working-ring-turn {
  to { rotate: 1turn; }
}

@media (prefers-reduced-motion: reduce) {
  .working-ring { animation: none; }
}
</style>
