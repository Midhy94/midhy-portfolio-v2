<template>
  <AdminLayout>
    <div class="adm-editor-page">
      <header class="adm-editor-header">
        <div>
          <p class="adm-editor-kicker font-mono">Phase D.4.2 · Portfolio Taxonomy</p>
          <h1 class="adm-editor-title">Project Categories</h1>
          <p class="adm-editor-sub">
            Manage portfolio &amp; archive categories, URL slugs, ordering, visibility, and dependency safety.
          </p>
        </div>

        <div class="adm-editor-header-actions">
          <AdmButton
            type="button"
            variant="secondary"
            size="sm"
            :loading="isLoading"
            :disabled="ctrl.isBusy.value || isReordering || isCreating"
            @click="loadAll"
          >
            <RefreshCw :size="14" aria-hidden="true" />
            <span>Refresh</span>
          </AdmButton>
          <AdmButton
            type="button"
            variant="primary"
            size="sm"
            :disabled="!ctrl.gateState.value.enabled || isCreating || ctrl.isBusy.value || isReordering"
            @click="createNewCategory"
          >
            <Plus :size="14" aria-hidden="true" />
            <span>New Category</span>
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
        No project categories found yet.
      </div>

      <div v-else class="adm-split-workspace">
        <aside class="adm-record-rail" aria-label="Project categories list">
          <div class="adm-record-rail__head">
            <h2 class="adm-record-rail__title">Categories ({{ filteredRecords.length }}/{{ records.length }})</h2>
          </div>

          <div class="adm-cat-filters">
            <AdmInput
              v-model="searchQuery"
              label="Search"
              placeholder="Label or slug…"
            />
            <AdmSelect
              v-model="statusFilter"
              label="Status"
              :options="statusFilterOptions"
            />
          </div>

          <p v-if="isFilterActive" class="adm-cat-reorder-note font-mono">
            Clear search/filter to reorder categories.
          </p>

          <div v-if="filteredRecords.length === 0" class="adm-cat-empty-filter">
            No categories match "{{ searchQuery || statusFilter }}".
          </div>

          <ul v-else class="adm-record-list">
            <li v-for="rec in filteredRecords" :key="rec.id" class="adm-order-row">
              <button
                type="button"
                class="adm-record-item"
                :class="{ 'is-active': selectedId === rec.id }"
                :disabled="ctrl.isBusy.value || isReordering || isCreating"
                @click="selectRecord(rec.id)"
              >
                <div class="adm-record-item__body">
                  <span class="adm-record-item__name">
                    {{ String(rec.draftData.label || 'Untitled Category') }}
                  </span>
                  <span class="adm-record-item__meta font-mono">
                    <span>/{{ rec.slug || '—' }}</span>
                    <span>· #{{ rec.sortOrder ?? 0 }}</span>
                  </span>
                  <span class="adm-record-item__meta font-mono">
                    <span>{{ getDependencyCounts(rec.id).draftProjects }} proj</span>
                    <span>· {{ getDependencyCounts(rec.id).draftPins }} pins</span>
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
                  :disabled="!ctrl.gateState.value.enabled || isFilterActive || getRecordIndex(rec.id) <= 0 || isReordering || ctrl.isBusy.value || ctrl.isDirty.value"
                  :aria-label="`Move ${String(rec.draftData.label || 'category')} up`"
                  @click="moveItem(getRecordIndex(rec.id), -1)"
                >
                  <ChevronUp :size="13" aria-hidden="true" />
                </button>
                <button
                  type="button"
                  class="adm-order-btn"
                  :disabled="!ctrl.gateState.value.enabled || isFilterActive || getRecordIndex(rec.id) >= records.length - 1 || isReordering || ctrl.isBusy.value || ctrl.isDirty.value"
                  :aria-label="`Move ${String(rec.draftData.label || 'category')} down`"
                  @click="moveItem(getRecordIndex(rec.id), 1)"
                >
                  <ChevronDown :size="13" aria-hidden="true" />
                </button>
              </div>
            </li>
          </ul>
        </aside>

        <div class="adm-editor-main">
          <div v-if="requestedMissingId" class="adm-error-box adm-missing-record-box" role="alert">
            <span>
              Requested category <code>{{ requestedMissingId }}</code> was not found or is no longer available.
            </span>
            <AdmButton type="button" variant="secondary" size="sm" @click="clearMissingSelection">
              Clear selection
            </AdmButton>
          </div>

          <div v-else-if="!selectedRecord" class="adm-empty-state">
            Select a category from the list to inspect or edit its settings.
          </div>

          <template v-else>
            <AdmPublishToolbar
              :record="selectedRecord"
              :is-dirty="ctrl.isDirty.value"
              :valid="ctrl.validation.value.valid"
              :validation-issues="ctrl.validation.value.issueList"
              :diff-count="ctrl.diffEntries.value.length"
              :busy="ctrl.isBusy.value"
              :saving="ctrl.isSaving.value"
              :publishing="ctrl.isPublishing.value"
              :mutations-enabled="ctrl.gateState.value.enabled"
              :has-conflict="ctrl.hasConflict.value"
              :has-uncertain-outcome="ctrl.hasUncertainOutcome.value"
              :can-save="ctrl.canSaveDraft.value"
              :can-publish="ctrl.canPublish.value"
              :can-discard="ctrl.canDiscardDraft.value"
              :can-revert-local="ctrl.canRevertLocal.value"
              :active-action="ctrl.activeOperation.value?.action ?? null"
              :record-title="String(selectedRecord.draftData.label || 'Untitled Category')"
              :short-id="formatShortRecordId(selectedRecord.id)"
              :error-message="ctrl.actionError.value"
              @save="ctrl.saveDraft()"
              @publish="ctrl.publishCurrent()"
              @discard="ctrl.discardChanges()"
              @revert="ctrl.revertLocalEdits()"
              @preview="diffOpen = true"
              @reload="ctrl.reloadOnConflict()"
            />

            <AdmEditorShell
              title="Category Details"
              description="Changes save to draft first and only affect the live portfolio after explicit publication."
            >
              <div class="adm-form-grid">
                <AdmInput
                  v-model="d.label"
                  label="Category Label"
                  required
                  placeholder="e.g. Fintech & Web3"
                  :error="err('label')"
                  hint="Displayed in public work & archive filters (1–50 characters)."
                />

                <AdmInput
                  v-model="ctrl.localSlug.value"
                  label="URL Slug"
                  required
                  placeholder="e.g. fintech"
                  :error="err('slug')"
                  hint="Lowercase letters, numbers, and hyphens only (1–40 chars). Not auto-rewritten when label changes."
                />

                <div
                  v-if="slugChangeWarning"
                  class="adm-cat-warning adm-form-grid__full"
                  role="status"
                >
                  <AlertTriangle :size="15" aria-hidden="true" />
                  <span>{{ slugChangeWarning }}</span>
                </div>

                <div class="adm-switch-row adm-form-grid__full">
                  <div>
                    <p class="adm-field-title">Visible on live portfolio</p>
                    <p class="adm-field-sub">
                      Draft visibility: <strong>{{ ctrl.localVisible.value ? 'Visible' : 'Hidden' }}</strong>
                      <template v-if="selectedRecord.publishedIsVisible !== null">
                        · Published visibility: <strong>{{ selectedRecord.publishedIsVisible ? 'Visible' : 'Hidden' }}</strong>
                      </template>
                    </p>
                  </div>
                  <AdmSwitch
                    v-model="ctrl.localVisible.value"
                    label="Category visibility"
                  />
                </div>
              </div>

              <div class="adm-cat-meta-grid">
                <div class="adm-cat-meta-card">
                  <p class="adm-cat-meta-card__label font-mono">RECORD IDENTITY</p>
                  <dl class="adm-cat-dl">
                    <div>
                      <dt>UUID</dt>
                      <dd class="font-mono">{{ selectedRecord.id }}</dd>
                    </div>
                    <div>
                      <dt>Sort Order</dt>
                      <dd class="font-mono">
                        Draft #{{ selectedRecord.sortOrder ?? 0 }}
                        <template v-if="selectedRecord.publishedSortOrder !== null">
                          · Live #{{ selectedRecord.publishedSortOrder }}
                        </template>
                      </dd>
                    </div>
                    <div>
                      <dt>Ordering Note</dt>
                      <dd>
                        Reordering in the list saves draft order across all rows via guarded RPC without auto-publishing unrelated drafts.
                      </dd>
                    </div>
                  </dl>
                </div>

                <div class="adm-cat-meta-card">
                  <p class="adm-cat-meta-card__label font-mono">RELATIONSHIP INTEGRITY</p>
                  <dl class="adm-cat-dl">
                    <div>
                      <dt>Linked Projects</dt>
                      <dd class="font-mono">
                        {{ selectedDeps.draftProjects }} draft · {{ selectedDeps.publishedProjects }} published
                      </dd>
                    </div>
                    <div>
                      <dt>Linked Archive Pins</dt>
                      <dd class="font-mono">
                        {{ selectedDeps.draftPins }} draft · {{ selectedDeps.publishedPins }} published
                      </dd>
                    </div>
                    <div v-if="dependencyGuardReason">
                      <dt>Protection</dt>
                      <dd>{{ dependencyGuardReason }}</dd>
                    </div>
                  </dl>
                </div>
              </div>

              <div class="adm-lifecycle-bar">
                <AdmButton
                  v-if="selectedRecord.status === 'published'"
                  type="button"
                  variant="secondary"
                  size="sm"
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value || hasPublishedDependencies"
                  :title="hasPublishedDependencies ? dependencyGuardReason ?? undefined : undefined"
                  @click="ctrl.unpublishCurrent()"
                >
                  Unpublish
                </AdmButton>
                <AdmButton
                  v-if="selectedRecord.status !== 'archived'"
                  type="button"
                  variant="secondary"
                  size="sm"
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value || hasPublishedDependencies"
                  :title="hasPublishedDependencies ? dependencyGuardReason ?? undefined : undefined"
                  @click="ctrl.archiveCurrent()"
                >
                  Archive
                </AdmButton>
                <AdmButton
                  v-if="selectedRecord.status !== 'published'"
                  type="button"
                  variant="danger"
                  size="sm"
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value || hasAnyDependencies"
                  :title="hasAnyDependencies ? dependencyGuardReason ?? undefined : undefined"
                  @click="ctrl.deleteCurrent()"
                >
                  <Trash2 :size="14" aria-hidden="true" />
                  <span>Delete Draft</span>
                </AdmButton>
              </div>
            </AdmEditorShell>
          </template>
        </div>
      </div>
    </div>

    <AdmDiffPreviewDialog
      v-model:open="diffOpen"
      :record-title="String(selectedRecord?.draftData?.label || 'Category')"
      :diffs="ctrl.diffEntries.value"
      :preview-title="String(d.label || 'Untitled Category')"
      :preview-subtitle="`/${ctrl.localSlug.value || 'slug'} · Sort #${selectedRecord?.sortOrder ?? 0}`"
    />
  </AdminLayout>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { AlertTriangle, ChevronDown, ChevronUp, Plus, RefreshCw, Trash2 } from 'lucide-vue-next';
