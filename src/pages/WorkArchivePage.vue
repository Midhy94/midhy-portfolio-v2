<template>
  <div ref="archiveRootRef" class="pinterest-archive-page" :class="{ 'modal-open': !!activePin }">
    <!-- Living Dynamic Mesh Hero Stage with Embedded Navbar -->
    <InnerHeroStage mode="works" :colors="[...siteSettings.heroStagePalettes.archive]">
      <div class="archive-hero-inner">
        <h1 class="archive-headline font-serif">
          {{ archiveHero.headline }}
        </h1>
        <p class="archive-description font-sans">
          {{ archiveHero.description }}
        </p>
      </div>
    </InnerHeroStage>

    <div class="archive-container">
      <!-- Pinterest Top Filter Bar (Left-Aligned Text Tabs with Underline Indicator) -->
      <nav class="pinterest-filter-bar" aria-label="Archive Categories">
        <div class="filter-tabs-scroll">
          <button
            v-for="cat in categories"
            :key="cat.id"
            type="button"
            class="filter-tab-btn"
            :class="{ 'is-active': selectedCategory === cat.id }"
            @click="selectedCategory = cat.id"
          >
            <span class="tab-label">{{ cat.label }}</span>
            <span v-if="selectedCategory === cat.id" class="active-indicator" aria-hidden="true" />
          </button>
        </div>

        <div class="filter-meta-count font-mono" aria-live="polite">
          {{ filteredPins.length }} items
        </div>
      </nav>

      <!-- Pinterest Multi-Column Masonry Grid -->
      <div v-if="filteredPins.length === 0" class="empty-state">
        <p class="empty-text">No archive items found for this category.</p>
        <button type="button" class="reset-btn" @click="selectedCategory = 'all'">
          Show all items
        </button>
      </div>

      <div v-else class="pinterest-masonry-grid">
        <article
          v-for="pin in filteredPins"
          :key="pin.id"
          class="pin-card"
          data-cursor-pill="View"
          tabindex="0"
          role="button"
          :aria-label="`View details for ${pin.title}`"
          @click="openPinView(pin)"
          @keydown.enter="openPinView(pin)"
        >
          <!-- Pin Media Box with Rounded Corners & Aspect Ratio -->
          <div class="pin-media" :class="[pin.aspectClass, 'theme-' + pin.theme]">
            <!-- Graphic Artwork Preview -->
            <div class="pin-graphic" :style="{ background: pin.gradient }">
              <!-- Top Pin Badge -->
              <div class="graphic-top-row">
                <span class="pin-code font-mono">{{ pin.code }}</span>
                <span class="pin-year font-mono">{{ pin.year }}</span>
              </div>

              <!-- Center Display Element -->
              <div class="graphic-center">
                <span class="pin-keyword font-pixel">{{ pin.pixelWord }}</span>
                <span v-if="pin.mockupType === 'chart'" class="micro-chart" aria-hidden="true">
                  <span class="bar bar-1" />
                  <span class="bar bar-2" />
                  <span class="bar bar-3" />
                  <span class="bar bar-4" />
                  <span class="bar bar-5" />
                </span>
                <span v-else-if="pin.mockupType === 'toggle'" class="micro-toggle" aria-hidden="true">
                  <span class="toggle-pill active" />
                  <span class="toggle-pill" />
                </span>
                <span v-else-if="pin.mockupType === 'code'" class="micro-code font-mono" aria-hidden="true">
                  <span>{ token: '$color-laterite' }</span>
                </span>
                <span v-else-if="pin.mockupType === 'stats'" class="micro-stats font-mono" aria-hidden="true">
                  <span class="stat-num">{{ pin.statVal || '99.9%' }}</span>
                  <span class="stat-lbl">{{ pin.statLbl || 'EFFICIENCY' }}</span>
                </span>
              </div>

              <!-- Bottom Graphic Metadata -->
              <div class="graphic-bottom-row">
                <span class="discipline-tag">{{ pin.categoryLabel }}</span>
              </div>
            </div>

            <!-- Subtle Hover Scrim (touch/keyboard fallback CTA shown only when cursor pill disabled) -->
            <div class="pin-hover-overlay" aria-hidden="true">
              <button
                type="button"
                class="pin-hover-cta"
                tabindex="-1"
                @click.stop="openPinView(pin)"
              >
                <span>View</span>
                <span class="cta-arrow">↗</span>
              </button>
            </div>
          </div>

          <!-- Pin Text Details (Title & Subtext below Image, matching Pinterest) -->
          <div class="pin-info">
            <h2 class="pin-title">{{ pin.title }}</h2>
            <div class="pin-meta-row">
              <span class="pin-author">{{ pin.categoryLabel }} &middot; {{ pin.year }}</span>
            </div>
          </div>
        </article>
      </div>
    </div>

    <!-- Shared Jithin RP Liquid Gooey Cursor Pill -->
    <LiquidCursorPill :scope="archiveRootRef" default-label="View" />

    <!-- PINTEREST PIN DETAIL VIEW MODAL (EXPANDED VIEW SHEET) -->
    <Transition name="pin-modal-fade">
      <div
        v-if="activePin"
        class="pin-view-overlay"
        data-no-cursor-pill
        @click.self="closePinView"
        @keydown.esc="closePinView"
      >
        <div class="pin-view-sheet">
          <!-- Sheet Header Bar -->
          <div class="sheet-top-bar">
            <div class="sheet-meta">
              <span class="sheet-code font-mono">{{ activePin.code }}</span>
              <span class="sheet-divider">&bull;</span>
              <span class="sheet-cat">{{ activePin.categoryLabel }}</span>
              <span class="sheet-divider">&bull;</span>
              <span class="sheet-year font-mono">{{ activePin.year }}</span>
            </div>

            <button
              type="button"
              class="sheet-close-btn"
              aria-label="Close detailed view"
              @click="closePinView"
            >
              ✕
            </button>
          </div>

          <!-- Sheet Body: Two Columns (Visual Left + Editorial Right) -->
          <div class="sheet-body">
            <!-- Left: Hero Visual Showcase -->
            <div class="sheet-visual-showcase" :style="{ background: activePin.gradient }">
              <div class="showcase-watermark font-pixel">
                {{ activePin.pixelWord }}
              </div>
              <div v-if="activePin.statVal" class="showcase-metric font-mono">
                <span class="metric-big">{{ activePin.statVal }}</span>
                <span class="metric-small">{{ activePin.statLbl }}</span>
              </div>
            </div>

            <!-- Right: Editorial Content & Rationale -->
            <div class="sheet-content-panel">
              <h2 class="sheet-title font-serif">{{ activePin.title }}</h2>
              <p class="sheet-summary">{{ activePin.summary }}</p>

              <!-- Tags Cluster -->
              <div class="sheet-tags-section">
                <span class="section-label font-mono">DISCIPLINES &amp; TOOLS</span>
                <div class="sheet-tags-row">
                  <span v-for="tag in activePin.tags" :key="tag" class="sheet-tag-pill">
                    {{ tag }}
                  </span>
                </div>
              </div>

              <!-- Navigation & Case Study Actions -->
              <div class="sheet-action-footer">
                <!-- If Pin has a dedicated Case Study Page -->
                <button
                  v-if="activePin.hasCaseStudy && activePin.slug"
                  type="button"
                  class="read-case-study-btn liquid-fill-btn"
                  data-no-cursor-pill
                  @click="goToCaseStudy(activePin.slug)"
                >
                  <span>Read Full Case Study</span>
                  <span class="btn-arrow">↗</span>
                </button>

                <!-- Step Previous / Next Work -->
                <div class="sheet-nav-arrows">
                  <button
                    type="button"
                    class="nav-arrow-btn"
                    title="Previous item (Left Arrow)"
                    aria-label="Previous item"
                    @click="stepPin(-1)"
                  >
                    ←
                  </button>
                  <button
                    type="button"
                    class="nav-arrow-btn"
                    title="Next item (Right Arrow)"
                    aria-label="Next item"
                    @click="stepPin(1)"
                  >
                    →
                  </button>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </Transition>
  </div>
