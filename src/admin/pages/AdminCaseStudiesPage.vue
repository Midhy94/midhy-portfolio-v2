<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { onBeforeRouteLeave } from 'vue-router';
import AdminLayout from '@/admin/layouts/AdminLayout.vue';
import CaseStudyField from '@/admin/components/editors/CaseStudyField.vue';
import AdmDiffPreviewDialog from '@/admin/components/editors/AdmDiffPreviewDialog.vue';
import AdmPublishToolbar from '@/admin/components/editors/AdmPublishToolbar.vue';
import AdmReleaseGateBanner from '@/admin/components/editors/AdmReleaseGateBanner.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmInput from '@/admin/components/ui/AdmInput.vue';
import AdmSelect from '@/admin/components/ui/AdmSelect.vue';
import AdmSwitch from '@/admin/components/ui/AdmSwitch.vue';
import { useAdminRecordSelection } from '@/admin/composables/useAdminRecordSelection';
import { useCmsRecordController } from '@/admin/composables/useCmsRecordController';
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
import { useStudyCreation } from '@/admin/composables/useStudyCreation';
import { eligibleProject, sections } from '@/admin/utils/caseStudyEditor';
import {
  classifyCmsError,
  fetchCmsRecords,
  fetchPublishedMediaOptions,
  formatShortRecordId,
  type CmsRecord,
  type PublishedMediaOption,
} from '@/admin/services/adminContentService';

