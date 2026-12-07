<template>
  <AdminLayout>
    <div class="adm-editor-page">
      <header class="adm-editor-header">
        <div>
          <p class="adm-editor-kicker font-mono">Phase D.3.3 · Craft &amp; Impact</p>
          <h1 class="adm-editor-title">Capabilities, Tools &amp; Impact Metrics</h1>
          <p class="adm-editor-sub">
            Structured management for core capability pillars, design stack toolkits, and headline impact stats.
          </p>
        </div>

        <div class="adm-editor-header-actions">
          <AdmButton type="button" variant="secondary" size="sm" :loading="isLoading" :disabled="ctrl.isBusy.value || isReordering || isCreating" @click="loadActiveTab">
            <RefreshCw :size="14" aria-hidden="true" />
            <span>Refresh</span>
          </AdmButton>
          <AdmButton
            type="button"
            variant="primary"
            size="sm"
            :disabled="!ctrl.gateState.value.enabled || isCreating || ctrl.isBusy.value || isReordering"
            @click="createItem"
          >
            <Plus :size="14" aria-hidden="true" />
            <span>Add {{ activeTabMeta.singular }}</span>
          </AdmButton>
        </div>
      </header>

      <AdmReleaseGateBanner />

      <div class="adm-tabs" role="tablist" aria-label="Skills and tools module">
        <button
          v-for="tab in tabs"
          :key="tab.table"
          type="button"
          role="tab"
          :aria-selected="activeTable === tab.table"
          :disabled="ctrl.isBusy.value || isReordering || isCreating"
          class="adm-tab"
          :class="{ 'is-active': activeTable === tab.table }"
          @click="switchTab(tab.table)"
        >
          {{ tab.label }}
        </button>
      </div>

      <div v-if="isLoading" class="adm-loading-stack" aria-busy="true">
        <div v-for="n in 4" :key="n" class="adm-skeleton-block" />
      </div>

      <div v-else-if="loadError" class="adm-error-box" role="alert">
        <span>{{ loadError }}</span>
        <AdmButton type="button" variant="secondary" size="sm" @click="loadActiveTab">Retry</AdmButton>
      </div>

      <div v-else-if="records.length === 0" class="adm-empty-state">
        No records found in {{ activeTabMeta.label }}.
      </div>

      <div v-else class="adm-split-workspace">
        <aside class="adm-record-rail" :aria-label="`${activeTabMeta.label} selector`">
          <div class="adm-record-rail__head">
            <h2 class="adm-record-rail__title">{{ activeTabMeta.label }} ({{ records.length }})</h2>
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
                  <span class="adm-record-item__name">{{ recordLabel(rec) }}</span>
                  <span class="adm-record-item__meta font-mono">#{{ idx + 1 }}</span>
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
                  :aria-label="`Move ${recordLabel(rec)} up`"
                  @click="moveItem(idx, -1)"
                >
                  <ChevronUp :size="13" aria-hidden="true" />
                </button>
                <button
                  type="button"
                  class="adm-order-btn"
                  :disabled="!ctrl.gateState.value.enabled || idx === records.length - 1 || isReordering || ctrl.isBusy.value"
                  :aria-label="`Move ${recordLabel(rec)} down`"
                  @click="moveItem(idx, 1)"
                >
                  <ChevronDown :size="13" aria-hidden="true" />
                </button>
              </div>
            </li>
          </ul>
        </aside>

        <div v-if="requestedMissingId" class="adm-missing-record" role="alert">
          <h2>Requested {{ activeTabMeta.singular.toLowerCase() }} unavailable</h2>
          <p>
            No {{ activeTabMeta.singular.toLowerCase() }} matches requested ID
            <code class="font-mono">{{ requestedMissingId }}</code>. Select an item from the list or load the first item.
          </p>
          <AdmButton type="button" variant="secondary" size="sm" @click="clearMissingSelection">
            Select first available item
          </AdmButton>
        </div>

        <section v-else-if="selectedRecord" :key="`${activeTable}-${selectedRecord.id}`" class="adm-card" :aria-label="`Edit ${activeTabMeta.singular}`">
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
            :record-title="recordLabel(selectedRecord)"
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

          <template v-if="activeTable === 'capability_groups'">
            <div class="adm-field-grid">
              <div class="adm-field-full">
                <AdmInput v-model="d.category" label="Capability Category" :error="err('category')" required />
              </div>
              <div class="adm-field-full">
                <AdmTextarea v-model="d.details" label="Details" :rows="4" :error="err('details')" required />
              </div>
              <div class="adm-field-full">
                <AdmSwitch id="skill-cap-vis" v-model="ctrl.localVisible.value" label="Visible on site" />
              </div>
            </div>
          </template>

          <template v-else-if="activeTable === 'tool_categories'">
            <div class="adm-field-grid">
              <AdmInput v-model="d.title" label="Toolkit Category Title" :error="err('title')" required />
              <AdmSwitch id="skill-tool-vis" v-model="ctrl.localVisible.value" label="Visible on site" />
            </div>

            <div class="adm-repeat-list">
              <div class="adm-repeat-card__head">
                <h3 class="adm-card__title">Tools (min 1)</h3>
                <AdmButton type="button" variant="secondary" size="sm" @click="addToolItem">
                  <Plus :size="14" aria-hidden="true" />
                  <span>Add Tool</span>
                </AdmButton>
              </div>
              <div v-for="(_item, idx) in toolItems" :key="`${selectedRecord.id}-tool-${idx}`" class="adm-inline-row">
                <AdmInput
                  :model-value="toolItems[idx]"
                  :label="`Tool ${idx + 1}`"
                  :error="err(`items.${idx}`)"
                  @update:model-value="setToolItem(idx, $event)"
                />
                <AdmButton
                  type="button"
                  variant="ghost"
                  size="sm"
                  aria-label="Remove tool"
                  :disabled="toolItems.length <= 1 || ctrl.isBusy.value"
                  @click="removeToolItem(idx)"
                >
                  <Trash2 :size="14" aria-hidden="true" />
                </AdmButton>
              </div>
            </div>
          </template>

          <template v-else-if="activeTable === 'impact_metrics'">
            <div class="adm-field-grid">
              <AdmInput v-model="d.value" label="Metric Value" :error="err('value')" placeholder="8+ Years" required />
              <AdmInput v-model="d.label" label="Metric Label" :error="err('label')" placeholder="Product Design Leadership" required />
              <div class="adm-field-full">
                <AdmSwitch id="skill-metric-vis" v-model="ctrl.localVisible.value" label="Visible on site" />
              </div>
            </div>
          </template>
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
      :preview-title="selectedRecord ? recordLabel(selectedRecord) : activeTabMeta.singular"
      :preview-subtitle="String(d.details || d.label || (Array.isArray(d.items) ? d.items.join(', ') : ''))"
      :visible="ctrl.localVisible.value"
      @update:open="diffOpen = $event"
    />
  </AdminLayout>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRoute, useRouter, type LocationQuery } from 'vue-router';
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
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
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

