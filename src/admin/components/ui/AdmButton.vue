<template>
  <button
    :type="type"
    class="adm-btn"
    :class="[`adm-btn--${variant}`, `adm-btn--${size}`, { 'is-loading': loading }]"
    :disabled="disabled || loading"
    :aria-busy="loading || undefined"
  >
    <Loader2 v-if="loading" :size="14" class="adm-btn__spinner" aria-hidden="true" />
    <slot />
  </button>
</template>

<script setup lang="ts">
import { Loader2 } from 'lucide-vue-next';

withDefaults(
  defineProps<{
    type?: 'button' | 'submit' | 'reset';
    variant?: 'primary' | 'secondary' | 'ghost' | 'danger';
    size?: 'sm' | 'md';
    loading?: boolean;
    disabled?: boolean;
  }>(),
  {
    type: 'button',
    variant: 'secondary',
    size: 'md',
    loading: false,
    disabled: false,
  }
);
</script>

<style scoped lang="scss">
.adm-btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 6px;
  font-weight: 500;
  white-space: nowrap;
  cursor: pointer;
  border-radius: var(--adm-radius-md);
  border: 1px solid transparent;
  transition: background-color 140ms ease, border-color 140ms ease, color 140ms ease, opacity 140ms ease;

  &:disabled {
    opacity: 0.55;
    cursor: not-allowed;
  }
}

.adm-btn--sm {
  height: 32px;
  padding: 0 var(--adm-space-3);
  font-size: 0.8125rem;
}

.adm-btn--md {
  height: 36px;
  padding: 0 var(--adm-space-4);
  font-size: 0.875rem;
}

.adm-btn--primary {
  background-color: var(--adm-btn-primary);
  color: var(--adm-btn-primary-fg);

  &:hover:not(:disabled) {
    background-color: var(--adm-btn-primary-hover);
  }
}

.adm-btn--secondary {
  background-color: var(--adm-surface);
  border-color: var(--adm-border);
  color: var(--adm-text);

  &:hover:not(:disabled) {
    background-color: var(--adm-surface-subtle);
    border-color: var(--adm-border-strong);
  }
}

.adm-btn--ghost {
  background-color: transparent;
  color: var(--adm-text-muted);

  &:hover:not(:disabled) {
    background-color: var(--adm-surface-subtle);
    color: var(--adm-text);
  }
}

.adm-btn--danger {
  background-color: var(--adm-danger-bg);
  border-color: var(--adm-danger-border);
  color: var(--adm-danger-text);

  &:hover:not(:disabled) {
    filter: brightness(0.96);
  }
}

.adm-btn__spinner {
  animation: admBtnSpin 0.85s linear infinite;
}

@keyframes admBtnSpin {
  to {
    transform: rotate(360deg);
  }
}
</style>