const { confirm } = useConfirmDialog();
const records = ref<CmsRecord[]>([]);
const projects = ref<CmsRecord[]>([]);
const media = ref<PublishedMediaOption[]>([]);
const loading = ref(false);
const creation = useStudyCreation();
const { creating, pending, notice } = creation;
const failure = ref('');
const mediaFailure = ref(false);
const diffOpen = ref(false);
const search = ref('');
const filter = ref('all');
const projectId = ref('');
const tabs = {
  facts: 'Overview',
  cover: 'Cover',
  outcomes: 'Outcomes',
  chapters: 'Chapters',
  reflection: 'Reflection',
  preview: 'Preview',
};
const tab = ref<keyof typeof tabs>('facts');
const snapshots = { local: 'Current local draft', saved: 'Saved draft', live: 'Published snapshot' };
const snapshot = ref<keyof typeof snapshots>('local');
const {
  selectedRecord,
  requestedMissingId,
  syncSelectionWithRecords,
  selectRecord,
  selectCreatedRecord,
  handleRecordDeleted,
} = useAdminRecordSelection({
  records,
  strictRecordParam: true,
  itemNoun: 'case study',
  isDirty: (): boolean => ctrl.isDirty.value,
  isBusy: (): boolean => busy.value,
});
const ctrl = useCmsRecordController({
  table: 'case_studies',
  selectedRecord,
  onRecordUpdated(updated) {
    const index = records.value.findIndex((r) => r.id === updated.id);
    if (index >= 0) records.value[index] = updated;
  },
  async onRecordDeleted(id) {
    records.value = records.value.filter((r) => r.id !== id);
    await handleRecordDeleted(id);
  },
  writesLocked: () => !!pending.value || creating.value || loading.value,
  onReloadRequested: reload,
});
const busy = computed(() => loading.value || creating.value || ctrl.isBusy.value);
const blocked = computed(
  () =>
    busy.value ||
    !!pending.value ||
    !ctrl.gateState.value.enabled ||
    ctrl.isDirty.value ||
    ctrl.hasConflict.value ||
    ctrl.hasUncertainOutcome.value,
);
const draft = ctrl.localDraft;
const parent = computed(() => projects.value.find((p) => p.id === selectedRecord.value?.projectId));
const canLink = computed(
  () =>
    parent.value?.status === 'published' &&
    parent.value.publishedIsVisible &&
    parent.value.publishedSlug === ctrl.localSlug.value,
);
const eligible = computed(() => projects.value.filter((p) => eligibleProject(p, records.value)));
function title(r: CmsRecord) {
  const p = projects.value.find((p) => p.id === r.projectId);
  return String(p?.publishedData?.title ?? p?.draftData.title ?? 'Missing project');
}
const filtered = computed(() =>
  records.value.filter(
    (r) =>
      (filter.value === 'all' ||
        filter.value === r.status ||
        (filter.value === 'changed' && r.hasUnpublishedChanges)) &&
      [r.slug, r.id, title(r)].join(' ').toLowerCase().includes(search.value.toLowerCase().trim()),
  ),
);
const preview = computed(() => {
  const r = selectedRecord.value;
  if (!r) return null;
  if (snapshot.value === 'live')
    return (
      r.publishedData && { slug: r.publishedSlug, visible: r.publishedIsVisible, data: r.publishedData }
    );
  if (snapshot.value === 'saved') return { slug: r.slug, visible: r.isVisible, data: r.draftData };
  return { slug: ctrl.localSlug.value, visible: ctrl.localVisible.value, data: draft.value };
});
watch(selectedRecord, (r) => ctrl.syncFromRecord(r), { immediate: true });
onBeforeRouteLeave(() => !creating.value);
async function reload() {
  if (busy.value) return;
  loading.value = true;
  try {
    if (
      ctrl.isDirty.value &&
      !(await confirm({
        title: 'Reload this case study?',
        description: 'Your unsaved edits will be lost.',
        confirmLabel: 'Discard and reload',
        cancelLabel: 'Keep editing',
        tone: 'danger',
      }))
    )
      return;
    mediaFailure.value = false;
    const [studies, parents, images] = await Promise.all([
      fetchCmsRecords('case_studies', undefined, !!pending.value),
      fetchCmsRecords('projects', undefined, !!pending.value),
      fetchPublishedMediaOptions().catch(() => {
        mediaFailure.value = true;
        return [];
      }),
    ]);
    projects.value = parents;
    records.value = studies;
    media.value = images;
    projectId.value = '';
    failure.value = '';
    if (pending.value) await creation.reconcile(studies, parents, showCreated);
    else await syncSelectionWithRecords(studies);
  } catch (e) {
    failure.value = classifyCmsError(e).message;
  } finally {
    loading.value = false;
  }
}
async function showCreated(id: string) {
  projectId.value = '';
  search.value = '';
  filter.value = 'all';
  tab.value = 'facts';
  await selectCreatedRecord(id);
}
async function create() {
  const p = eligible.value.find((p) => p.id === projectId.value);
  if (blocked.value || !p) return;
  failure.value = '';
  try {
    await creation.create(p, async row => {
      if (records.value.some(record => record.id === row.id)) throw new Error('Unexpected existing study.');
      records.value.push(row);
      await showCreated(row.id);
    });
  } catch (e) {
    failure.value = classifyCmsError(e).message;
  }
}
onMounted(reload);
</script>