</template>

<script setup lang="ts">
import { ref, computed, watch, onMounted, onBeforeUnmount } from 'vue';
import { useRouter } from 'vue-router';
import { usePortfolioData } from '@/composables/usePortfolioData';
import InnerHeroStage from '@/components/common/InnerHeroStage.vue';
import LiquidCursorPill from '@/components/common/LiquidCursorPill.vue';

const router = useRouter();
const archiveRootRef = ref<HTMLElement | null>(null);
const { siteSettings, sections, archiveCategories, resolvedArchivePins } = usePortfolioData();

const archiveHero = computed(() => sections.value.archive_hero);
const categories = archiveCategories;
const allPins = resolvedArchivePins;

const selectedCategory = ref<string>('all');

type ArchivePinView = (typeof allPins.value)[number];

// Reset filter safely if an active category is unpublished remotely
watch(categories, (nextCats) => {
  if (!nextCats.some((cat) => cat.id === selectedCategory.value)) {
    selectedCategory.value = 'all';
  }
});

// Computed filtered pins based on active tab
const filteredPins = computed(() => {
  if (selectedCategory.value === 'all') return allPins.value;
  const activeCat = categories.value.find((cat) => cat.id === selectedCategory.value);
  return allPins.value.filter(
    (pin) =>
      (activeCat?.categoryId && pin.categoryId === activeCat.categoryId) ||
      pin.category === selectedCategory.value ||
      pin.categorySlug === selectedCategory.value
  );
});

