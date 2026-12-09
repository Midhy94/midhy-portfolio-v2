<template>
  <AdminLayout page-title="Featured & Homepage">
    <div class="adm-feat-page">
      <AdmReleaseGateBanner />

      <div class="adm-feat-toolbar">
        <div class="adm-feat-toolbar__intro">
          <h1 class="adm-feat-toolbar__title">Featured &amp; Homepage</h1>
          <p class="adm-feat-toolbar__sub">
            Curate the single Featured project and the ordered Homepage showcase selection. Draft assignments never alter the live site until explicitly published.
          </p>
        </div>

        <div class="adm-feat-toolbar__actions">
          <AdmButton
            type="button"
            variant="ghost"
            size="sm"
            :disabled="isMutating"
            @click="loadAll(true)"
          >
            <RefreshCw :size="14" aria-hidden="true" />
            <span>Reload</span>
          </AdmButton>
        </div>
      </div>

      <div v-if="actionError" class="adm-error-banner" role="alert">
        <AlertTriangle :size="16" aria-hidden="true" />
        <div class="adm-error-banner__copy">
          <strong>{{ conflictDetected ? 'Concurrent Modification Detected' : 'Operation Notice' }}</strong>
          <span>{{ actionError }}</span>
        </div>
        <AdmButton type="button" variant="secondary" size="sm" @click="loadAll(true)">
          Reload Latest
        </AdmButton>
      </div>

      <div v-if="loadError" class="adm-error-state" role="alert">
        <p>{{ loadError }}</p>
        <AdmButton type="button" variant="secondary" size="sm" @click="loadAll(true)">
          Retry loading featured &amp; homepage data
        </AdmButton>
      </div>

      <div v-else-if="isLoading" class="adm-loading-state">
        <div class="adm-skeleton" style="height: 180px" />
        <div class="adm-skeleton" style="height: 320px" />
      </div>

      <div v-else-if="projects.length === 0" class="adm-empty-state">
        <p>No projects found in the database.</p>
      </div>

      <div v-else class="adm-feat-sections">
        <!-- SECTION A: FEATURED PROJECT MANAGEMENT -->
        <section class="adm-feat-section" aria-labelledby="feat-sec-a">
          <header class="adm-feat-section__head">
            <div>
              <h2 id="feat-sec-a" class="adm-feat-section__title">A. Featured Project Assignment</h2>
              <p class="adm-feat-section__desc">
                Assign a draft featured project, then publish the handoff. Other draft content stays private.
              </p>
            </div>
            <AdmBadge :tone="hasPendingFeaturedHandoff ? 'warning' : 'published'" dot>
              {{ hasPendingFeaturedHandoff ? 'Pending Featured Handoff' : 'Live & Draft Aligned' }}
            </AdmBadge>
          </header>

          <div class="adm-feat-compare">
            <!-- Currently Live Featured -->
            <article class="adm-feat-card" aria-label="Currently live featured project">
              <div class="adm-feat-card__eyebrow">
                <AdmBadge tone="published" dot>Currently Live Featured</AdmBadge>
                <span v-if="publishedFeatured" class="font-mono adm-feat-card__ver">v{{ publishedFeatured.version }}</span>
              </div>

              <div v-if="publishedFeatured" class="adm-feat-card__body">
                <div class="adm-feat-card__hero">
                  <img
                    v-if="resolveCoverUrl(publishedFeatured.publishedCoverMediaId ?? publishedFeatured.coverMediaId)"
                    :src="resolveCoverUrl(publishedFeatured.publishedCoverMediaId ?? publishedFeatured.coverMediaId)!"
                    :alt="String((publishedFeatured.publishedData ?? publishedFeatured.draftData).title || 'Featured cover')"
                    class="adm-feat-card__thumb"
                    loading="lazy"
                  />
                  <div class="adm-feat-card__headings">
                    <span class="adm-feat-card__num font-mono">
                      {{ String((publishedFeatured.publishedData ?? publishedFeatured.draftData).number || '—') }} · {{ resolveCategoryLabel(publishedFeatured.publishedCategoryId ?? publishedFeatured.categoryId) }}
                    </span>
                    <h3 class="adm-feat-card__title">
                      {{ String((publishedFeatured.publishedData ?? publishedFeatured.draftData).title || 'Untitled') }}
                    </h3>
                  </div>
                </div>
                <p class="adm-feat-card__summary">
                  {{ String((publishedFeatured.publishedData ?? publishedFeatured.draftData).summary || '') }}
                </p>
                <div class="adm-feat-card__meta">
                  <AdmBadge tone="published">{{ publishedFeatured.status }}</AdmBadge>
                  <AdmBadge :tone="publishedFeatured.publishedIsVisible ? 'neutral' : 'warning'">
                    {{ publishedFeatured.publishedIsVisible ? 'Visible' : 'Hidden' }}
                  </AdmBadge>
                  <AdmBadge v-if="publishedFeatured.hasUnpublishedChanges" tone="warning">
                    Has unpublished edits
                  </AdmBadge>
                  <span class="adm-feat-card__time font-mono" :title="publishedFeatured.updatedAt || ''">
                    Updated {{ formatReadableTimestamp(publishedFeatured.updatedAt) }}
                  </span>
                </div>
                <div class="adm-feat-card__foot">
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    :disabled="isMutating"
                    @click="openInProjectsManager(publishedFeatured.id)"
                  >
                    <ExternalLink :size="13" aria-hidden="true" />
                    <span>Open in Projects</span>
                  </AdmButton>
                </div>
              </div>
              <p v-else class="adm-feat-card__empty">
                No published featured project is currently live.
              </p>
            </article>

            <!-- Draft Featured Assignment -->
            <article class="adm-feat-card" aria-label="Draft featured assignment">
              <div class="adm-feat-card__eyebrow">
                <AdmBadge :tone="hasPendingFeaturedHandoff ? 'warning' : 'brand'" dot>
                  {{ hasPendingFeaturedHandoff ? 'Draft Featured (Pending Publish)' : 'Draft Featured Assignment' }}
                </AdmBadge>
                <span v-if="draftFeatured" class="font-mono adm-feat-card__ver">v{{ draftFeatured.version }}</span>
              </div>

              <div v-if="draftFeatured" class="adm-feat-card__body">
                <div class="adm-feat-card__hero">
                  <img
                    v-if="resolveCoverUrl(draftFeatured.coverMediaId)"
                    :src="resolveCoverUrl(draftFeatured.coverMediaId)!"
                    :alt="String(draftFeatured.draftData.title || 'Draft featured cover')"
                    class="adm-feat-card__thumb"
                    loading="lazy"
                  />
                  <div class="adm-feat-card__headings">
                    <span class="adm-feat-card__num font-mono">
                      {{ String(draftFeatured.draftData.number || '—') }} · {{ resolveCategoryLabel(draftFeatured.categoryId) }}
                    </span>
                    <h3 class="adm-feat-card__title">
                      {{ String(draftFeatured.draftData.title || 'Untitled') }}
                    </h3>
                  </div>
                </div>
                <p class="adm-feat-card__summary">
                  {{ String(draftFeatured.draftData.summary || '') }}
                </p>
                <div class="adm-feat-card__meta">
                  <AdmBadge :tone="draftFeatured.status === 'published' ? 'published' : 'draft'">
                    {{ draftFeatured.status }}
                  </AdmBadge>
                  <AdmBadge :tone="draftFeatured.isVisible ? 'neutral' : 'warning'">
                    Draft {{ draftFeatured.isVisible ? 'Visible' : 'Hidden' }}
                  </AdmBadge>
                  <AdmBadge v-if="draftFeatured.hasUnpublishedChanges" tone="warning">
                    Pending draft changes
                  </AdmBadge>
                  <span class="adm-feat-card__time font-mono" :title="draftFeatured.updatedAt || ''">
                    Updated {{ formatReadableTimestamp(draftFeatured.updatedAt) }}
                  </span>
                </div>

                <div v-if="featuredPublishBlocker" class="adm-inline-warn" role="status">
                  <AlertTriangle :size="14" aria-hidden="true" />
                  <span>{{ featuredPublishBlocker }}</span>
                </div>

                <div class="adm-feat-card__foot">
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    :disabled="isMutating"
                    @click="openInProjectsManager(draftFeatured.id)"
                  >
                    <ExternalLink :size="13" aria-hidden="true" />
                    <span>Open in Projects</span>
                  </AdmButton>

                  <AdmButton
                    v-if="hasPendingFeaturedHandoff"
                    type="button"
                    variant="primary"
                    size="sm"
                    :disabled="!mutationsEnabled || isMutating || Boolean(featuredPublishBlocker)"
                    @click="handlePublishFeatured"
                  >
                    <UploadCloud :size="14" aria-hidden="true" />
                    <span>Publish Featured Handoff</span>
                  </AdmButton>
                </div>
              </div>
              <p v-else class="adm-feat-card__empty">
                No draft featured project assigned. Select an eligible project below to assign one in draft.
              </p>
            </article>
          </div>

          <div class="adm-feat-picker">
            <div class="adm-feat-picker__head">
              <h3>Select Draft Featured Project</h3>
              <p class="adm-feat-picker__note">
                Archived projects cannot be assigned as featured. Assigning a draft featured project updates <code>is_featured</code> in draft only and does not alter the live portfolio.
              </p>
            </div>

            <div class="adm-feat-filters">
              <AdmInput
                v-model="featuredSearch"
                label="Search projects"
                placeholder="Title, number, or slug…"
              />
              <AdmSelect
                v-model="featuredCategoryFilter"
                label="Category filter"
                :options="categoryFilterOptions"
              />
            </div>

            <ul class="adm-feat-list">
              <li
                v-for="proj in filteredFeaturedCandidates"
                :key="proj.id"
                class="adm-feat-row"
                :class="{ 'is-current': draftFeatured?.id === proj.id }"
              >
                <div class="adm-feat-row__info">
                  <img
                    v-if="resolveCoverUrl(proj.coverMediaId)"
                    :src="resolveCoverUrl(proj.coverMediaId)!"
                    :alt="String(proj.draftData.title || 'Cover')"
                    class="adm-feat-row__thumb"
                    loading="lazy"
                  />
                  <div class="adm-feat-row__text">
                    <strong>{{ String(proj.draftData.title || 'Untitled Project') }}</strong>
                    <span class="font-mono adm-feat-row__sub">
                      {{ String(proj.draftData.number || '—') }} · {{ resolveCategoryLabel(proj.categoryId) }} · v{{ proj.version }}
                    </span>
                    <div class="adm-feat-row__badges">
                      <AdmBadge :tone="proj.status === 'published' ? 'published' : proj.status === 'archived' ? 'neutral' : 'draft'">
                        {{ proj.status }}
                      </AdmBadge>
                      <AdmBadge v-if="proj.publishedIsFeatured" tone="published">Live Featured</AdmBadge>
                      <AdmBadge v-if="proj.isFeatured" tone="brand">Draft Featured</AdmBadge>
                      <AdmBadge v-if="proj.status === 'archived'" tone="warning">
                        Ineligible (archived)
                      </AdmBadge>
                    </div>
                  </div>
                </div>

                <div class="adm-feat-row__actions">
                  <AdmButton
                    type="button"
                    variant="secondary"
                    size="sm"
                    :disabled="!mutationsEnabled || isMutating || proj.status === 'archived' || draftFeatured?.id === proj.id"
                    @click="handleAssignDraftFeatured(proj)"
                  >
                    <Star :size="13" aria-hidden="true" />
                    <span>{{ draftFeatured?.id === proj.id ? 'Draft Featured' : 'Assign Draft Featured' }}</span>
                  </AdmButton>
                </div>
              </li>
            </ul>
          </div>
        </section>

        <!-- SECTION B: HOMEPAGE SELECTION & ORDERING -->
        <section class="adm-feat-section" aria-labelledby="feat-sec-b">
          <header class="adm-feat-section__head">
            <div>
              <h2 id="feat-sec-b" class="adm-feat-section__title">B. Homepage Selection &amp; Ordering</h2>
              <p class="adm-feat-section__desc">
                Controls <code>is_home_selected</code> and <code>home_sort_order</code> independently from general Works ordering. Public homepage renders all published selected projects sorted ascending (currently {{ publishedHomeProjects.length }} live; no hardcoded cap).
              </p>
            </div>
            <AdmBadge :tone="hasAnyHomePending ? 'warning' : 'published'" mono>
              {{ draftHomeProjects.length }} Draft / {{ publishedHomeProjects.length }} Live
            </AdmBadge>
          </header>

          <div class="adm-inline-info" role="note">
            <Info :size="15" aria-hidden="true" />
            <div class="adm-home-pub-bar">
              <span>
                Save the draft selection and order first. Publish when you are ready to update the live homepage.
              </span>
              <AdmButton
                type="button"
                variant="primary"
                size="sm"
                :disabled="!mutationsEnabled || isMutating || !hasAnyHomePending || Boolean(homepageArrangementBlocker)"
                @click="handlePublishHomepageArrangement"
              >
                <UploadCloud :size="14" aria-hidden="true" />
                <span>Publish Homepage Arrangement</span>
              </AdmButton>
            </div>
          </div>

          <div v-if="homepageArrangementBlocker && hasAnyHomePending" class="adm-inline-warn" role="status">
            <AlertTriangle :size="15" aria-hidden="true" />
            <span>{{ homepageArrangementBlocker }}</span>
          </div>

          <div class="adm-home-queue">
            <h3>Draft Homepage Selection ({{ draftHomeProjects.length }})</h3>
            <p v-if="draftHomeProjects.length === 0" class="adm-feat-card__empty">
              No projects are currently selected for the homepage in draft.
            </p>
            <ul v-else class="adm-feat-list">
              <li
                v-for="(proj, idx) in draftHomeProjects"
                :key="proj.id"
                class="adm-feat-row"
              >
                <div class="adm-feat-row__order" aria-label="Homepage order">
                  <button
                    type="button"
                    class="adm-order-btn"
                    :disabled="!mutationsEnabled || isMutating || idx === 0"
                    :aria-label="`Move ${String(proj.draftData.title || 'project')} up in homepage order`"
                    @click="handleMoveHomeOrder(proj.id, -1)"
                  >
                    <ChevronUp :size="14" aria-hidden="true" />
                  </button>
                  <button
                    type="button"
                    class="adm-order-btn"
                    :disabled="!mutationsEnabled || isMutating || idx === draftHomeProjects.length - 1"
                    :aria-label="`Move ${String(proj.draftData.title || 'project')} down in homepage order`"
                    @click="handleMoveHomeOrder(proj.id, 1)"
                  >
                    <ChevronDown :size="14" aria-hidden="true" />
                  </button>
                </div>

                <div class="adm-feat-row__info">
                  <img
                    v-if="resolveCoverUrl(proj.coverMediaId)"
                    :src="resolveCoverUrl(proj.coverMediaId)!"
                    :alt="String(proj.draftData.title || 'Cover')"
                    class="adm-feat-row__thumb"
                    loading="lazy"
                  />
                  <div class="adm-feat-row__text">
                    <strong>{{ String(proj.draftData.title || 'Untitled Project') }}</strong>
                    <span class="font-mono adm-feat-row__sub">
                      Draft Home #{{ proj.homeSortOrder ?? idx + 1 }} · Live {{ proj.publishedIsHomeSelected ? `#${proj.publishedHomeSortOrder ?? 0}` : 'Not on Home' }} · {{ resolveCategoryLabel(proj.categoryId) }}
                    </span>
                    <div class="adm-feat-row__badges">
                      <AdmBadge :tone="proj.status === 'published' ? 'published' : 'draft'">{{ proj.status }}</AdmBadge>
                      <AdmBadge v-if="!proj.isVisible" tone="warning">Hidden</AdmBadge>
                      <AdmBadge v-if="hasHomepageMetadataChanges(proj)" tone="warning">Home diff pending</AdmBadge>
                      <AdmBadge v-if="hasUnrelatedNonHomepageChanges(proj)" tone="danger">
                        Unrelated draft edits (resolve in Projects)
                      </AdmBadge>
                    </div>
                  </div>
                </div>

                <div class="adm-feat-row__actions">
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    :disabled="isMutating"
                    @click="openDiffPreview(proj)"
                  >
                    <Eye :size="13" aria-hidden="true" />
                    <span>Diff</span>
                  </AdmButton>
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    :disabled="isMutating"
                    @click="openInProjectsManager(proj.id)"
                  >
                    <ExternalLink :size="13" aria-hidden="true" />
                    <span>Edit</span>
                  </AdmButton>
                  <AdmButton
                    type="button"
                    variant="secondary"
                    size="sm"
                    :disabled="!mutationsEnabled || isMutating"
                    @click="handleToggleHomeSelected(proj, false)"
                  >
                    Remove
                  </AdmButton>
                </div>
              </li>
            </ul>
          </div>

          <div v-if="pendingHomeRemovals.length > 0" class="adm-home-queue">
            <h3>Pending Homepage Removals ({{ pendingHomeRemovals.length }})</h3>
            <ul class="adm-feat-list">
              <li v-for="proj in pendingHomeRemovals" :key="proj.id" class="adm-feat-row">
                <div class="adm-feat-row__info">
                  <div class="adm-feat-row__text">
                    <strong>{{ String(proj.draftData.title || 'Untitled') }}</strong>
                    <span class="font-mono adm-feat-row__sub">
                      Live Home #{{ proj.publishedHomeSortOrder ?? 0 }} &rarr; Removed in draft
                    </span>
                  </div>
                </div>
                <div class="adm-feat-row__actions">
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    :disabled="isMutating"
                    @click="openDiffPreview(proj)"
                  >
                    Diff
                  </AdmButton>
                  <AdmButton
                    type="button"
                    variant="secondary"
                    size="sm"
                    :disabled="!mutationsEnabled || isMutating"
                    @click="handleToggleHomeSelected(proj, true)"
                  >
                    Restore to Draft
                  </AdmButton>
                </div>
              </li>
            </ul>
          </div>

          <div class="adm-home-queue">
            <h3>Add Eligible Projects to Homepage</h3>
            <p v-if="eligibleToAddToHome.length === 0" class="adm-feat-card__empty">
              All non-archived projects are already in the draft homepage selection.
            </p>
            <ul v-else class="adm-feat-list">
              <li v-for="proj in eligibleToAddToHome" :key="proj.id" class="adm-feat-row">
                <div class="adm-feat-row__info">
                  <img
                    v-if="resolveCoverUrl(proj.coverMediaId)"
                    :src="resolveCoverUrl(proj.coverMediaId)!"
                    :alt="String(proj.draftData.title || 'Cover')"
                    class="adm-feat-row__thumb"
                    loading="lazy"
                  />
                  <div class="adm-feat-row__text">
                    <strong>{{ String(proj.draftData.title || 'Untitled') }}</strong>
                    <span class="font-mono adm-feat-row__sub">
                      {{ String(proj.draftData.number || '—') }} · {{ resolveCategoryLabel(proj.categoryId) }}
                    </span>
                  </div>
                </div>
                <div class="adm-feat-row__actions">
                  <AdmButton
                    type="button"
                    variant="secondary"
                    size="sm"
                    :disabled="!mutationsEnabled || isMutating"
                    @click="handleToggleHomeSelected(proj, true)"
                  >
                    <Plus :size="13" aria-hidden="true" />
                    <span>Add to Homepage</span>
                  </AdmButton>
                </div>
              </li>
            </ul>
          </div>
        </section>

        <!-- SECTION C: READ-ONLY HOMEPAGE ARRANGEMENT PREVIEW -->
        <section class="adm-feat-section" aria-labelledby="feat-sec-c">
          <header class="adm-feat-section__head">
            <div>
              <h2 id="feat-sec-c" class="adm-feat-section__title">C. Homepage Arrangement Preview (Read-Only)</h2>
              <p class="adm-feat-section__desc">
                Side-by-side comparison of currently live homepage cards versus your draft homepage queue.
              </p>
            </div>
          </header>

          <div class="adm-preview-columns">
            <div class="adm-preview-col">
              <h3>Published Live Homepage ({{ publishedHomeProjects.length }})</h3>
              <ol class="adm-preview-cards">
                <li v-for="(proj, idx) in publishedHomeProjects" :key="proj.id" class="adm-preview-item">
                  <span class="adm-preview-item__idx font-mono">#{{ idx + 1 }}</span>
                  <img
                    v-if="resolveCoverUrl(proj.publishedCoverMediaId ?? proj.coverMediaId)"
                    :src="resolveCoverUrl(proj.publishedCoverMediaId ?? proj.coverMediaId)!"
                    :alt="String((proj.publishedData ?? proj.draftData).title || 'Cover')"
                    class="adm-preview-item__thumb"
                    loading="lazy"
                  />
                  <div class="adm-preview-item__copy">
                    <strong>{{ String((proj.publishedData ?? proj.draftData).title || 'Untitled') }}</strong>
                    <span class="font-mono">
                      {{ String((proj.publishedData ?? proj.draftData).number || '—') }} · {{ resolveCategoryLabel(proj.publishedCategoryId ?? proj.categoryId) }}
                    </span>
                  </div>
                  <AdmBadge v-if="(proj.publishedData ?? proj.draftData).homeShowcase" tone="published" mono>
                    homeShowcase
                  </AdmBadge>
                </li>
              </ol>
            </div>

            <div class="adm-preview-col">
              <h3>Draft Homepage Arrangement ({{ draftHomeProjects.length }})</h3>
              <ol class="adm-preview-cards">
                <li v-for="(proj, idx) in draftHomeProjects" :key="proj.id" class="adm-preview-item">
                  <span class="adm-preview-item__idx font-mono">#{{ idx + 1 }}</span>
                  <img
                    v-if="resolveCoverUrl(proj.coverMediaId)"
                    :src="resolveCoverUrl(proj.coverMediaId)!"
                    :alt="String(proj.draftData.title || 'Cover')"
                    class="adm-preview-item__thumb"
                    loading="lazy"
                  />
                  <div class="adm-preview-item__copy">
                    <strong>{{ String(proj.draftData.title || 'Untitled') }}</strong>
                    <span class="font-mono">
                      {{ String(proj.draftData.number || '—') }} · {{ resolveCategoryLabel(proj.categoryId) }}
                    </span>
                  </div>
                  <AdmBadge v-if="proj.draftData.homeShowcase" tone="brand" mono>
                    homeShowcase
                  </AdmBadge>
                </li>
              </ol>
            </div>
          </div>
        </section>
      </div>
    </div>

    <AdmDiffPreviewDialog
      v-model:open="diffOpen"
      :record-title="String(diffTarget?.draftData?.title || 'Project')"
      :diffs="diffTargetEntries"
      :preview-title="String(diffTarget?.draftData?.title || 'Untitled Project')"
      :preview-subtitle="`Home: ${diffTarget?.isHomeSelected ? `#${diffTarget?.homeSortOrder ?? 0}` : 'Off'} · Live: ${diffTarget?.publishedIsHomeSelected ? `#${diffTarget?.publishedHomeSortOrder ?? 0}` : 'Off'}`"
    />
  </AdminLayout>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import {
  AlertTriangle,
  ChevronDown,
  ChevronUp,
  ExternalLink,
  Eye,
  Info,
  Plus,
  RefreshCw,
  Star,
  UploadCloud,
} from 'lucide-vue-next';
import AdminLayout from '@/admin/layouts/AdminLayout.vue';
import AdmDiffPreviewDialog from '@/admin/components/editors/AdmDiffPreviewDialog.vue';
import AdmReleaseGateBanner from '@/admin/components/editors/AdmReleaseGateBanner.vue';
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmInput from '@/admin/components/ui/AdmInput.vue';
import AdmSelect from '@/admin/components/ui/AdmSelect.vue';
import { isAdminMutationsEnabled } from '@/admin/config/releaseGate';
import { useAdminToast } from '@/admin/composables/useAdminToast';
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
import { useUnsavedChanges } from '@/admin/composables/useUnsavedChanges';
import {
  assignFeaturedProjectDraft,
  classifyCmsError,
  computeRecordDiff,
  fetchCmsRecords,
  fetchPublishedMediaOptions,
  hasHomepageMetadataChanges,
  hasUnrelatedNonHomepageChanges,
  publishFeaturedProject,
  publishHomepageArrangement,
  saveHomepageArrangementDraft,
  type CmsRecord,
  type PublishedMediaOption,
} from '@/admin/services/adminContentService';

