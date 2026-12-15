<script setup lang="ts" generic="T extends string">
import { computed } from "vue"
import AppIcon from "./AppIcon.vue"
import AppMenu from "./AppMenu.vue"
import type { Choice } from "./ChoiceMenu.vue"

// A button with several ways to do its action, and an arrow whose menu
// chooses one: choosing changes the button's label and does nothing else,
// pressing the button does it. With a single way there is no arrow.
const props = defineProps<{ choices: Choice<T>[]; menuLabel: string; disabled?: boolean }>()
const selected = defineModel<T>({ required: true })
const emit = defineEmits<{ press: [] }>()

const label = computed(() => props.choices.find((choice) => choice.value === selected.value)?.label ?? "")
</script>

<template>
  <button v-if="choices.length < 2" type="button" class="button" :disabled="disabled" @click="emit('press')">{{ label }}</button>
  <span v-else class="split-button">
    <button type="button" class="button split-button__action" :disabled="disabled" @click="emit('press')">{{ label }}</button>
    <AppMenu :label="menuLabel" align="end">
      <template #trigger="{ id, expanded }">
        <button
          type="button"
          class="button split-button__arrow"
          :popovertarget="id"
          :aria-expanded="expanded"
          :aria-label="menuLabel"
          :disabled="disabled"
        >
          <AppIcon name="expand_more" :size="20" />
        </button>
      </template>
      <template #default="{ close }">
        <button
          v-for="choice in choices"
          :key="choice.value"
          type="button"
          class="menu__item"
          :aria-current="choice.value === selected ? 'true' : undefined"
          @click="selected = choice.value; close()"
        >
          <AppIcon :name="choice.value === selected ? 'check_circle' : 'radio_button_unchecked'" :size="18" />
          <span>{{ choice.label }}</span>
        </button>
      </template>
    </AppMenu>
  </span>
</template>

<style scoped>
.split-button { display: inline-flex; max-inline-size: 100%; }

.split-button__action {
  min-inline-size: 0;
  border-start-end-radius: 0;
  border-end-end-radius: 0;
  white-space: normal;
}

.split-button__arrow {
  padding-inline: var(--space-1);
  border-start-start-radius: 0;
  border-end-start-radius: 0;
  border-inline-start-color: rgb(255 255 255 / 0.35);
}

/* Above its neighbour, so that the outline shows on every side. */
.split-button .button:focus-visible { position: relative; z-index: 1; }
</style>
