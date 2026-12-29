<script setup lang="ts">
import { computed } from "vue"
import type { ContextReading } from "../../api/types.ts"
import { contextLevel, contextShare } from "../../composables/context.ts"
import { contextCompact, contextDetails, contextUsage } from "./contextTexts.ts"

// How full the agent's context is (spec web-client, "Context meter on the
// change page", "Details of the context meter", "Context meter states" and
// "Context on the changes screen"; context-window-tracking design.md,
// decision 7): a bar filled to the share of the window, with "277k / 1M ·
// 28%" and the model, or, compact, a short bar and "28%". It warns from 80%,
// and is full while the change is blocked. Its tooltip and accessible name
// give the provider, model, effort, exact tokens and window, and when the
// reading was taken. Without a window it shows the tokens and no bar.
const props = defineProps<{ reading: ContextReading; blocked: boolean; compact?: boolean }>()

const share = computed(() => contextShare(props.reading))
const level = computed(() => contextLevel(props.reading, props.blocked))
const fill = computed(() => (props.blocked ? 100 : share.value ?? 0))
const text = computed(() => (props.compact ? contextCompact(props.reading, props.blocked) : contextUsage(props.reading, props.blocked)))
const details = computed(() => contextDetails(props.reading))
const windowTokens = computed(() => props.reading.window)
</script>

<template>
  <span
    v-if="windowTokens"
    class="context-meter"
    :class="[`context-meter--${level}`, { 'context-meter--compact': compact }]"
    role="meter"
    aria-valuemin="0"
    :aria-valuemax="windowTokens"
    :aria-valuenow="blocked ? windowTokens : Math.min(reading.tokens, windowTokens)"
    :aria-valuetext="text"
    :aria-label="details"
    :title="details"
    data-testid="context-meter"
  >
    <span class="context-meter__track" aria-hidden="true">
      <span class="context-meter__fill" :style="{ inlineSize: `${fill}%` }" />
    </span>
    <span class="context-meter__text" aria-hidden="true">{{ text }}</span>
    <span v-if="!compact" class="context-meter__model small muted" aria-hidden="true">{{ reading.model }}</span>
  </span>
  <span
    v-else
    class="context-meter"
    :class="[`context-meter--${level}`, { 'context-meter--compact': compact }]"
    :title="details"
    data-testid="context-meter"
  >
    <span class="context-meter__text" aria-hidden="true">{{ text }}</span>
    <span v-if="!compact" class="context-meter__model small muted" aria-hidden="true">{{ reading.model }}</span>
    <span class="visually-hidden">{{ details }}</span>
  </span>
</template>

<style scoped>
/* It wraps on narrow screens: the bar and numbers stay together, and a long
   model name breaks rather than widening the page. */
.context-meter {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--space-1) var(--space-2);
  min-inline-size: 0;
  max-inline-size: 100%;
  font-size: var(--text-sm);
  font-variant-numeric: tabular-nums;
}

.context-meter__text { white-space: nowrap; }
.context-meter__model { min-inline-size: 0; overflow-wrap: anywhere; }

.context-meter__track {
  flex: none;
  inline-size: 96px;
  block-size: 6px;
  border-radius: 999px;
  background: var(--color-border);
  overflow: hidden;
}

.context-meter--compact { gap: var(--space-1); font-size: var(--text-xs); }
.context-meter--compact .context-meter__track { inline-size: 40px; }

.context-meter__fill {
  display: block;
  block-size: 100%;
  border-radius: inherit;
  background: var(--color-primary);
  transition: inline-size 0.3s;
}

.context-meter--warning .context-meter__fill { background: var(--color-warning); }
.context-meter--warning .context-meter__text { color: var(--color-warning); }
.context-meter--full .context-meter__fill { background: var(--color-danger); }
.context-meter--full .context-meter__text { color: var(--color-danger); font-weight: 500; }

@media (prefers-reduced-motion: reduce) {
  .context-meter__fill { transition: none; }
}
</style>
