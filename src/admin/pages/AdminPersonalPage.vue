<template>
  <AdminLayout>
    <div class="adm-editor-page">
      <header class="adm-editor-header">
        <div>
          <p class="adm-editor-kicker font-mono">Phase D.3.1 · Core Sections</p>
          <h1 class="adm-editor-title">Personal Information Sections</h1>
          <p class="adm-editor-sub">
            Structured draft and publication workflows across all 11 landing, About, Works, and Archive sections.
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
        <aside class="adm-record-rail" aria-label="Personal sections selector">
          <div class="adm-record-rail__head">
            <h2 class="adm-record-rail__title">Sections ({{ records.length }})</h2>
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
                  <span class="adm-record-item__name">{{ sectionTitle(rec.sectionKey) }}</span>
                  <span class="adm-record-item__meta font-mono">
                    <span>{{ rec.sectionKey }}</span>
                    <span v-if="!rec.isVisible">· hidden</span>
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
          <h2>Requested section unavailable</h2>
          <p>
            No personal section matches requested ID <code class="font-mono">{{ requestedMissingId }}</code>.
            Choose a section from the left rail or explicitly load the first available section.
          </p>
          <AdmButton type="button" variant="secondary" size="sm" @click="clearMissingSelection">
            Select first available section
          </AdmButton>
        </div>

        <section v-else-if="selectedRecord" :key="selectedRecord.id" class="adm-card" :aria-label="`Edit ${sectionTitle(selectedRecord.sectionKey)} section`">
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
            :record-title="sectionTitle(selectedRecord.sectionKey)"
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
              <h2 class="adm-card__title">{{ sectionTitle(selectedRecord.sectionKey) }}</h2>
              <p class="adm-card__sub font-mono">section_key: {{ selectedRecord.sectionKey }}</p>
            </div>
            <AdmSwitch
              id="personal-section-visible"
              v-model="ctrl.localVisible.value"
              label="Visible on site"
              description="Uncheck to hide without deleting."
            />
          </div>

          <!-- 1. HERO -->
          <template v-if="selectedRecord.sectionKey === 'hero'">
            <div class="adm-field-grid">
              <AdmInput v-model="d.greeting" label="Greeting" :error="err('greeting')" required />
              <AdmInput v-model="d.overline" label="Overline" :error="err('overline')" required />
              <AdmInput v-model="d.roleLine1" label="Role Line 1" :error="err('roleLine1')" required />
              <AdmInput v-model="d.roleLine2" label="Role Line 2" :error="err('roleLine2')" required />
              <AdmInput v-model="d.headlineStart" label="Headline Start" :error="err('headlineStart')" required />
              <AdmInput v-model="d.headlineMiddle" label="Headline Middle" :error="err('headlineMiddle')" required />
              <AdmInput v-model="d.headlineEnd" label="Headline End" :error="err('headlineEnd')" required />
              <AdmInput v-model="d.headlineAccent" label="Headline Accent" :error="err('headlineAccent')" required />
              <AdmInput v-model="d.primaryCta" label="Primary CTA" :error="err('primaryCta')" required />
              <AdmInput v-model="d.secondaryCta" label="Secondary CTA" :error="err('secondaryCta')" required />
              <AdmInput v-model="d.scrollCueLabel" label="Scroll Cue Label (optional)" :error="err('scrollCueLabel')" />
              <AdmInput v-model="d.portraitTag" label="Portrait Badge Tag" :error="err('portraitTag')" required />
              <AdmInput v-model="d.portraitAlt" label="Portrait Alt Text (optional)" :error="err('portraitAlt')" />
              <AdmInput v-model="d.statementTitle" label="Statement Mini Title" :error="err('statementTitle')" required />
              <div class="adm-field-full">
                <AdmTextarea v-model="d.bio" label="Hero Bio" :rows="3" :error="err('bio')" required />
              </div>
              <div class="adm-field-full">
                <AdmTextarea v-model="d.statementDesc" label="Statement Mini Description" :rows="2" :error="err('statementDesc')" required />
              </div>
              <div class="adm-field-full">
                <AdmMediaUrlField
                  v-model="d.portrait"
                  label="Hero Portrait Image"
                  :media-options="mediaOptions"
                  :error="err('portrait')"
                />
              </div>
              <div class="adm-field-full">
                <AdmMediaUrlField
                  v-model="d.resumeUrl"
                  label="Hero Résumé Link"
                  :show-thumbnail="false"
                  :error="err('resumeUrl')"
                  hint="Verified public HTTPS PDF URL or relative /Midhun_M_Resume.pdf."
                />
              </div>
            </div>

            <div class="adm-repeat-list">
              <div class="adm-repeat-card__head">
                <h3 class="adm-card__title">Core Pillars (1–6)</h3>
                <AdmButton
                  type="button"
                  variant="secondary"
                  size="sm"
                  :disabled="arr('pillars').length >= 6"
                  @click="pushArrayItem('pillars', { number: '0' + (arr('pillars').length + 1), label: 'New pillar' })"
                >
                  <Plus :size="14" aria-hidden="true" />
                  <span>Add Pillar</span>
                </AdmButton>
              </div>
              <div v-for="(pillar, idx) in arr('pillars')" :key="`${selectedRecord.id}-pillar-${idx}`" class="adm-repeat-card">
                <div class="adm-repeat-card__head">
                  <span class="adm-repeat-card__label font-mono">Pillar {{ idx + 1 }}</span>
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    :disabled="arr('pillars').length <= 1"
                    @click="removeArrayItem('pillars', idx)"
                  >
                    <Trash2 :size="14" aria-hidden="true" />
                    <span>Remove</span>
                  </AdmButton>
                </div>
                <div class="adm-field-grid">
                  <AdmInput v-model="pillar.number" label="Number" :error="err(`pillars.${idx}.number`)" required />
                  <AdmInput v-model="pillar.label" label="Label" :error="err(`pillars.${idx}.label`)" required />
                </div>
              </div>
            </div>
          </template>

          <!-- 2. STATEMENT -->
          <template v-else-if="selectedRecord.sectionKey === 'statement'">
            <div class="adm-field-grid">
              <div class="adm-field-full">
                <AdmTextarea v-model="d.text" label="Statement Headline" :rows="4" :error="err('text')" required />
              </div>
              <div class="adm-field-full">
                <AdmTextarea v-model="d.tagline" label="Statement Tagline" :rows="2" :error="err('tagline')" required />
              </div>
            </div>
          </template>

          <!-- 3. IDENTITY -->
          <template v-else-if="selectedRecord.sectionKey === 'identity'">
            <div class="adm-field-grid">
              <AdmInput v-model="d.sectionTag" label="Section Tag" :error="err('sectionTag')" required />
              <AdmInput v-model="d.metaLabel" label="Meta Label" :error="err('metaLabel')" required />
              <AdmInput v-model="d.headlineStart" label="Headline Start" :error="err('headlineStart')" required />
              <AdmInput v-model="d.headlineAccent" label="Headline Accent" :error="err('headlineAccent')" required />
              <div class="adm-field-full">
                <AdmTextarea v-model="d.leadColumn" label="Lead Column" :rows="3" :error="err('leadColumn')" required />
              </div>
              <div class="adm-field-full">
                <AdmTextarea v-model="d.detailColumnPrimary" label="Primary Detail Column" :rows="3" :error="err('detailColumnPrimary')" required />
              </div>
              <div class="adm-field-full">
                <AdmTextarea v-model="d.detailColumnSecondary" label="Secondary Detail Column" :rows="3" :error="err('detailColumnSecondary')" required />
              </div>
              <AdmInput v-model="d.storyCtaLabel" label="Story CTA Label" :error="err('storyCtaLabel')" required />
            </div>

            <div class="adm-repeat-list">
              <div class="adm-repeat-card__head">
                <h3 class="adm-card__title">Portrait Frames (1–6)</h3>
                <AdmButton
                  type="button"
                  variant="secondary"
                  size="sm"
                  :disabled="arr('frames').length >= 6"
                  @click="pushArrayItem('frames', { id: `frame-${Date.now().toString(36)}`, image: '/images/designer-portrait.png', alt: 'Studio portrait frame', tag: 'Frame', caption: 'Portrait caption', tint: 'editorial', focus: '50% 50%' })"
                >
                  <Plus :size="14" aria-hidden="true" />
                  <span>Add Frame</span>
                </AdmButton>
              </div>
              <div v-for="(frame, idx) in arr('frames')" :key="`${selectedRecord.id}-frame-${idx}`" class="adm-repeat-card">
                <div class="adm-repeat-card__head">
                  <span class="adm-repeat-card__label font-mono">Frame {{ idx + 1 }}</span>
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    :disabled="arr('frames').length <= 1"
                    @click="removeArrayItem('frames', idx)"
                  >
                    <Trash2 :size="14" aria-hidden="true" />
                    <span>Remove</span>
                  </AdmButton>
                </div>
                <div class="adm-field-grid">
                  <AdmInput v-model="frame.id" label="ID" :error="err(`frames.${idx}.id`)" mono required />
                  <AdmInput v-model="frame.tag" label="Tag" :error="err(`frames.${idx}.tag`)" required />
                  <AdmInput v-model="frame.caption" label="Caption" :error="err(`frames.${idx}.caption`)" required />
                  <AdmSelect
                    v-model="frame.tint"
                    label="Tint Style"
                    :options="frameTintOptions"
                  />
                  <AdmInput v-model="frame.focus" label="CSS Focus (optional)" :error="err(`frames.${idx}.focus`)" />
                  <AdmInput v-model="frame.alt" label="Alt Text" :error="err(`frames.${idx}.alt`)" required />
                  <div class="adm-field-full">
                    <AdmMediaUrlField
                      v-model="frame.image"
                      label="Frame Image URL"
                      :media-options="mediaOptions"
                      :error="err(`frames.${idx}.image`)"
                    />
                  </div>
                </div>
              </div>
            </div>

            <div class="adm-repeat-list">
              <div class="adm-repeat-card__head">
                <h3 class="adm-card__title">Identity Highlights (1–6)</h3>
                <AdmButton
                  type="button"
                  variant="secondary"
                  size="sm"
                  :disabled="arr('highlights').length >= 6"
                  @click="pushArrayItem('highlights', { id: `hl-${Date.now().toString(36)}`, icon: 'layers', title: 'Systems Design', subtitle: 'Design systems & architecture' })"
                >
                  <Plus :size="14" aria-hidden="true" />
                  <span>Add Highlight</span>
                </AdmButton>
              </div>
              <div v-for="(hl, idx) in arr('highlights')" :key="`${selectedRecord.id}-hl-${idx}`" class="adm-repeat-card">
                <div class="adm-repeat-card__head">
                  <span class="adm-repeat-card__label font-mono">Highlight {{ idx + 1 }}</span>
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    :disabled="arr('highlights').length <= 1"
                    @click="removeArrayItem('highlights', idx)"
                  >
                    <Trash2 :size="14" aria-hidden="true" />
                    <span>Remove</span>
                  </AdmButton>
                </div>
                <div class="adm-field-grid">
                  <AdmInput v-model="hl.id" label="ID" :error="err(`highlights.${idx}.id`)" mono required />
                  <AdmSelect
                    v-model="hl.icon"
                    label="Icon"
                    :options="highlightIconOptions"
                  />
                  <AdmInput v-model="hl.title" label="Title" :error="err(`highlights.${idx}.title`)" required />
                  <AdmInput v-model="hl.subtitle" label="Subtitle" :error="err(`highlights.${idx}.subtitle`)" required />
                </div>
              </div>
            </div>
          </template>

          <!-- 4. PHILOSOPHY -->
          <template v-else-if="selectedRecord.sectionKey === 'philosophy'">
            <div class="adm-field-grid">
              <AdmInput v-model="d.sectionTag" label="Section Tag" :error="err('sectionTag')" required />
              <AdmInput v-model="d.sidebarHeadlineTop" label="Sidebar Headline Top" :error="err('sidebarHeadlineTop')" required />
              <AdmInput v-model="d.sidebarHeadlineAccent" label="Sidebar Headline Accent" :error="err('sidebarHeadlineAccent')" required />
              <div class="adm-field-full">
                <AdmTextarea v-model="d.lead" label="Lead Copy" :rows="3" :error="err('lead')" required />
              </div>
            </div>

            <div class="adm-repeat-list">
              <div class="adm-repeat-card__head">
                <h3 class="adm-card__title">Design Principles (1–12)</h3>
                <AdmButton
                  type="button"
                  variant="secondary"
                  size="sm"
                  :disabled="arr('principles').length >= 12"
                  @click="pushArrayItem('principles', { title: 'Principle Title', description: 'Principle description text.', image: 'https://images.unsplash.com/photo-1558655146-d09347e92766?w=1200&q=80', alt: 'Principle visual' })"
                >
                  <Plus :size="14" aria-hidden="true" />
                  <span>Add Principle</span>
                </AdmButton>
              </div>
              <div v-for="(pr, idx) in arr('principles')" :key="`${selectedRecord.id}-pr-${idx}`" class="adm-repeat-card">
                <div class="adm-repeat-card__head">
                  <span class="adm-repeat-card__label font-mono">Principle {{ idx + 1 }}</span>
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    :disabled="arr('principles').length <= 1"
                    @click="removeArrayItem('principles', idx)"
                  >
                    <Trash2 :size="14" aria-hidden="true" />
                    <span>Remove</span>
                  </AdmButton>
                </div>
                <div class="adm-field-grid">
                  <AdmInput v-model="pr.title" label="Title" :error="err(`principles.${idx}.title`)" required />
                  <AdmInput v-model="pr.alt" label="Alt Text" :error="err(`principles.${idx}.alt`)" required />
                  <div class="adm-field-full">
                    <AdmTextarea v-model="pr.description" label="Description" :rows="2" :error="err(`principles.${idx}.description`)" required />
                  </div>
                  <div class="adm-field-full">
                    <AdmMediaUrlField
                      v-model="pr.image"
                      label="Visual URL"
                      :media-options="mediaOptions"
                      :error="err(`principles.${idx}.image`)"
                    />
                  </div>
                </div>
              </div>
            </div>
          </template>

          <!-- 5. LEGACY -->
          <template v-else-if="selectedRecord.sectionKey === 'legacy'">
            <div class="adm-field-grid">
              <AdmInput v-model="d.sectionTag" label="Section Tag" :error="err('sectionTag')" required />
              <AdmInput v-model="d.statementLead" label="Statement Lead" :error="err('statementLead')" required />
              <AdmInput v-model="d.headlinePart1" label="Headline Part 1" :error="err('headlinePart1')" required />
              <AdmInput v-model="d.headlinePart2" label="Headline Part 2" :error="err('headlinePart2')" required />
              <div class="adm-field-full">
                <AdmTextarea v-model="d.statementDetail" label="Statement Detail" :rows="3" :error="err('statementDetail')" required />
              </div>
            </div>

            <div class="adm-field-grid">
              <div class="adm-repeat-list">
                <div class="adm-repeat-card__head">
                  <h3 class="adm-card__title">Marquee Row 1 (min 3)</h3>
                  <AdmButton type="button" variant="secondary" size="sm" @click="pushStringItem('marqueeRow1', 'New item')">
                    <Plus :size="14" aria-hidden="true" />
                    <span>Add</span>
                  </AdmButton>
                </div>
                <div v-for="(_item, idx) in strArr('marqueeRow1')" :key="`mr1-${idx}`" class="adm-inline-row">
                  <AdmInput
                    :model-value="strArr('marqueeRow1')[idx]"
                    :label="`Row 1 · #${idx + 1}`"
                    :error="err(`marqueeRow1.${idx}`)"
                    @update:model-value="setStringItem('marqueeRow1', idx, $event)"
                  />
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    aria-label="Remove item"
                    :disabled="strArr('marqueeRow1').length <= 3"
                    @click="removeStringItem('marqueeRow1', idx)"
                  >
                    <Trash2 :size="14" aria-hidden="true" />
                  </AdmButton>
                </div>
              </div>

              <div class="adm-repeat-list">
                <div class="adm-repeat-card__head">
                  <h3 class="adm-card__title">Marquee Row 2 (min 3)</h3>
                  <AdmButton type="button" variant="secondary" size="sm" @click="pushStringItem('marqueeRow2', 'New outcome')">
                    <Plus :size="14" aria-hidden="true" />
                    <span>Add</span>
                  </AdmButton>
                </div>
                <div v-for="(_item, idx) in strArr('marqueeRow2')" :key="`mr2-${idx}`" class="adm-inline-row">
                  <AdmInput
                    :model-value="strArr('marqueeRow2')[idx]"
                    :label="`Row 2 · #${idx + 1}`"
                    :error="err(`marqueeRow2.${idx}`)"
                    @update:model-value="setStringItem('marqueeRow2', idx, $event)"
                  />
                  <AdmButton
                    type="button"
                    variant="ghost"
                    size="sm"
                    aria-label="Remove item"
                    :disabled="strArr('marqueeRow2').length <= 3"
                    @click="removeStringItem('marqueeRow2', idx)"
                  >
                    <Trash2 :size="14" aria-hidden="true" />
                  </AdmButton>
                </div>
              </div>
            </div>
          </template>

          <!-- 6 & 10. BRIDGES -->
          <template v-else-if="selectedRecord.sectionKey === 'career_bridge' || selectedRecord.sectionKey === 'works_bridge'">
            <div class="adm-field-grid">
              <AdmInput v-model="d.title" label="Bridge Title" :error="err('title')" required />
              <AdmInput v-model="d.ctaLabel" label="CTA Button Label" :error="err('ctaLabel')" required />
              <AdmInput v-model="d.ctaRoute" label="CTA Target Route" :error="err('ctaRoute')" mono required />
              <div class="adm-field-full">
                <AdmTextarea v-model="d.description" label="Description" :rows="3" :error="err('description')" required />
              </div>
            </div>
          </template>

          <!-- 7. ABOUT HERO -->
          <template v-else-if="selectedRecord.sectionKey === 'about_hero'">
            <div class="adm-field-grid">
              <div class="adm-field-full">
                <AdmInput v-model="d.title" label="About Hero Title" :error="err('title')" required />
              </div>
              <div class="adm-field-full">
                <AdmTextarea v-model="d.subtext" label="Subtext" :rows="3" :error="err('subtext')" required />
              </div>
              <AdmInput v-model="d.resumeCtaLabel" label="Résumé CTA Label" :error="err('resumeCtaLabel')" required />
              <AdmInput v-model="d.worksCtaLabel" label="Works CTA Label" :error="err('worksCtaLabel')" required />
            </div>
          </template>

          <!-- 8. ABOUT STORY -->
          <template v-else-if="selectedRecord.sectionKey === 'about_story'">
            <div class="adm-field-grid">
              <AdmInput v-model="d.sectionTag" label="Story Section Tag" :error="err('sectionTag')" required />
              <AdmInput v-model="d.sidebarHeadlineTop" label="Sidebar Headline Top" :error="err('sidebarHeadlineTop')" required />
              <AdmInput v-model="d.sidebarHeadlineBottom" label="Sidebar Headline Bottom" :error="err('sidebarHeadlineBottom')" required />
              <AdmInput v-model="d.careerSectionTag" label="Career Section Tag" :error="err('careerSectionTag')" required />
              <AdmInput v-model="d.careerPixelTitle" label="Career Pixel Title" :error="err('careerPixelTitle')" required />
              <AdmInput v-model="d.capabilitiesSectionTag" label="Capabilities Tag" :error="err('capabilitiesSectionTag')" required />
              <AdmInput v-model="d.capabilitiesHeadline" label="Capabilities Headline" :error="err('capabilitiesHeadline')" required />
              <AdmInput v-model="d.credentialsSectionTag" label="Credentials Tag" :error="err('credentialsSectionTag')" required />
              <AdmInput v-model="d.credentialsHeadline" label="Credentials Headline" :error="err('credentialsHeadline')" required />
              <div class="adm-field-full">
                <AdmTextarea v-model="d.lead" label="Story Lead" :rows="2" :error="err('lead')" required />
              </div>
              <div class="adm-field-full">
                <AdmTextarea v-model="d.paragraph" label="Story Paragraph" :rows="4" :error="err('paragraph')" required />
              </div>
            </div>
          </template>

          <!-- 9. WORKS HERO -->
          <template v-else-if="selectedRecord.sectionKey === 'works_hero'">
            <div class="adm-field-grid">
              <AdmInput v-model="d.overline" label="Overline" :error="err('overline')" required />
              <AdmInput v-model="d.headlineStart" label="Headline Start" :error="err('headlineStart')" required />
              <AdmInput v-model="d.headlineMiddle" label="Headline Middle" :error="err('headlineMiddle')" required />
              <AdmInput v-model="d.headlineAccent" label="Headline Accent" :error="err('headlineAccent')" required />
              <AdmInput v-model="d.selectedBadge" label="Featured Badge Label" :error="err('selectedBadge')" required />
              <AdmInput v-model="d.selectedHeadline" label="Featured Section Headline" :error="err('selectedHeadline')" required />
              <AdmInput v-model="d.selectedCta" label="Featured CTA Label" :error="err('selectedCta')" required />
              <AdmInput v-model="d.galleryTitle" label="Gallery Section Title" :error="err('galleryTitle')" required />
              <div class="adm-field-full">
                <AdmTextarea v-model="d.lead" label="Works Lead Copy" :rows="3" :error="err('lead')" required />
              </div>
              <div class="adm-field-full">
                <AdmTextarea v-model="d.selectedSubtext" label="Featured Section Subtext" :rows="2" :error="err('selectedSubtext')" required />
              </div>
            </div>
          </template>

          <!-- 11. ARCHIVE HERO -->
          <template v-else-if="selectedRecord.sectionKey === 'archive_hero'">
            <div class="adm-field-grid">
              <div class="adm-field-full">
                <AdmInput v-model="d.headline" label="Archive Headline" :error="err('headline')" required />
              </div>
              <div class="adm-field-full">
                <AdmTextarea v-model="d.description" label="Archive Description" :rows="3" :error="err('description')" required />
              </div>
            </div>
          </template>
          </fieldset>
        </section>
      </div>
    </div>

    <AdmDiffPreviewDialog
      :open="diffOpen"
      :diffs="ctrl.diffEntries.value"
      :preview-title="sectionTitle(selectedRecord?.sectionKey ?? null)"
      :preview-subtitle="previewSummaryText"
      :visible="ctrl.localVisible.value"
      @update:open="diffOpen = $event"
    />
  </AdminLayout>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { Plus, RefreshCw, Trash2 } from 'lucide-vue-next';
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
import AdmMediaUrlField from '@/admin/components/editors/AdmMediaUrlField.vue';
import { useAdminToast } from '@/admin/composables/useAdminToast';
import { useAdminRecordSelection } from '@/admin/composables/useAdminRecordSelection';
import { useCmsRecordController } from '@/admin/composables/useCmsRecordController';
import {
  classifyCmsError,
  fetchCmsRecords,
  fetchPublishedMediaOptions,
  formatShortRecordId,
  type CmsRecord,
  type PublishedMediaOption,
} from '@/admin/services/adminContentService';
import type { PersonalSectionKey } from '@/schemas/portfolioSchemas';