<template>
  <AdminLayout page-title="Case Studies">
    <div class="studies">
      <AdmReleaseGateBanner />
      <header>
        <h1>Case studies</h1>
        <AdmButton variant="secondary" :disabled="busy" @click="reload">Reload</AdmButton>
      </header>
      <p v-if="pending" role="alert">
        Creation of {{ pending.slug }} is unconfirmed. Writes are locked. Reload to check the project before retrying.
      </p>
      <p v-else-if="notice" role="status">{{ notice }}</p>
      <p v-if="failure" role="alert">{{ failure }}</p>
      <p v-if="loading" role="status">Loading studies…</p>
      <div v-else class="workspace">
        <aside class="inventory">
          <AdmInput v-model="search" label="Search studies" placeholder="Project, slug or UUID" />
          <AdmSelect
            v-model="filter"
            label="Status"
            :options="
              ['all', 'published', 'draft', 'archived', 'changed'].map((value) => ({
                value,
                label: value === 'changed' ? 'Saved changes' : value,
              }))
            "
          />
          <details>
            <summary>New case study</summary>
            <p v-if="!eligible.length">
              No available projects. Each visible published project can have one study, including
              archived studies.
            </p>
            <template v-else>
              <AdmSelect
                v-model="projectId"
                label="Published project"
                :disabled="busy"
                :options="
                  eligible.map((p) => ({
                    value: p.id,
                    label: String(p.publishedData?.title) + ' / ' + p.publishedSlug,
                  }))
                "
              />
              <p>Starts hidden. Replace the starter text before publishing.</p>
              <AdmButton :disabled="blocked || !projectId" @click="create">Create draft</AdmButton>
            </template>
          </details>
          <p v-if="!filtered.length">
            {{ records.length ? 'No matching studies.' : 'No studies yet.' }}
          </p>
          <div class="rail">
            <button
              v-for="r in filtered"
              :key="r.id"
              class="record"
              :aria-pressed="selectedRecord?.id === r.id"
              :disabled="busy"
              @click="selectRecord(r.id)"
            >
              <strong>{{ title(r) }}</strong>
              <span>{{ r.slug }} · v{{ r.version }}</span>
              <span
                >{{ r.status }} · {{ r.isVisible ? 'Visible' : 'Hidden' }}
                {{ r.hasUnpublishedChanges ? '· Saved changes' : '' }}
                {{ selectedRecord?.id === r.id && ctrl.isDirty.value ? '· Unsaved' : '' }}</span
              >
              <small>{{ r.updatedAt && new Date(r.updatedAt).toLocaleString() }}</small>
            </button>
          </div>
        </aside>
        <p v-if="requestedMissingId" role="alert">
          Invalid or missing case study UUID “{{ requestedMissingId }}”. Choose a study.
        </p>
        <section v-else-if="selectedRecord" :key="selectedRecord.id">
          <h2>{{ title(selectedRecord) }}</h2>
          <span>{{ selectedRecord.slug }} · {{ selectedRecord.id }}</span>

          <p v-if="!canLink" role="alert">
            Publishing requires a visible published parent with a matching slug.
          </p>
          <p v-if="mediaFailure" role="alert">Media choices unavailable. Reload to retry.</p>
          <AdmPublishToolbar
            :record="selectedRecord"
            :is-dirty="ctrl.isDirty.value"
            :valid="ctrl.validation.value.valid"
            :validation-issues="ctrl.validation.value.issueList"
            :diff-count="ctrl.diffEntries.value.length"
            :busy="busy"
            :saving="ctrl.isSaving.value"
            :publishing="ctrl.isPublishing.value"
            :mutations-enabled="ctrl.gateState.value.enabled"
            :has-conflict="ctrl.hasConflict.value"
            :has-uncertain-outcome="ctrl.hasUncertainOutcome.value"
            :can-save="ctrl.canSaveDraft.value"
            :can-publish="ctrl.canPublish.value && !!canLink"
            :can-discard="ctrl.canDiscardDraft.value"
            :can-revert-local="ctrl.canRevertLocal.value"
            :active-action="ctrl.activeOperation.value?.action ?? null"
            :record-title="title(selectedRecord)"
            :short-id="formatShortRecordId(selectedRecord.id)"
            :error-message="ctrl.actionError.value"
            @save="ctrl.saveDraft()"
            @publish="canLink && ctrl.publishCurrent()"
            @discard="ctrl.discardChanges()"
            @revert="ctrl.revertLocalEdits()"
            @preview="diffOpen = true"
            @reload="reload()"
          />
          <nav aria-label="Study sections">
            <AdmButton
              v-for="(label, key) in tabs"
              :key="key"
              :aria-pressed="tab === key"
              size="sm"
              :variant="tab === key ? 'primary' : 'secondary'"
              @click="tab = key"
              >{{ label }}</AdmButton
            >
          </nav>
          <fieldset :inert="busy">
            <template v-if="tab === 'facts'">
              <p>Linked project · {{ selectedRecord.projectId }}</p>
              <AdmInput
                v-model="ctrl.localSlug.value"
                label="Study slug"
                :error="ctrl.validation.value.fieldErrors.slug"
                :hint="'Match the published project slug: ' + (parent?.publishedSlug ?? 'unavailable')"
              />
              <AdmSwitch v-model="ctrl.localVisible.value" label="Visible on publication" />
            </template>
            <template v-if="tab === 'preview'">
              <AdmSelect
                v-model="snapshot"
                label="Preview source"
                :options="Object.entries(snapshots).map(([value, label]) => ({ value, label }))"
              />
              <template v-if="preview">
                <strong>{{ preview.slug }} · {{ preview.visible ? 'Visible' : 'Hidden' }}</strong>
                <details v-for="(value, key) in preview.data" :key="key" open>
                  <summary>{{ key }}</summary>
                  <pre>{{ JSON.stringify(value, null, 2) }}</pre>
                </details>
              </template>
              <p v-else>No published snapshot.</p>
            </template>
            <CaseStudyField
              v-else
              :key="selectedRecord.id + ':' + tab"
              v-model="draft[tab]"
              :parent="draft"
              :schema="sections[tab]"
              :name="tab"
              :path="tab"
              :errors="ctrl.validation.value.fieldErrors"
              :media="media"
            />
          </fieldset>
          <footer>
            <AdmButton
              v-if="selectedRecord.status === 'published'"
              variant="secondary"
              :disabled="blocked"
              @click="ctrl.unpublishCurrent()"
              >Unpublish</AdmButton
            >
            <AdmButton
              v-if="selectedRecord.status !== 'archived'"
              variant="secondary"
              :disabled="blocked"
              @click="ctrl.archiveCurrent()"
              >Archive</AdmButton
            >
            <AdmButton
              v-if="selectedRecord.status !== 'published'"
              variant="ghost"
              :disabled="blocked"
              @click="ctrl.deleteCurrent()"
              >Delete study</AdmButton
            >
          </footer>
        </section>
      </div>
      <AdmDiffPreviewDialog
        v-model:open="diffOpen"
        :diffs="ctrl.diffEntries.value"
        :visible="ctrl.localVisible.value"
        :preview-title="selectedRecord ? title(selectedRecord) : 'Study'"
        :preview-subtitle="ctrl.localSlug.value"
      />
    </div>
  </AdminLayout>