// View Modal State
const activePin = ref<ArchivePinView | null>(null);

watch(allPins, (pins) => {
  if (!activePin.value) return;
  const refreshed = pins.find((p) => p.id === activePin.value?.id);
  activePin.value = refreshed ?? null;
});

const openPinView = (pin: ArchivePinView) => {
  activePin.value = pin;
};

const closePinView = () => {
  activePin.value = null;
};

const stepPin = (step: number) => {
  if (!activePin.value) return;
  const list = filteredPins.value;
  const currentIndex = list.findIndex((p) => p.id === activePin.value?.id);
  if (currentIndex === -1) return;
  const nextIndex = (currentIndex + step + list.length) % list.length;
  activePin.value = list[nextIndex];
};

const goToCaseStudy = (slug: string) => {
  if (!activePin.value?.hasCaseStudy || !slug) return;
  router.push(`/work/${slug}`);
};

// Keyboard listener for Escape & Left/Right Arrows
const handleKeyDown = (e: KeyboardEvent) => {
  if (activePin.value) {
    if (e.key === 'Escape') {
      closePinView();
    } else if (e.key === 'ArrowRight') {
      stepPin(1);
    } else if (e.key === 'ArrowLeft') {
      stepPin(-1);
    }
  }
};

onMounted(() => {
  window.addEventListener('keydown', handleKeyDown);
});

onBeforeUnmount(() => {
  window.removeEventListener('keydown', handleKeyDown);
});
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.pinterest-archive-page {
  width: 100%;
  min-height: 100vh;
  background-color: var(--color-paper);
  color: var(--color-ink);
  padding-top: 0;
  padding-bottom: 7rem;
  font-family: $font-family-sans;

  &.modal-open {
    overflow: hidden;
  }
}

.archive-hero-inner {
  max-width: 860px;

  .archive-headline {
    font-size: clamp(2.5rem, 4.5vw, 3.85rem);
    font-weight: 400;
    line-height: 1.15;
    letter-spacing: -0.025em;
    color: #FFFFFF;
    margin: 0 0 1rem 0;
  }

  .archive-description {
    font-size: clamp(1rem, 1.5vw, 1.1875rem);
    line-height: 1.6;
    color: rgba(255, 255, 255, 0.76);
    margin: 0;
    max-width: 660px;
    text-wrap: pretty;
  }
}