const { pushToast } = useAdminToast();

const isLoading = ref(true);
const loadError = ref<string | null>(null);
const records = ref<CmsRecord<Record<string, unknown>>[]>([]);
const mediaOptions = ref<PublishedMediaOption[]>([]);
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
  itemNoun: 'section',
});

const ctrl = useCmsRecordController({
  table: 'personal_sections',
  selectedRecord,
  onRecordUpdated: (updated) => {
    records.value = records.value.map((r) => (r.id === updated.id ? updated : r));
  },
  onReloadRequested: async () => {
    await loadAll();
  },
});

// Writable proxy object directly bound to ctrl.localDraft for template v-model expressions.
// eslint-disable-next-line @typescript-eslint/no-explicit-any
const d = computed(() => ctrl.localDraft.value as Record<string, any>);

watch(
  selectedRecord,
  (rec) => {
    ctrl.syncFromRecord(rec);
  },
  { immediate: true }
);

const SECTION_LABELS: Record<PersonalSectionKey, string> = {
  hero: 'Home Hero',
  statement: 'Vision Statement',
  identity: 'Identity & Portraits',
  philosophy: 'Design Philosophy',
  legacy: 'Legacy & Outcomes',
  career_bridge: 'Career Bridge CTA',
  about_hero: 'About Hero',
  about_story: 'About Story & Headings',
  works_hero: 'Works Portal Hero',
  works_bridge: 'Works Bridge CTA',
  archive_hero: 'Archive Masonry Hero',
};

