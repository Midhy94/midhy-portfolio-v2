<template>
  <AdmDialog
    :open="open"
    title="Draft vs Published Diff & Private Preview"
    description="Authenticated AAL2 preview only — public visitors continue seeing the live snapshot until you publish."
    max-width="720px"
    @update:open="$emit('update:open', $event)"
  >
    <div class="adm-diff-scroll">
      <section class="adm-diff-preview-card" aria-label="Private draft preview summary">
        <div class="adm-diff-preview-card__head">
          <span class="adm-diff-kicker font-mono">PRIVATE DRAFT PREVIEW</span>
          <AdmBadge :tone="visible ? 'published' : 'neutral'" mono>
            {{ visible ? 'Publicly Visible' : 'Hidden on Public Site' }}
          </AdmBadge>
        </div>
        <h3 class="adm-diff-preview-card__title">{{ previewTitle }}</h3>
        <p v-if="previewSubtitle" class="adm-diff-preview-card__sub">{{ previewSubtitle }}</p>
      </section>

      <section class="adm-diff-changes" aria-label="Field differences">
        <h4 class="adm-diff-section-title">Changes ({{ diffs.length }})</h4>

        <p v-if="diffs.length === 0" class="adm-diff-empty">
          Draft matches the live published snapshot identically.
        </p>

        <ul v-else class="adm-diff-list">
          <li v-for="entry in diffs" :key="entry.path" class="adm-diff-row">
            <div class="adm-diff-row__head">
              <span class="adm-diff-row__path font-mono">{{ entry.path }}</span>
              <AdmBadge :tone="badgeTone(entry.status)" mono>{{ entry.status }}</AdmBadge>
            </div>
            <div class="adm-diff-row__cols">
              <div class="adm-diff-cell adm-diff-cell--before">
                <span class="adm-diff-cell__lbl font-mono">Live</span>
                <p class="adm-diff-cell__val">{{ entry.before }}</p>
              </div>
              <div class="adm-diff-cell adm-diff-cell--after">
                <span class="adm-diff-cell__lbl font-mono">Draft</span>
                <p class="adm-diff-cell__val">{{ entry.after }}</p>
              </div>
            </div>
          </li>
        </ul>
      </section>
    </div>

    <template #footer>
      <AdmButton type="button" variant="secondary" size="sm" @click="$emit('update:open', false)">
        Close
      </AdmButton>
    </template>
  </AdmDialog>
</template>

<script setup lang="ts">
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmDialog from '@/admin/components/ui/AdmDialog.vue';
import type { DiffEntry } from '@/admin/services/adminContentService';

defineProps<{
  open: boolean;
  diffs: DiffEntry[];
  previewTitle: string;
  previewSubtitle?: string;
  visible: boolean;
}>();

defineEmits<{
  (e: 'update:open', value: boolean): void;
}>();

function badgeTone(status: DiffEntry['status']) {
  if (status === 'added') return 'published' as const;
  if (status === 'removed') return 'danger' as const;
  return 'warning' as const;
}
</script>

<style scoped lang="scss">
.adm-diff-scroll {
  overflow-y: auto;
  max-height: 60vh;
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-4);
  padding-right: 4px;
}

.adm-diff-preview-card {
  padding: var(--adm-space-4);
  background-color: var(--adm-surface-subtle);
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-md);
}

.adm-diff-preview-card__head {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-2);
  margin-bottom: var(--adm-space-2);
}

.adm-diff-kicker {
  font-size: 0.6875rem;
  color: var(--adm-text-subtle);
  letter-spacing: 0.05em;
}

.adm-diff-preview-card__title {
  margin: 0;
  font-size: 1rem;
  font-weight: 600;
  color: var(--adm-text);
}

.adm-diff-preview-card__sub {
  margin: 4px 0 0;
  font-size: 0.8125rem;
  color: var(--adm-text-muted);
}

.adm-diff-section-title {
  margin: 0 0 var(--adm-space-2);
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--adm-text);
}

.adm-diff-empty {
  margin: 0;
  padding: var(--adm-space-4);
  border: 1px dashed var(--adm-border);
  border-radius: var(--adm-radius-md);
  color: var(--adm-text-subtle);
  font-size: 0.8125rem;
}

.adm-diff-list {
  list-style: none;
  margin: 0;
  padding: 0;
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-3);
}

.adm-diff-row {
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-md);
  padding: var(--adm-space-3);
  background-color: var(--adm-surface);
}

.adm-diff-row__head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-2);
  margin-bottom: var(--adm-space-2);
}

.adm-diff-row__path {
  font-size: 0.75rem;
  color: var(--adm-text);
  word-break: break-all;
}

.adm-diff-row__cols {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: var(--adm-space-2);

  @media (max-width: 640px) {
    grid-template-columns: 1fr;
  }
}

.adm-diff-cell {
  padding: var(--adm-space-2);
  border-radius: var(--adm-radius-sm);
  border: 1px solid var(--adm-border);
  min-width: 0;
}

.adm-diff-cell--before {
  background-color: var(--adm-surface-subtle);
}

.adm-diff-cell--after {
  background-color: var(--adm-accent-subtle);
}

.adm-diff-cell__lbl {
  display: block;
  font-size: 0.6875rem;
  color: var(--adm-text-subtle);
  margin-bottom: 2px;
}

.adm-diff-cell__val {
  margin: 0;
  font-size: 0.75rem;
  color: var(--adm-text);
  white-space: pre-wrap;
  word-break: break-word;
}
</style>