.archive-container {
  width: 100%;
  max-width: 100%;
  margin: clamp(1.25rem, 2.5vw, 2rem) auto 0;
  // Precise left and right alignment matching the hero card's content guideline
  padding-inline: calc(clamp(0.75rem, 1.25vw, 1.25rem) + clamp(1.5rem, 3.5vw, 3.5rem));
  box-sizing: border-box;
}

// ------------------------------------------
// PINTEREST FILTER TABS (LEFT-ALIGNED WITH UNDERLINE)
// ------------------------------------------
.pinterest-filter-bar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 1.5rem;
  margin-bottom: clamp(1.25rem, 2vw, 1.75rem);
  padding-bottom: 0.75rem;
  border-bottom: 1px solid rgba(220, 218, 212, 0.6);

  .filter-tabs-scroll {
    display: flex;
    align-items: center;
    gap: 1.75rem;
    overflow-x: auto;
    scrollbar-width: none;
    -webkit-overflow-scrolling: touch;
    padding-bottom: 0.25rem;

    &::-webkit-scrollbar {
      display: none;
    }
  }

  .filter-tab-btn {
    position: relative;
    background: transparent;
    border: none;
    padding: 0.5rem 0.1rem;
    font-size: 0.9375rem;
    font-weight: 500;
    color: var(--color-muted);
    cursor: pointer;
    white-space: nowrap;
    transition: color 0.18s ease;

    &:hover {
      color: var(--color-ink);
    }

    &.is-active {
      color: var(--color-ink);
      font-weight: 700;

      .active-indicator {
        position: absolute;
        bottom: -0.55rem;
        left: 0;
        right: 0;
        height: 2.5px;
        background-color: var(--color-ink);
        border-radius: 9999px;
      }
    }
  }

  .filter-meta-count {
    font-size: 0.8125rem;
    color: var(--color-muted-light);
    white-space: nowrap;
    flex-shrink: 0;
  }
}

// ------------------------------------------
// PINTEREST MASONRY GRID (CSS MULTI-COLUMN)
// ------------------------------------------
.pinterest-masonry-grid {
  column-count: 5;
  column-gap: 16px;

  @media (max-width: 1540px) {
    column-count: 4;
  }

  @media (max-width: 1120px) {
    column-count: 3;
    column-gap: 14px;
  }

  @media (max-width: 720px) {
    column-count: 2;
    column-gap: 12px;
  }

  @media (max-width: 440px) {
    column-count: 2;
    column-gap: 10px;
  }
}

// ------------------------------------------
// PIN CARD COMPONENT
// ------------------------------------------
.pin-card {
  break-inside: avoid;
  display: inline-block;
  width: 100%;
  margin-bottom: 20px;
  cursor: pointer;
  outline: none;
  transition: transform 0.2s ease;

  &:focus-visible .pin-media {
    outline: 2px solid $color-laterite;
    outline-offset: 3px;
  }
}

// ------------------------------------------
// PIN MEDIA CONTAINER & HOVER EFFECTS
// ------------------------------------------
.pin-media {
  position: relative;
  width: 100%;
  border-radius: 16px;
  overflow: hidden;
  background-color: #141210;
  box-shadow: 0 1px 3px rgba(20, 18, 16, 0.05);
  transition: transform 0.25s cubic-bezier(0.16, 1, 0.3, 1), box-shadow 0.25s ease;

  // Staggered Aspect Ratios for organic Pinterest layout
  &.aspect-tall {
    aspect-ratio: 1 / 1.55;
  }
  &.aspect-medium {
    aspect-ratio: 1 / 1.32;
  }
  &.aspect-extra-tall {
    aspect-ratio: 1 / 1.82;
  }
  &.aspect-square {
    aspect-ratio: 1 / 1;
  }
  &.aspect-wide {
    aspect-ratio: 1 / 0.88;
  }

  // Hover dark dim overlay & show white CTA
  &:hover {
    box-shadow: 0 8px 24px rgba(20, 18, 16, 0.14);

    .pin-hover-overlay {
      opacity: 1;
    }

    .pin-hover-cta {
      opacity: 1;
      transform: translateY(0);
    }
  }
}

