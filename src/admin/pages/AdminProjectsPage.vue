<template>
  <AdminLayout page-title="Projects">
    <div class="adm-proj-page">
      <AdmReleaseGateBanner />

      <div class="adm-proj-toolbar">
        <div class="adm-proj-toolbar__intro">
          <h1 class="adm-proj-toolbar__title">Projects</h1>
          <p class="adm-proj-toolbar__sub">
            Manage portfolio project cards, slugs, categories, tags, and cover media. Draft edits save safely and only reach the live site after explicit publication.
          </p>
        </div>

        <div class="adm-proj-toolbar__actions">
          <AdmButton
            type="button"
            variant="ghost"
            size="sm"
            :disabled="ctrl.isBusy.value || isReordering || isCreating"
            @click="loadProjects(true)"
          >
            <RefreshCw :size="14" aria-hidden="true" />
            <span>Reload</span>
          </AdmButton>
          <AdmButton
            type="button"
            variant="primary"
            size="sm"
            :disabled="!ctrl.gateState.value.enabled || isCreating || ctrl.isBusy.value || isReordering"
            :loading="isCreating"
            @click="handleCreateProject"
          >
            <Plus :size="14" aria-hidden="true" />
            <span>New Project</span>
          </AdmButton>
        </div>
      </div>

      <div v-if="loadError" class="adm-error-state" role="alert">
        <p>{{ loadError }}</p>
        <AdmButton type="button" variant="secondary" size="sm" @click="loadProjects(true)">
          Retry loading projects
        </AdmButton>
      </div>

      <div v-else-if="isLoading" class="adm-loading-state">
        <div class="adm-skeleton" style="height: 52px" />
        <div class="adm-skeleton" style="height: 460px" />
      </div>

      <div v-else-if="records.length === 0" class="adm-empty-state">
        <p>No project records found in the database.</p>
        <AdmButton
          type="button"
          variant="primary"
          size="sm"
          :disabled="!ctrl.gateState.value.enabled || isCreating"
          @click="handleCreateProject"
        >
          <Plus :size="14" aria-hidden="true" />
          <span>Create First Project</span>
        </AdmButton>
      </div>

      <div v-else class="adm-proj-grid">
        <aside class="adm-record-rail" aria-label="Project records">
          <div class="adm-record-rail__head">
            <h2 class="adm-record-rail__title">Projects ({{ filteredRecords.length }}/{{ records.length }})</h2>
            <p class="adm-record-rail__hint">
              Order changes call <code>reorder_items_guarded</code>. Clear search/filters and save local edits before reordering.
            </p>
          </div>

          <div class="adm-proj-filters">
            <AdmInput
              v-model="searchQuery"
              label="Search projects"
              placeholder="Title, number, slug, or tag…"
            />
            <AdmSelect
              v-model="categoryFilter"
              label="Category filter"
              :options="categoryFilterOptions"
            />
            <AdmSelect
              v-model="statusFilter"
              label="Publication status"
              :options="statusFilterOptions"
            />
          </div>

          <div v-if="filteredRecords.length === 0" class="adm-proj-empty-filter">
            <p>No projects match the current search or filter.</p>
            <AdmButton type="button" variant="ghost" size="sm" @click="resetFilters">
              Reset filters
            </AdmButton>
          </div>

          <ul v-else class="adm-record-list">
            <li
              v-for="rec in filteredRecords"
              :key="rec.id"
              class="adm-record-item"
              :class="{ 'is-selected': selectedId === rec.id }"
            >
              <button
                type="button"
                class="adm-record-item__btn"
                :aria-current="selectedId === rec.id ? 'true' : undefined"
                :disabled="ctrl.isBusy.value || isReordering || isCreating"
                @click="selectRecord(rec.id)"
              >
                <div class="adm-record-item__top">
                  <img
                    v-if="resolveCoverUrl(rec.coverMediaId)"
                    :src="resolveCoverUrl(rec.coverMediaId)!"
                    :alt="String(rec.draftData.title || 'Project cover')"
                    class="adm-record-item__thumb"
                    loading="lazy"
                  />
                  <div class="adm-record-item__body">
                    <div class="adm-record-item__title-row">
                      <span class="adm-record-item__title">
                        {{ String(rec.draftData.title || 'Untitled Project') }}
                      </span>
                      <span
                        v-if="rec.hasUnpublishedChanges || (selectedId === rec.id && ctrl.isDirty.value)"
                        class="adm-unsaved-dot"
                        title="Unpublished or unsaved changes"
                      />
                    </div>
                    <span class="adm-record-item__sub font-mono">
                      {{ String(rec.draftData.number || '—') }} · /{{ rec.slug || 'no-slug' }} · #{{ rec.sortOrder ?? 0 }}
                    </span>
                  </div>
                </div>

                <div class="adm-record-item__meta">
                  <AdmBadge :tone="rec.status === 'published' ? 'published' : rec.status === 'archived' ? 'neutral' : 'draft'">
                    {{ rec.status }}
                  </AdmBadge>
                  <AdmBadge v-if="!rec.isVisible" tone="neutral">Hidden</AdmBadge>
                  <AdmBadge v-if="rec.isFeatured || rec.publishedIsFeatured" tone="brand">
                    {{ rec.isFeatured && !rec.publishedIsFeatured ? 'Featured (Draft)' : 'Featured' }}
                  </AdmBadge>
                  <AdmBadge v-if="rec.isHomeSelected || rec.publishedIsHomeSelected" tone="neutral">Home</AdmBadge>
                  <AdmBadge tone="neutral">{{ resolveCategoryLabel(rec.categoryId) }}</AdmBadge>
                  <AdmBadge v-if="getLinkedCaseStudyCount(rec.id) > 0" tone="neutral" mono>
                    {{ getLinkedCaseStudyCount(rec.id) }} CS
                  </AdmBadge>
                </div>
              </button>

              <div class="adm-record-item__order" aria-label="Reorder project">
                <button
                  type="button"
                  class="adm-order-btn"
                  :disabled="!ctrl.gateState.value.enabled || isFilterActive || getRecordIndex(rec.id) <= 0 || isReordering || ctrl.isBusy.value || ctrl.isDirty.value"
                  :aria-label="`Move ${String(rec.draftData.title || 'project')} up`"
                  @click="moveRecord(rec.id, -1)"
                >
                  <ChevronUp :size="14" aria-hidden="true" />
                </button>
                <button
                  type="button"
                  class="adm-order-btn"
                  :disabled="!ctrl.gateState.value.enabled || isFilterActive || getRecordIndex(rec.id) >= records.length - 1 || isReordering || ctrl.isBusy.value || ctrl.isDirty.value"
                  :aria-label="`Move ${String(rec.draftData.title || 'project')} down`"
                  @click="moveRecord(rec.id, 1)"
                >
                  <ChevronDown :size="14" aria-hidden="true" />
                </button>
              </div>
            </li>
          </ul>
        </aside>

        <section class="adm-editor-main" aria-label="Project editor">
          <div v-if="requestedMissingId" class="adm-missing-banner" role="alert">
            <AlertTriangle :size="16" aria-hidden="true" />
            <div>
              <strong>Requested project not found.</strong>
              <span>
                No project record matches UUID <code>{{ requestedMissingId }}</code>. Select a valid project from the list instead of silently editing another record.
              </span>
            </div>
          </div>

          <div v-else-if="!selectedRecord" class="adm-empty-state">
            <p>Select a project from the list to inspect or edit its details.</p>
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
              :record-title="String(selectedRecord.draftData.title || 'Untitled Project')"
              :short-id="formatShortRecordId(selectedRecord.id)"
              :error-message="ctrl.actionError.value"
              @save="ctrl.saveDraft()"
              @publish="ctrl.publishCurrent()"
              @discard="ctrl.discardChanges()"
              @revert="ctrl.revertLocalEdits()"
              @preview="diffOpen = true"
              @reload="ctrl.reloadOnConflict()"
            />

            <div
              v-if="hasPendingFeaturedHandoff"
              class="adm-featured-warning"
              role="status"
            >
              <AlertTriangle :size="16" aria-hidden="true" />
              <div>
                <strong>Pending Featured Handoff Detected</strong>
                <span>
                  Draft featured state (<code>{{ String(selectedRecord.isFeatured) }}</code>) differs from published featured state (<code>{{ String(selectedRecord.publishedIsFeatured) }}</code>). Migration 010 blocks generic <code>publish_content_guarded</code> until the featured handoff is published via the Phase D.4.4 Featured &amp; Homepage workflow.
                </span>
              </div>
            </div>

            <!-- A. Project Information -->
            <section class="adm-proj-section" aria-labelledby="proj-sec-a">
              <header class="adm-proj-section__head">
                <h2 id="proj-sec-a" class="adm-proj-section__title">A. Project Information</h2>
                <p class="adm-proj-section__desc">
                  Core identity, slug, number, and editorial copy. Changes save to draft first and never auto-rewrite slugs.
                </p>
              </header>
              <div class="adm-form-grid">
                <AdmInput
                  v-model="d.title"
                  label="Project Title"
                  required
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                  :error="fieldErr('title')"
                  hint="Public title displayed on Works and project cards (1–140 chars)."
                />
                <AdmInput
                  v-model="ctrl.localSlug.value"
                  label="URL Slug"
                  required
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                  :error="fieldErr('slug')"
                  hint="Lowercase letters, numbers, and hyphens only. Not auto-rewritten when title changes."
                />
                <AdmInput
                  v-model="d.number"
                  label="Project Number"
                  required
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                  :error="fieldErr('number')"
                  hint="Display index or timeline label (e.g. '01 / 2025', 2–60 chars)."
                />
                <AdmInput
                  v-model="d.actionLabel"
                  label="Action Label"
                  required
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                  :error="fieldErr('actionLabel')"
                  hint="Primary CTA text on the project card (e.g. 'Explore Case Study')."
                />
                <AdmInput
                  v-model="d.pixelWord"
                  label="Pixel Word"
                  required
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                  :error="fieldErr('pixelWord')"
                  hint="Short typographic accent keyword rendered on the card."
                />
              </div>

              <AdmTextarea
                v-model="d.summary"
                label="Project Summary"
                required
                :rows="3"
                :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                :error="fieldErr('summary')"
                hint="Concise description shown on portfolio project cards (5–400 chars)."
              />

              <div v-if="slugChangedWithLinks" class="adm-slug-warning" role="status">
                <AlertTriangle :size="15" aria-hidden="true" />
                <span>
                  Changing the slug from <code>/{{ selectedRecord.publishedSlug }}</code> to <code>/{{ ctrl.localSlug.value.trim() }}</code> alters the live project URL referenced by {{ linkedCaseStudies.length }} case study record(s) and {{ linkedArchivePins.length }} archive pin(s).
                </span>
              </div>
            </section>

            <!-- B. Category & Classification -->
            <section class="adm-proj-section" aria-labelledby="proj-sec-b">
              <header class="adm-proj-section__head">
                <h2 id="proj-sec-b" class="adm-proj-section__title">B. Category &amp; Classification</h2>
                <p class="adm-proj-section__desc">
                  Assign an existing category and inspect database sort position.
                </p>
              </header>
              <div class="adm-form-grid">
                <AdmSelect
                  :key="`cat-${categories.length}`"
                  :model-value="ctrl.localCategoryId.value ?? '__none__'"
                  label="Project Category"
                  :options="categorySelectOptions"
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value || categoriesLoading"
                  :error="categoriesError ?? fieldErr('categoryId')"
                  hint="Draft, hidden, or archived categories are marked below. Public publication requires a valid, published category."
                  @update:model-value="(val) => (ctrl.localCategoryId.value = val && val !== '__none__' ? val : null)"
                />

                <div class="adm-readonly-field">
                  <span class="adm-readonly-field__label">Sort Order</span>
                  <strong class="adm-readonly-field__val font-mono">
                    Draft #{{ selectedRecord.sortOrder ?? 0 }} · Live {{ selectedRecord.publishedSortOrder !== null ? `#${selectedRecord.publishedSortOrder}` : 'Unpublished' }}
                  </strong>
                  <span class="adm-readonly-field__hint">
                    Use the Up/Down controls in the project rail to reorder safely via <code>reorder_items_guarded</code>.
                  </span>
                </div>
              </div>

              <div class="adm-cat-nav-row">
                <span class="adm-cat-nav-row__note">
                  Need to add or publish a category first?
                </span>
                <AdmButton
                  type="button"
                  variant="ghost"
                  size="sm"
                  :disabled="ctrl.isBusy.value"
                  @click="navigateToCategories"
                >
                  <ExternalLink :size="13" aria-hidden="true" />
                  <span>Open Category Manager</span>
                </AdmButton>
              </div>
            </section>

            <!-- C. Visual Presentation -->
            <section class="adm-proj-section" aria-labelledby="proj-sec-c">
              <header class="adm-proj-section__head">
                <h2 id="proj-sec-c" class="adm-proj-section__title">C. Visual Presentation</h2>
                <p class="adm-proj-section__desc">
                  Configure card theme, in-progress badge, and eligible published cover media.
                </p>
              </header>
              <div class="adm-form-grid">
                <AdmSelect
                  v-model="d.theme"
                  label="Card Theme"
                  :options="themeOptions"
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                  :error="fieldErr('theme')"
                />

                <div class="adm-switch-row">
                  <div>
                    <strong class="adm-switch-row__title">In-Progress Status</strong>
                    <p class="adm-switch-row__desc">
                      Marks the project as active/in-progress on portfolio cards (<code>inProgress</code>).
                    </p>
                  </div>
                  <AdmSwitch
                    v-model="d.inProgress"
                    label="Toggle in-progress status"
                    :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                  />
                </div>
              </div>

              <AdmMediaAssetSelect
                :model-value="ctrl.localCoverMediaId.value"
                :assets="mediaOptions"
                :loading="mediaLoading"
                :load-error="mediaError"
                :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                @update:model-value="(val) => (ctrl.localCoverMediaId.value = val)"
                @retry="loadAuxiliaryData"
              />
            </section>

            <!-- D. Tags & Nested Metadata -->
            <section class="adm-proj-section" aria-labelledby="proj-sec-d">
              <header class="adm-proj-section__head">
                <h2 id="proj-sec-d" class="adm-proj-section__title">D. Tags &amp; Metadata</h2>
                <p class="adm-proj-section__desc">
                  Manage project tags and inspect preserved nested data blocks.
                </p>
              </header>
              <AdmTagListField
                :model-value="Array.isArray(d.tags) ? d.tags : []"
                label="Project Tags"
                required
                :min-items="1"
                :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                :error="fieldErr('tags')"
                hint="Preserves exact tag strings and order. At least one tag is required by projectDataSchema."
                @update:model-value="(next) => (d.tags = next)"
              />

              <div v-if="d.homeShowcase || d.caseStudy" class="adm-nested-note">
                <strong>Preserved Nested JSON Blocks:</strong>
                <div class="adm-nested-note__badges">
                  <AdmBadge v-if="d.homeShowcase" tone="brand" mono>
                    homeShowcase ({{ d.homeShowcase.metrics?.length ?? 0 }} metrics, {{ d.homeShowcase.tools?.length ?? 0 }} tools)
                  </AdmBadge>
                  <AdmBadge v-if="d.caseStudy" tone="neutral" mono>
                    caseStudy summary ({{ d.caseStudy.keyDecisions?.length ?? 0 }} decisions)
                  </AdmBadge>
                </div>
                <span class="adm-nested-note__hint">
                  These optional nested structures are preserved verbatim during project edits and validated on save.
                </span>
              </div>
            </section>

            <!-- E. Visibility, Featured Safety & Lifecycle -->
            <section class="adm-proj-section" aria-labelledby="proj-sec-e">
              <header class="adm-proj-section__head">
                <h2 id="proj-sec-e" class="adm-proj-section__title">E. Visibility, Featured Safety &amp; Lifecycle</h2>
                <p class="adm-proj-section__desc">
                  Control card visibility, inspect read-only Featured/Homepage assignments, and perform guarded lifecycle actions.
                </p>
              </header>
              <div class="adm-switch-row">
                <div>
                  <strong class="adm-switch-row__title">
                    Draft visibility: {{ ctrl.localVisible.value ? 'Visible' : 'Hidden' }}
                  </strong>
                  <p class="adm-switch-row__desc">
                    Published visibility:
                    <strong>{{ selectedRecord.publishedIsVisible === null ? 'Not published yet' : selectedRecord.publishedIsVisible ? 'Visible' : 'Hidden' }}</strong>
                  </p>
                </div>
                <AdmSwitch
                  v-model="ctrl.localVisible.value"
                  label="Toggle project visibility"
                  :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value"
                />
              </div>

              <div class="adm-meta-grid">
                <div class="adm-meta-card">
                  <h3>Featured &amp; Homepage (Read-Only · D.4.4)</h3>
                  <dl class="adm-meta-dl">
                    <div>
                      <dt>Draft Featured</dt>
                      <dd>{{ selectedRecord.isFeatured ? 'Yes (Featured)' : 'No' }}</dd>
                    </div>
                    <div>
                      <dt>Published Featured</dt>
                      <dd>{{ selectedRecord.publishedIsFeatured === null ? '—' : selectedRecord.publishedIsFeatured ? 'Yes (Featured)' : 'No' }}</dd>
                    </div>
                    <div>
                      <dt>Draft Home Selected</dt>
                      <dd>{{ selectedRecord.isHomeSelected ? `Yes (Order #${selectedRecord.homeSortOrder ?? 0})` : 'No' }}</dd>
                    </div>
                    <div>
                      <dt>Published Home Selected</dt>
                      <dd>{{ selectedRecord.publishedIsHomeSelected ? `Yes (Order #${selectedRecord.publishedHomeSortOrder ?? 0})` : 'No' }}</dd>
                    </div>
                  </dl>
                  <p class="adm-meta-card__note">
                    Featured reassignment and homepage curation are reserved for Phase D.4.4. Generic project saves never pass <code>is_featured</code>.
                  </p>
                </div>

                <div class="adm-meta-card">
                  <h3>Lifecycle Actions</h3>
                  <p class="adm-meta-card__note">
                    Projects with linked published Case Studies or Archive Pins cannot be unpublished or deleted until dependencies are resolved.
                  </p>
                  <div class="adm-lifecycle-actions">
                    <AdmButton
                      v-if="selectedRecord.status === 'published'"
                      type="button"
                      variant="secondary"
                      size="sm"
                      :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value || hasPublishedDependencies || Boolean(selectedRecord.publishedIsFeatured)"
                      @click="ctrl.unpublishCurrent()"
                    >
                      Unpublish
                    </AdmButton>
                    <AdmButton
                      v-if="selectedRecord.status !== 'archived'"
                      type="button"
                      variant="secondary"
                      size="sm"
                      :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value || hasPublishedDependencies || Boolean(selectedRecord.isFeatured || selectedRecord.publishedIsFeatured)"
                      @click="ctrl.archiveCurrent()"
                    >
                      Archive
                    </AdmButton>
                    <AdmButton
                      v-if="selectedRecord.status === 'draft' && selectedRecord.publishedData === null"
                      type="button"
                      variant="danger"
                      size="sm"
                      :disabled="!ctrl.gateState.value.enabled || ctrl.isBusy.value || hasAnyDependencies"
                      @click="ctrl.deleteCurrent()"
                    >
                      <Trash2 :size="13" aria-hidden="true" />
                      <span>Delete Draft</span>
                    </AdmButton>
                  </div>
                </div>
              </div>
            </section>

            <!-- F. Linked Content & Record Identity -->
            <section class="adm-proj-section" aria-labelledby="proj-sec-f">
              <header class="adm-proj-section__head">
                <h2 id="proj-sec-f" class="adm-proj-section__title">F. Linked Content &amp; Record Identity</h2>
                <p class="adm-proj-section__desc">
                  Database identifiers, timestamps, and cross-entity relationships enforced by Migrations 008 and 010.
                </p>
              </header>
              <div class="adm-meta-grid">
                <div class="adm-meta-card">
                  <h3>Record Identity</h3>
                  <dl class="adm-meta-dl">
                    <div class="adm-meta-dl__stack">
                      <dt>Record UUID</dt>
                      <dd class="adm-uuid-row">
                        <code class="font-mono adm-uuid-code">{{ selectedRecord.id }}</code>
                        <AdmButton
                          type="button"
                          variant="ghost"
                          size="sm"
                          aria-label="Copy record UUID"
                          @click="copyRecordUuid(selectedRecord.id)"
                        >
                          <Copy :size="12" aria-hidden="true" />
                          <span>Copy</span>
                        </AdmButton>
                      </dd>
                    </div>
                    <div>
                      <dt>Version</dt>
                      <dd class="font-mono">v{{ selectedRecord.version }}</dd>
                    </div>
                    <div>
                      <dt>Status</dt>
                      <dd>{{ selectedRecord.status }}</dd>
                    </div>
                    <div>
                      <dt>Updated</dt>
                      <dd class="font-mono" :title="selectedRecord.updatedAt || ''">{{ formatReadableTimestamp(selectedRecord.updatedAt) }}</dd>
                    </div>
                    <div>
                      <dt>Published</dt>
                      <dd class="font-mono" :title="selectedRecord.publishedAt || ''">{{ selectedRecord.publishedAt ? formatReadableTimestamp(selectedRecord.publishedAt) : 'Not published' }}</dd>
                    </div>
                  </dl>
                </div>

                <div class="adm-meta-card">
                  <h3>Cross-Entity Relationships</h3>
                  <dl class="adm-meta-dl">
                    <div>
                      <dt>Case Studies (Draft / Live)</dt>
                      <dd class="font-mono">{{ linkedCaseStudies.length }} / {{ linkedPublishedCaseStudiesCount }}</dd>
                    </div>
                    <div>
                      <dt>Archive Pins (Draft / Live)</dt>
                      <dd class="font-mono">{{ linkedArchivePins.length }} / {{ linkedPublishedArchivePinsCount }}</dd>
                    </div>
                    <div>
                      <dt>Category</dt>
                      <dd>{{ resolveCategoryLabel(ctrl.localCategoryId.value) }}</dd>
                    </div>
                  </dl>
                  <div v-if="linkedCaseStudies.length > 0" class="adm-rel-list">
                    <span class="adm-rel-list__label">Linked Case Studies:</span>
                    <ul class="adm-rel-list__ul">
                      <li v-for="cs in linkedCaseStudies" :key="cs.id" class="font-mono">
                        /{{ cs.slug || 'no-slug' }} ({{ cs.status }})
                      </li>
                    </ul>
                  </div>
                </div>
              </div>
            </section>
          </template>
        </section>
      </div>
    </div>

    <AdmDiffPreviewDialog
      v-model:open="diffOpen"
      :record-title="String(selectedRecord?.draftData?.title || 'Project')"
      :diffs="ctrl.diffEntries.value"
      :preview-title="String(d.title || 'Untitled Project')"
      :preview-subtitle="`${String(d.number || '—')} · /${ctrl.localSlug.value || 'slug'} · ${resolveCategoryLabel(ctrl.localCategoryId.value)}`"
    />
  </AdminLayout>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import {
  AlertTriangle,
  ChevronDown,
  ChevronUp,
  Copy,
  ExternalLink,
  Plus,
  RefreshCw,
  Trash2,
} from 'lucide-vue-next';
import AdminLayout from '@/admin/layouts/AdminLayout.vue';
import AdmMediaAssetSelect from '@/admin/components/AdmMediaAssetSelect.vue';
import AdmTagListField from '@/admin/components/AdmTagListField.vue';
import AdmDiffPreviewDialog from '@/admin/components/editors/AdmDiffPreviewDialog.vue';
import AdmPublishToolbar from '@/admin/components/editors/AdmPublishToolbar.vue';
import AdmReleaseGateBanner from '@/admin/components/editors/AdmReleaseGateBanner.vue';
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmInput from '@/admin/components/ui/AdmInput.vue';
import AdmSelect from '@/admin/components/ui/AdmSelect.vue';
import AdmSwitch from '@/admin/components/ui/AdmSwitch.vue';
import AdmTextarea from '@/admin/components/ui/AdmTextarea.vue';
import { useAdminRecordSelection } from '@/admin/composables/useAdminRecordSelection';
import { useAdminToast } from '@/admin/composables/useAdminToast';
import { useCmsRecordController } from '@/admin/composables/useCmsRecordController';
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
import {
  classifyCmsError,
  createCmsDraft,
  fetchCmsRecords,
  fetchPublishedMediaOptions,
  formatShortRecordId,
  reorderCmsRecords,
  type CmsRecord,
  type PublishedMediaOption,
} from '@/admin/services/adminContentService';