const router = useRouter();
const { pushToast } = useAdminToast();
const { confirm } = useConfirmDialog();

const projects = ref<CmsRecord<Record<string, unknown>>[]>([]);
const categories = ref<CmsRecord<Record<string, unknown>>[]>([]);
const mediaOptions = ref<PublishedMediaOption[]>([]);

const isLoading = ref(true);
const loadError = ref<string | null>(null);
const actionError = ref<string | null>(null);
const conflictDetected = ref(false);
const isMutating = ref(false);

const featuredSearch = ref('');
const featuredCategoryFilter = ref('all');

const diffOpen = ref(false);
const diffTarget = ref<CmsRecord<Record<string, unknown>> | null>(null);

let loadGeneration = 0;

const mutationsEnabled = computed(() => isAdminMutationsEnabled());

useUnsavedChanges(
  computed(() => false),
  {
    isBusy: isMutating,
    onBusyBlocked: () => {
      pushToast({
        title: 'Operation in progress',
        description: 'Wait for the active request to finish before leaving Featured & Homepage.',
        tone: 'warning',
      });
    },
  }
);

const publishedFeatured = computed(
  () => projects.value.find((p) => p.publishedIsFeatured && p.status === 'published') ?? null
);

const draftFeatured = computed(
  () => projects.value.find((p) => p.isFeatured && p.status !== 'archived') ?? null
);

