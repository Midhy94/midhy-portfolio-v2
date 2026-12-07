<template>
  <AdminLayout>
    <div class="adm-editor-page">
      <header class="adm-editor-header">
        <div>
          <p class="adm-editor-kicker font-mono">Phase D.3.4 · Credentials</p>
          <h1 class="adm-editor-title">Achievements, Education, Certifications &amp; Languages</h1>
          <p class="adm-editor-sub">
            Structured credential management across all four kinds with category filtering, search, and safe ordering.
          </p>
        </div>

        <div class="adm-editor-header-actions">
          <RouterLink to="/admin/experience" class="adm-subroute-link">
            Career Timeline
          </RouterLink>
          <AdmButton type="button" variant="secondary" size="sm" :loading="isLoading" :disabled="ctrl.isBusy.value || isReordering || isCreating" @click="loadAll">
            <RefreshCw :size="14" aria-hidden="true" />
            <span>Refresh</span>
          </AdmButton>
        </div>
      </header>

      <AdmReleaseGateBanner />

      <div class="adm-cred-controls">
        <div class="adm-tabs" role="tablist" aria-label="Filter credentials by category">
          <button
            v-for="tab in kindTabs"
            :key="tab.value"
            type="button"
            role="tab"
            :aria-selected="kindFilter === tab.value"
            class="adm-tab"
            :class="{ 'is-active': kindFilter === tab.value }"
            @click="kindFilter = tab.value"
          >
            {{ tab.label }}
          </button>
        </div>

        <div class="adm-cred-tools">
          <AdmInput v-model="searchQuery" label="Search credentials" placeholder="Filter by title, issuer, degree..." />
          <div class="adm-cred-add">
            <AdmSelect
              v-model="newKind"
              label="New item kind"
              :options="kindCreateOptions"
              :disabled="ctrl.isBusy.value || isCreating"
            />
            <AdmButton
              type="button"
              variant="primary"
              size="sm"
              :disabled="!ctrl.gateState.value.enabled || isCreating || ctrl.isBusy.value || isReordering"
              @click="createCredential"
            >
              <Plus :size="14" aria-hidden="true" />
              <span>Add</span>
            </AdmButton>
          </div>
        </div>
      </div>

      <div v-if="isLoading" class="adm-loading-stack" aria-busy="true">
        <div v-for="n in 4" :key="n" class="adm-skeleton-block" />
      </div>

      <div v-else-if="loadError" class="adm-error-box" role="alert">
        <span>{{ loadError }}</span>
        <AdmButton type="button" variant="secondary" size="sm" @click="loadAll">Retry</AdmButton>
      </div>

      <div v-else-if="filteredRecords.length === 0" class="adm-empty-state">
        No credentials match the active filter.
      </div>

      <div v-else class="adm-split-workspace">
        <aside class="adm-record-rail" aria-label="Credential items list">
          <div class="adm-record-rail__head">
            <h2 class="adm-record-rail__title">Items ({{ filteredRecords.length }})</h2>
          </div>

          <ul class="adm-record-list">
            <li v-for="rec in filteredRecords" :key="rec.id" class="adm-order-row">
              <button
                type="button"
                class="adm-record-item"
                :class="{ 'is-active': selectedId === rec.id }"
                :disabled="ctrl.isBusy.value || isReordering || isCreating"
                @click="selectRecord(rec.id)"
              >
                <div class="adm-record-item__body">
                  <span class="adm-record-item__name">{{ credentialSummary(rec) }}</span>
                  <span class="adm-record-item__meta font-mono">
                    <span>{{ rec.kind }}</span>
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

              <div v-if="kindFilter === 'all' && !searchQuery.trim()" class="adm-record-item__order-btns">
                <button
                  type="button"
                  class="adm-order-btn"
                  :disabled="!ctrl.gateState.value.enabled || indexInAll(rec.id) === 0 || isReordering || ctrl.isBusy.value"
                  :aria-label="`Move ${credentialSummary(rec)} up`"
                  @click="moveItem(indexInAll(rec.id), -1)"
                >
                  <ChevronUp :size="13" aria-hidden="true" />
                </button>
                <button
                  type="button"
                  class="adm-order-btn"
                  :disabled="!ctrl.gateState.value.enabled || indexInAll(rec.id) === records.length - 1 || isReordering || ctrl.isBusy.value"
                  :aria-label="`Move ${credentialSummary(rec)} down`"
                  @click="moveItem(indexInAll(rec.id), 1)"
                >
                  <ChevronDown :size="13" aria-hidden="true" />
                </button>
              </div>
            </li>
          </ul>
        </aside>

        <div v-if="requestedMissingId" class="adm-missing-record" role="alert">
          <h2>Requested credential unavailable</h2>
          <p>
            No credential record matches requested ID <code class="font-mono">{{ requestedMissingId }}</code>.
            Choose an item from the list or explicitly load the first available credential.
          </p>
          <AdmButton type="button" variant="secondary" size="sm" @click="clearMissingSelection">
            Select first available credential
          </AdmButton>
        </div>

        <section v-else-if="selectedRecord" :key="selectedRecord.id" class="adm-card" aria-label="Edit credential item">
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
            :record-title="credentialSummary(selectedRecord)"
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

          <div class="adm-section-banner">
            <div>
              <h2 class="adm-card__title">{{ credentialSummary(selectedRecord) }}</h2>
              <p class="adm-card__sub font-mono">kind: {{ ctrl.localKind.value }}</p>
            </div>
            <AdmSwitch
              id="cred-visible"
              v-model="ctrl.localVisible.value"
              label="Visible on site"
            />
          </div>

          <!-- Kind-specific fields -->
          <div v-if="ctrl.localKind.value === 'achievement'" class="adm-field-grid">
            <AdmInput v-model="d.slugKey" label="Slug Key" :error="err('slugKey')" mono required />
            <AdmInput v-model="d.metric" label="Metric Highlight" :error="err('metric')" required />
            <div class="adm-field-full">
              <AdmInput v-model="d.title" label="Achievement Title" :error="err('title')" required />
            </div>
            <div class="adm-field-full">
              <AdmTextarea v-model="d.detail" label="Detail" :rows="3" :error="err('detail')" required />
            </div>
          </div>

          <div v-else-if="ctrl.localKind.value === 'education'" class="adm-field-grid">
            <AdmInput v-model="d.slugKey" label="Slug Key" :error="err('slugKey')" mono required />
            <AdmInput v-model="d.year" label="Year / Period" :error="err('year')" required />
            <div class="adm-field-full">
              <AdmInput v-model="d.degree" label="Degree / Program" :error="err('degree')" required />
            </div>
            <div class="adm-field-full">
              <AdmInput v-model="d.institution" label="Institution" :error="err('institution')" required />
            </div>
          </div>

          <div v-else-if="ctrl.localKind.value === 'certification'" class="adm-field-grid">
            <AdmInput v-model="d.slugKey" label="Slug Key" :error="err('slugKey')" mono required />
            <AdmSelect
              v-model="d.status"
              label="Completion Status"
              :options="certStatusOptions"
            />
            <div class="adm-field-full">
              <AdmInput v-model="d.title" label="Certification Title" :error="err('title')" required />
            </div>
            <div class="adm-field-full">
              <AdmInput v-model="d.issuer" label="Issuing Body" :error="err('issuer')" required />
            </div>
          </div>

          <div v-else-if="ctrl.localKind.value === 'language'" class="adm-field-grid">
            <AdmInput v-model="d.name" label="Language Name" :error="err('name')" required />
            <AdmInput v-model="d.proficiency" label="Proficiency Level" :error="err('proficiency')" required />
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
      :preview-title="selectedRecord ? credentialSummary(selectedRecord) : 'Credential'"
      :preview-subtitle="String(d.detail || d.institution || d.issuer || d.proficiency || '')"
      :visible="ctrl.localVisible.value"
      @update:open="diffOpen = $event"
    />
  </AdminLayout>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { ChevronDown, ChevronUp, Plus, RefreshCw } from 'lucide-vue-next';
