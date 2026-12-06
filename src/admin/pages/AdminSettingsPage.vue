<template>
  <AdminLayout>
    <div class="adm-editor-page">
      <header class="adm-editor-header">
        <div>
          <p class="adm-editor-kicker font-mono">Phase D.3.5 · Brand, Palettes &amp; Socials</p>
          <h1 class="adm-editor-title">Site Settings &amp; Social Links</h1>
          <p class="adm-editor-sub">
            Manage global identity details, availability status, footer copy, hero ambient palettes, and social links.
          </p>
        </div>

        <div class="adm-editor-header-actions">
          <AdmButton type="button" variant="secondary" size="sm" :loading="isLoading" @click="loadAll">
            <RefreshCw :size="14" aria-hidden="true" />
            <span>Refresh</span>
          </AdmButton>
        </div>
      </header>

      <AdmReleaseGateBanner />

      <div class="adm-tabs" role="tablist" aria-label="Settings section">
        <button
          type="button"
          role="tab"
          :aria-selected="activeTab === 'general'"
          class="adm-tab"
          :class="{ 'is-active': activeTab === 'general' }"
          @click="switchTab('general')"
        >
          Brand, Contact &amp; 404
        </button>
        <button
          type="button"
          role="tab"
          :aria-selected="activeTab === 'palettes'"
          class="adm-tab"
          :class="{ 'is-active': activeTab === 'palettes' }"
          @click="switchTab('palettes')"
        >
          Hero Stage Palettes (6 Routes)
        </button>
        <button
          type="button"
          role="tab"
          :aria-selected="activeTab === 'socials'"
          class="adm-tab"
          :class="{ 'is-active': activeTab === 'socials' }"
          @click="switchTab('socials')"
        >
          Social Links ({{ socialRecords.length }})
        </button>
      </div>

      <div v-if="isLoading" class="adm-loading-stack" aria-busy="true">
        <div v-for="n in 4" :key="n" class="adm-skeleton-block" />
      </div>

      <div v-else-if="loadError" class="adm-error-box" role="alert">
        <span>{{ loadError }}</span>
        <AdmButton type="button" variant="secondary" size="sm" @click="loadAll">Retry</AdmButton>
      </div>

      <!-- TAB 1: SITE SETTINGS GENERAL -->
      <section v-else-if="activeTab === 'general' && siteRecord" class="adm-card" aria-label="General site settings">
        <AdmPublishToolbar
          :record="siteRecord"
          :is-dirty="siteCtrl.isDirty.value"
          :valid="siteCtrl.validation.value.valid"
          :validation-issues="siteCtrl.validation.value.issueList"
          :diff-count="siteCtrl.diffEntries.value.length"
          :mutations-enabled="siteCtrl.gateState.value.enabled"
          :saving="siteCtrl.isSaving.value"
          :publishing="siteCtrl.isPublishing.value"
          :busy="siteCtrl.isBusy.value"
          :has-conflict="siteCtrl.hasConflict.value"
          :error-message="siteCtrl.actionError.value"
          @save="siteCtrl.saveDraft()"
          @publish="siteCtrl.publishCurrent()"
          @discard="siteCtrl.discardChanges()"
          @preview="siteDiffOpen = true"
          @reload="loadAll"
        />

        <div class="adm-field-grid">
          <AdmInput v-model="sd.brandName" label="Brand Name" :error="siteErr('brandName')" required />
          <AdmInput v-model="sd.roleLabel" label="Role Label" :error="siteErr('roleLabel')" required />
          <AdmInput v-model="sd.availabilityLabel" label="Availability Badge Text" :error="siteErr('availabilityLabel')" required />
          <AdmSwitch id="settings-avail-active" v-model="availabilityActiveFlag" label="Availability Active Indicator" />
          <AdmInput v-model="sd.locationShort" label="Short Location" :error="siteErr('locationShort')" required />
          <AdmInput v-model="sd.locationFull" label="Full Location" :error="siteErr('locationFull')" required />
          <AdmInput v-model="sd.contactEmail" label="Contact Email" type="email" :error="siteErr('contactEmail')" required />
          <AdmInput v-model="sd.contactPhone" label="Contact Phone" :error="siteErr('contactPhone')" required />
          <AdmInput v-model="sd.footerOverline" label="Footer Overline" :error="siteErr('footerOverline')" required />
          <AdmInput v-model="sd.copyrightText" label="Copyright Line" :error="siteErr('copyrightText')" required />

          <div class="adm-field-full">
            <AdmTextarea v-model="sd.shortBio" label="Short Bio" :rows="2" :error="siteErr('shortBio')" required />
          </div>
          <AdmInput v-model="sd.footerPersonalHeadline" label="Personal Footer Headline" :error="siteErr('footerPersonalHeadline')" required />
          <AdmInput v-model="sd.footerWorksHeadline" label="Works Footer Headline" :error="siteErr('footerWorksHeadline')" required />
          <AdmTextarea v-model="sd.footerPersonalSubtext" label="Personal Footer Subtext" :rows="2" :error="siteErr('footerPersonalSubtext')" required />
          <AdmTextarea v-model="sd.footerWorksSubtext" label="Works Footer Subtext" :rows="2" :error="siteErr('footerWorksSubtext')" required />
        </div>

        <div v-if="sd.notFound" class="adm-repeat-card">
          <h3 class="adm-card__title">404 Fallback Copy</h3>
          <div class="adm-field-grid">
            <AdmInput v-model="sd.notFound.badge" label="404 Badge" :error="siteErr('notFound.badge')" required />
            <AdmInput v-model="sd.notFound.title" label="404 Title" :error="siteErr('notFound.title')" required />
            <AdmInput v-model="sd.notFound.ctaLabel" label="404 CTA Label" :error="siteErr('notFound.ctaLabel')" required />
            <div class="adm-field-full">
              <AdmTextarea v-model="sd.notFound.description" label="404 Description" :rows="2" :error="siteErr('notFound.description')" required />
            </div>
          </div>
        </div>
      </section>

      <!-- TAB 2: HERO STAGE PALETTES -->
      <section v-else-if="activeTab === 'palettes' && siteRecord" class="adm-card" aria-label="Hero stage palettes">
        <AdmPublishToolbar
          :record="siteRecord"
          :is-dirty="siteCtrl.isDirty.value"
          :valid="siteCtrl.validation.value.valid"
          :validation-issues="siteCtrl.validation.value.issueList"
          :diff-count="siteCtrl.diffEntries.value.length"
          :mutations-enabled="siteCtrl.gateState.value.enabled"
          :saving="siteCtrl.isSaving.value"
          :publishing="siteCtrl.isPublishing.value"
          :busy="siteCtrl.isBusy.value"
          :has-conflict="siteCtrl.hasConflict.value"
          :error-message="siteCtrl.actionError.value"
          @save="siteCtrl.saveDraft()"
          @publish="siteCtrl.publishCurrent()"
          @discard="siteCtrl.discardChanges()"
          @preview="siteDiffOpen = true"
          @reload="loadAll"
        />

        <div v-if="sd.heroStagePalettes" class="adm-palette-grid">
          <div v-for="key in PALETTE_ROUTES" :key="key" class="adm-repeat-card">
            <div class="adm-repeat-card__head">
              <div>
                <h3 class="adm-card__title font-mono">{{ key }}</h3>
                <p class="adm-card__sub">Minimum 2 hex color stops (#RRGGBB)</p>
              </div>
              <AdmButton type="button" variant="secondary" size="sm" @click="addPaletteColor(key)">
                <Plus :size="14" aria-hidden="true" />
                <span>Add Stop</span>
              </AdmButton>
            </div>

            <div class="adm-palette-bar" :style="{ background: paletteGradient(key) }" />

            <div v-for="(hex, idx) in paletteColors(key)" :key="`${key}-${idx}`" class="adm-color-row">
              <input
                type="color"
                class="adm-color-picker"
                :value="isValidHex(hex) ? hex : '#000000'"
                :aria-label="`Pick color ${idx + 1} for ${key}`"
                @input="setPaletteColor(key, idx, ($event.target as HTMLInputElement).value)"
              />
              <AdmInput
                :model-value="hex"
                :label="`Stop ${idx + 1}`"
                :error="siteErr(`heroStagePalettes.${key}.${idx}`)"
                mono
                @update:model-value="setPaletteColor(key, idx, $event)"
              />
              <AdmButton
                type="button"
                variant="ghost"
                size="sm"
                aria-label="Remove color stop"
                :disabled="paletteColors(key).length <= 2"
                @click="removePaletteColor(key, idx)"
              >
                <Trash2 :size="14" aria-hidden="true" />
              </AdmButton>
            </div>
          </div>
        </div>
      </section>

      <!-- TAB 3: SOCIAL LINKS -->
      <section v-else-if="activeTab === 'socials'" class="adm-editor-page">
        <div class="adm-social-head">
          <p class="adm-card__sub">External links require HTTPS and clean ordering across header and footer portals.</p>
          <AdmButton
            type="button"
            variant="primary"
            size="sm"
            :disabled="!socialCtrl.gateState.value.enabled || isCreatingSocial"
            @click="createSocial"
          >
            <Plus :size="14" aria-hidden="true" />
            <span>Add Social Link</span>
          </AdmButton>
        </div>

        <div v-if="socialRecords.length === 0" class="adm-empty-state">No social links configured yet.</div>

        <div v-else class="adm-split-workspace">
          <aside class="adm-record-rail" aria-label="Social links selector">
            <div class="adm-record-rail__head">
              <h2 class="adm-record-rail__title">Links ({{ socialRecords.length }})</h2>
            </div>

            <ul class="adm-record-list">
              <li v-for="(rec, idx) in socialRecords" :key="rec.id" class="adm-order-row">
                <button
                  type="button"
                  class="adm-record-item"
                  :class="{ 'is-active': selectedSocialId === rec.id }"
                  @click="selectSocial(rec.id)"
                >
                  <div class="adm-record-item__body">
                    <span class="adm-record-item__name">{{ String(rec.draftData.label || 'Link') }}</span>
                    <span class="adm-record-item__meta font-mono">{{ String(rec.draftData.placement || 'both') }}</span>
                  </div>
                  <AdmBadge
                    v-if="rec.hasUnpublishedChanges || (selectedSocialId === rec.id && socialCtrl.isDirty.value)"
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
                    :disabled="!socialCtrl.gateState.value.enabled || idx === 0 || isReordering"
                    :aria-label="`Move ${String(rec.draftData.label || 'link')} up`"
                    @click="moveSocial(idx, -1)"
                  >
                    <ChevronUp :size="13" aria-hidden="true" />
                  </button>
                  <button
                    type="button"
                    class="adm-order-btn"
                    :disabled="!socialCtrl.gateState.value.enabled || idx === socialRecords.length - 1 || isReordering"
                    :aria-label="`Move ${String(rec.draftData.label || 'link')} down`"
                    @click="moveSocial(idx, 1)"
                  >
                    <ChevronDown :size="13" aria-hidden="true" />
                  </button>
                </div>
              </li>
            </ul>
          </aside>

          <section v-if="selectedSocial" class="adm-card" aria-label="Edit social link">
            <AdmPublishToolbar
              :record="selectedSocial"
              :is-dirty="socialCtrl.isDirty.value"
              :valid="socialCtrl.validation.value.valid"
              :validation-issues="socialCtrl.validation.value.issueList"
              :diff-count="socialCtrl.diffEntries.value.length"
              :mutations-enabled="socialCtrl.gateState.value.enabled"
              :saving="socialCtrl.isSaving.value"
              :publishing="socialCtrl.isPublishing.value"
              :busy="socialCtrl.isBusy.value"
              :has-conflict="socialCtrl.hasConflict.value"
              :error-message="socialCtrl.actionError.value"
              @save="socialCtrl.saveDraft()"
              @publish="socialCtrl.publishCurrent()"
              @discard="socialCtrl.discardChanges()"
              @preview="socialDiffOpen = true"
              @reload="loadAll"
            />

            <div class="adm-field-grid">
              <AdmInput v-model="sld.label" label="Label" :error="socialErr('label')" required />
              <AdmSelect v-model="sld.placement" label="Placement" :options="placementOptions" />
              <div class="adm-field-full">
                <AdmInput
                  v-model="sld.url"
                  label="Destination HTTPS URL"
                  placeholder="https://..."
                  :error="socialErr('url')"
                  mono
                  required
                />
              </div>
              <div class="adm-field-full">
                <AdmSwitch id="social-vis" v-model="socialCtrl.localVisible.value" label="Visible on site" />
              </div>
            </div>

            <div class="adm-lifecycle-footer">
              <span class="adm-card__sub font-mono">sort_order: {{ socialCtrl.localSortOrder.value }}</span>
              <div class="adm-lifecycle-actions">
                <AdmButton
                  v-if="selectedSocial.status === 'published'"
                  type="button"
                  variant="ghost"
                  size="sm"
                  :disabled="!socialCtrl.gateState.value.enabled || socialCtrl.isBusy.value"
                  @click="socialCtrl.unpublishCurrent()"
                >
                  Unpublish
                </AdmButton>
                <AdmButton
                  v-if="selectedSocial.status !== 'archived'"
                  type="button"
                  variant="ghost"
                  size="sm"
                  :disabled="!socialCtrl.gateState.value.enabled || socialCtrl.isBusy.value"
                  @click="socialCtrl.archiveCurrent()"
                >
                  Archive
                </AdmButton>
                <AdmButton
                  v-if="selectedSocial.status !== 'published'"
                  type="button"
                  variant="danger"
                  size="sm"
                  :disabled="!socialCtrl.gateState.value.enabled || socialCtrl.isBusy.value"
                  @click="socialCtrl.deleteCurrent()"
                >
                  Delete
                </AdmButton>
              </div>
            </div>
          </section>
        </div>
      </section>
    </div>

    <AdmDiffPreviewDialog
      :open="siteDiffOpen"
      :diffs="siteCtrl.diffEntries.value"
      :preview-title="`${String(sd.brandName || 'Site Settings')} — Global Config`"
      :preview-subtitle="String(sd.shortBio || '')"
      :visible="siteCtrl.localVisible.value"
      @update:open="siteDiffOpen = $event"
    />

    <AdmDiffPreviewDialog
      :open="socialDiffOpen"
      :diffs="socialCtrl.diffEntries.value"
      :preview-title="String(sld.label || 'Social Link')"
      :preview-subtitle="String(sld.url || '')"
      :visible="socialCtrl.localVisible.value"
      @update:open="socialDiffOpen = $event"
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
import AdmSelect from '@/admin/components/ui/AdmSelect.vue';
import AdmSwitch from '@/admin/components/ui/AdmSwitch.vue';
import AdmTextarea from '@/admin/components/ui/AdmTextarea.vue';
import AdmReleaseGateBanner from '@/admin/components/editors/AdmReleaseGateBanner.vue';
import AdmPublishToolbar from '@/admin/components/editors/AdmPublishToolbar.vue';
import AdmDiffPreviewDialog from '@/admin/components/editors/AdmDiffPreviewDialog.vue';
import { useAdminToast } from '@/admin/composables/useAdminToast';
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
import { useCmsRecordController } from '@/admin/composables/useCmsRecordController';
import {
  classifyCmsError,
  createCmsDraft,
  fetchCmsRecords,
  reorderCmsRecords,
  type CmsRecord,
} from '@/admin/services/adminContentService';

const PALETTE_ROUTES = ['home', 'about', 'works', 'archive', 'caseStudy', 'minimal'] as const;
type PaletteRouteKey = (typeof PALETTE_ROUTES)[number];

const placementOptions = [
  { value: 'both', label: 'Header & Footer' },
  { value: 'header', label: 'Header Only' },
  { value: 'footer', label: 'Footer Only' },
];

const { pushToast } = useAdminToast();
const { confirm } = useConfirmDialog();

const activeTab = ref<'general' | 'palettes' | 'socials'>('general');
const isLoading = ref(true);
const loadError = ref<string | null>(null);

const siteRecords = ref<CmsRecord<Record<string, unknown>>[]>([]);
const socialRecords = ref<CmsRecord<Record<string, unknown>>[]>([]);
const selectedSocialId = ref<string | null>(null);
const isCreatingSocial = ref(false);
const isReordering = ref(false);
const siteDiffOpen = ref(false);
const socialDiffOpen = ref(false);

const siteRecord = computed(() => siteRecords.value[0] ?? null);
const selectedSocial = computed(
  () => socialRecords.value.find((r) => r.id === selectedSocialId.value) ?? null
);

const siteCtrl = useCmsRecordController({
  table: 'site_settings',
  selectedRecord: siteRecord,
  onRecordUpdated: (u) => {
    siteRecords.value = [u];
  },
  onReloadRequested: async () => {
    await loadAll();
  },
});

const socialCtrl = useCmsRecordController({
  table: 'social_links',
  selectedRecord: selectedSocial,
  onRecordUpdated: (u) => {
    socialRecords.value = socialRecords.value.map((r) => (r.id === u.id ? u : r));
  },
  onRecordDeleted: (id) => {
    socialRecords.value = socialRecords.value.filter((r) => r.id !== id);
    selectedSocialId.value = socialRecords.value[0]?.id ?? null;
  },
  onReloadRequested: async () => {
    await loadAll();
  },
});

// eslint-disable-next-line @typescript-eslint/no-explicit-any
const sd = computed(() => siteCtrl.localDraft.value as Record<string, any>);
// eslint-disable-next-line @typescript-eslint/no-explicit-any
const sld = computed(() => socialCtrl.localDraft.value as Record<string, any>);

watch(
  siteRecord,
  (rec) => {
    siteCtrl.syncFromRecord(rec);
  },
  { immediate: true }
);

watch(
  selectedSocial,
  (rec) => {
    socialCtrl.syncFromRecord(rec);
  },
  { immediate: true }
);

const availabilityActiveFlag = computed({
  get: () => Boolean(sd.value.availabilityActive),
  set: (v: boolean) => {
    sd.value.availabilityActive = v;
  },
});

function siteErr(path: string): string | undefined {
  return siteCtrl.validation.value.fieldErrors[path];
}

function socialErr(path: string): string | undefined {
  return socialCtrl.validation.value.fieldErrors[path];
}

function isValidHex(val: unknown): boolean {
  return typeof val === 'string' && /^#[0-9A-Fa-f]{6}$/.test(val);
}

function paletteColors(route: PaletteRouteKey): string[] {
  const palettes = sd.value.heroStagePalettes as Record<string, unknown> | undefined;
  const list = palettes?.[route];
  return Array.isArray(list) ? (list as string[]) : [];
}

function paletteGradient(route: PaletteRouteKey): string {
  const colors = paletteColors(route).filter(isValidHex);
  if (colors.length < 2) return '#e4e4e7';
  return `linear-gradient(90deg, ${colors.join(', ')})`;
}

function setPaletteColor(route: PaletteRouteKey, idx: number, val: string) {
  const palettes = (sd.value.heroStagePalettes ?? {}) as Record<string, string[]>;
  const cur = (palettes[route] ?? []).slice();
  cur[idx] = val;
  palettes[route] = cur;
}

function addPaletteColor(route: PaletteRouteKey) {
  const palettes = (sd.value.heroStagePalettes ?? {}) as Record<string, string[]>;
  const cur = (palettes[route] ?? []).slice();
  cur.push('#1e293b');
  palettes[route] = cur;
}

function removePaletteColor(route: PaletteRouteKey, idx: number) {
  const palettes = (sd.value.heroStagePalettes ?? {}) as Record<string, string[]>;
  const cur = (palettes[route] ?? []).slice();
  if (cur.length <= 2) return;
  cur.splice(idx, 1);
  palettes[route] = cur;
}

async function switchTab(next: 'general' | 'palettes' | 'socials') {
  if (next === activeTab.value) return;
  if (activeTab.value === 'socials' && socialCtrl.isDirty.value) {
    const leave = await confirm({
      title: 'Discard unsaved link edits?',
      description: 'Switching tabs discards local unsaved edits on the selected social link.',
      confirmLabel: 'Switch tab',
      cancelLabel: 'Stay',
      danger: true,
    });
    if (!leave) return;
  }
  activeTab.value = next;
}

async function selectSocial(nextId: string) {
  if (nextId === selectedSocialId.value) return;
  if (socialCtrl.isDirty.value) {
    const leave = await confirm({
      title: 'Discard unsaved link edits?',
      description: 'Switching social links discards local unsaved changes.',
      confirmLabel: 'Switch link',
      cancelLabel: 'Stay',
      danger: true,
    });
    if (!leave) return;
  }
  selectedSocialId.value = nextId;
}

async function createSocial() {
  if (!socialCtrl.gateState.value.enabled) return;
  isCreatingSocial.value = true;
  try {
    const created = await createCmsDraft('social_links', {
      sortOrder: socialRecords.value.length + 1,
      isVisible: true,
      draftData: {
        label: 'Portfolio Profile',
        url: 'https://linkedin.com/in/midhunmohan',
        placement: 'both',
      },
    });
    socialRecords.value = [...socialRecords.value, created];
    selectedSocialId.value = created.id;
    pushToast({ title: 'Draft social link added', tone: 'success' });
  } catch (error) {
    pushToast({ title: 'Creation failed', description: classifyCmsError(error).message, tone: 'danger' });
  } finally {
    isCreatingSocial.value = false;
  }
}

async function moveSocial(index: number, delta: -1 | 1) {
  if (!socialCtrl.gateState.value.enabled) return;
  const target = index + delta;
  if (target < 0 || target >= socialRecords.value.length) return;

  const prev = socialRecords.value.slice();
  const reordered = socialRecords.value.slice();
  const [moved] = reordered.splice(index, 1);
  reordered.splice(target, 0, moved);
  socialRecords.value = reordered;
  isReordering.value = true;

  try {
    await reorderCmsRecords('social_links', reordered);
    await loadAll();
    pushToast({ title: 'Social links reordered', tone: 'success' });
  } catch (error) {
    socialRecords.value = prev;
    pushToast({ title: 'Reorder failed', description: classifyCmsError(error).message, tone: 'danger' });
  } finally {
    isReordering.value = false;
  }
}

async function loadAll() {
  isLoading.value = true;
  loadError.value = null;
  try {
    const [sites, socials] = await Promise.all([
      fetchCmsRecords('site_settings'),
      fetchCmsRecords('social_links'),
    ]);
    siteRecords.value = sites;
    socialRecords.value = socials;
    if (!selectedSocialId.value || !socials.some((s) => s.id === selectedSocialId.value)) {
      selectedSocialId.value = socials[0]?.id ?? null;
    }
    siteCtrl.syncFromRecord(sites[0] ?? null);
    if (selectedSocial.value) {
      socialCtrl.syncFromRecord(selectedSocial.value);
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

.adm-palette-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: var(--adm-space-4);

  @media (max-width: 780px) {
    grid-template-columns: 1fr;
  }
}

.adm-palette-bar {
  height: 18px;
  width: 100%;
  border-radius: var(--adm-radius-md);
  border: 1px solid var(--adm-border);
}

.adm-color-row {
  display: flex;
  align-items: flex-end;
  gap: var(--adm-space-2);

  > :nth-child(2) {
    flex: 1 1 auto;
    min-width: 0;
  }
}

.adm-color-picker {
  width: 38px;
  height: 36px;
  padding: 2px;
  border-radius: var(--adm-radius-md);
  border: 1px solid var(--adm-border);
  background-color: var(--adm-surface);
  cursor: pointer;
  flex-shrink: 0;
}

.adm-social-head {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-3);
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
</style>
