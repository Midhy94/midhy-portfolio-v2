<template>
  <div class="adm-toast-region" aria-live="polite" aria-label="Status notifications">
    <div
      v-for="item in toasts"
      :key="item.id"
      class="adm-toast-card"
      :class="`adm-toast-card--${item.tone}`"
      role="status"
    >
      <div class="adm-toast-body">
        <p class="adm-toast-title">{{ item.title }}</p>
        <p v-if="item.description" class="adm-toast-desc">{{ item.description }}</p>
      </div>
      <button
        type="button"
        class="adm-toast-close"
        aria-label="Dismiss notification"
        @click="dismissToast(item.id)"
      >
        <X :size="14" aria-hidden="true" />
      </button>
    </div>
  </div>
</template>

<script setup lang="ts">
import { X } from 'lucide-vue-next';
import { useAdminToast } from '@/admin/composables/useAdminToast';

const { toasts, dismissToast } = useAdminToast();
</script>

<style scoped lang="scss">
.adm-toast-region {
  position: fixed;
  right: var(--adm-space-4);
  bottom: var(--adm-space-4);
  z-index: 80;
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-2);
  width: min(360px, calc(100vw - 32px));
  pointer-events: none;
}

.adm-toast-card {
  pointer-events: auto;
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: var(--adm-space-3);
  padding: var(--adm-space-3) var(--adm-space-4);
  border-radius: var(--adm-radius-md);
  border: 1px solid var(--adm-border);
  background-color: var(--adm-surface);
  color: var(--adm-text);
  box-shadow: var(--adm-shadow-md);
}

.adm-toast-card--success {
  border-color: var(--adm-success-border);
}

.adm-toast-card--warning {
  border-color: var(--adm-warn-border);
}

.adm-toast-card--danger {
  border-color: var(--adm-danger-border);
}

.adm-toast-title {
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--adm-text);
}

.adm-toast-desc {
  margin: 2px 0 0 0;
  font-size: 0.75rem;
  color: var(--adm-text-muted);
}

.adm-toast-close {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 24px;
  height: 24px;
  border: none;
  border-radius: var(--adm-radius-sm);
  background: transparent;
  color: var(--adm-text-subtle);
  cursor: pointer;
  flex-shrink: 0;

  &:hover {
    background-color: var(--adm-surface-subtle);
    color: var(--adm-text);
  }
}
</style>