const router = useRouter();
const { pushToast } = useAdminToast();
const { confirm } = useConfirmDialog();

const records = ref<CmsRecord<Record<string, unknown>>[]>([]);
const categories = ref<CmsRecord<Record<string, unknown>>[]>([]);
const caseStudies = ref<CmsRecord<Record<string, unknown>>[]>([]);
const archivePins = ref<CmsRecord<Record<string, unknown>>[]>([]);
const mediaOptions = ref<PublishedMediaOption[]>([]);

const isLoading = ref(true);
const loadError = ref<string | null>(null);
const categoriesLoading = ref(false);
const categoriesError = ref<string | null>(null);
const mediaLoading = ref(false);
const mediaError = ref<string | null>(null);

const isCreating = ref(false);
const isReordering = ref(false);
const diffOpen = ref(false);
const searchQuery = ref('');
const categoryFilter = ref('all');
const statusFilter = ref<'all' | 'published' | 'draft' | 'unpublished_changes' | 'archived'>('all');

let loadGeneration = 0;

const {
  selectedId,
  selectedRecord,
  requestedMissingId,
  syncSelectionWithRecords,
  selectRecord,
  onRecordDeleted,
} = useAdminRecordSelection({
  records,
  isDirty: () => ctrl.isDirty.value,
  isBusy: () => ctrl.isBusy.value || isReordering.value || isCreating.value,
  itemNoun: 'project',
});