const frameTintOptions = [
  { value: 'editorial', label: 'Editorial' },
  { value: 'halftone', label: 'Halftone' },
  { value: 'warm', label: 'Warm' },
  { value: 'mono', label: 'Monochrome' },
];

const highlightIconOptions = [
  { value: 'award', label: 'Award' },
  { value: 'compass', label: 'Compass' },
  { value: 'layers', label: 'Layers' },
  { value: 'terminal', label: 'Terminal' },
];

function sectionTitle(key: PersonalSectionKey | null): string {
  if (!key) return 'Section';
  return SECTION_LABELS[key] ?? key;
}

function err(path: string): string | undefined {
  return ctrl.validation.value.fieldErrors[path];
}

// eslint-disable-next-line @typescript-eslint/no-explicit-any
function arr(key: string): Record<string, any>[] {
  const val = ctrl.localDraft.value[key];
  return Array.isArray(val) ? (val as Record<string, unknown>[]) : [];
}

function strArr(key: string): string[] {
  const val = ctrl.localDraft.value[key];
  return Array.isArray(val) ? (val as string[]) : [];
}

function pushArrayItem(key: string, template: Record<string, unknown>) {
  const cur = Array.isArray(ctrl.localDraft.value[key])
    ? [...(ctrl.localDraft.value[key] as unknown[])]
    : [];
  cur.push(template);
  ctrl.localDraft.value[key] = cur;
}