const hasPendingFeaturedHandoff = computed(() => {
  const pubId = publishedFeatured.value?.id ?? null;
  const draftId = draftFeatured.value?.id ?? null;
  return pubId !== draftId;
});

const featuredPublishBlocker = computed(() => {
  const rec = draftFeatured.value;
  if (!rec || !hasPendingFeaturedHandoff.value) return null;
  if (rec.status !== 'published' || rec.publishedData === null) {
    return 'This project is still an unpublished draft. Publish the project in Projects Manager before promoting it as live featured.';
  }
  if (rec.publishedIsVisible !== true) {
    return 'This project is hidden on the live portfolio. Publish visibility = Visible in Projects Manager before promoting it as live featured.';
  }
  return null;
});

const categoryFilterOptions = computed(() => [
  { value: 'all', label: 'All categories' },
  ...categories.value.map((c) => ({
    value: c.id,
    label: String(c.draftData.label || c.slug || c.id.slice(0, 8)),
  })),
]);

const filteredFeaturedCandidates = computed(() => {
  const q = featuredSearch.value.trim().toLowerCase();
  return projects.value.filter((p) => {
    if (featuredCategoryFilter.value !== 'all' && p.categoryId !== featuredCategoryFilter.value) {
      return false;
    }
    if (!q) return true;
    const title = String(p.draftData.title ?? '').toLowerCase();
    const num = String(p.draftData.number ?? '').toLowerCase();
    const slug = String(p.slug ?? '').toLowerCase();
    return title.includes(q) || num.includes(q) || slug.includes(q);
  });
});

