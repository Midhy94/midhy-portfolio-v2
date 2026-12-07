<template>
  <AdminLayout>
    <div class="adm-editor-page">
      <header class="adm-editor-header">
        <div>
          <p class="adm-editor-kicker font-mono">Phase D.3.2 · Career Timeline</p>
          <h1 class="adm-editor-title">Career &amp; Experience</h1>
          <p class="adm-editor-sub">
            Manage work history entries, highlights (up to 6), ordering, and publication status.
          </p>
        </div>

        <div class="adm-editor-header-actions">
          <RouterLink to="/admin/credentials" class="adm-subroute-link">
            Open Credentials
          </RouterLink>
          <AdmButton type="button" variant="secondary" size="sm" :loading="isLoading" :disabled="ctrl.isBusy.value || isReordering || isCreating" @click="loadAll">
            <RefreshCw :size="14" aria-hidden="true" />
            <span>Refresh</span>
          </AdmButton>
          <AdmButton
            type="button"
            variant="primary"
            size="sm"
            :disabled="!ctrl.gateState.value.enabled || isCreating || ctrl.isBusy.value || isReordering"
            @click="createNewItem"
          >
            <Plus :size="14" aria-hidden="true" />
            <span>Add Role</span>
          </AdmButton>
        </div>
      </header>

      <AdmReleaseGateBanner />

      <div v-if="isLoading" class="adm-loading-stack" aria-busy="true">
        <div v-for="n in 4" :key="n" class="adm-skeleton-block" />
      </div>

      <div v-else-if="loadError" class="adm-error-box" role="alert">
        <span>{{ loadError }}</span>
        <AdmButton type="button" variant="secondary" size="sm" @click="loadAll">Retry</AdmButton>
      </div>

      <div v-else-if="records.length === 0" class="adm-empty-state">
        No experience records found yet.
      </div>

      <div v-else class="adm-split-workspace">
        <aside class="adm-record-rail" aria-label="Experience timeline list">
          <div class="adm-record-rail__head">
            <h2 class="adm-record-rail__title">Timeline ({{ records.length }})</h2>
          </div>

          <ul class="adm-record-list">
            <li v-for="(rec, idx) in records" :key="rec.id" class="adm-order-row">
              <button
                type="button"
                class="adm-record-item"
                :class="{ 'is-active': selectedId === rec.id }"
                :disabled="ctrl.isBusy.value || isReordering || isCreating"
                @click="selectRecord(rec.id)"
              >
                <div class="adm-record-item__body">
                  <span class="adm-record-item__name">
                    {{ String(rec.draftData.company || 'Untitled Role') }}
                  </span>
                  <span class="adm-record-item__meta font-mono">
                    <span>{{ String(rec.draftData.period || 'Period') }}</span>
                    <span>· #{{ idx + 1 }}</span>
                  </span>
                </div>
                <AdmBadge
                  v-if="rec.hasUnpublishedChanges || (selectedId === rec.id && ctrl.isDirty.value)"
                  tone="warning"
                  dot
                >
                  Draft
                </AdmBadge>
                <AdmBadge v-else :tone="rec.status === 'published' ? 'published' : 'neutral'" dot>
                  {{ rec.status }}
                </AdmBadge>
              </button>

              <div class="adm-record-item__order-btns">
                <button
                  type="button"
                  class="adm-order-btn"
                  :disabled="!ctrl.gateState.value.enabled || idx === 0 || isReordering || ctrl.isBusy.value"
                  :aria-label="`Move ${String(rec.draftData.company || 'item')} up`"
                  @click="moveItem(idx, -1)"
                >
                  <ChevronUp :size="13" aria-hidden="true" />
                </button>
                <button
                  type="button"
                  class="adm-order-btn"
                  :disabled="!ctrl.gateState.value.enabled || idx === records.length - 1 || isReordering || ctrl.isBusy.value"
                  :aria-label="`Move ${String(rec.draftData.company || 'item')} down`"
                  @click="moveItem(idx, 1)"
                >
                  <ChevronDown :size="13" aria-hidden="true" />
                </button>
              </div>
            </li>
          </ul>
        </aside>

        <div v-if="requestedMissingId" class="adm-missing-record" role="alert">
          <h2>Requested experience record unavailable</h2>
          <p>
            No experience record matches requested ID <code class="font-mono">{{ requestedMissingId }}</code>.
            Select an item from the timeline rail or explicitly load the first available role below.
          </p>
          <AdmButton type="button" variant="secondary" size="sm" @click="clearMissingSelection">
            Select first available record
          </AdmButton>
        </div>

        <section
          v-else-if="selectedRecord"
          :key="selectedRecord.id"
          class="adm-card"
          aria-label="Edit experience entry"
        >
          <AdmPublishToolbar
            :record="selectedRecord"
            :is-dirty="ctrl.isDirty.value"
            :valid="ctrl.validation.value.valid"
            :validation-issues="ctrl.validation.value.issueList"
            :diff-count="ctrl.diffEntries.value.length"
            :mutations-enabled="ctrl.gateState.value.enabled"
            :saving="ctrl.isSaving.value"
            :publishing="ctrl.isPublishing.value"
            :busy="ctrl.isBusy.value"
            :has-conflict="ctrl.hasConflict.value"
            :has-uncertain-outcome="ctrl.hasUncertainOutcome.value"
            :can-save="ctrl.canSaveDraft.value"
            :can-publish="ctrl.canPublish.value"
            :can-discard="ctrl.canDiscardDraft.value"
            :can-revert-local="ctrl.canRevertLocal.value"
            :active-action="ctrl.activeOperation.value?.action ?? null"
            :record-title="String(d.company || 'Experience')"
            :short-id="formatShortRecordId(selectedRecord.id)"
            :error-message="ctrl.actionError.value"
            @save="ctrl.saveDraft()"
            @publish="ctrl.publishCurrent()"
            @discard="ctrl.discardChanges()"
            @revert="ctrl.revertLocalEdits()"
            @preview="diffOpen = true"
            @reload="ctrl.reloadOnConflict()"
          />

          <fieldset :disabled="ctrl.isBusy.value" class="adm-form-fieldset">
            <div>
              <p class="adm-field-group-label font-mono">Role Metadata</p>
              <div class="adm-field-grid">
                <AdmInput v-model="d.company" label="Company / Organization" :error="err('company')" required />
                <AdmInput v-model="d.role" label="Role Title" :error="err('role')" required />
                <AdmInput v-model="d.period" label="Period" :error="err('period')" placeholder="2023 — Present" required />
                <AdmInput v-model="d.slugKey" label="Slug Key" :error="err('slugKey')" mono required />
              </div>
            </div>

            <div>
              <p class="adm-field-group-label font-mono">Role Description &amp; Visibility</p>
              <div class="adm-field-grid">
                <div class="adm-field-full">
                  <AdmTextarea v-model="d.description" label="Role Description" :rows="4" :error="err('description')" required />
                </div>
                <div class="adm-field-full">
                  <AdmSwitch
                    id="exp-visible"
                    v-model="ctrl.localVisible.value"
                    label="Visible on site"
                    description="Controls whether this role renders in your About career timeline."
                  />
                </div>
              </div>
            </div>

            <div class="adm-repeat-list">
              <div class="adm-repeat-card__head">
                <h3 class="adm-card__title">Key Highlights (optional, max 6)</h3>
                <AdmButton
                  type="button"
                  variant="secondary"
                  size="sm"
                  :disabled="highlights.length >= 6 || ctrl.isBusy.value"
                  @click="addHighlight"
                >
                  <Plus :size="14" aria-hidden="true" />
                  <span>Add Highlight</span>
                </AdmButton>
              </div>

              <div v-for="(_hl, idx) in highlights" :key="`${selectedRecord.id}-hl-${idx}`" class="adm-inline-row">
                <AdmInput
                  :model-value="highlights[idx]"
                  :label="`Highlight ${idx + 1}`"
                  :error="err(`highlights.${idx}`)"
                  @update:model-value="setHighlight(idx, $event)"
                />
                <AdmButton
                  type="button"
                  variant="ghost"
                  size="sm"
                  aria-label="Remove highlight"
                  :disabled="ctrl.isBusy.value"
                  @click="removeHighlight(idx)"
                >
                  <Trash2 :size="14" aria-hidden="true" />
                </AdmButton>
              </div>
            </div>
          </fieldset>

          <div class="adm-lifecycle-footer">
            <span class="adm-card__sub font-mono">sort_order: {{ ctrl.localSortOrder.value }}</span>
            <div class="adm-lifecycle-actions">
              <AdmButton
                v-if="selectedRecord.status === 'published'"
                type="button"
                variant="ghost"
                size="sm"
                :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                @click="ctrl.unpublishCurrent()"
              >
                Unpublish
              </AdmButton>
              <AdmButton
                v-if="selectedRecord.status !== 'archived'"
                type="button"
                variant="ghost"
                size="sm"
                :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                @click="ctrl.archiveCurrent()"
              >
                Archive
              </AdmButton>
              <AdmButton
                v-if="selectedRecord.status !== 'published'"
                type="button"
                variant="danger"
                size="sm"
                :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                @click="ctrl.deleteCurrent()"
              >
                Delete
              </AdmButton>
            </div>
          </div>
        </section>
      </div>
    </div>

    <AdmDiffPreviewDialog
      :open="diffOpen"
      :diffs="ctrl.diffEntries.value"
      :preview-title="`${String(d.role || 'Role')} — ${String(d.company || 'Company')}`"
      :preview-subtitle="String(d.description || '')"
      :visible="ctrl.localVisible.value"
      @update:open="diffOpen = $event"
    />
  </AdminLayout>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { ChevronDown, ChevronUp, Plus, RefreshCw, Trash2 } from 'lucide-vue-next';
