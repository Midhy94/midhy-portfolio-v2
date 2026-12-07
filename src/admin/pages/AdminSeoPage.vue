<template>
  <AdminLayout>
    <div class="adm-editor-page">
      <header class="adm-editor-header">
        <div>
          <p class="adm-editor-kicker font-mono">Phase D.3.5 · Search &amp; Indexing</p>
          <h1 class="adm-editor-title">SEO &amp; Metadata</h1>
          <p class="adm-editor-sub">
            Manage page titles, descriptions, and indexing directives for every portfolio route.
          </p>
        </div>

        <div class="adm-editor-header-actions">
          <AdmButton type="button" variant="secondary" size="sm" :loading="isLoading" :disabled="ctrl.isBusy.value" @click="loadAll">
            <RefreshCw :size="14" aria-hidden="true" />
            <span>Refresh</span>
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

      <div v-else class="adm-split-workspace">
        <aside class="adm-record-rail" aria-label="Route metadata selector">
          <div class="adm-record-rail__head">
            <h2 class="adm-record-rail__title">Routes ({{ records.length }})</h2>
          </div>

          <ul class="adm-record-list">
            <li v-for="rec in records" :key="rec.id">
              <button
                type="button"
                class="adm-record-item"
                :class="{ 'is-active': selectedId === rec.id }"
                :disabled="ctrl.isBusy.value"
                @click="selectRecord(rec.id)"
              >
                <div class="adm-record-item__body">
                  <span class="adm-record-item__name font-mono">{{ rec.routeKey }}</span>
                  <span class="adm-record-item__meta">
                    <span>{{ String(rec.draftData.meta_title || '').slice(0, 32) }}</span>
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
                  {{ rec.status === 'published' ? 'Live' : rec.status }}
                </AdmBadge>
              </button>
            </li>
          </ul>
        </aside>

        <div v-if="requestedMissingId" class="adm-missing-record" role="alert">
          <h2>Requested route metadata unavailable</h2>
          <p>
            No SEO metadata record matches requested ID <code class="font-mono">{{ requestedMissingId }}</code>.
            Select a route from the rail or load the first available route below.
          </p>
          <AdmButton type="button" variant="secondary" size="sm" @click="clearMissingSelection">
            Select first available route
          </AdmButton>
        </div>

        <section v-else-if="selectedRecord" :key="selectedRecord.id" class="adm-card" :aria-label="`Edit SEO for ${selectedRecord.routeKey}`">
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
            :record-title="selectedRecord.routeKey || 'Route'"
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
              <h2 class="adm-card__title font-mono">Route: {{ selectedRecord.routeKey }}</h2>
              <p class="adm-card__sub">
                Canonical base follows the configured site environment dynamically (never hardcoded).
              </p>
            </div>
            <AdmSwitch
              id="seo-noindex"
              v-model="noindexFlag"
              label="Noindex directive"
              description="Adds robots noindex for utility/404 routes."
            />
          </div>

          <div class="adm-field-grid">
            <div class="adm-field-full">
              <AdmInput
                v-model="d.meta_title"
                label="Meta Title"
                :maxlength="80"
                :error="err('meta_title')"
                :hint="`${titleLen} / 80 chars (50–60 recommended for search snippets)`"
                required
              />
            </div>

            <div class="adm-field-full">
              <AdmTextarea
                v-model="d.meta_description"
                label="Meta Description"
                :rows="3"
                :maxlength="200"
                :error="err('meta_description')"
                :hint="`${descLen} / 200 chars (120–160 recommended)`"
              />
            </div>
          </div>

          <div class="adm-serp-preview" aria-label="Search snippet preview">
            <p class="adm-serp-preview__kicker font-mono">SEARCH SNIPPET PREVIEW</p>
            <p class="adm-serp-preview__url font-mono">
              Route {{ selectedRecord.routeKey }}
              <span v-if="noindexFlag"> · noindex active</span>
            </p>
            <p class="adm-serp-preview__title">{{ String(d.meta_title || 'Untitled page') }}</p>
            <p class="adm-serp-preview__desc">
              {{ String(d.meta_description || 'No meta description set.') }}
            </p>
          </div>
          </fieldset>
        </section>
      </div>
    </div>

    <AdmDiffPreviewDialog
      :open="diffOpen"
      :diffs="ctrl.diffEntries.value"
      :preview-title="`SEO · ${selectedRecord?.routeKey ?? '/'}`"
      :preview-subtitle="String(d.meta_title || '')"
      :visible="!noindexFlag"
      @update:open="diffOpen = $event"
    />
  </AdminLayout>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { RefreshCw } from 'lucide-vue-next';
import AdminLayout from '@/admin/layouts/AdminLayout.vue';
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmInput from '@/admin/components/ui/AdmInput.vue';
import AdmSwitch from '@/admin/components/ui/AdmSwitch.vue';
import AdmTextarea from '@/admin/components/ui/AdmTextarea.vue';
import AdmReleaseGateBanner from '@/admin/components/editors/AdmReleaseGateBanner.vue';
import AdmPublishToolbar from '@/admin/components/editors/AdmPublishToolbar.vue';
import AdmDiffPreviewDialog from '@/admin/components/editors/AdmDiffPreviewDialog.vue';
import { useAdminRecordSelection } from '@/admin/composables/useAdminRecordSelection';
import { useCmsRecordController } from '@/admin/composables/useCmsRecordController';
import {
  classifyCmsError,
  fetchCmsRecords,
  formatShortRecordId,
  type CmsRecord,
} from '@/admin/services/adminContentService';

const isLoading = ref(true);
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
} = useAdminRecordSelection({
  records,
  isDirty: () => ctrl.isDirty.value,
  isBusy: () => ctrl.isBusy.value,
  itemNoun: 'route',
});

const ctrl = useCmsRecordController({
  table: 'seo_metadata',
  selectedRecord,
  onRecordUpdated: (u) => {
    records.value = records.value.map((r) => (r.id === u.id ? u : r));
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

const noindexFlag = computed({
  get: () => Boolean(d.value.noindex),
  set: (val: boolean) => {
    d.value.noindex = val;
  },
});

const titleLen = computed(() => String(d.value.meta_title ?? '').length);
const descLen = computed(() => String(d.value.meta_description ?? '').length);

function err(path: string): string | undefined {
  return ctrl.validation.value.fieldErrors[path];
}

async function loadAll() {
  isLoading.value = true;
  loadError.value = null;
  try {
    const fetched = await fetchCmsRecords('seo_metadata');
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

.adm-section-banner {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-3);
  padding-bottom: var(--adm-space-3);
  border-bottom: 1px solid var(--adm-border);
}

.adm-serp-preview {
  padding: var(--adm-space-4);
  background-color: var(--adm-surface-subtle);
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-md);
}

.adm-serp-preview__kicker {
  margin: 0 0 6px;
  font-size: 0.6875rem;
  color: var(--adm-text-subtle);
}

.adm-serp-preview__url {
  margin: 0 0 4px;
  font-size: 0.75rem;
  color: var(--adm-success-text);
}

.adm-serp-preview__title {
  margin: 0 0 4px;
  font-size: 1rem;
  font-weight: 600;
  color: var(--adm-accent);
}

.adm-serp-preview__desc {
  margin: 0;
  font-size: 0.8125rem;
  color: var(--adm-text-muted);
}
</style>