const publishedHomeProjects = computed(() =>
  projects.value
    .filter((p) => p.status === 'published' && p.publishedIsVisible === true && p.publishedIsHomeSelected === true)
    .sort((a, b) => (a.publishedHomeSortOrder ?? 0) - (b.publishedHomeSortOrder ?? 0))
);

const draftHomeProjects = computed(() =>
  projects.value
    .filter((p) => p.status !== 'archived' && p.isHomeSelected === true)
    .sort((a, b) => (a.homeSortOrder ?? 0) - (b.homeSortOrder ?? 0))
);

const savedDraftArrangement = computed(() =>
  draftHomeProjects.value.map((p) => ({ id: p.id, homeSortOrder: p.homeSortOrder ?? 0 }))
);

const publishedArrangement = computed(() =>
  projects.value
    .filter((p) => p.status === 'published' && p.publishedIsHomeSelected === true)
    .map((p) => ({ id: p.id, homeSortOrder: p.publishedHomeSortOrder ?? 0 }))
    .sort((a, b) => a.homeSortOrder - b.homeSortOrder)
);

const pendingHomeRemovals = computed(() =>
  projects.value.filter(
    (p) => p.status === 'published' && p.publishedIsHomeSelected === true && p.isHomeSelected === false
  )
);

const eligibleToAddToHome = computed(() =>
  projects.value.filter((p) => p.status !== 'archived' && !p.isHomeSelected)
);