type SkillsTable = 'capability_groups' | 'tool_categories' | 'impact_metrics';

const tabs: ReadonlyArray<{ table: SkillsTable; label: string; singular: string }> = [
  { table: 'capability_groups', label: 'Capability Groups', singular: 'Capability' },
  { table: 'tool_categories', label: 'Tool Categories', singular: 'Tool Category' },
  { table: 'impact_metrics', label: 'Impact Metrics', singular: 'Metric' },
];

const route = useRoute();
const router = useRouter();
const { pushToast } = useAdminToast();
const { confirm } = useConfirmDialog();

function resolveTabFromQuery(): SkillsTable {
  const raw = route.query.tab;
  const candidate = Array.isArray(raw) ? raw[0] : raw;
  if (candidate === 'tool_categories' || candidate === 'impact_metrics' || candidate === 'capability_groups') {
    return candidate;
  }
  return 'capability_groups';
}

const activeTable = ref<SkillsTable>(resolveTabFromQuery());
const isLoading = ref(true);
const isCreating = ref(false);
const isReordering = ref(false);
const loadError = ref<string | null>(null);
const records = ref<CmsRecord<Record<string, unknown>>[]>([]);
const diffOpen = ref(false);

const activeTabMeta = computed(
  () => tabs.find((t) => t.table === activeTable.value) ?? tabs[0]
);