const ctrl = useCmsRecordController<Record<string, unknown>>({
  table: 'projects',
  selectedRecord,
  onRecordUpdated: (updated) => {
    const idx = records.value.findIndex((r) => r.id === updated.id);
    if (idx !== -1) records.value[idx] = updated;
  },
  onRecordDeleted: async (deletedId) => {
    records.value = records.value.filter((r) => r.id !== deletedId);
    await onRecordDeleted(deletedId, records.value);
  },
  onReloadRequested: async () => {
    await loadProjects(true);
  },
});

const d = computed(() => ctrl.localDraft.value as Record<string, any>);

watch(
  selectedRecord,
  (rec) => {
    ctrl.syncFromRecord(rec);
  },
  { immediate: true }
);

const isFilterActive = computed(
  () =>
    searchQuery.value.trim().length > 0 ||
    categoryFilter.value !== 'all' ||
    statusFilter.value !== 'all'
);

const themeOptions = [
  { value: 'dark', label: 'Dark' },
  { value: 'terracotta', label: 'Terracotta' },
  { value: 'stone', label: 'Stone' },
];

const statusFilterOptions = [
  { value: 'all', label: 'All statuses' },
  { value: 'published', label: 'Published' },
  { value: 'draft', label: 'Draft only' },
  { value: 'unpublished_changes', label: 'Unpublished changes' },
  { value: 'archived', label: 'Archived' },
];

