<template>
  <div class="adm-pubbar">
    <div class="adm-pubbar__status">
      <div class="adm-pubbar__badges">
        <AdmBadge :tone="statusTone" dot>{{ statusLabel }}</AdmBadge>
        <AdmBadge v-if="record?.hasUnpublishedChanges || isDirty" tone="warning" dot>
          {{ isDirty ? 'Unsaved edits' : 'Unpublished draft' }}
        </AdmBadge>
        <AdmBadge tone="neutral" mono>v{{ record?.version ?? 1 }}</AdmBadge>
      </div>

      <p class="adm-pubbar__meta font-mono">
        <span>Updated {{ formatTimestamp(record?.updatedAt ?? null) }}</span>
        <span aria-hidden="true">·</span>
        <span>Live {{ formatTimestamp(record?.publishedAt ?? null) }}</span>
      </p>
    </div>

    <div class="adm-pubbar__actions">
      <AdmButton
        type="button"
        variant="ghost"
        size="sm"
        @click="$emit('preview')"
      >
        <Eye :size="14" aria-hidden="true" />
        <span>Diff &amp; Preview</span>
        <span v-if="diffCount > 0" class="adm-pubbar__count font-mono">{{ diffCount }}</span>
      </AdmButton>

      <AdmButton
        v-if="record?.hasUnpublishedChanges || isDirty"
        type="button"
        variant="ghost"
        size="sm"
        :disabled="busy || (!mutationsEnabled && !isDirty)"
        @click="$emit('discard')"
      >
        <RotateCcw :size="14" aria-hidden="true" />
        <span>Discard</span>
      </AdmButton>

      <AdmButton
        type="button"
        variant="secondary"
        size="sm"
        :loading="saving"
        :disabled="!mutationsEnabled || busy || !isDirty || !valid"
        @click="$emit('save')"
      >
        <Save :size="14" aria-hidden="true" />
        <span>Save Draft</span>
      </AdmButton>

      <AdmButton
        type="button"
        variant="primary"
        size="sm"
        :loading="publishing"
        :disabled="!mutationsEnabled || busy || !valid"
        @click="$emit('publish')"
      >
        <UploadCloud :size="14" aria-hidden="true" />
        <span>Publish</span>
      </AdmButton>
    </div>
  </div>

  <div v-if="hasConflict" class="adm-pubbar__alert adm-pubbar__alert--warn" role="alert">
    <AlertTriangle :size="16" aria-hidden="true" />
    <div class="adm-pubbar__alert-body">
      <p class="adm-pubbar__alert-title">Version conflict detected (HTTP / PG 40001)</p>
      <p class="adm-pubbar__alert-msg">{{ errorMessage }}</p>
    </div>
    <AdmButton type="button" variant="secondary" size="sm" @click="$emit('reload')">
      Reload latest
    </AdmButton>
  </div>

  <div v-else-if="errorMessage" class="adm-pubbar__alert adm-pubbar__alert--error" role="alert">
    <AlertCircle :size="16" aria-hidden="true" />
    <p class="adm-pubbar__alert-msg">{{ errorMessage }}</p>
  </div>

  <div v-if="validationIssues.length" class="adm-pubbar__validation" role="status">
    <p class="adm-pubbar__validation-title">
      Fix {{ validationIssues.length }} validation {{ validationIssues.length === 1 ? 'issue' : 'issues' }}:
    </p>
    <ul class="adm-pubbar__validation-list">
      <li v-for="issue in validationIssues.slice(0, 4)" :key="issue">{{ issue }}</li>
    </ul>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue';
import {
  AlertCircle,
  AlertTriangle,
  Eye,
  RotateCcw,
  Save,
  UploadCloud,
} from 'lucide-vue-next';
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import type { CmsRecord } from '@/admin/services/adminContentService';

const props = defineProps<{
  record: CmsRecord<Record<string, unknown>> | null;
  isDirty: boolean;
  valid: boolean;
  validationIssues: string[];
  diffCount: number;
  mutationsEnabled: boolean;
  saving: boolean;
  publishing: boolean;
  busy: boolean;
  hasConflict: boolean;
  errorMessage: string | null;
}>();

defineEmits<{
  (e: 'save'): void;
  (e: 'publish'): void;
  (e: 'discard'): void;
  (e: 'preview'): void;
  (e: 'reload'): void;
}>();

const statusTone = computed(() => {
  const s = props.record?.status;
  if (s === 'published') return 'published' as const;
  if (s === 'archived') return 'neutral' as const;
  return 'draft' as const;
});

const statusLabel = computed(() => {
  const s = props.record?.status ?? 'draft';
  return s.charAt(0).toUpperCase() + s.slice(1);
});

function formatTimestamp(iso: string | null): string {
  if (!iso) return 'Never';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '—';
  return d.toLocaleString(undefined, {
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
}
</script>

<style scoped lang="scss">
.adm-pubbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-3);
  padding: var(--adm-space-3) var(--adm-space-4);
  background-color: var(--adm-surface);
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-lg);
}

.adm-pubbar__status {
  display: flex;
  flex-direction: column;
  gap: 4px;
  min-width: 0;
}

.adm-pubbar__badges {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--adm-space-2);
}

.adm-pubbar__meta {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  margin: 0;
  font-size: 0.72rem;
  color: var(--adm-text-subtle);
}

.adm-pubbar__actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--adm-space-2);
}

.adm-pubbar__count {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 18px;
  height: 18px;
  padding: 0 5px;
  border-radius: var(--adm-radius-full);
  background-color: var(--adm-accent-subtle);
  color: var(--adm-accent);
  font-size: 0.6875rem;
}

.adm-pubbar__alert {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--adm-space-3);
  margin-top: var(--adm-space-3);
  padding: var(--adm-space-3) var(--adm-space-4);
  border-radius: var(--adm-radius-md);
  font-size: 0.8125rem;
}

.adm-pubbar__alert--warn {
  background-color: var(--adm-warn-bg);
  border: 1px solid var(--adm-warn-border);
  color: var(--adm-warn-text);
}

.adm-pubbar__alert--error {
  background-color: var(--adm-danger-bg);
  border: 1px solid var(--adm-danger-border);
  color: var(--adm-danger-text);
}

.adm-pubbar__alert-body {
  flex: 1 1 220px;
}

.adm-pubbar__alert-title {
  margin: 0;
  font-weight: 600;
}

.adm-pubbar__alert-msg {
  margin: 2px 0 0;
  font-size: 0.75rem;
}

.adm-pubbar__validation {
  margin-top: var(--adm-space-3);
  padding: var(--adm-space-3) var(--adm-space-4);
  border-radius: var(--adm-radius-md);
  background-color: var(--adm-danger-bg);
  border: 1px solid var(--adm-danger-border);
  color: var(--adm-danger-text);
  font-size: 0.75rem;
}

.adm-pubbar__validation-title {
  margin: 0 0 4px;
  font-weight: 600;
}

.adm-pubbar__validation-list {
  margin: 0;
  padding-left: 18px;
}
</style>