// Graphic Artwork Surface
.pin-graphic {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  padding: 1.25rem 1.15rem;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  color: #FCFBF9;

  .graphic-top-row {
    display: flex;
    justify-content: space-between;
    align-items: center;
    font-size: 0.6875rem;
    opacity: 0.65;
    letter-spacing: 0.05em;
  }

  .graphic-center {
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    text-align: center;
    gap: 0.75rem;
    padding: 1rem 0;

    .pin-keyword {
      font-size: clamp(1.25rem, 2.2vw, 1.85rem);
      font-weight: 800;
      letter-spacing: 0.08em;
      line-height: 1.1;
      opacity: 0.95;
      text-transform: uppercase;
    }

    // Micro UI Visuals
    .micro-chart {
      display: inline-flex;
      align-items: flex-end;
      gap: 4px;
      height: 24px;

      .bar {
        width: 4px;
        background: #E14B27;
        border-radius: 2px;
        opacity: 0.85;

        &.bar-1 { height: 40%; }
        &.bar-2 { height: 75%; }
        &.bar-3 { height: 50%; }
        &.bar-4 { height: 100%; }
        &.bar-5 { height: 60%; }
      }
    }

    .micro-toggle {
      display: inline-flex;
      background: rgba(255, 255, 255, 0.12);
      padding: 3px;
      border-radius: 9999px;
      gap: 3px;

      .toggle-pill {
        width: 18px;
        height: 10px;
        border-radius: 9999px;
        background: transparent;

        &.active {
          background: #FFFFFF;
        }
      }
    }

    .micro-code {
      font-size: 0.6875rem;
      background: rgba(0, 0, 0, 0.35);
      padding: 0.25rem 0.5rem;
      border-radius: 4px;
      opacity: 0.8;
      border: 1px solid rgba(255, 255, 255, 0.1);
    }

    .micro-stats {
      display: flex;
      flex-direction: column;
      align-items: center;
      gap: 2px;

      .stat-num {
        font-size: 1.35rem;
        font-weight: 700;
        color: #E14B27;
      }

      .stat-lbl {
        font-size: 0.625rem;
        letter-spacing: 0.08em;
        opacity: 0.65;
      }
    }
  }

  .graphic-bottom-row {
    display: flex;
    align-items: center;

    .discipline-tag {
      font-size: 0.6875rem;
      font-weight: 600;
      padding: 0.2rem 0.55rem;
      border-radius: 9999px;
      background: rgba(255, 255, 255, 0.14);
      backdrop-filter: blur(8px);
      letter-spacing: 0.02em;
    }
  }
}

// Light theme graphic overrides
.theme-paper .pin-graphic {
  color: #141210;

  .graphic-top-row {
    opacity: 0.5;
  }
  .discipline-tag {
    background: rgba(20, 18, 16, 0.08);
  }
  .micro-code {
    background: rgba(255, 255, 255, 0.7);
    border-color: rgba(20, 18, 16, 0.1);
  }
}