const categoryFilterOptions = computed(() => [
  { value: 'all', label: 'All categories' },
  ...categories.value.map((c) => ({
    value: c.id,
    label: String(c.draftData.label || c.slug || c.id.slice(0, 8)),
  })),
]);

const categorySelectOptions = computed(() => {
  const base = [{ value: '__none__', label: 'Unassigned (no category)' }];
  const mapped = categories.value.map((c) => {
    const name = String(c.draftData.label || c.slug || 'Untitled');
    const tags: string[] = [];
    if (c.status !== 'published') tags.push(c.status);
    if (!c.isVisible) tags.push('hidden');
    const suffix = tags.length > 0 ? ` [${tags.join(', ')}]` : '';
    return { value: c.id, label: `${name}${suffix}` };
  });
  if (
    ctrl.localCategoryId.value &&
    !categories.value.some((c) => c.id === ctrl.localCategoryId.value)
  ) {
    mapped.unshift({
      value: ctrl.localCategoryId.value,
      label: `Referenced category (${ctrl.localCategoryId.value.slice(0, 8)}…)`,
    });
  }
  return [...base, ...mapped];
});

const filteredRecords = computed(() => {
  const q = searchQuery.value.trim().toLowerCase();
  return records.value.filter((rec) => {
    if (categoryFilter.value !== 'all' && rec.categoryId !== categoryFilter.value) {
      return false;
    }
    if (statusFilter.value === 'unpublished_changes') {
      if (!rec.hasUnpublishedChanges) return false;
    } else if (statusFilter.value !== 'all' && rec.status !== statusFilter.value) {
      return false;
    }
    if (!q) return true;
    const title = String(rec.draftData.title ?? '').toLowerCase();
    const num = String(rec.draftData.number ?? '').toLowerCase();
    const slug = String(rec.slug ?? '').toLowerCase();
    const tags = Array.isArray(rec.draftData.tags)
      ? rec.draftData.tags.map((t) => String(t).toLowerCase()).join(' ')
      : '';
    return title.includes(q) || num.includes(q) || slug.includes(q) || tags.includes(q);
  });
});

