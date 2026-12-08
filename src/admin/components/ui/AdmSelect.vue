<template>
  <div class="adm-field">
    <Label v-if="label" :for="selectId" class="adm-field__label">{{ label }}</Label>

    <SelectRoot
      :model-value="modelValue"
      :disabled="disabled"
      @update:model-value="emit('update:modelValue', String($event))"
    >
      <SelectTrigger
        :id="selectId"
        class="adm-select-trigger"
        :aria-label="ariaLabel || label || placeholder"
      >
        <SelectValue :placeholder="placeholder" />
        <ChevronDown :size="14" class="adm-select-chevron" aria-hidden="true" />
      </SelectTrigger>

      <SelectPortal>
        <div class="admin-shell adm-portal-select-host" :data-admin-theme="adminTheme">
          <SelectContent class="adm-select-content" position="popper" :side-offset="6">
            <SelectViewport class="adm-select-viewport">
              <SelectItem
                v-for="opt in options"
                :key="opt.value"
                :value="opt.value"
                :disabled="opt.disabled"
                class="adm-select-item"
              >
                <SelectItemText>{{ opt.label }}</SelectItemText>
                <SelectItemIndicator class="adm-select-check">
                  <Check :size="13" aria-hidden="true" />
                </SelectItemIndicator>
              </SelectItem>
            </SelectViewport>
          </SelectContent>
        </div>
      </SelectPortal>
    </SelectRoot>
    <p v-if="error || hint" class="adm-field__msg" :class="{ 'is-error': Boolean(error) }">
      {{ error || hint }}
    </p>
  </div>
</template>

<script setup lang="ts">
import { computed, useId } from 'vue';
import {
  Label,
  SelectContent,
  SelectItem,
  SelectItemIndicator,
  SelectItemText,
  SelectPortal,
  SelectRoot,
  SelectTrigger,
  SelectValue,
  SelectViewport,
} from 'reka-ui';
import { Check, ChevronDown } from 'lucide-vue-next';
import { useAdminTheme } from '@/admin/composables/useAdminTheme';

export interface AdmSelectOption {
  value: string;
  label: string;
  disabled?: boolean;
}

const props = withDefaults(
  defineProps<{
    id?: string;
    modelValue: string;
    options: AdmSelectOption[];
    label?: string;
    ariaLabel?: string;
    placeholder?: string;
    disabled?: boolean;
    hint?: string;
    error?: string;
  }>(),
  {
    id: undefined,
    label: undefined,
    ariaLabel: undefined,
    placeholder: 'Select option',
    disabled: false,
    hint: undefined,
    error: undefined,
  }
);

const emit = defineEmits<{
  (e: 'update:modelValue', value: string): void;
}>();

const { adminTheme } = useAdminTheme();
const uid = useId();
const selectId = computed(() => props.id || `adm-select-${uid}`);
</script>

<style scoped lang="scss">
.adm-field {
  display: flex;
  flex-direction: column;
  gap: 6px;
}

.adm-field__label {
  font-size: 0.8125rem;
  font-weight: 500;
  color: var(--adm-text);
}

.adm-field__msg {
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.4;
  color: var(--adm-text-muted);

  &.is-error {
    color: var(--adm-danger-text);
  }
}

.adm-select-trigger {
  display: inline-flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-2);
  width: 100%;
  min-width: 0;
  height: 36px;
  padding: 0 11px;
  border-radius: var(--adm-radius-md);
  border: 1px solid var(--adm-border-strong);
  background-color: var(--adm-surface);
  color: var(--adm-text);
  font-size: 0.875rem;
  cursor: pointer;
  transition: border-color 140ms ease, background-color 140ms ease;

  &:hover:not([data-disabled]) {
    border-color: var(--adm-text-subtle);
  }

  &[data-disabled] {
    opacity: 0.55;
    cursor: not-allowed;
  }
}

.adm-select-chevron {
  color: var(--adm-text-subtle);
  flex-shrink: 0;
}
</style>

<style lang="scss">
.adm-portal-select-host {
  min-height: 0 !important;
  width: auto !important;
  background: transparent !important;

  .adm-select-content {
    z-index: 90;
    min-width: var(--reka-select-trigger-width);
    max-height: 260px;
    background-color: var(--adm-surface);
    border: 1px solid var(--adm-border);
    border-radius: var(--adm-radius-md);
    box-shadow: var(--adm-shadow-md);
    overflow: hidden;
  }

  .adm-select-viewport {
    padding: 4px;
  }

  .adm-select-item {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    padding: 7px 10px;
    border-radius: var(--adm-radius-sm);
    font-size: 0.8125rem;
    color: var(--adm-text);
    cursor: pointer;
    user-select: none;
    outline: none;

    &[data-highlighted] {
      background-color: var(--adm-surface-subtle);
    }

    &[data-state='checked'] {
      font-weight: 600;
    }

    &[data-disabled] {
      opacity: 0.45;
      cursor: not-allowed;
    }
  }

  .adm-select-check {
    color: var(--adm-brand-text);
    display: inline-flex;
    align-items: center;
  }
}
</style>