const {
  selectedId,
  selectedRecord,
  requestedMissingId,
  syncSelectionWithRecords,
  selectRecord,
  clearMissingSelection,
  selectCreatedRecord,
  handleRecordDeleted,
  replaceQueryRecord,
} = useAdminRecordSelection({
  records,
  isDirty: () => ctrl.value.isDirty.value,
  isBusy: () => ctrl.value.isBusy.value || isReordering.value || isCreating.value,
  itemNoun: 'item',
});

const capCtrl = useCmsRecordController({
  table: 'capability_groups',
  selectedRecord: computed(() => (activeTable.value === 'capability_groups' ? selectedRecord.value : null)),
  onRecordUpdated: (u) => { records.value = records.value.map((r) => (r.id === u.id ? u : r)); },
  onRecordDeleted: (id) => { records.value = records.value.filter((r) => r.id !== id); void handleRecordDeleted(id); },
  onReloadRequested: async () => { await loadActiveTab(); },
});
const toolCtrl = useCmsRecordController({
  table: 'tool_categories',
  selectedRecord: computed(() => (activeTable.value === 'tool_categories' ? selectedRecord.value : null)),
  onRecordUpdated: (u) => { records.value = records.value.map((r) => (r.id === u.id ? u : r)); },
  onRecordDeleted: (id) => { records.value = records.value.filter((r) => r.id !== id); void handleRecordDeleted(id); },
  onReloadRequested: async () => { await loadActiveTab(); },
});
const metricCtrl = useCmsRecordController({
  table: 'impact_metrics',
  selectedRecord: computed(() => (activeTable.value === 'impact_metrics' ? selectedRecord.value : null)),
  onRecordUpdated: (u) => { records.value = records.value.map((r) => (r.id === u.id ? u : r)); },
  onRecordDeleted: (id) => { records.value = records.value.filter((r) => r.id !== id); void handleRecordDeleted(id); },
  onReloadRequested: async () => { await loadActiveTab(); },
});

const ctrl = computed(() => {
  if (activeTable.value === 'tool_categories') return toolCtrl;
  if (activeTable.value === 'impact_metrics') return metricCtrl;
  return capCtrl;
});

// eslint-disable-next-line @typescript-eslint/no-explicit-any
const d = computed(() => ctrl.value.localDraft.value as Record<string, any>);

watch(
  [activeTable, selectedRecord],
  ([tbl, rec]) => {
    if (tbl === 'capability_groups') capCtrl.syncFromRecord(rec);
    else if (tbl === 'tool_categories') toolCtrl.syncFromRecord(rec);
    else metricCtrl.syncFromRecord(rec);
  },
  { immediate: true }
);

const toolItems = computed(() =>
  Array.isArray(d.value.items) ? (d.value.items as string[]) : []
);

function err(path: string): string | undefined {
  return ctrl.value.validation.value.fieldErrors[path];
}

function recordLabel(rec: CmsRecord<Record<string, unknown>>): string {
  const data = rec.draftData;
  if (activeTable.value === 'impact_metrics') {
    return `${String(data.value ?? '')} · ${String(data.label ?? 'Metric')}`;
  }
  return String(data.category ?? data.title ?? 'Item');
}

function addToolItem() {
  const cur = toolItems.value.slice();
  cur.push('New Tool');
  d.value.items = cur;
}