import AdminLayout from '@/admin/layouts/AdminLayout.vue';
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmInput from '@/admin/components/ui/AdmInput.vue';
import AdmSelect from '@/admin/components/ui/AdmSelect.vue';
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
  type CredentialKind,
} from '@/admin/services/adminContentService';

const { pushToast } = useAdminToast();

const isLoading = ref(true);
const isCreating = ref(false);
const isReordering = ref(false);
const loadError = ref<string | null>(null);
const records = ref<CmsRecord<Record<string, unknown>>[]>([]);
const kindFilter = ref<'all' | CredentialKind>('all');
const newKind = ref<CredentialKind>('achievement');
const searchQuery = ref('');
const diffOpen = ref(false);

const kindTabs = [
  { value: 'all', label: 'All' },
  { value: 'achievement', label: 'Achievements' },
  { value: 'education', label: 'Education' },
  { value: 'certification', label: 'Certifications' },
  { value: 'language', label: 'Languages' },
] as const;

const kindCreateOptions = [
  { value: 'achievement', label: 'Achievement' },
  { value: 'education', label: 'Education' },
  { value: 'certification', label: 'Certification' },
  { value: 'language', label: 'Language' },
];

const certStatusOptions = [
  { value: 'Completed', label: 'Completed' },
  { value: 'In Progress', label: 'In Progress' },
];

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
  itemNoun: 'credential',
});