const hasAnyHomePending = computed(() => {
  const draft = savedDraftArrangement.value;
  const published = publishedArrangement.value;
  return draft.length !== published.length || draft.some((item) =>
    !published.some((live) => item.id === live.id && item.homeSortOrder === live.homeSortOrder)
  );
});

const homepageArrangementBlocker = computed(() => {
  for (const proj of draftHomeProjects.value) {
    if (proj.status !== 'published' || proj.publishedData === null) {
      return `Project "${String(proj.draftData.title || proj.slug)}" is still an unpublished draft. Remove it from the draft arrangement, publish it in Projects Manager, then add it again.`;
    }
    if (proj.publishedIsVisible !== true) {
      return `Project "${String(proj.draftData.title || proj.slug)}" is hidden on the live site. Remove it from the draft arrangement, publish visibility in Projects Manager, then add it again.`;
    }
  }
  return null;
});

const diffTargetEntries = computed(() => {
  const rec = diffTarget.value;
  if (!rec) return [];
  return computeRecordDiff(
    rec.publishedData as Record<string, unknown> | null,
    rec.draftData as Record<string, unknown>,
    {
      publishedVisible: rec.publishedIsVisible,
      draftVisible: rec.isVisible,
      publishedSortOrder: rec.publishedSortOrder,
      draftSortOrder: rec.sortOrder,
      publishedSlug: rec.publishedSlug ?? null,
      draftSlug: rec.slug ?? null,
      publishedCategoryId: rec.publishedCategoryId ?? null,
      draftCategoryId: rec.categoryId ?? null,
      publishedCoverMediaId: rec.publishedCoverMediaId ?? null,
      draftCoverMediaId: rec.coverMediaId ?? null,
      publishedHomeSelected: rec.publishedIsHomeSelected ?? null,
      draftHomeSelected: rec.isHomeSelected ?? false,
      publishedHomeSortOrder: rec.publishedHomeSortOrder ?? null,
      draftHomeSortOrder: rec.homeSortOrder ?? 0,
    }
  );
});

