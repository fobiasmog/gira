<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from "vue"
import type { Effort } from "../../api/types.ts"
import { EFFORT_POSITIONS, effortAt, effortName, effortPosition } from "./effort.ts"

// Chooses an effort (spec web-client, "Effort slider"; model-effort
// design.md, decision 6): a native range input with the name of its position
// beside it. It shows the position while it moves, and emits the effort once
// it is chosen: when the thumb is released, or at each press of a key. It
// shows the effort it is given otherwise, but never moves a thumb that is
// being held. Attributes, such as the id its label names, go to the input.
defineOptions({ inheritAttrs: false })
const props = defineProps<{ effort: Effort | null }>()
const emit = defineEmits<{ choose: [effort: Effort | null] }>()

const position = ref(effortPosition(props.effort))
const name = computed(() => effortName(effortAt(position.value)))
let held = false

const show = () => { position.value = effortPosition(props.effort) }
watch(() => props.effort, () => { if (!held) show() })

const valueOf = (event: Event) => Number((event.target as HTMLInputElement).value)

// A thumb let go where it was gives no change event, so the release is
// watched for too, anywhere on the page. It comes before the change event,
// which still has to find the thumb where it was let go, hence the timeout.
function hold() {
  held = true
  window.addEventListener("pointerup", release)
  window.addEventListener("pointercancel", release)
}

function letGo() {
  held = false
  window.removeEventListener("pointerup", release)
  window.removeEventListener("pointercancel", release)
}

function release() {
  setTimeout(() => {
    letGo()
    show()
  })
}

onBeforeUnmount(letGo)
</script>

<template>
  <span class="effort-slider">
    <input
      v-bind="$attrs"
      type="range"
      class="effort-slider__input"
      min="0"
      :max="EFFORT_POSITIONS.length - 1"
      step="1"
      :value="position"
      :aria-valuetext="name"
      @pointerdown="hold"
      @input="position = valueOf($event)"
      @change="emit('choose', effortAt(valueOf($event)))"
    >
    <span class="effort-slider__name" aria-hidden="true">{{ name }}</span>
  </span>
</template>

<style scoped>
.effort-slider {
  display: inline-flex;
  align-items: center;
  gap: var(--space-3);
  min-inline-size: 0;
  max-inline-size: 100%;
}

.effort-slider__input {
  flex: 0 1 14rem;
  inline-size: 14rem;
  min-inline-size: 0;
  min-block-size: var(--target-size);
  margin: 0;
  accent-color: var(--color-primary);
  cursor: pointer;
}

/* As wide as the longest name, so that nothing beside it moves. */
.effort-slider__name {
  flex: none;
  min-inline-size: 4rem;
  font-size: var(--text-sm);
  font-weight: 500;
}
</style>