function setToolItem(idx: number, val: string) {
  const cur = toolItems.value.slice();
  cur[idx] = val;
  d.value.items = cur;
}

function removeToolItem(idx: number) {
  const cur = toolItems.value.slice();
  cur.splice(idx, 1);
  d.value.items = cur;
}

async function switchTab(nextTable: SkillsTable) {
  if (nextTable === activeTable.value) return;
  if (ctrl.value.isBusy.value || isReordering.value || isCreating.value) {
    pushToast({ title: 'Operation in progress', description: 'Wait for the current action before switching tabs.', tone: 'warning' });
    return;
  }
  if (ctrl.value.isDirty.value) {
    const leave = await confirm({
      title: 'Revert unsaved edits and switch tab?',
      description: 'Switching module tabs will revert unsaved local edits.',
      confirmLabel: 'Revert unsaved edits',
      cancelLabel: 'Keep editing',
      tone: 'danger',
    });
    if (!leave) return;
  }
  selectedId.value = null;
  activeTable.value = nextTable;
  await router.replace({ query: { ...route.query, tab: nextTable, record: undefined } as unknown as LocationQuery });
  await loadActiveTab();
}

async function createItem() {
  if (!ctrl.value.gateState.value.enabled || ctrl.value.isBusy.value) return;
  isCreating.value = true;
  try {
    const draftData =
      activeTable.value === 'capability_groups'
        ? { category: 'New Capability Group', details: 'Describe tools, workflows, and craft strengths.' }
        : activeTable.value === 'tool_categories'
          ? { title: 'New Stack Category', items: ['Figma'] }
          : { value: '10+', label: 'Systems Delivered' };

    const created = await createCmsDraft(activeTable.value, {
      sortOrder: records.value.length + 1,
      isVisible: true,
      draftData,
    });
    records.value = [...records.value, created];
    await selectCreatedRecord(created.id);
    pushToast({ title: `${activeTabMeta.value.singular} draft created`, tone: 'success' });
  } catch (error) {
    pushToast({ title: 'Could not create item', description: classifyCmsError(error).message, tone: 'danger' });
  } finally {
    isCreating.value = false;
  }
}

async function moveItem(index: number, delta: -1 | 1) {
  if (!ctrl.value.gateState.value.enabled || ctrl.value.isBusy.value) return;
  const target = index + delta;
  if (target < 0 || target >= records.value.length) return;

  const prev = records.value.slice();
  const reordered = records.value.slice();
  const [moved] = reordered.splice(index, 1);
  reordered.splice(target, 0, moved);
  records.value = reordered;
  isReordering.value = true;

  try {
    await reorderCmsRecords(activeTable.value, reordered);
    await loadActiveTab();
    pushToast({ title: 'Order saved', tone: 'success' });
  } catch (error) {
    records.value = prev;
    pushToast({ title: 'Reorder failed', description: classifyCmsError(error).message, tone: 'danger' });
  } finally {
    isReordering.value = false;
  }
}

async function loadActiveTab() {
  isLoading.value = true;
  loadError.value = null;
  try {
    const fetched = await fetchCmsRecords(activeTable.value);
    records.value = fetched;
    await syncSelectionWithRecords(fetched);
    if (selectedRecord.value) {
      ctrl.value.syncFromRecord(selectedRecord.value);
    }
  } catch (error) {
    loadError.value = classifyCmsError(error).message;
  } finally {
    isLoading.value = false;
  }
}

watch(
  () => resolveTabFromQuery(),
  async (nextTab) => {
    if (nextTab === activeTable.value) return;
    if (ctrl.value.isBusy.value) {
      await replaceQueryRecord(selectedId.value);
      return;
    }
    selectedId.value = null;
    activeTable.value = nextTab;
    await loadActiveTab();
  }
);

onMounted(() => {
  void loadActiveTab();
});
</script>

<style scoped lang="scss">
@use '@/admin/styles/admin-editor-shared';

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