const filteredRecords = computed(() => {
  const q = searchQuery.value.trim().toLowerCase();
  return records.value.filter((rec) => {
    if (kindFilter.value !== 'all' && rec.kind !== kindFilter.value) return false;
    if (!q) return true;
    return JSON.stringify(rec.draftData).toLowerCase().includes(q);
  });
});

const ctrl = useCmsRecordController({
  table: 'credential_items',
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

function credentialSummary(rec: CmsRecord<Record<string, unknown>>): string {
  const data = rec.draftData;
  return String(data.title ?? data.degree ?? data.name ?? rec.kind ?? 'Credential');
}

function err(path: string): string | undefined {
  return ctrl.validation.value.fieldErrors[path];
}

function indexInAll(id: string): number {
  return records.value.findIndex((r) => r.id === id);
}

async function createCredential() {
  if (!ctrl.gateState.value.enabled || ctrl.isBusy.value) return;
  isCreating.value = true;
  try {
    const created = await createCmsDraft('credential_items', {
      kind: newKind.value,
      sortOrder: records.value.length + 1,
      isVisible: true,
      draftData: templateForKind(newKind.value),
    });
    records.value = [...records.value, created];
    await selectCreatedRecord(created.id);
    pushToast({ title: 'Draft credential created', tone: 'success' });
  } catch (error) {
    pushToast({ title: 'Creation failed', description: classifyCmsError(error).message, tone: 'danger' });
  } finally {
    isCreating.value = false;
  }
}

async function moveItem(index: number, delta: -1 | 1) {
  if (!ctrl.gateState.value.enabled || ctrl.isBusy.value || index < 0) return;
  const target = index + delta;
  if (target < 0 || target >= records.value.length) return;

  const prev = records.value.slice();
  const reordered = records.value.slice();
  const [moved] = reordered.splice(index, 1);
  reordered.splice(target, 0, moved);
  records.value = reordered;
  isReordering.value = true;

  try {
    await reorderCmsRecords('credential_items', reordered);
    await loadAll();
    pushToast({ title: 'Credential order saved', tone: 'success' });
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
    const fetched = await fetchCmsRecords('credential_items');
    records.value = fetched;
    await syncSelectionWithRecords(fetched);
    if (selectedRecord.value) {
      ctrl.syncFromRecord(selectedRecord.value);
    }
  } catch (error) {
    loadError.value = classifyCmsError(error).message;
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
}

.adm-cred-controls {
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-3);
}

.adm-cred-tools {
  display: grid;
  grid-template-columns: minmax(0, 1fr) auto;
  gap: var(--adm-space-3);
  align-items: end;

  @media (max-width: 720px) {
    grid-template-columns: 1fr;
  }
}

.adm-cred-add {
  display: flex;
  align-items: flex-end;
  gap: var(--adm-space-2);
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

.adm-section-banner {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-3);
  padding-bottom: var(--adm-space-3);
  border-bottom: 1px solid var(--adm-border);
}
</style>