// ------------------------------------------
// PINTEREST HOVER OVERLAY (SOLID WHITE CTA BUTTON)
// ------------------------------------------
.pin-hover-overlay {
  position: absolute;
  inset: 0;
  background: rgba(0, 0, 0, 0.28);
  opacity: 0;
  transition: opacity 0.22s ease;
  pointer-events: none;
  z-index: 5;

  // Solid White CTA Button (Clean high-contrast Pinterest aesthetic)
  .pin-hover-cta {
    position: absolute;
    top: 12px;
    right: 12px;
    display: inline-flex;
    align-items: center;
    gap: 0.35rem;
    background-color: #FFFFFF;
    color: #141210;
    border: none;
    border-radius: 9999px;
    padding: 0.52rem 1.05rem;
    font-size: 0.8125rem;
    font-weight: 600;
    font-family: var(--font-family-sans);
    cursor: pointer;
    box-shadow: 0 4px 14px rgba(0, 0, 0, 0.2), 0 0 0 1px rgba(0, 0, 0, 0.06);
    opacity: 0;
    transform: translateY(-4px);
    transition: opacity 0.2s cubic-bezier(0.16, 1, 0.3, 1),
                transform 0.2s cubic-bezier(0.16, 1, 0.3, 1),
                background-color 0.15s ease,
                box-shadow 0.15s ease;
    pointer-events: auto;

    &:hover {
      background-color: #F8F7F4;
      transform: translateY(-1px) scale(1.03);
      box-shadow: 0 6px 20px rgba(0, 0, 0, 0.26);
    }

    .cta-arrow {
      font-size: 0.875rem;
      line-height: 1;
    }

    @media (hover: hover) and (pointer: fine) {
      display: none;
    }
  }
}

// ------------------------------------------
// PIN INFO BELOW IMAGE (TITLE & META)
// ------------------------------------------
.pin-info {
  margin-top: 8px;
  padding-inline: 4px;

  .pin-title {
    font-size: 0.875rem;
    font-weight: 600;
    line-height: 1.35;
    color: var(--color-ink);
    margin: 0 0 3px 0;
    display: -webkit-box;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    -webkit-box-orient: vertical;
    overflow: hidden;
  }

  .pin-meta-row {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 0.5rem;

    .pin-author {
      font-size: 0.75rem;
      color: var(--color-muted);
      white-space: nowrap;
      overflow: hidden;
      text-overflow: ellipsis;
    }
  }
}

// ------------------------------------------
// PIN VIEW MODAL / EXPANDED VIEW SHEET
// ------------------------------------------
.pin-view-overlay {
  position: fixed;
  inset: 0;
  z-index: 100;
  background: rgba(14, 12, 10, 0.72);
  backdrop-filter: blur(24px);
  -webkit-backdrop-filter: blur(24px);
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 1.5rem;
  touch-action: pan-y;
}