const linkedCaseStudies = computed(() => {
  const id = selectedRecord.value?.id;
  if (!id) return [];
  return caseStudies.value.filter(
    (cs) => cs.projectId === id || cs.publishedProjectId === id
  );
});

const linkedPublishedCaseStudiesCount = computed(
  () =>
    linkedCaseStudies.value.filter(
      (cs) => cs.status === 'published' && cs.publishedProjectId === selectedRecord.value?.id
    ).length
);

const linkedArchivePins = computed(() => {
  const id = selectedRecord.value?.id;
  if (!id) return [];
  return archivePins.value.filter(
    (ap) => ap.projectId === id || ap.publishedProjectId === id
  );
});

const linkedPublishedArchivePinsCount = computed(
  () =>
    linkedArchivePins.value.filter(
      (ap) => ap.status === 'published' && ap.publishedProjectId === selectedRecord.value?.id
    ).length
);

const hasAnyDependencies = computed(
  () => linkedCaseStudies.value.length > 0 || linkedArchivePins.value.length > 0
);

const hasPublishedDependencies = computed(
  () => linkedPublishedCaseStudiesCount.value > 0 || linkedPublishedArchivePinsCount.value > 0
);

const slugChangedWithLinks = computed(() => {
  const rec = selectedRecord.value;
  if (!rec || !rec.publishedSlug) return false;
  return (
    ctrl.localSlug.value.trim() !== rec.publishedSlug &&
    hasAnyDependencies.value
  );
});

