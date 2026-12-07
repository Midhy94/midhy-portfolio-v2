<template>
  <div class="adm-pubbar-wrap">
    <div class="adm-pubbar">
      <div class="adm-pubbar__status">
        <div class="adm-pubbar__badges">
          <AdmBadge :tone="statusTone" dot>{{ statusLabel }}</AdmBadge>
          <AdmBadge v-if="busy" tone="brand" mono>
            {{ busyLabel }}
          </AdmBadge>
          <AdmBadge v-else-if="isDirty" tone="warning" dot>
            Unsaved local edits
          </AdmBadge>
          <AdmBadge v-else-if="record?.hasUnpublishedChanges" tone="warning" dot>
            Saved unpublished draft
          </AdmBadge>
          <AdmBadge v-else-if="record?.status === 'published'" tone="published" mono>
            Clean · No pending draft
          </AdmBadge>
          <AdmBadge tone="neutral" mono>v{{ record?.version ?? 1 }}</AdmBadge>
          <span
            v-if="shortId"
            class="adm-pubbar__rec-id font-mono"
            :title="record?.id || shortId"
          >
            {{ recordTitle ? `${recordTitle} · ` : '' }}{{ shortId }}
          </span>
        </div>

        <p class="adm-pubbar__meta font-mono">
          <span>Updated {{ formatTimestamp(record?.updatedAt ?? null) }}</span>
          <span aria-hidden="true">·</span>
          <span>Live {{ formatTimestamp(record?.publishedAt ?? null) }}</span>
        </p>

        <p class="adm-pubbar__hint" :class="`is-${workflowHint.tone}`">
          {{ workflowHint.text }}
        </p>
      </div>

      <div class="adm-pubbar__actions">
        <AdmButton
          type="button"
          variant="ghost"
          size="sm"
          :disabled="busy"
          @click="$emit('preview')"
        >
          <Eye :size="14" aria-hidden="true" />
          <span>Diff &amp; Preview</span>
          <span v-if="diffCount > 0" class="adm-pubbar__count font-mono">{{ diffCount }}</span>
        </AdmButton>

        <AdmButton
          v-if="isDirty"
          type="button"
          variant="ghost"
          size="sm"
          :disabled="!canRevertEffective"
          @click="$emit('revert')"
        >
          <RotateCcw :size="14" aria-hidden="true" />
          <span>Revert unsaved edits</span>
        </AdmButton>

        <AdmButton
          v-else
          type="button"
          variant="ghost"
          size="sm"
          :disabled="!canDiscardEffective"
          @click="$emit('discard')"
        >
          <RotateCcw :size="14" aria-hidden="true" />
          <span>Discard unpublished draft</span>
        </AdmButton>

        <AdmButton
          type="button"
          variant="secondary"
          size="sm"
          :loading="saving"
          :disabled="!canSaveEffective"
          @click="$emit('save')"
        >
          <Save :size="14" aria-hidden="true" />
          <span>Save draft</span>
        </AdmButton>

        <AdmButton
          type="button"
          variant="primary"
          size="sm"
          :loading="publishing"
          :disabled="!canPublishEffective"
          :title="isDirty ? 'Save draft before publishing.' : undefined"
          @click="$emit('publish')"
        >
          <UploadCloud :size="14" aria-hidden="true" />
          <span>Publish changes</span>
        </AdmButton>
      </div>
    </div>

    <div
      v-if="hasConflict || hasUncertainOutcome"
      class="adm-pubbar__alert adm-pubbar__alert--warn"
      role="alert"
    >
      <AlertTriangle :size="16" aria-hidden="true" />
      <div class="adm-pubbar__alert-body">
        <p class="adm-pubbar__alert-title">
          {{
            hasUncertainOutcome
              ? 'Uncertain network outcome — reconciliation required'
              : 'Version conflict detected (HTTP / PG 40001)'
          }}
        </p>
        <p class="adm-pubbar__alert-msg">{{ errorMessage }}</p>
      </div>
      <AdmButton type="button" variant="secondary" size="sm" :disabled="busy" @click="$emit('reload')">
        Reload &amp; reconcile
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
import {
  hasPublishableChanges,
  type CmsRecord,
} from '@/admin/services/adminContentService';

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
  hasUncertainOutcome?: boolean;
  errorMessage: string | null;
  canSave?: boolean;
  canPublish?: boolean;
  canDiscard?: boolean;
  canRevertLocal?: boolean;
  activeAction?: string | null;
  recordTitle?: string;
  shortId?: string;
}>();

