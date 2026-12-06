<template>
  <div class="adm-table-wrap">
    <div v-if="$slots.toolbar" class="adm-table-toolbar">
      <slot name="toolbar" />
    </div>

    <div v-if="loading" class="adm-table-state" aria-busy="true">
      <div v-for="idx in skeletonRows" :key="idx" class="adm-skeleton-row" />
    </div>

    <div v-else-if="error" class="adm-table-state adm-table-state--error" role="alert">
      <AlertCircle :size="18" aria-hidden="true" />
      <p class="adm-state-msg">{{ error }}</p>
      <slot name="error-action" />
    </div>

    <div v-else-if="empty" class="adm-table-state">
      <Inbox :size="20" class="adm-state-icon" aria-hidden="true" />
      <p class="adm-state-title">{{ emptyTitle }}</p>
      <p v-if="emptyDescription" class="adm-state-msg">{{ emptyDescription }}</p>
      <slot name="empty-action" />
    </div>

    <div v-else class="adm-table-scroll">
      <table class="adm-table">
        <thead>
          <tr>
            <th v-for="col in columns" :key="col.key" :style="col.width ? { width: col.width } : undefined">
              {{ col.label }}
            </th>
          </tr>
        </thead>
        <tbody>
          <slot />
        </tbody>
      </table>
    </div>
  </div>
</template>

<script setup lang="ts">
import { AlertCircle, Inbox } from 'lucide-vue-next';

export interface AdmTableColumn {
  key: string;
  label: string;
  width?: string;
}

withDefaults(
  defineProps<{
    columns: AdmTableColumn[];
    loading?: boolean;
    error?: string | null;
    empty?: boolean;
    emptyTitle?: string;
    emptyDescription?: string;
    skeletonRows?: number;
  }>(),
  {
    loading: false,
    error: null,
    empty: false,
    emptyTitle: 'No matching items',
    emptyDescription: undefined,
    skeletonRows: 4,
  }
);
</script>

<style scoped lang="scss">
.adm-table-wrap {
  background-color: var(--adm-surface);
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-lg);
  overflow: hidden;
}

.adm-table-toolbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-3);
  padding: var(--adm-space-3) var(--adm-space-4);
  border-bottom: 1px solid var(--adm-border);
  background-color: var(--adm-surface-subtle);
}

.adm-table-scroll {
  width: 100%;
  overflow-x: auto;
}

.adm-table {
  width: 100%;
  border-collapse: collapse;
  text-align: left;
  font-size: 0.8125rem;

  thead tr {
    border-bottom: 1px solid var(--adm-border);
    background-color: var(--adm-surface-subtle);
  }

  th {
    padding: var(--adm-space-2) var(--adm-space-4);
    font-size: 0.6875rem;
    font-weight: 600;
    letter-spacing: 0.05em;
    text-transform: uppercase;
    color: var(--adm-text-subtle);
    white-space: nowrap;
  }

  :deep(tbody tr) {
    border-bottom: 1px solid var(--adm-border);
    transition: background-color 120ms ease;

    &:last-child {
      border-bottom: none;
    }

    &:hover {
      background-color: var(--adm-surface-subtle);
    }
  }

  :deep(td) {
    padding: var(--adm-space-3) var(--adm-space-4);
    color: var(--adm-text);
    vertical-align: middle;
  }
}

.adm-table-state {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: var(--adm-space-2);
  padding: var(--adm-space-8) var(--adm-space-4);
  text-align: center;
}

.adm-table-state--error {
  color: var(--adm-danger-text);
}

.adm-state-icon {
  color: var(--adm-text-subtle);
}

.adm-state-title {
  margin: 0;
  font-size: 0.875rem;
  font-weight: 600;
  color: var(--adm-text);
}

.adm-state-msg {
  margin: 0;
  font-size: 0.8125rem;
  color: var(--adm-text-muted);
  max-width: 400px;
}

.adm-skeleton-row {
  width: 100%;
  height: 36px;
  border-radius: var(--adm-radius-md);
  background-color: var(--adm-surface-subtle);
}
</style>