import AdminLayout from '@/admin/layouts/AdminLayout.vue';
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmInput from '@/admin/components/ui/AdmInput.vue';
import AdmSwitch from '@/admin/components/ui/AdmSwitch.vue';
import AdmTextarea from '@/admin/components/ui/AdmTextarea.vue';
import AdmReleaseGateBanner from '@/admin/components/editors/AdmReleaseGateBanner.vue';
import AdmPublishToolbar from '@/admin/components/editors/AdmPublishToolbar.vue';
import AdmDiffPreviewDialog from '@/admin/components/editors/AdmDiffPreviewDialog.vue';
import { useAdminToast } from '@/admin/composables/useAdminToast';
import { useAdminRecordSelection } from '@/admin/composables/useAdminRecordSelection';
import { useCmsRecordController } from '@/admin/composables/useCmsRecordController';
import {
  classifyCmsError,
  createCmsDraft,
  fetchCmsRecords,
  formatShortRecordId,
  reorderCmsRecords,
  type CmsRecord,
} from '@/admin/services/adminContentService';

const { pushToast } = useAdminToast();

const isLoading = ref(true);
const isCreating = ref(false);
const isReordering = ref(false);
const loadError = ref<string | null>(null);
const records = ref<CmsRecord<Record<string, unknown>>[]>([]);
const diffOpen = ref(false);

