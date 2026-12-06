<template>
  <div class="adm-switch-row">
    <div v-if="label || description" class="adm-switch-row__meta">
      <Label :for="switchId" class="adm-switch-row__label">{{ label }}</Label>
      <p v-if="description" class="adm-switch-row__desc">{{ description }}</p>
    </div>

    <SwitchRoot
      :id="switchId"
      :model-value="modelValue"
      :disabled="disabled"
      class="adm-switch-track"
      @update:model-value="emit('update:modelValue', Boolean($event))"
    >
      <SwitchThumb class="adm-switch-thumb" />
    </SwitchRoot>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue';
import { Label, SwitchRoot, SwitchThumb } from 'reka-ui';

const props = withDefaults(
  defineProps<{
    id?: string;
    modelValue: boolean;
    label?: string;
    description?: string;
    disabled?: boolean;
  }>(),
  {
    id: undefined,
    label: undefined,
    description: undefined,
    disabled: false,
  }
);

const emit = defineEmits<{
  (e: 'update:modelValue', value: boolean): void;
}>();

const fallbackId = `adm-switch-${Math.random().toString(36).slice(2, 8)}`;
const switchId = computed(() => props.id || fallbackId);
</script>

<style scoped lang="scss">
.adm-switch-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-4);
}

.adm-switch-row__meta {
  display: flex;
  flex-direction: column;
  gap: 2px;
}

.adm-switch-row__label {
  font-size: 0.875rem;
  font-weight: 500;
  color: var(--adm-text);
  cursor: pointer;
}

.adm-switch-row__desc {
  margin: 0;
  font-size: 0.75rem;
  color: var(--adm-text-subtle);
}

.adm-switch-track {
  position: relative;
  display: inline-flex;
  align-items: center;
  flex-shrink: 0;
  width: 38px;
  height: 22px;
  padding: 2px;
  border-radius: 9999px;
  border: 1px solid var(--adm-border-strong);
  background-color: var(--adm-surface-subtle);
  cursor: pointer;
  transition: background-color 140ms ease, border-color 140ms ease;

  &[data-state='checked'] {
    background-color: var(--adm-brand);
    border-color: var(--adm-brand);
  }

  &[data-disabled] {
    opacity: 0.5;
    cursor: not-allowed;
  }
}

.adm-switch-thumb {
  display: block;
  width: 16px;
  height: 16px;
  border-radius: 9999px;
  background-color: #ffffff;
  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.2);
  transform: translateX(0);
  transition: transform 140ms cubic-bezier(0.16, 1, 0.3, 1);

  &[data-state='checked'] {
    transform: translateX(16px);
  }
}
</style>
