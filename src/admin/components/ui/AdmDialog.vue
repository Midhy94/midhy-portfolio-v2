<template>
  <DialogRoot :open="open" @update:open="emit('update:open', $event)">
    <DialogPortal>
      <div class="admin-shell adm-portal-dialog-host" :data-admin-theme="adminTheme">
        <DialogOverlay class="adm-dialog-overlay" />
        <DialogContent
          class="adm-dialog-content"
          :style="maxWidth ? { maxWidth } : undefined"
          :aria-describedby="description ? descId : undefined"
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
}>();

const { adminTheme } = useAdminTheme();
const descId = `adm-dialog-desc-${Math.random().toString(36).slice(2, 8)}`;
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
    align-items: center;
    justify-content: flex-end;
    gap: var(--adm-space-2);
  }
}
</style>