function resolveCategoryLabel(catId: string | null | undefined): string {
  if (!catId) return 'Uncategorized';
  const found = categories.value.find((c) => c.id === catId);
  return found ? String(found.draftData.label || found.slug || 'Category') : `Cat ${catId.slice(0, 6)}`;
}

function resolveCoverUrl(mediaId: string | null | undefined): string | null {
  if (!mediaId) return null;
  return mediaOptions.value.find((m) => m.id === mediaId)?.publicUrl ?? null;
}

function formatReadableTimestamp(iso: string | null | undefined): string {
  if (!iso) return '—';
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return iso;
  return dt.toLocaleString(undefined, {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
}

function openDiffPreview(proj: CmsRecord<Record<string, unknown>>) {
  diffTarget.value = proj;
  diffOpen.value = true;
}

async function openInProjectsManager(projectId: string) {
  if (isMutating.value) return;
  await router.push({ path: '/admin/projects', query: { record: projectId } });
}

async function loadAll(silent = false) {
  const gen = ++loadGeneration;
  if (!silent) isLoading.value = true;
  loadError.value = null;
  actionError.value = null;
  conflictDetected.value = false;

  try {
    const [projRes, catRes, mediaRes] = await Promise.all([
      fetchCmsRecords('projects'),
      fetchCmsRecords('project_categories'),
      fetchPublishedMediaOptions(),
    ]);
    if (gen !== loadGeneration) return;
    projects.value = projRes;
    categories.value = catRes;
    mediaOptions.value = mediaRes;
  } catch (err) {
    if (gen !== loadGeneration) return;
    loadError.value = classifyCmsError(err).message;
  } finally {
    if (gen === loadGeneration) {
      isLoading.value = false;
    }
  }
}

async function handleAssignDraftFeatured(target: CmsRecord<Record<string, unknown>>) {
  if (!mutationsEnabled.value || isMutating.value || target.status === 'archived') return;
  isMutating.value = true;
  actionError.value = null;
  conflictDetected.value = false;
  try {
    await assignFeaturedProjectDraft(target, draftFeatured.value);
    await loadAll(true);
    pushToast({
      title: 'Draft featured updated',
      description: `${String(target.draftData.title || 'Project')} assigned as draft featured. Live site unchanged until published.`,
      tone: 'success',
    });
  } catch (err) {
    const classified = classifyCmsError(err);
    actionError.value = classified.message;
    conflictDetected.value = classified.category === 'conflict';
    pushToast({ title: 'Could not assign draft featured', description: classified.message, tone: 'danger' });
  } finally {
    isMutating.value = false;
  }
}

async function handlePublishFeatured() {
  const next = draftFeatured.value;
  if (!mutationsEnabled.value || isMutating.value || !next || !hasPendingFeaturedHandoff.value || featuredPublishBlocker.value) {
    return;
  }
  const currentName = publishedFeatured.value
    ? String((publishedFeatured.value.publishedData ?? publishedFeatured.value.draftData).title || 'Untitled')
    : 'None';
  const nextName = String(next.draftData.title || 'Untitled');

  isMutating.value = true;
  try {
    const confirmed = await confirm({
      title: 'Publish live featured project handoff?',
      description:
        'This executes publish_featured_project_guarded atomically across both affected projects without publishing unrelated draft content.',
      confirmLabel: 'Publish Featured Handoff',
      cancelLabel: 'Cancel',
      metaRows: [
        { label: 'Current live featured project', value: currentName },
        { label: 'New live featured project', value: nextName },
        { label: 'New featured UUID', value: next.id, mono: true },
        { label: 'Concurrency token', value: `v${next.version}`, mono: true },
      ],
    });
    if (!confirmed) return;

    actionError.value = null;
    conflictDetected.value = false;
    await publishFeaturedProject(next, publishedFeatured.value, '');
    await loadAll(true);
    pushToast({
      title: 'Featured project published',
      description: `${nextName} is now the live featured project.`,
      tone: 'success',
    });
  } catch (err) {
    const classified = classifyCmsError(err);
    actionError.value = classified.message;
    conflictDetected.value = classified.category === 'conflict';
    pushToast({ title: 'Featured publication failed', description: classified.message, tone: 'danger' });
  } finally {
    isMutating.value = false;
  }
}

function buildArrangementTokens(targetIds: string[], baselineIds: string[]) {
  const affectedIds = Array.from(new Set([...targetIds, ...baselineIds]));
  const tokens: Record<string, { version: number; updated_at: string | null }> = {};
  for (const id of affectedIds) {
    const rec = projects.value.find((p) => p.id === id);
    if (rec) {
      tokens[id] = { version: rec.version, updated_at: rec.updatedAt };
    }
  }
  return tokens;
}

async function handleToggleHomeSelected(proj: CmsRecord<Record<string, unknown>>, nextSelected: boolean) {
  if (!mutationsEnabled.value || isMutating.value || loadError.value || proj.status === 'archived') return;
  isMutating.value = true;
  actionError.value = null;
  conflictDetected.value = false;
  try {
    const currentDraft = savedDraftArrangement.value;
    const nextList = nextSelected
      ? [...draftHomeProjects.value, proj]
      : draftHomeProjects.value.filter((p) => p.id !== proj.id);
    const items = nextList.map((p, idx) => ({ id: p.id, homeSortOrder: idx + 1 }));
    const tokens = buildArrangementTokens(items.map((i) => i.id), currentDraft.map((p) => p.id));
    await saveHomepageArrangementDraft(items, currentDraft, tokens);
    await loadAll(true);
    pushToast({
      title: nextSelected ? 'Added to draft homepage' : 'Removed from draft homepage',
      description: `${String(proj.draftData.title || 'Project')} saved in draft arrangement.`,
      tone: 'success',
    });
  } catch (err) {
    const classified = classifyCmsError(err);
    if (classified.category === 'conflict' || classified.category === 'network' || classified.code === 'NO_OP_HOMEPAGE_PUBLICATION') {
      await loadAll(true);
    }
    actionError.value = classified.message;
    conflictDetected.value = classified.category === 'conflict';
    pushToast({ title: 'Homepage draft save failed', description: classified.message, tone: 'danger' });
  } finally {
    isMutating.value = false;
  }
}

async function handleMoveHomeOrder(projectId: string, delta: -1 | 1) {
  if (!mutationsEnabled.value || isMutating.value || loadError.value) return;
  const list = [...draftHomeProjects.value];
  const idx = list.findIndex((p) => p.id === projectId);
  const target = idx + delta;
  if (idx < 0 || target < 0 || target >= list.length) return;
  const currentDraft = savedDraftArrangement.value;
  const [moved] = list.splice(idx, 1);
  list.splice(target, 0, moved);

  isMutating.value = true;
  actionError.value = null;
  conflictDetected.value = false;
  try {
    const items = list.map((p, orderIdx) => ({ id: p.id, homeSortOrder: orderIdx + 1 }));
    const tokens = buildArrangementTokens(items.map((i) => i.id), currentDraft.map((p) => p.id));
    await saveHomepageArrangementDraft(items, currentDraft, tokens);
    await loadAll(true);
    pushToast({
      title: 'Homepage order updated',
      description: 'Draft homepage arrangement saved via save_homepage_arrangement_draft_guarded.',
      tone: 'success',
    });
  } catch (err) {
    const classified = classifyCmsError(err);
    if (classified.category === 'conflict' || classified.category === 'network' || classified.code === 'NO_OP_HOMEPAGE_PUBLICATION') {
      await loadAll(true);
    }
    actionError.value = classified.message;
    conflictDetected.value = classified.category === 'conflict';
    pushToast({ title: 'Homepage reorder blocked', description: classified.message, tone: 'danger' });
  } finally {
    isMutating.value = false;
  }
}

async function handlePublishHomepageArrangement() {
  if (
    !mutationsEnabled.value ||
    isMutating.value ||
    loadError.value ||
    !hasAnyHomePending.value ||
    homepageArrangementBlocker.value
  ) {
    return;
  }
  const items = savedDraftArrangement.value;
  const expectedPublished = publishedArrangement.value;
  const tokens = buildArrangementTokens(items.map((i) => i.id), expectedPublished.map((p) => p.id));

  isMutating.value = true;
  try {
    const confirmed = await confirm({
      title: 'Publish complete homepage arrangement?',
      description:
        'Executes publish_homepage_arrangement_guarded atomically across all affected projects without publishing unrelated draft content.',
      confirmLabel: 'Publish Homepage Arrangement',
      cancelLabel: 'Cancel',
      metaRows: [
        { label: 'Live count', value: `${expectedPublished.length} project(s)` },
        { label: 'Draft count', value: `${items.length} project(s)` },
        {
          label: 'New live order',
          value: draftHomeProjects.value.map((p, i) => `${i + 1}. ${String(p.draftData.title || p.slug)}`).join(' · ') || 'None',
        },
      ],
    });
    if (!confirmed) return;

    actionError.value = null;
    conflictDetected.value = false;
    await publishHomepageArrangement(items, items, expectedPublished, tokens, '');
    await loadAll(true);
    pushToast({
      title: 'Homepage arrangement published',
      description: 'All affected homepage assignments updated atomically.',
      tone: 'success',
    });
  } catch (err) {
    const classified = classifyCmsError(err);
    if (classified.category === 'conflict' || classified.category === 'network' || classified.code === 'NO_OP_HOMEPAGE_PUBLICATION') {
      await loadAll(true);
    }
    actionError.value = classified.message;
    conflictDetected.value = classified.category === 'conflict';
    pushToast({ title: 'Homepage publication failed', description: classified.message, tone: 'danger' });
  } finally {
    isMutating.value = false;
  }
}

onMounted(() => {
  void loadAll(false);
});
</script>

<style scoped lang="scss">
.adm-feat-page {
  display: flex;
  flex-direction: column;
  gap: 16px;
  min-width: 0;
  width: 100%;
  container-type: inline-size;
}

.adm-feat-toolbar {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
  justify-content: space-between;
  gap: 12px;
}

.adm-feat-toolbar__title {
  margin: 0;
  font-size: 1.35rem;
  font-weight: 600;
  color: var(--adm-text);
}

.adm-feat-toolbar__sub {
  margin: 4px 0 0;
  font-size: 0.85rem;
  color: var(--adm-text-muted);
}

.adm-feat-sections {
  display: flex;
  flex-direction: column;
  gap: 18px;
  min-width: 0;
}

.adm-feat-section {
  display: flex;
  flex-direction: column;
  gap: 14px;
  min-width: 0;
  padding: 18px 20px;
  border-radius: 14px;
  border: 1px solid var(--adm-border);
  background: var(--adm-surface);
  container-type: inline-size;
}

.adm-feat-section__head {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
  justify-content: space-between;
  gap: 10px;
}

.adm-feat-section__title {
  margin: 0;
  font-size: 1.05rem;
  font-weight: 600;
  color: var(--adm-text);
}

.adm-feat-section__desc {
  overflow-wrap: anywhere;
  margin: 4px 0 0;
  font-size: 0.82rem;
  color: var(--adm-text-muted);
  line-height: 1.45;
}

.adm-feat-compare,
.adm-preview-columns {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 14px;

  @container (max-width: 680px) {
    grid-template-columns: minmax(0, 1fr);
  }
}

.adm-feat-card,
.adm-preview-col {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
  padding: 14px;
  border-radius: 12px;
  border: 1px solid var(--adm-border);
  background: var(--adm-surface-2);
}

.adm-feat-card__eyebrow {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
}

.adm-feat-card__ver {
  font-size: 0.74rem;
  color: var(--adm-text-muted);
}

.adm-feat-card__hero {
  display: flex;
  align-items: center;
  gap: 12px;
  min-width: 0;
}

.adm-feat-card__thumb,
.adm-feat-row__thumb,
.adm-preview-item__thumb {
  object-fit: cover;
  border-radius: 6px;
  border: 1px solid var(--adm-border);
  flex-shrink: 0;
}

.adm-feat-card__thumb {
  width: 64px;
  height: 46px;
}

.adm-feat-row__thumb,
.adm-preview-item__thumb {
  width: 44px;
  height: 32px;
}

.adm-feat-card__headings {
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 2px;
}

.adm-feat-card__num {
  font-size: 0.72rem;
  color: var(--adm-text-muted);
}

.adm-feat-card__title {
  margin: 0;
  font-size: 0.98rem;
  font-weight: 600;
  color: var(--adm-text);
}

.adm-feat-card__summary {
  margin: 0;
  font-size: 0.82rem;
  color: var(--adm-text-muted);
  line-height: 1.45;
}

.adm-feat-card__meta {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
}

.adm-feat-card__time {
  font-size: 0.72rem;
  color: var(--adm-text-muted);
}

.adm-feat-card__foot {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  padding-top: 4px;
}

.adm-feat-card__empty {
  margin: 0;
  font-size: 0.82rem;
  color: var(--adm-text-muted);
}

.adm-feat-picker,
.adm-home-queue {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;

  h3 {
    margin: 0;
    font-size: 0.88rem;
    font-weight: 600;
    color: var(--adm-text);
  }
}

.adm-feat-picker__note {
  margin: 2px 0 0;
  font-size: 0.78rem;
  color: var(--adm-text-muted);
}

.adm-feat-filters {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 12px;

  @container (max-width: 540px) {
    grid-template-columns: minmax(0, 1fr);
  }
}

.adm-feat-list {
  list-style: none;
  margin: 0;
  padding: 0;
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.adm-feat-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  padding: 10px 12px;
  border-radius: 10px;
  border: 1px solid var(--adm-border);
  background: var(--adm-surface-2);

  &.is-current {
    border-color: var(--adm-brand);
    box-shadow: 0 0 0 1px var(--adm-brand);
  }
}

.adm-feat-row__order {
  display: flex;
  flex-direction: column;
  border: 1px solid var(--adm-border);
  border-radius: 6px;
  overflow: hidden;
  flex-shrink: 0;
}

.adm-order-btn {
  width: 28px;
  height: 22px;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  background: var(--adm-surface);
  border: 0;
  color: var(--adm-text-muted);
  cursor: pointer;

  &:hover:not(:disabled) {
    color: var(--adm-text);
  }

  &:disabled {
    opacity: 0.35;
    cursor: not-allowed;
  }

  & + & {
    border-top: 1px solid var(--adm-border);
  }
}

.adm-feat-row__info {
  flex: 1 1 240px;
  min-width: 0;
  display: flex;
  align-items: center;
  gap: 10px;
}

.adm-feat-row__text {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 3px;

  strong {
    font-size: 0.86rem;
    color: var(--adm-text);
  }
}

.adm-feat-row__sub {
  font-size: 0.72rem;
  color: var(--adm-text-muted);
}

.adm-feat-row__badges {
  display: flex;
  flex-wrap: wrap;
  gap: 5px;
}

.adm-feat-row__actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
}

.adm-preview-cards {
  list-style: none;
  margin: 0;
  padding: 0;
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.adm-preview-item {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 8px 10px;
  border-radius: 8px;
  border: 1px solid var(--adm-border);
  background: var(--adm-surface);
}

.adm-preview-item__idx {
  font-size: 0.78rem;
  font-weight: 600;
  color: var(--adm-text-muted);
  flex-shrink: 0;
}

.adm-preview-item__copy {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 2px;

  strong {
    font-size: 0.84rem;
    color: var(--adm-text);
  }

  span {
    font-size: 0.72rem;
    color: var(--adm-text-muted);
  }
}

.adm-inline-warn,
.adm-inline-info,
.adm-error-banner {
  display: flex;
  align-items: flex-start;
  gap: 10px;
  padding: 10px 12px;
  border-radius: 10px;
  font-size: 0.78rem;
  line-height: 1.45;
}

.adm-inline-warn {
  border: 1px solid var(--adm-warn-border);
  background: var(--adm-warn-bg);
  color: var(--adm-warn-text);
}

.adm-inline-info {
  border: 1px solid var(--adm-border);
  background: var(--adm-surface-2);
  color: var(--adm-text-muted);
}

.adm-home-pub-bar {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;

  > span {
    flex: 1 1 260px;
  }
}

.adm-error-banner {
  border: 1px solid var(--adm-danger-border);
  background: var(--adm-danger-bg);
  color: var(--adm-danger-text);
  justify-content: space-between;
  flex-wrap: wrap;
}

.adm-error-banner__copy {
  flex: 1 1 240px;
  display: flex;
  flex-direction: column;
  gap: 2px;
}

.adm-error-state,
.adm-empty-state {
  padding: 20px;
  border-radius: 12px;
  border: 1px solid var(--adm-border);
  background: var(--adm-surface);
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  gap: 10px;
  font-size: 0.86rem;
  color: var(--adm-text-muted);
}

.adm-loading-state {
  display: flex;
  flex-direction: column;
  gap: 12px;
}
</style>
