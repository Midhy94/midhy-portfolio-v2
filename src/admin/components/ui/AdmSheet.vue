<template>
  <DialogRoot :open="open" @update:open="emit('update:open', $event)">
    <DialogPortal>
      <div class="admin-shell adm-portal-sheet-host" :data-admin-theme="adminTheme">
        <DialogOverlay class="adm-sheet-overlay" />
        <DialogContent
          class="adm-sheet-content"
          :class="`adm-sheet-content--${side}`"
          :aria-describedby="description ? descId : undefined"
        >
          <div class="adm-sheet-header">
            <div>
              <DialogTitle class="adm-sheet-title">{{ title }}</DialogTitle>
              <DialogDescription v-if="description" :id="descId" class="adm-sheet-desc">
                {{ description }}
              </DialogDescription>
            </div>
            <DialogClose class="adm-sheet-close" aria-label="Close panel">
              <X :size="16" aria-hidden="true" />
            </DialogClose>
          </div>

          <div class="adm-sheet-body">
            <slot />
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

withDefaults(
  defineProps<{
    open: boolean;
    title: string;
    description?: string;
    side?: 'left' | 'right';
  }>(),
  {
    description: undefined,
    side: 'right',
  }
);

const emit = defineEmits<{
  (e: 'update:open', value: boolean): void;
}>();

const { adminTheme } = useAdminTheme();
const descId = `adm-sheet-desc-${Math.random().toString(36).slice(2, 8)}`;
</script>

<style lang="scss">
@use '@/admin/styles/admin-tokens';

.adm-portal-sheet-host {
  min-height: 0 !important;
  width: auto !important;
  background: transparent !important;

  .adm-sheet-overlay {
    position: fixed;
    inset: 0;
    z-index: 95;
    background-color: rgba(9, 9, 11, 0.52);
  }

  .adm-sheet-content {
    position: fixed;
    top: 0;
    bottom: 0;
    z-index: 100;
    width: min(320px, 86vw);
    display: flex;
    flex-direction: column;
    background-color: var(--adm-surface);
    border-color: var(--adm-border);
    box-shadow: var(--adm-shadow-md);
    outline: none;
  }

  .adm-sheet-content--left {
    left: 0;
    border-right: 1px solid var(--adm-border);
  }

  .adm-sheet-content--right {
    right: 0;
    border-left: 1px solid var(--adm-border);
    width: min(440px, 92vw);
  }

  .adm-sheet-header {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--adm-space-3);
    padding: var(--adm-space-4) var(--adm-space-5);
    border-bottom: 1px solid var(--adm-border);
  }

  .adm-sheet-title {
    margin: 0;
    font-size: 0.9375rem;
    font-weight: 600;
    color: var(--adm-text);
  }

  .adm-sheet-desc {
    margin: 4px 0 0 0;
    font-size: 0.75rem;
    color: var(--adm-text-subtle);
  }

  .adm-sheet-close {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 28px;
    height: 28px;
    border: 1px solid var(--adm-border);
    border-radius: var(--adm-radius-md);
    background-color: var(--adm-surface);
    color: var(--adm-text-muted);
    cursor: pointer;

    &:hover {
      background-color: var(--adm-surface-subtle);
      color: var(--adm-text);
    }
  }

  .adm-sheet-body {
    flex: 1;
    overflow-y: auto;
    padding: var(--adm-space-4) var(--adm-space-5);
  }
}
</style>
