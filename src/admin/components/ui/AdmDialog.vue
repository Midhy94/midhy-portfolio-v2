<template>
  <DialogRoot :open="open" @update:open="emit('update:open', $event)">
    <DialogPortal>
      <div class="admin-shell adm-portal-dialog-host" :data-admin-theme="adminTheme">
        <DialogOverlay class="adm-dialog-overlay" />
        <DialogContent
          class="adm-dialog-content"
          :style="maxWidth ? { maxWidth } : undefined"
          :aria-describedby="description ? descId : undefined"
          @open-auto-focus="emit('openAutoFocus', $event)"
        >
          <div class="adm-dialog-header">
            <DialogTitle class="adm-dialog-title">{{ title }}</DialogTitle>
            <DialogClose class="adm-dialog-close" aria-label="Close dialog">
              <X :size="16" aria-hidden="true" />
            </DialogClose>
          </div>

          <DialogDescription v-if="description" :id="descId" class="adm-dialog-desc">
            {{ description }}
          </DialogDescription>

          <div v-if="$slots.default" class="adm-dialog-body">
            <slot />
          </div>

          <div v-if="$slots.footer" class="adm-dialog-footer">
            <slot name="footer" />
          </div>
        </DialogContent>
      </div>
    </DialogPortal>
  </DialogRoot>
</template>

<script setup lang="ts">
import { computed, useId } from 'vue';
import {
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui';
import { X } from 'lucide-vue-next';
import { useAdminTheme } from '@/admin/composables/useAdminTheme';

defineProps<{
  open: boolean;
  title: string;
  description?: string;
  maxWidth?: string;
}>();

const emit = defineEmits<{
  (e: 'update:open', value: boolean): void;
  (e: 'openAutoFocus', event: Event): void;
}>();

const { adminTheme } = useAdminTheme();
const uid = useId();
const descId = computed(() => `adm-dialog-desc-${uid}`);
</script>

<style lang="scss">
@use '@/admin/styles/admin-tokens';

.adm-portal-dialog-host {
  min-height: 0 !important;
  width: auto !important;
  background: transparent !important;

  .adm-dialog-overlay {
    position: fixed;
    inset: 0;
    z-index: 95;
    background-color: rgba(9, 9, 11, 0.52);
  }

  .adm-dialog-content {
    position: fixed;
    top: 50%;
    left: 50%;
    transform: translate(-50%, -50%);
    z-index: 100;
    width: calc(100vw - 32px);
    max-width: 440px;
    max-height: calc(100vh - 32px);
    overflow-y: auto;
    background-color: var(--adm-surface);
    border: 1px solid var(--adm-border);
    border-radius: var(--adm-radius-lg);
    padding: var(--adm-space-6);
    box-shadow: var(--adm-shadow-md);
    outline: none;
  }

  .adm-dialog-header {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--adm-space-3);
    margin-bottom: var(--adm-space-2);
  }

  .adm-dialog-title {
    margin: 0;
    font-size: 1rem;
    font-weight: 600;
    color: var(--adm-text);
  }

  .adm-dialog-close {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 28px;
    height: 28px;
    border: 1px solid transparent;
    border-radius: var(--adm-radius-md);
    color: var(--adm-text-muted);
    background: transparent;
    cursor: pointer;

    &:hover {
      background-color: var(--adm-surface-subtle);
      color: var(--adm-text);
    }
  }

  .adm-dialog-desc {
    margin: 0 0 var(--adm-space-5) 0;
    font-size: 0.875rem;
    line-height: 1.5;
    color: var(--adm-text-muted);
  }

  .adm-dialog-body {
    margin-bottom: var(--adm-space-5);
  }

  .adm-dialog-footer {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: flex-end;
    gap: var(--adm-space-2);
  }

  .adm-confirm-body {
    display: flex;
    flex-direction: column;
    gap: var(--adm-space-3);
  }

  .adm-confirm-meta {
    margin: 0;
    padding: var(--adm-space-3);
    border-radius: var(--adm-radius-md);
    border: 1px solid var(--adm-border);
    background-color: var(--adm-surface-subtle);
    display: flex;
    flex-direction: column;
    gap: 6px;
  }

  .adm-confirm-meta__row {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    gap: var(--adm-space-3);
    font-size: 0.78rem;

    dt {
      color: var(--adm-text-subtle);
      flex-shrink: 0;
    }

    dd {
      margin: 0;
      color: var(--adm-text);
      font-weight: 500;
      text-align: right;
      min-width: 0;
      word-break: break-word;
    }
  }

  .adm-confirm-diffs {
    padding: var(--adm-space-3);
    border-radius: var(--adm-radius-md);
    border: 1px solid var(--adm-border);
    background-color: var(--adm-surface);
  }

  .adm-confirm-diffs__title {
    margin: 0 0 6px;
    font-size: 0.6875rem;
    font-weight: 600;
    color: var(--adm-text-subtle);
  }

  .adm-confirm-diffs__list {
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-direction: column;
    gap: 6px;
    max-height: 150px;
    overflow-y: auto;
  }

  .adm-confirm-diffs__item {
    display: flex;
    flex-direction: column;
    gap: 2px;
    font-size: 0.75rem;
    padding-bottom: 6px;
    border-bottom: 1px solid var(--adm-border);

    &:last-child {
      border-bottom: 0;
      padding-bottom: 0;
    }
  }

  .adm-confirm-diffs__path {
    color: var(--adm-accent);
    font-weight: 600;
  }

  .adm-confirm-diffs__vals {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
    color: var(--adm-text-muted);
    word-break: break-word;
  }

  .adm-confirm-diffs__before {
    text-decoration: line-through;
    opacity: 0.78;
  }

  .adm-confirm-diffs__after {
    color: var(--adm-text);
    font-weight: 500;
  }

  .adm-confirm-diffs__more {
    margin: 6px 0 0;
    font-size: 0.72rem;
    color: var(--adm-text-subtle);
  }

  .adm-confirm-warning {
    margin: 0;
    padding: var(--adm-space-2) var(--adm-space-3);
    border-radius: var(--adm-radius-md);
    background-color: var(--adm-warn-bg);
    border: 1px solid var(--adm-warn-border);
    color: var(--adm-warn-text);
    font-size: 0.76rem;
    line-height: 1.45;
  }

  .adm-confirm-cancel-btn {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    height: 32px;
    padding: 0 var(--adm-space-3);
    font-size: 0.8125rem;
    font-weight: 500;
    border-radius: var(--adm-radius-md);
    background-color: var(--adm-surface);
    border: 1px solid var(--adm-border);
    color: var(--adm-text);
    cursor: pointer;

    &:hover {
      background-color: var(--adm-surface-subtle);
      border-color: var(--adm-border-strong);
    }

    &:focus-visible {
      outline: 2px solid var(--adm-accent);
      outline-offset: 2px;
    }
  }
}
</style>