defineEmits<{
  (e: 'save'): void;
  (e: 'publish'): void;
  (e: 'discard'): void;
  (e: 'revert'): void;
  (e: 'preview'): void;
  (e: 'reload'): void;
}>();

const blocked = computed(
  () => props.busy || props.hasConflict || Boolean(props.hasUncertainOutcome)
);

const canSaveEffective = computed(() =>
  props.canSave !== undefined
    ? props.canSave
    : !blocked.value && props.mutationsEnabled && props.isDirty && props.valid
);

const canPublishEffective = computed(() => {
  if (props.canPublish !== undefined) return props.canPublish;
  if (blocked.value || !props.mutationsEnabled || props.isDirty || !props.valid) return false;
  return hasPublishableChanges(props.record);
});

const canDiscardEffective = computed(() => {
  if (props.canDiscard !== undefined) return props.canDiscard;
  return (
    !blocked.value &&
    props.mutationsEnabled &&
    !props.isDirty &&
    Boolean(props.record?.hasUnpublishedChanges && props.record?.publishedData !== null)
  );
});

const canRevertEffective = computed(() =>
  props.canRevertLocal !== undefined ? props.canRevertLocal : !props.busy && props.isDirty
);

const busyLabel = computed(() => {
  if (props.saving || props.activeAction === 'save') return 'Saving draft...';
  if (props.publishing || props.activeAction === 'publish') return 'Publishing...';
  if (props.activeAction === 'discard') return 'Discarding draft...';
  if (props.activeAction === 'reconcile') return 'Reloading record...';
  return 'Processing...';
});

const workflowHint = computed<{ tone: 'neutral' | 'warn' | 'info' | 'danger'; text: string }>(() => {
  if (props.hasConflict || props.hasUncertainOutcome) {
    return {
      tone: 'danger',
      text: 'Conflict or unverified network result — reload this record before saving or publishing.',
    };
  }
  if (props.busy) {
    return {
      tone: 'info',
      text: 'Operation locked in progress — inputs and record switching are temporarily disabled.',
    };
  }
  if (props.isDirty) {
    return {
      tone: 'warn',
      text: 'Local edits have not been saved yet. Click Save draft first; Publish remains disabled until saved.',
    };
  }
  if (props.record?.hasUnpublishedChanges) {
    return {
      tone: 'info',
      text: 'Saved draft differs from live site. Live public content stays unchanged until you click Publish changes.',
    };
  }
  if (props.record && props.record.status !== 'published') {
    return {
      tone: 'info',
      text: `Record is currently ${props.record.status}. Review and click Publish changes when ready to make it live.`,
    };
  }
  return {
    tone: 'neutral',
    text: 'Published and up to date — no unpublished changes.',
  };
});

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
.adm-pubbar-wrap {
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-2);
}

.adm-pubbar {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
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
  gap: 5px;
  min-width: 0;
  flex: 1 1 280px;
}

.adm-pubbar__badges {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--adm-space-2);
}

.adm-pubbar__rec-id {
  font-size: 0.72rem;
  color: var(--adm-text-muted);
  padding: 2px 7px;
  border-radius: var(--adm-radius-sm);
  background-color: var(--adm-surface-subtle);
  border: 1px solid var(--adm-border);
  max-width: 100%;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.adm-pubbar__meta {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  margin: 0;
  font-size: 0.72rem;
  color: var(--adm-text-subtle);
}

.adm-pubbar__hint {
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.4;
  color: var(--adm-text-muted);

  &.is-warn {
    color: var(--adm-warn-text);
  }
  &.is-info {
    color: var(--adm-accent);
  }
  &.is-danger {
    color: var(--adm-danger-text);
  }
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
  padding: var(--adm-space-3) var(--adm-space-4);
  border-radius: var(--adm-radius-md);
  background-color: var(--adm-warn-bg);
  border: 1px solid var(--adm-warn-border);
  color: var(--adm-warn-text);
  font-size: 0.78rem;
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