const hasPendingFeaturedHandoff = computed(() => {
  const rec = selectedRecord.value;
  if (!rec) return false;
  return Boolean(rec.isFeatured) !== Boolean(rec.publishedIsFeatured);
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

function getLinkedCaseStudyCount(projectId: string): number {
  return caseStudies.value.filter(
    (cs) => cs.projectId === projectId || cs.publishedProjectId === projectId
  ).length;
}

function getRecordIndex(id: string): number {
  return records.value.findIndex((r) => r.id === id);
}

function fieldErr(path: string): string | undefined {
  return ctrl.validation.value.fieldErrors[path];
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

async function copyRecordUuid(id: string) {
  try {
    await navigator.clipboard.writeText(id);
    pushToast({ title: 'UUID copied', description: id, tone: 'success' });
  } catch {
    pushToast({ title: 'Copy unavailable', description: 'Select and copy the UUID manually.', tone: 'warning' });
  }
}

function resetFilters() {
  searchQuery.value = '';
  categoryFilter.value = 'all';
  statusFilter.value = 'all';
}

async function loadAuxiliaryData(gen: number = loadGeneration) {
  categoriesLoading.value = true;
  categoriesError.value = null;
  mediaLoading.value = true;
  mediaError.value = null;

  const [catRes, mediaRes, csRes, apRes] = await Promise.allSettled([
    fetchCmsRecords('project_categories'),
    fetchPublishedMediaOptions(),
    fetchCmsRecords('case_studies'),
    fetchCmsRecords('archive_pins'),
  ]);

  if (gen !== loadGeneration) return;

  if (catRes.status === 'fulfilled') {
    categories.value = catRes.value;
  } else {
    categoriesError.value = classifyCmsError(catRes.reason).message;
  }
  categoriesLoading.value = false;

  if (mediaRes.status === 'fulfilled') {
    mediaOptions.value = mediaRes.value;
  } else {
    mediaError.value = classifyCmsError(mediaRes.reason).message;
  }
  mediaLoading.value = false;

  if (csRes.status === 'fulfilled') caseStudies.value = csRes.value;
  if (apRes.status === 'fulfilled') archivePins.value = apRes.value;
}

async function loadProjects(preserveSelection = false) {
  const gen = ++loadGeneration;
  isLoading.value = true;
  loadError.value = null;
  try {
    const [fetched] = await Promise.all([
      fetchCmsRecords('projects'),
      loadAuxiliaryData(gen),
    ]);
    if (gen !== loadGeneration) return;
    records.value = fetched;
    await syncSelectionWithRecords(fetched);
    if (!preserveSelection) {
      ctrl.syncFromRecord(selectedRecord.value);
    }
  } catch (err) {
    if (gen !== loadGeneration) return;
    loadError.value = classifyCmsError(err).message;
  } finally {
    if (gen === loadGeneration) {
      isLoading.value = false;
    }
  }
}

async function handleCreateProject() {
  if (!ctrl.gateState.value.enabled || ctrl.isBusy.value || isReordering.value || isCreating.value) {
    return;
  }
  if (ctrl.isDirty.value) {
    const discardOk = await confirm({
      title: 'Discard unsaved edits to create a project?',
      description: 'You have unsaved local edits on the current project. Creating a new draft will switch away and discard those unsaved edits.',
      confirmLabel: 'Discard & create draft',
      cancelLabel: 'Keep editing',
      tone: 'danger',
    });
    if (!discardOk) return;
  }

  isCreating.value = true;
  try {
    const nextOrder = records.value.length + 1;
    const suffix = String(Date.now()).slice(-4);
    const created = await createCmsDraft('projects', {
      slug: `new-project-${suffix}`,
      categoryId: categories.value[0]?.id ?? null,
      sortOrder: nextOrder,
      isVisible: true,
      draftData: {
        number: `${String(nextOrder).padStart(2, '0')} / ${new Date().getFullYear()}`,
        actionLabel: 'Explore Case Study',
        pixelWord: 'WORK',
        title: 'Untitled Project',
        summary: 'Draft project summary awaiting editorial details.',
        tags: ['Product Design'],
        theme: 'dark',
        inProgress: true,
      },
    });
    records.value = [...records.value, created];
    await selectRecord(created.id);
    pushToast({
      title: 'Draft project created',
      description: `Created draft /${created.slug}. Edit and save before publishing.`,
      tone: 'success',
    });
  } catch (err) {
    pushToast({
      title: 'Could not create project',
      description: classifyCmsError(err).message,
      tone: 'danger',
    });
  } finally {
    isCreating.value = false;
  }
}

async function moveRecord(id: string, delta: -1 | 1) {
  if (
    !ctrl.gateState.value.enabled ||
    isFilterActive.value ||
    ctrl.isBusy.value ||
    ctrl.isDirty.value ||
    isReordering.value
  ) {
    return;
  }
  const index = getRecordIndex(id);
  const target = index + delta;
  if (index < 0 || target < 0 || target >= records.value.length) return;

  const reordered = [...records.value];
  const [moved] = reordered.splice(index, 1);
  reordered.splice(target, 0, moved);

  isReordering.value = true;
  try {
    await reorderCmsRecords('projects', reordered);
    await loadProjects(true);
    pushToast({
      title: 'Project order updated',
      description: 'Draft project ordering saved cleanly.',
      tone: 'success',
    });
  } catch (err) {
    pushToast({
      title: 'Reorder blocked',
      description: classifyCmsError(err).message,
      tone: 'danger',
    });
    await loadProjects(true);
  } finally {
    isReordering.value = false;
  }
}

async function navigateToCategories() {
  if (ctrl.isBusy.value) return;
  if (ctrl.isDirty.value) {
    const proceed = await confirm({
      title: 'Leave Projects with unsaved edits?',
      description: 'You have unsaved local edits on the current project. Navigating to Category Manager will discard them.',
      confirmLabel: 'Leave & discard edits',
      cancelLabel: 'Stay on Projects',
      tone: 'danger',
    });
    if (!proceed) return;
  }
  await router.push('/admin/categories');
}

onMounted(() => {
  void loadProjects(false);
});
</script>

<style scoped lang="scss">
.adm-proj-page {
  display: flex;
  flex-direction: column;
  gap: 16px;
}

.adm-proj-toolbar {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
  justify-content: space-between;
  gap: 12px;
}

.adm-proj-toolbar__title {
  margin: 0;
  font-size: 1.35rem;
  font-weight: 600;
  color: var(--adm-text-primary);
}

.adm-proj-toolbar__sub {
  margin: 4px 0 0;
  font-size: 0.85rem;
  color: var(--adm-text-secondary);
}

.adm-proj-toolbar__actions {
  display: flex;
  align-items: center;
  gap: 8px;
}

.adm-proj-grid {
  display: grid;
  grid-template-columns: minmax(270px, 320px) minmax(0, 1fr);
  gap: 18px;
  align-items: start;
  width: 100%;

  @media (max-width: 1024px) {
    grid-template-columns: minmax(0, 1fr);
  }
}

.adm-record-rail {
  display: flex;
  flex-direction: column;
  gap: 12px;
  min-width: 0;
  padding: 14px;
  border-radius: 14px;
  background: var(--adm-surface);
  border: 1px solid var(--adm-border);
}

.adm-record-rail__title {
  margin: 0;
  font-size: 0.92rem;
  font-weight: 600;
  color: var(--adm-text-primary);
}

.adm-record-rail__hint {
  margin: 4px 0 0;
  font-size: 0.74rem;
  color: var(--adm-text-muted);
  line-height: 1.4;
}

.adm-proj-filters {
  display: flex;
  flex-direction: column;
  gap: 10px;
}

.adm-proj-empty-filter {
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  gap: 8px;
  padding: 12px;
  border-radius: 10px;
  border: 1px dashed var(--adm-border-subtle);
  font-size: 0.82rem;
  color: var(--adm-text-muted);
}

.adm-record-list {
  list-style: none;
  margin: 0;
  padding: 0;
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.adm-record-item {
  display: flex;
  align-items: stretch;
  gap: 6px;
  border-radius: 10px;
  border: 1px solid var(--adm-border-subtle);
  background: var(--adm-bg-elevated);
  overflow: hidden;

  &.is-selected {
    border-color: var(--adm-brand);
    box-shadow: 0 0 0 1px var(--adm-brand);
  }
}

.adm-record-item__btn {
  flex: 1;
  min-width: 0;
  text-align: left;
  padding: 10px 12px;
  background: transparent;
  border: 0;
  cursor: pointer;
  display: flex;
  flex-direction: column;
  gap: 8px;
  color: inherit;

  &:focus-visible {
    outline: 2px solid var(--adm-brand-ring);
    outline-offset: -2px;
  }
}

.adm-record-item__top {
  display: flex;
  align-items: center;
  gap: 10px;
}

.adm-record-item__thumb {
  width: 40px;
  height: 30px;
  object-fit: cover;
  border-radius: 5px;
  border: 1px solid var(--adm-border-subtle);
  flex-shrink: 0;
}

.adm-record-item__body {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 3px;
}

.adm-record-item__title-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 6px;
}

.adm-record-item__title {
  font-size: 0.86rem;
  font-weight: 600;
  color: var(--adm-text-primary);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.adm-record-item__sub {
  font-size: 0.72rem;
  color: var(--adm-text-muted);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.adm-unsaved-dot {
  width: 8px;
  height: 8px;
  border-radius: 50%;
  background: var(--adm-warning-text);
  flex-shrink: 0;
}

.adm-record-item__meta {
  display: flex;
  flex-wrap: wrap;
  gap: 5px;
}

.adm-record-item__order {
  display: flex;
  flex-direction: column;
  border-left: 1px solid var(--adm-border-subtle);
}

.adm-order-btn {
  flex: 1;
  width: 28px;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  background: transparent;
  border: 0;
  color: var(--adm-text-muted);
  cursor: pointer;

  &:hover:not(:disabled) {
    background: var(--adm-bg-surface);
    color: var(--adm-text-primary);
  }

  &:disabled {
    opacity: 0.35;
    cursor: not-allowed;
  }

  & + & {
    border-top: 1px solid var(--adm-border-subtle);
  }
}

.adm-editor-main {
  display: flex;
  flex-direction: column;
  gap: 16px;
  min-width: 0;
  width: 100%;
  container-type: inline-size;
}

.adm-proj-section {
  display: flex;
  flex-direction: column;
  gap: 14px;
  min-width: 0;
  padding: 18px 20px;
  border-radius: 14px;
  border: 1px solid var(--adm-border);
  background: var(--adm-surface);
}

.adm-proj-section__head {
  display: flex;
  flex-direction: column;
  gap: 4px;
}

.adm-proj-section__title {
  margin: 0;
  font-size: 1.02rem;
  font-weight: 600;
  letter-spacing: -0.01em;
  color: var(--adm-text);
}

.adm-proj-section__desc {
  margin: 0;
  font-size: 0.82rem;
  line-height: 1.45;
  color: var(--adm-text-muted);
}

.adm-form-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 14px;

  @container (max-width: 540px) {
    grid-template-columns: minmax(0, 1fr);
  }

  @media (max-width: 640px) {
    grid-template-columns: minmax(0, 1fr);
  }
}

.adm-readonly-field {
  display: flex;
  flex-direction: column;
  gap: 4px;
  padding: 10px 12px;
  border-radius: 10px;
  border: 1px solid var(--adm-border-subtle);
  background: var(--adm-bg-elevated);
}

.adm-readonly-field__label {
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--adm-text-secondary);
}

.adm-readonly-field__val {
  font-size: 0.82rem;
  color: var(--adm-text-primary);
}

.adm-readonly-field__hint {
  font-size: 0.72rem;
  color: var(--adm-text-muted);
}

.adm-cat-nav-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  padding-top: 4px;
}

.adm-cat-nav-row__note {
  font-size: 0.78rem;
  color: var(--adm-text-muted);
}

.adm-switch-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  padding: 12px 14px;
  border-radius: 10px;
  border: 1px solid var(--adm-border);
  background: var(--adm-surface-2);

  > div {
    flex: 1;
    min-width: 0;
  }

  > :last-child {
    flex-shrink: 0;
  }
}

.adm-switch-row__title {
  font-size: 0.84rem;
  color: var(--adm-text-primary);
}

.adm-switch-row__desc {
  margin: 2px 0 0;
  font-size: 0.76rem;
  color: var(--adm-text-muted);
}

.adm-nested-note {
  display: flex;
  flex-direction: column;
  gap: 6px;
  padding: 10px 12px;
  border-radius: 10px;
  border: 1px solid var(--adm-border-subtle);
  background: var(--adm-bg-elevated);
  font-size: 0.78rem;
  color: var(--adm-text-secondary);
}

.adm-nested-note__badges {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}

.adm-nested-note__hint {
  font-size: 0.74rem;
  color: var(--adm-text-muted);
}

.adm-meta-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 14px;

  @container (max-width: 580px) {
    grid-template-columns: minmax(0, 1fr);
  }

  @media (max-width: 768px) {
    grid-template-columns: minmax(0, 1fr);
  }
}