const {
  selectedId,
  selectedRecord,
  requestedMissingId,
  syncSelectionWithRecords,
  selectRecord,
  clearMissingSelection,
  selectCreatedRecord,
  handleRecordDeleted,
} = useAdminRecordSelection({
  records,
  isDirty: () => ctrl.isDirty.value,
  isBusy: () => ctrl.isBusy.value || isReordering.value || isCreating.value,
  itemNoun: 'experience record',
});

const ctrl = useCmsRecordController({
  table: 'experience_items',
  selectedRecord,
  onRecordUpdated: (updated) => {
    records.value = records.value.map((r) => (r.id === updated.id ? updated : r));
  },
  onRecordDeleted: (deletedId) => {
    records.value = records.value.filter((r) => r.id !== deletedId);
    void handleRecordDeleted(deletedId);
  },
  onReloadRequested: async () => {
    await loadAll();
  },
});

// eslint-disable-next-line @typescript-eslint/no-explicit-any
const d = computed(() => ctrl.localDraft.value as Record<string, any>);

watch(
  selectedRecord,
  (rec) => {
    ctrl.syncFromRecord(rec);
  },
  { immediate: true }
);

const highlights = computed(() =>
  Array.isArray(d.value.highlights) ? (d.value.highlights as string[]) : []
);