function removeArrayItem(key: string, idx: number) {
  const cur = Array.isArray(ctrl.localDraft.value[key])
    ? [...(ctrl.localDraft.value[key] as unknown[])]
    : [];
  cur.splice(idx, 1);
  ctrl.localDraft.value[key] = cur;
}

function pushStringItem(key: string, fallbackVal: string) {
  const cur = strArr(key).slice();
  cur.push(fallbackVal);
  ctrl.localDraft.value[key] = cur;
}

function setStringItem(key: string, idx: number, val: string) {
  const cur = strArr(key).slice();
  cur[idx] = val;
  ctrl.localDraft.value[key] = cur;
}

function removeStringItem(key: string, idx: number) {
  const cur = strArr(key).slice();
  cur.splice(idx, 1);
  ctrl.localDraft.value[key] = cur;
}

const previewSummaryText = computed(() => {
  const val = d.value;
  return String(
    val.bio ?? val.tagline ?? val.lead ?? val.leadColumn ?? val.description ?? val.statementLead ?? val.subtext ?? ''
  );
});

async function loadAll() {
  isLoading.value = true;
  loadError.value = null;
  try {
    const [fetchedSections, fetchedMedia] = await Promise.all([
      fetchCmsRecords('personal_sections'),
      fetchPublishedMediaOptions().catch(() => [] as PublishedMediaOption[]),
    ]);
    records.value = fetchedSections;
    mediaOptions.value = fetchedMedia;

    await syncSelectionWithRecords(fetchedSections);
    if (selectedRecord.value) {
      ctrl.syncFromRecord(selectedRecord.value);
    }
  } catch (error) {
    const mapped = classifyCmsError(error);
    loadError.value = mapped.message;
    pushToast({ title: 'Could not load sections', description: mapped.message, tone: 'danger' });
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