.pin-view-sheet {
  width: 100%;
  max-width: 860px;
  max-height: 88vh;
  overflow-y: auto;
  border-radius: 24px;
  background-color: #FCFBF9;
  border: 1px solid rgba(220, 218, 212, 0.8);
  box-shadow: 0 24px 64px rgba(0, 0, 0, 0.35);
  display: flex;
  flex-direction: column;
  position: relative;
  z-index: 105;
  animation: sheet-pop 0.28s cubic-bezier(0.16, 1, 0.3, 1);

  .sheet-top-bar {
    padding: 1.25rem 1.75rem;
    display: flex;
    align-items: center;
    justify-content: space-between;
    border-bottom: 1px solid rgba(220, 218, 212, 0.5);

    .sheet-meta {
      display: flex;
      align-items: center;
      gap: 0.5rem;
      font-size: 0.75rem;
      color: var(--color-muted-light);

      .sheet-cat {
        font-weight: 600;
        color: $color-laterite;
      }
    }

    .sheet-close-btn {
      width: 2rem;
      height: 2rem;
      border-radius: 50%;
      background: rgba(20, 18, 16, 0.06);
      border: none;
      color: var(--color-ink);
      font-size: 0.85rem;
      display: grid;
      place-items: center;
      cursor: pointer;
      transition: background-color 0.15s ease, transform 0.15s ease;

      &:hover {
        background-color: rgba(20, 18, 16, 0.12);
        transform: scale(1.05);
      }
    }
  }

  .sheet-body {
    display: grid;
    grid-template-columns: 1fr 1fr;
    min-height: 420px;

    @media (max-width: 768px) {
      grid-template-columns: 1fr;
    }
  }

  .sheet-visual-showcase {
    padding: 2.5rem 1.75rem;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    text-align: center;
    position: relative;
    color: #FCFBF9;

    .showcase-watermark {
      font-size: clamp(2.5rem, 5vw, 3.75rem);
      font-weight: 800;
      letter-spacing: 0.08em;
      opacity: 0.95;
      text-transform: uppercase;
      margin-bottom: 1.5rem;
    }

    .showcase-metric {
      display: inline-flex;
      flex-direction: column;
      align-items: center;
      background: rgba(0, 0, 0, 0.32);
      backdrop-filter: blur(12px);
      padding: 0.65rem 1.25rem;
      border-radius: 12px;
      border: 1px solid rgba(255, 255, 255, 0.15);

      .metric-big {
        font-size: 1.5rem;
        font-weight: 700;
        color: #E14B27;
      }

      .metric-small {
        font-size: 0.6875rem;
        letter-spacing: 0.08em;
        opacity: 0.8;
      }
    }
  }

  .sheet-content-panel {
    padding: 2rem 2rem 2.25rem;
    display: flex;
    flex-direction: column;
    justify-content: space-between;

    .sheet-title {
      font-size: clamp(1.5rem, 2.8vw, 2rem);
      font-weight: 500;
      line-height: 1.2;
      color: var(--color-ink);
      margin: 0 0 1rem 0;
    }

    .sheet-summary {
      font-size: 0.9375rem;
      line-height: 1.6;
      color: var(--color-muted);
      margin: 0 0 1.5rem 0;
    }

    .sheet-tags-section {
      margin-bottom: 1.75rem;

      .section-label {
        font-size: 0.6875rem;
        color: var(--color-muted-light);
        letter-spacing: 0.06em;
        display: block;
        margin-bottom: 0.5rem;
      }

      .sheet-tags-row {
        display: flex;
        flex-wrap: wrap;
        gap: 0.4rem;

        .sheet-tag-pill {
          font-size: 0.75rem;
          font-weight: 500;
          padding: 0.25rem 0.65rem;
          border-radius: 9999px;
          background: rgba(20, 18, 16, 0.06);
          color: var(--color-ink);
        }
      }
    }

    .sheet-action-footer {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 1rem;
      padding-top: 1.25rem;
      border-top: 1px solid rgba(220, 218, 212, 0.5);

      .read-case-study-btn {
        padding: 0.72rem 1.45rem;
        font-size: 0.875rem;
        font-weight: 600;
        font-family: var(--font-family-sans);
      }

      .sheet-nav-arrows {
        display: flex;
        align-items: center;
        gap: 0.4rem;

        .nav-arrow-btn {
          width: 2.25rem;
          height: 2.25rem;
          border-radius: 50%;
          background: rgba(20, 18, 16, 0.05);
          border: none;
          color: var(--color-ink);
          font-size: 1rem;
          display: grid;
          place-items: center;
          cursor: pointer;
          transition: background-color 0.15s ease, transform 0.15s ease;

          &:hover {
            background-color: rgba(20, 18, 16, 0.1);
            transform: scale(1.06);
          }
        }
      }
    }
  }
}

@keyframes sheet-pop {
  0% {
    opacity: 0;
    transform: scale(0.94) translateY(10px);
  }
  100% {
    opacity: 1;
    transform: scale(1) translateY(0);
  }
}

.pin-modal-fade-enter-active,
.pin-modal-fade-leave-active {
  transition: opacity 0.25s ease;
}

.pin-modal-fade-enter-from,
.pin-modal-fade-leave-to {
  opacity: 0;
}

// Empty State
.empty-state {
  text-align: center;
  padding: 4rem 1rem;

  .empty-text {
    font-size: 1rem;
    color: var(--color-muted);
    margin-bottom: 1.25rem;
  }

  .reset-btn {
    background: var(--color-ink);
    color: #FCFBF9;
    border: none;
    padding: 0.6rem 1.25rem;
    border-radius: 9999px;
    font-size: 0.875rem;
    font-weight: 500;
    cursor: pointer;
  }
}
</style>