function err(path: string): string | undefined {
  return ctrl.validation.value.fieldErrors[path];
}

function addHighlight() {
  const next = highlights.value.slice();
  if (next.length >= 6) return;
  next.push('Key design contribution');
  d.value.highlights = next;
}

function setHighlight(idx: number, val: string) {
  const next = highlights.value.slice();
  next[idx] = val;
  d.value.highlights = next;
}

function removeHighlight(idx: number) {
  const next = highlights.value.slice();
  next.splice(idx, 1);
  if (next.length === 0) {
    delete d.value.highlights;
  } else {
    d.value.highlights = next;
  }
}

async function createNewItem() {
  if (!ctrl.gateState.value.enabled || ctrl.isBusy.value) return;
  isCreating.value = true;
  try {
    const nextOrder = records.value.length + 1;
    const created = await createCmsDraft('experience_items', {
      sortOrder: nextOrder,
      isVisible: true,
      draftData: {
        slugKey: `role-${Date.now().toString(36)}`,
        company: 'New Organization',
        period: '2026',
        role: 'Lead Product Designer',
        description: 'Summarize scope, leadership responsibilities, and shipped outcomes.',
      },
    });
    records.value = [...records.value, created];
    await selectCreatedRecord(created.id);
    pushToast({ title: 'Draft role created', tone: 'success' });
  } catch (error) {
    pushToast({ title: 'Could not create item', description: classifyCmsError(error).message, tone: 'danger' });
  } finally {
    isCreating.value = false;
  }
}

async function moveItem(index: number, delta: -1 | 1) {
  if (!ctrl.gateState.value.enabled || ctrl.isBusy.value) return;
  const target = index + delta;
  if (target < 0 || target >= records.value.length) return;

  const prev = records.value.slice();
  const reordered = records.value.slice();
  const [moved] = reordered.splice(index, 1);
  reordered.splice(target, 0, moved);
  records.value = reordered;
  isReordering.value = true;

  try {
    await reorderCmsRecords('experience_items', reordered);
    await loadAll();
    pushToast({ title: 'Timeline order saved', tone: 'success' });
  } catch (error) {
    records.value = prev;
    pushToast({ title: 'Reorder failed', description: classifyCmsError(error).message, tone: 'danger' });
  } finally {
    isReordering.value = false;
  }
}

async function loadAll() {
  isLoading.value = true;
  loadError.value = null;
  try {
    const fetched = await fetchCmsRecords('experience_items');
    records.value = fetched;
    await syncSelectionWithRecords(fetched);
    if (selectedRecord.value) {
      ctrl.syncFromRecord(selectedRecord.value);
    }
  } catch (error) {
    const mapped = classifyCmsError(error);
    loadError.value = mapped.message;
  } finally {
    isLoading.value = false;
  }
}

onMounted(() => {
  void loadAll();
});
</script>

<style scoped lang="scss">
@use '@/admin/styles/admin-editor-shared';

.adm-subroute-link {
  display: inline-flex;
  align-items: center;
  padding: 6px 12px;
  border-radius: var(--adm-radius-md);
  border: 1px solid var(--adm-border);
  background-color: var(--adm-surface);
  color: var(--adm-text);
  font-size: 0.78rem;
  font-weight: 500;
  text-decoration: none;

  &:hover {
    background-color: var(--adm-surface-subtle);
  }
}

.adm-order-row {
  display: flex;
  align-items: stretch;
  gap: 6px;

  > .adm-record-item {
    flex: 1 1 auto;
    min-width: 0;
  }
}

.adm-inline-row {
  display: flex;
  align-items: flex-end;
  gap: var(--adm-space-2);

  > :first-child {
    flex: 1 1 auto;
    min-width: 0;
  }
}
</style>