</template>

<style scoped lang="scss">
.studies {
  color: var(--adm-text-primary);
  overflow-wrap: anywhere;
  font-size: 14px;
  line-height: 1.55;
}
.studies,
.inventory,
.workspace > section,
fieldset,
.rail {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: 16px;
  min-width: 0;
  align-content: start;
}
header,
nav,
footer {
  display: flex;
  align-items: center;
  gap: 8px;
  flex-wrap: wrap;
}
header {
  justify-content: space-between;
}
.workspace {
  display: grid;
  grid-template-columns: minmax(215px, 26%) minmax(0, 1fr);
  gap: 24px;
}
.rail {
  gap: 6px;
  max-height: 70vh;
  overflow: auto;
  padding: 3px;
}
.record,
fieldset {
  background: var(--adm-surface);
  border: 1px solid var(--adm-border);
  border-radius: 10px;
  padding: 16px;
  margin: 0;
}
.record {
  display: grid;
  gap: 4px;
  font: inherit;
  text-align: left;
  color: inherit;
  cursor: pointer;
}
.record[aria-pressed='true'] {
  border-color: var(--adm-brand);
  background: var(--adm-bg-elevated);
}
.record span,
small,
p {
  color: var(--adm-text-secondary);
  font-size: 13px;
}
summary {
  cursor: pointer;
  font-weight: 600;
  margin-bottom: 8px;
}
pre {
  white-space: pre-wrap;
  font-size: 13px;
}
:deep(:focus-visible) {
  outline: 2px solid var(--adm-brand-ring);
  outline-offset: 2px;
}
@media (max-width: 1100px) {
  .workspace {
    grid-template-columns: minmax(0, 1fr);
  }
  .rail {
    max-height: 200px;
  }
}
@media (max-width: 480px) {
  fieldset {
    padding: 10px;
  }
  .studies :deep(button) {
    max-width: 100%;
    white-space: normal;
    height: auto;
    min-height: 36px;
  }
}
</style>