.adm-meta-card {
  padding: 14px;
  border-radius: 10px;
  border: 1px solid var(--adm-border);
  background: var(--adm-surface-2);
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;

  h3 {
    margin: 0;
    font-size: 0.84rem;
    font-weight: 600;
    color: var(--adm-text);
  }
}

.adm-meta-card__note {
  margin: 0;
  font-size: 0.76rem;
  color: var(--adm-text-muted);
  line-height: 1.45;
}

.adm-meta-dl {
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 8px;

  > div {
    display: flex;
    flex-wrap: wrap;
    align-items: baseline;
    justify-content: space-between;
    gap: 4px 12px;
    font-size: 0.78rem;
  }

  > div.adm-meta-dl__stack {
    flex-direction: column;
    align-items: stretch;
    gap: 4px;
  }

  dt {
    color: var(--adm-text-muted);
    flex-shrink: 0;
  }

  dd {
    margin: 0;
    color: var(--adm-text);
    text-align: right;
    word-break: break-word;
  }
}

.adm-uuid-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  text-align: left !important;
}

.adm-uuid-code {
  font-size: 0.74rem;
  word-break: break-all;
  color: var(--adm-text);
}

.adm-rel-list {
  display: flex;
  flex-direction: column;
  gap: 4px;
  font-size: 0.74rem;
}