import AdmDiffPreviewDialog from '@/admin/components/editors/AdmDiffPreviewDialog.vue';
import AdmPublishToolbar from '@/admin/components/editors/AdmPublishToolbar.vue';
import AdmReleaseGateBanner from '@/admin/components/editors/AdmReleaseGateBanner.vue';
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmEditorShell from '@/admin/components/ui/AdmEditorShell.vue';
import AdmInput from '@/admin/components/ui/AdmInput.vue';
import AdmSelect from '@/admin/components/ui/AdmSelect.vue';
import AdmSwitch from '@/admin/components/ui/AdmSwitch.vue';
import { useAdminRecordSelection } from '@/admin/composables/useAdminRecordSelection';
import { useAdminToast } from '@/admin/composables/useAdminToast';
import { useCmsRecordController } from '@/admin/composables/useCmsRecordController';
import AdminLayout from '@/admin/layouts/AdminLayout.vue';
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
const projectsList = ref<CmsRecord<Record<string, unknown>>[]>([]);
const archivePinsList = ref<CmsRecord<Record<string, unknown>>[]>([]);
const searchQuery = ref('');
const statusFilter = ref<'all' | 'draft' | 'published' | 'archived' | 'dirty'>('all');
const diffOpen = ref(false);

const statusFilterOptions = [
  { label: 'All statuses', value: 'all' },
  { label: 'Published', value: 'published' },
  { label: 'Draft only', value: 'draft' },
  { label: 'Has unpublished changes', value: 'dirty' },
  { label: 'Archived', value: 'archived' },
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
  itemNoun: 'category record',
});

const ctrl = useCmsRecordController({
  table: 'project_categories',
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

const isFilterActive = computed(
  () => searchQuery.value.trim().length > 0 || statusFilter.value !== 'all'
);

const filteredRecords = computed(() => {
  const q = searchQuery.value.trim().toLowerCase();
  return records.value.filter((rec) => {
    if (statusFilter.value === 'dirty' && !rec.hasUnpublishedChanges) return false;
    if (
      statusFilter.value !== 'all' &&
      statusFilter.value !== 'dirty' &&
      rec.status !== statusFilter.value
    ) {
      return false;
    }
    if (!q) return true;
    const label = String(rec.draftData.label ?? '').toLowerCase();
    const slug = String(rec.slug ?? '').toLowerCase();
    return label.includes(q) || slug.includes(q);
  });
});

function getDependencyCounts(categoryId: string) {
  let draftProjects = 0;
  let publishedProjects = 0;
  for (const p of projectsList.value) {
    if (p.categoryId === categoryId) draftProjects += 1;
    if (p.publishedCategoryId === categoryId && p.status === 'published') publishedProjects += 1;
  }
  let draftPins = 0;
  let publishedPins = 0;
  for (const pin of archivePinsList.value) {
    if (pin.categoryId === categoryId) draftPins += 1;
    if (pin.publishedCategoryId === categoryId && pin.status === 'published') publishedPins += 1;
  }
  return { draftProjects, publishedProjects, draftPins, publishedPins };
}

const selectedDeps = computed(() =>
  selectedRecord.value
    ? getDependencyCounts(selectedRecord.value.id)
    : { draftProjects: 0, publishedProjects: 0, draftPins: 0, publishedPins: 0 }
);

const hasPublishedDependencies = computed(
  () => selectedDeps.value.publishedProjects > 0 || selectedDeps.value.publishedPins > 0
);

const hasAnyDependencies = computed(
  () =>
    hasPublishedDependencies.value ||
    selectedDeps.value.draftProjects > 0 ||
    selectedDeps.value.draftPins > 0
);

const dependencyGuardReason = computed(() => {
  const deps = selectedDeps.value;
  if (deps.publishedProjects > 0 || deps.publishedPins > 0) {
    return `Referenced by ${deps.publishedProjects} published project(s) and ${deps.publishedPins} published archive pin(s). Reassign or unpublish dependents before unpublishing, archiving, or deleting.`;
  }
  if (deps.draftProjects > 0 || deps.draftPins > 0) {
    return `Referenced in draft by ${deps.draftProjects} project(s) and ${deps.draftPins} archive pin(s). Reassign dependents before deleting.`;
  }
  return null;
});

const slugChangeWarning = computed(() => {
  const rec = selectedRecord.value;
  if (!rec) return null;
  const currentSlug = ctrl.localSlug.value.trim();
  const publishedSlug = rec.publishedSlug ?? null;
  if (publishedSlug && currentSlug !== publishedSlug) {
    return `Changing slug from "/${publishedSlug}" to "/${currentSlug}" affects category URLs and published filtering once published.`;
  }
  if (hasAnyDependencies.value && currentSlug !== (rec.slug ?? '')) {
    return 'This category has linked projects or archive pins; confirm slug changes carefully before saving.';
  }
  return null;
});

function err(path: string): string | undefined {
  return ctrl.validation.value.fieldErrors[path];
}

function getRecordIndex(id: string): number {
  return records.value.findIndex((r) => r.id === id);
}

async function createNewCategory() {
  if (!ctrl.gateState.value.enabled || ctrl.isBusy.value || isReordering.value) return;
  isCreating.value = true;
  try {
    const nextOrder = records.value.length + 1;
    const slugSuffix = Date.now().toString(36).slice(-5);
    const created = await createCmsDraft('project_categories', {
      slug: `category-${slugSuffix}`,
      sortOrder: nextOrder,
      isVisible: true,
      draftData: {
        label: 'New Category',
      },
    });
    records.value = [...records.value, created];
    await selectCreatedRecord(created.id);
    pushToast({ title: 'Draft category created', tone: 'success' });
  } catch (error) {
    pushToast({
      title: 'Could not create category',
      description: classifyCmsError(error).message,
      tone: 'danger',
    });
  } finally {
    isCreating.value = false;
  }
}

async function moveItem(index: number, delta: -1 | 1) {
  if (
    !ctrl.gateState.value.enabled ||
    isReordering.value ||
    ctrl.isBusy.value ||
    ctrl.isDirty.value ||
    isFilterActive.value
  ) {
    return;
  }
  const target = index + delta;
  if (index < 0 || target < 0 || target >= records.value.length) return;
  const reordered = records.value.slice();
  const [item] = reordered.splice(index, 1);
  reordered.splice(target, 0, item);

  isReordering.value = true;
  try {
    await reorderCmsRecords('project_categories', reordered);
    await loadAll();
    pushToast({
      title: 'Category draft order updated',
      description: 'Draft sort order saved. Live portfolio order updates only when categories are published.',
      tone: 'success',
    });
  } catch (error) {
    pushToast({
      title: 'Reorder blocked',
      description: classifyCmsError(error).message,
      tone: 'danger',
    });
  } finally {
    isReordering.value = false;
  }
}

async function loadAll() {
  isLoading.value = true;
  loadError.value = null;
  try {
    const [cats, projs, pins] = await Promise.all([
      fetchCmsRecords('project_categories'),
      fetchCmsRecords('projects'),
      fetchCmsRecords('archive_pins'),
    ]);
    records.value = cats;
    projectsList.value = projs;
    archivePinsList.value = pins;
    syncSelectionWithRecords(cats);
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
@use '../styles/admin-editor-shared';

.adm-cat-filters {
  display: grid;
  gap: 8px;
  padding: 10px 12px;
  border-bottom: 1px solid var(--adm-border);
}

.adm-cat-reorder-note,
.adm-cat-empty-filter {
  margin: 0;
  padding: 10px 12px;
  font-size: 11px;
  color: var(--adm-text-muted);
}

.adm-cat-warning {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  padding: 10px 12px;
  border-radius: 8px;
  border: 1px solid var(--adm-warning-border, rgba(217, 119, 6, 0.35));
  background: var(--adm-warning-bg, rgba(217, 119, 6, 0.08));
  color: var(--adm-text);
  font-size: 12px;
  line-height: 1.45;
}

.adm-cat-meta-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
  gap: 12px;
  margin-top: 16px;
}

.adm-cat-meta-card {
  padding: 12px 14px;
  border: 1px solid var(--adm-border);
  border-radius: 8px;
  background: var(--adm-surface-subtle, var(--adm-surface));
}

.adm-cat-meta-card__label {
  margin: 0 0 8px;
  font-size: 10px;
  letter-spacing: 0.08em;
  color: var(--adm-text-muted);
}

.adm-cat-dl {
  margin: 0;
  display: grid;
  gap: 8px;

  > div {
    display: grid;
    gap: 2px;
  }

  dt {
    font-size: 11px;
    color: var(--adm-text-muted);
  }

  dd {
    margin: 0;
    font-size: 12px;
    color: var(--adm-text);
    word-break: break-word;
  }
}
</style>