.adm-rel-list__label {
  color: var(--adm-text-muted);
}

.adm-rel-list__ul {
  margin: 0;
  padding-left: 16px;
  color: var(--adm-text-primary);
}

.adm-lifecycle-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}

.adm-missing-banner,
.adm-featured-warning,
.adm-slug-warning {
  display: flex;
  align-items: flex-start;
  gap: 10px;
  padding: 12px 14px;
  border-radius: 10px;
  font-size: 0.8rem;
  line-height: 1.45;

  > div {
    display: flex;
    flex-direction: column;
    gap: 2px;
  }
}

.adm-missing-banner {
  border: 1px solid var(--adm-danger-border);
  background: var(--adm-danger-bg);
  color: var(--adm-danger-text);
}

.adm-featured-warning,
.adm-slug-warning {
  border: 1px solid var(--adm-warning-border);
  background: var(--adm-warning-bg);
  color: var(--adm-warning-text);
}

.adm-error-state,
.adm-empty-state {
  padding: 20px;
  border-radius: 12px;
  border: 1px solid var(--adm-border-subtle);
  background: var(--adm-bg-surface);
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  gap: 10px;
  font-size: 0.86rem;
  color: var(--adm-text-secondary);
}

.adm-loading-state {
  display: flex;
  flex-direction: column;
  gap: 12px;
}
</style>
