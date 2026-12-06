<template>
  <div class="case-study-page" v-if="project && detail">
    <!-- Living Dynamic Mesh Hero Stage with Unified Embedded Navbar -->
    <InnerHeroStage mode="works" :colors="[...siteSettings.heroStagePalettes.caseStudy]">
      <div class="case-hero-inner">
        <nav class="case-nav-breadcrumb" aria-label="Breadcrumb">
          <RouterLink to="/work" class="back-link font-sans">
            ← Back to Selected Works
          </RouterLink>
        </nav>

        <header class="case-header">
          <div class="case-top-meta">
            <span class="project-num font-mono">{{ project.number }}</span>
            <div class="project-tags">
              <span v-for="tag in project.tags" :key="tag" class="tag-pill font-sans">{{ tag }}</span>
            </div>
          </div>

          <h1 class="case-headline font-serif">
            {{ project.caseStudy?.title || project.title }}
          </h1>

          <p class="case-subheadline font-sans">
            {{ project.caseStudy?.subtitle || project.summary }}
          </p>
        </header>
      </div>
    </InnerHeroStage>

    <!-- Band 1: 4-Column Architectural Facts Grid (Inspired by jithinrp.com ce-facts) -->
    <section class="case-facts-band" aria-label="Project Facts">
      <div class="container-editorial">
        <div class="facts-grid">
          <div class="fact-cell">
            <span class="fact-label font-mono">ROLE</span>
            <span class="fact-val font-sans">{{ detail.facts.role }}</span>
          </div>
          <div class="fact-cell">
            <span class="fact-label font-mono">METHODS</span>
            <span class="fact-val font-sans">{{ detail.facts.methods }}</span>
          </div>
          <div class="fact-cell">
            <span class="fact-label font-mono">PLATFORM</span>
            <span class="fact-val font-sans">{{ detail.facts.platform }}</span>
          </div>
          <div class="fact-cell">
            <span class="fact-label font-mono">TIMELINE</span>
            <span class="fact-val font-sans">{{ detail.facts.timeline }}</span>
          </div>
        </div>
      </div>
    </section>

    <div class="case-study-container container-editorial">
      <!-- Band 2: Bespoke Cover Showcase Triptych -->
      <section class="case-cover-band" aria-label="Project Visual Overview">
        <CaseStudyCoverMockup :cover="detail.cover" :theme="project.theme" />
      </section>

      <!-- Band 3: Headline Outcomes Summary Strip -->
      <section
        v-if="detail.outcomes.length"
        id="chapter-outcomes"
        class="case-outcomes-band"
        aria-label="Verified Outcomes"
      >
        <div class="outcomes-grid">
          <div
            v-for="item in detail.outcomes"
            :key="item.label"
            class="outcome-card"
          >
            <span class="outcome-value font-serif">{{ item.value }}</span>
            <h2 class="outcome-label font-sans">{{ item.label }}</h2>
            <p v-if="item.context" class="outcome-context font-sans">{{ item.context }}</p>
          </div>
        </div>
      </section>

      <!-- Band 4: Editorial Split Body with Sticky Left Index & Dynamic Chapters -->
      <div class="case-split-body" ref="bodyRef">
        <!-- Sticky Left Index Sidebar -->
        <aside class="case-toc" aria-label="Case study sections">
          <div class="toc-sticky">
            <div class="toc-progress-row">
              <span class="toc-heading font-mono">INDEX</span>
              <span class="toc-percent font-mono">{{ scrollPercent }}%</span>
            </div>
            <div class="toc-progress-bar" aria-hidden="true">
              <span class="toc-progress-fill" :style="{ width: `${scrollPercent}%` }" />
            </div>

            <nav class="toc-nav">
              <button
                v-for="item in tocItems"
                :key="item.id"
                type="button"
                class="toc-link font-sans"
                :class="{ 'is-active': activeSectionId === item.id }"
                @click="scrollToChapter(item.id)"
              >
                <span class="toc-dot" aria-hidden="true" />
                <span>{{ item.label }}</span>
              </button>
            </nav>
          </div>
        </aside>

        <!-- Dynamic Modular Narrative Stream -->
        <div class="case-stream">
          <section
            v-for="chapter in detail.chapters"
            :id="'chapter-' + chapter.id"
            :key="chapter.id"
            class="case-chapter"
            :data-chapter-id="chapter.id"
          >
            <header class="chapter-header">
              <span class="chapter-eyebrow font-mono">{{ chapter.eyebrow }}</span>
              <h2 class="chapter-title font-serif">{{ chapter.title }}</h2>
            </header>

            <div class="chapter-paragraphs">
              <p
                v-for="(para, pIdx) in chapter.paragraphs"
                :key="pIdx"
                class="chapter-paragraph font-sans"
              >
                {{ para }}
              </p>
            </div>

            <!-- Optional Italic Pivot Callout (ce-turn inspired) -->
            <blockquote v-if="chapter.turnCallout" class="chapter-turn font-serif">
              {{ chapter.turnCallout }}
            </blockquote>

            <!-- Optional Research Insights Stack -->
            <ul v-if="chapter.insights?.length" class="chapter-insights">
              <li
                v-for="(insight, iIdx) in chapter.insights"
                :key="iIdx"
                class="insight-item font-sans"
              >
                <span class="insight-num font-mono">0{{ iIdx + 1 }}</span>
                <span class="insight-text">{{ insight }}</span>
              </li>
            </ul>

            <!-- Optional Interactive Customer Journey & Sentiment Curve -->
            <CaseStudyJourneyMap
              v-if="chapter.journey"
              :journey="chapter.journey"
            />

            <!-- Optional Uploaded App Screens, Wireframes & Flows Gallery -->
            <CaseStudyMediaGallery
              v-if="chapter.media?.items?.length"
              :media="chapter.media"
            />

            <!-- Optional Two-Column Before vs After Comparison (ce-two inspired) -->
            <div v-if="chapter.comparison" class="chapter-comparison">
              <div
                v-for="(col, cIdx) in chapter.comparison"
                :key="cIdx"
                class="comparison-col"
                :class="col.tone === 'accent' ? 'is-accent' : 'is-muted'"
              >
                <span class="comp-badge font-mono">{{ col.badge }}</span>
                <h3 class="comp-title font-serif">{{ col.title }}</h3>
                <ul class="comp-points">
                  <li v-for="(pt, ptIdx) in col.points" :key="ptIdx" class="font-sans">
                    {{ pt }}
                  </li>
                </ul>
              </div>
            </div>

            <!-- Optional Numbered System / Design Decisions -->
            <div v-if="chapter.decisions?.length" class="chapter-decisions">
              <div
                v-for="(dec, dIdx) in chapter.decisions"
                :key="dIdx"
                class="decision-row"
              >
                <span class="decision-num font-mono">{{ dec.num || `0${dIdx + 1}` }}</span>
                <div class="decision-body">
                  <h3 class="decision-title font-sans">{{ dec.title }}</h3>
                  <p class="decision-detail font-sans">{{ dec.detail }}</p>
                  <p v-if="dec.impact" class="decision-impact font-mono">
                    Outcome: {{ dec.impact }}
                  </p>
                </div>
              </div>
            </div>

            <!-- Optional Deliverables Tags -->
            <div v-if="chapter.deliverables?.length" class="chapter-deliverables">
              <span class="deliverables-label font-mono">KEY DELIVERABLES</span>
              <div class="deliverables-pills">
                <span
                  v-for="deliv in chapter.deliverables"
                  :key="deliv"
                  class="deliverable-pill font-sans"
                >
                  {{ deliv }}
                </span>
              </div>
            </div>
          </section>

          <!-- Reflection Section -->
          <section
            id="chapter-reflection"
            class="case-chapter case-reflection"
            data-chapter-id="reflection"
          >
            <header class="chapter-header">
              <span class="chapter-eyebrow font-mono">REFLECTION</span>
              <h2 class="chapter-title font-serif">What stayed with me from this work.</h2>
            </header>

            <blockquote class="reflection-quote font-serif">
              “{{ detail.reflection.quote }}”
            </blockquote>

            <p class="reflection-note font-sans">
              {{ detail.reflection.closingNote }}
            </p>
          </section>
        </div>
      </div>

      <!-- Sequential Next Case Study Navigation -->
      <section v-if="nextProject" class="next-case-band" aria-label="Next case study">
        <RouterLink :to="`/work/${nextProject.slug}`" class="next-case-card">
          <div class="next-case-meta">
            <span class="next-label font-mono">UP NEXT CASE STUDY · {{ nextProject.number }}</span>
            <h3 class="next-title font-serif">{{ nextProject.caseStudy?.title || nextProject.title }}</h3>
            <p class="next-summary font-sans">{{ nextProject.summary }}</p>
          </div>
          <span class="next-arrow font-sans" aria-hidden="true">Read case study →</span>
        </RouterLink>
      </section>

      <!-- Bottom Return Links -->
      <footer class="case-bottom-nav">
        <RouterLink to="/work" class="return-works-btn font-sans">
          ← Back to Selected Works
        </RouterLink>
        <RouterLink to="/work/archive" class="archive-btn font-sans">
          View All Projects Archive →
        </RouterLink>
      </footer>
    </div>
  </div>

  <div v-else class="not-found-case container-editorial">
    <h1 class="font-serif">Case study not found.</h1>
    <p class="font-sans">The requested project does not exist or may have moved.</p>
    <RouterLink to="/work" class="font-sans">← Return to Selected Works</RouterLink>
  </div>
</template>

<script setup lang="ts">
import { ref, computed, watch, onMounted, onUnmounted, nextTick } from 'vue';
import { useRoute } from 'vue-router';
import { usePortfolioData } from '@/composables/usePortfolioData';
import InnerHeroStage from '@/components/common/InnerHeroStage.vue';
import CaseStudyCoverMockup from '@/components/works/CaseStudyCoverMockup.vue';
import CaseStudyJourneyMap from '@/components/works/CaseStudyJourneyMap.vue';
import CaseStudyMediaGallery from '@/components/works/CaseStudyMediaGallery.vue';
import type { Project, DetailedCaseStudy } from '@/types/portfolio';

const route = useRoute();
const { siteSettings, orderedWorkProjects, getCaseStudyBySlug } = usePortfolioData();

const allProjects = orderedWorkProjects;

const currentIndex = computed(() => {
  const rawSlug = route.params.slug;
  const slug = Array.isArray(rawSlug) ? rawSlug[0] : rawSlug;
  if (!slug || typeof slug !== 'string' || slug.length > 100) return -1;
  const normalizedSlug = slug.trim().toLowerCase();
  return allProjects.value.findIndex((p) => p.slug === normalizedSlug || p.id === normalizedSlug);
});

const project = computed<Project | null>(() =>
  currentIndex.value >= 0 ? allProjects.value[currentIndex.value] : null
);

const nextProject = computed<Project | null>(() => {
  if (currentIndex.value < 0 || allProjects.value.length < 2) return null;
  return allProjects.value[(currentIndex.value + 1) % allProjects.value.length];
});

// Resolve rich detailed structure strictly from published snapshot (or published project summary fallback)
const detail = computed<DetailedCaseStudy | null>(() => {
  const proj = project.value;
  if (!proj) return null;
  const rich = getCaseStudyBySlug(proj.slug);
  if (rich) {
    return {
      slug: rich.slug,
      ...rich.data,
    };
  }

  const cs = proj.caseStudy;
  return {
    slug: proj.slug,
    facts: {
      role: cs?.role || 'Senior UI/UX & Product Designer',
      methods: proj.tags.join(', '),
      platform: 'Web & Mobile Product Interface',
      timeline: cs?.timeline || 'Shipped'
    },
    cover: {
      caption: cs?.subtitle || proj.summary,
      leftPanel: {
        badge: 'OVERVIEW',
        title: proj.title,
        subtitle: proj.number,
        highlight: cs?.timeline || 'Featured',
        items: [{ label: 'Role', value: cs?.role || 'Lead Designer' }]
      },
      centerPanel: {
        badge: 'CORE SOLUTION',
        title: cs?.title || proj.title,
        subtitle: 'Key Outcomes',
        highlight: cs?.metrics?.[0]?.value || 'Shipped',
        items: (cs?.metrics || []).map(m => ({ label: m.label, value: m.value, accent: true }))
      },
      rightPanel: {
        badge: 'STATUS',
        title: proj.inProgress ? 'In Progress' : 'Verified Live',
        subtitle: 'Design Delivery',
        highlight: 'WCAG Ready',
        items: proj.tags.slice(0, 3).map(t => ({ label: 'Scope', value: t }))
      }
    },
    outcomes: (cs?.metrics || []).map(m => ({ value: m.value, label: m.label })),
    chapters: [
      {
        id: 'overview',
        navLabel: 'Overview',
        eyebrow: '01 / OVERVIEW',
        title: cs?.subtitle || proj.title,
        paragraphs: [cs?.overview || proj.summary]
      },
      ...(cs?.challenge
        ? [{
            id: 'challenge',
            navLabel: 'The Challenge',
            eyebrow: '02 / THE CHALLENGE',
            title: 'Core user and system constraints.',
            paragraphs: [cs.challenge],
            insights: cs.researchAndInsights
          }]
        : []),
      ...(cs?.keyDecisions?.length
        ? [{
            id: 'decisions',
            navLabel: 'Design Decisions',
            eyebrow: '03 / KEY DECISIONS',
            title: 'Structural choices behind the interface.',
            paragraphs: [cs.solution || ''],
            decisions: cs.keyDecisions.map((d, i) => ({
              num: `0${i + 1}`,
              title: d.title,
              detail: d.detail
            }))
          }]
        : [])
    ],
    reflection: {
      quote: cs?.takeaways || 'Focused clarity always outlasts visual decoration.',
      closingNote: 'Case study structured dynamically from portfolio records.'
    }
  };
});

const tocItems = computed(() => {
  if (!detail.value) return [];
  return [
    ...detail.value.chapters.map(ch => ({ id: ch.id, label: ch.navLabel })),
    { id: 'reflection', label: 'Reflection' }
  ];
});

const bodyRef = ref<HTMLElement | null>(null);
const activeSectionId = ref<string>('problem');
const scrollPercent = ref(0);
let observer: IntersectionObserver | null = null;
let scrollHandler: (() => void) | null = null;

function scrollToChapter(id: string) {
  const el = document.getElementById(`chapter-${id}`);
  if (!el) return;
  const top = el.getBoundingClientRect().top + window.scrollY - 108;
  window.scrollTo({ top, behavior: 'smooth' });
  activeSectionId.value = id;
}

function setupScrollTracking() {
  observer?.disconnect();
  observer = null;
  if (scrollHandler) {
    window.removeEventListener('scroll', scrollHandler);
    scrollHandler = null;
  }

  if (!detail.value) {
    scrollPercent.value = 0;
    return;
  }

  if (tocItems.value.length > 0) {
    activeSectionId.value = tocItems.value[0].id;
  }

  const chapterEls = document.querySelectorAll<HTMLElement>('.case-chapter[data-chapter-id]');
  if (chapterEls.length > 0 && 'IntersectionObserver' in window) {
    observer = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            const id = entry.target.getAttribute('data-chapter-id');
            if (id) activeSectionId.value = id;
          }
        });
      },
      { rootMargin: '-24% 0px -60% 0px', threshold: 0 }
    );
    chapterEls.forEach(el => observer?.observe(el));
  }

  scrollHandler = () => {
    const bodyEl = bodyRef.value;
    if (!bodyEl) return;
    const rect = bodyEl.getBoundingClientRect();
    const total = Math.max(1, bodyEl.offsetHeight - window.innerHeight * 0.65);
    const passed = Math.max(0, window.innerHeight * 0.35 - rect.top);
    scrollPercent.value = Math.min(100, Math.max(0, Math.round((passed / total) * 100)));
  };

  window.addEventListener('scroll', scrollHandler, { passive: true });
  scrollHandler();
}

onMounted(() => {
  nextTick(setupScrollTracking);
});

watch(
  () => route.params.slug,
  async () => {
    window.scrollTo({ top: 0 });
    await nextTick();
    setupScrollTracking();
  }
);

// Re-bind TOC observer cleanly if late remote hydration populates/changes the active case study
watch(
  () => `${project.value?.id ?? ''}:${detail.value?.chapters.length ?? 0}`,
  async () => {
    await nextTick();
    setupScrollTracking();
  }
);

onUnmounted(() => {
  observer?.disconnect();
  if (scrollHandler) window.removeEventListener('scroll', scrollHandler);
});
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.case-study-page {
  padding: 0 0 clamp(5rem, 8vw, 7.5rem);
  background-color: var(--color-paper);
}

.case-hero-inner {
  max-width: 920px;
}

.case-nav-breadcrumb {
  margin-bottom: 1.5rem;

  .back-link {
    font-size: 0.875rem;
    font-weight: 500;
    color: rgba(255, 255, 255, 0.74);
    transition: color $transition-fast, transform $transition-fast;
    display: inline-flex;
    align-items: center;
    gap: 0.35rem;
    text-decoration: none;

    &:hover {
      color: #FFFFFF;
      transform: translateX(-3px);
    }
  }
}

.case-header {
  .case-top-meta {
    display: flex;
    align-items: center;
    gap: 1.15rem;
    margin-bottom: 1.25rem;
    flex-wrap: wrap;

    .project-num {
      color: var(--color-laterite);
      font-weight: 700;
      font-size: 0.875rem;
      letter-spacing: 0.06em;
    }

    .project-tags {
      display: flex;
      gap: 0.5rem;
      flex-wrap: wrap;

      .tag-pill {
        font-size: 0.75rem;
        color: rgba(255, 255, 255, 0.88);
        background: rgba(255, 255, 255, 0.08);
        border: 1px solid rgba(255, 255, 255, 0.16);
        padding: 0.25rem 0.7rem;
        border-radius: var(--radius-full);
      }
    }
  }

  .case-headline {
    font-size: clamp(2.4rem, 5vw, 4.15rem);
    font-weight: 400;
    line-height: 1.08;
    letter-spacing: -0.025em;
    color: #FFFFFF;
    margin: 0 0 1.25rem;
  }

  .case-subheadline {
    font-size: clamp(1.0625rem, 1.9vw, 1.32rem);
    line-height: 1.6;
    color: rgba(255, 255, 255, 0.78);
    margin: 0;
    max-width: 760px;
    text-wrap: pretty;
  }
}

// ------------------------------------------------------------
// Band 1: 4-Column Architectural Facts Band (ce-facts inspired)
// ------------------------------------------------------------
.case-facts-band {
  border-top: 1px solid var(--color-border);
  border-bottom: 1px solid var(--color-border);
  background-color: var(--color-paper);
}

.facts-grid {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
}

.fact-cell {
  padding: clamp(1.35rem, 2.5vw, 1.85rem) clamp(1rem, 2vw, 1.5rem);
  border-right: 1px solid var(--color-border);
  display: flex;
  flex-direction: column;
  gap: 0.45rem;

  &:first-child {
    padding-left: 0;
  }

  &:last-child {
    border-right: none;
    padding-right: 0;
  }

  .fact-label {
    font-size: 0.6875rem;
    font-weight: 600;
    letter-spacing: 0.14em;
    color: var(--color-laterite);
  }

  .fact-val {
    font-size: 0.9375rem;
    line-height: 1.45;
    font-weight: 500;
    color: var(--color-ink);
  }
}

// ------------------------------------------------------------
// Band 2 & 3: Cover Triptych & Outcomes
// ------------------------------------------------------------
.case-study-container {
  padding-top: clamp(2.5rem, 4.5vw, 4rem);
}

.case-cover-band {
  margin-bottom: clamp(2.5rem, 4.5vw, 3.75rem);
}

.case-outcomes-band {
  margin-bottom: clamp(3rem, 5vw, 4.5rem);
}

.outcomes-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  border: 1px solid var(--color-border);
  border-radius: 14px;
  background-color: #FAF9F6;
  overflow: hidden;
}

.outcome-card {
  padding: clamp(1.5rem, 3vw, 2.25rem);
  border-right: 1px solid var(--color-border);
  display: flex;
  flex-direction: column;
  gap: 0.4rem;

  &:last-child {
    border-right: none;
  }

  .outcome-value {
    font-size: clamp(2rem, 3.5vw, 2.9rem);
    font-weight: 400;
    line-height: 1.05;
    letter-spacing: -0.02em;
    color: var(--color-laterite);
  }

  .outcome-label {
    font-size: 1rem;
    font-weight: 600;
    color: var(--color-ink);
    margin: 0.2rem 0 0;
  }

  .outcome-context {
    font-size: 0.875rem;
    line-height: 1.5;
    color: var(--color-muted);
    margin: 0;
  }
}

// ------------------------------------------------------------
// Band 4: Editorial Split Layout (Sticky Left Index + Stream)
// ------------------------------------------------------------
.case-split-body {
  display: grid;
  grid-template-columns: 230px minmax(0, 1fr);
  gap: clamp(2rem, 5vw, 4.5rem);
  align-items: stretch;
  border-top: 1px solid var(--color-border);
  padding-top: clamp(2.5rem, 4vw, 3.5rem);
  margin-bottom: clamp(3.5rem, 6vw, 5.5rem);
}

.case-toc {
  position: relative;
  height: 100%;

  .toc-sticky {
    position: sticky;
    top: 108px;
    padding-right: 1.5rem;
    border-right: 1px solid var(--color-border);
  }

  .toc-progress-row {
    display: flex;
    align-items: center;
    justify-content: space-between;
    margin-bottom: 0.45rem;

    .toc-heading {
      font-size: 0.6875rem;
      font-weight: 600;
      letter-spacing: 0.14em;
      color: var(--color-muted);
    }

    .toc-percent {
      font-size: 0.72rem;
      color: var(--color-ink);
      font-weight: 600;
    }
  }

  .toc-progress-bar {
    height: 2px;
    width: 100%;
    background-color: rgba(20, 18, 16, 0.1);
    margin-bottom: 1.35rem;
    overflow: hidden;

    .toc-progress-fill {
      display: block;
      height: 100%;
      background-color: var(--color-laterite);
      transition: width 0.15s linear;
    }
  }

  .toc-nav {
    display: flex;
    flex-direction: column;
    gap: 0.2rem;
  }

  .toc-link {
    appearance: none;
    background: transparent;
    border: none;
    padding: 0.48rem 0;
    display: flex;
    align-items: center;
    gap: 0.6rem;
    font-size: 0.875rem;
    font-weight: 400;
    color: var(--color-muted);
    cursor: pointer;
    text-align: left;
    transition: color $transition-fast, transform $transition-fast;

    .toc-dot {
      width: 6px;
      height: 6px;
      border-radius: 50%;
      background-color: transparent;
      border: 1px solid rgba(20, 18, 16, 0.25);
      flex-shrink: 0;
      transition: background-color $transition-fast, border-color $transition-fast, transform $transition-fast;
    }

    &:hover {
      color: var(--color-ink);
      transform: translateX(2px);
    }

    &.is-active {
      color: var(--color-ink);
      font-weight: 600;

      .toc-dot {
        background-color: var(--color-laterite);
        border-color: var(--color-laterite);
        transform: scale(1.2);
      }
    }

    &:focus-visible {
      outline: 2px solid var(--color-laterite);
      outline-offset: 2px;
      border-radius: 4px;
    }
  }
}

.case-stream {
  display: flex;
  flex-direction: column;
  gap: clamp(3.25rem, 5.5vw, 4.75rem);
  max-width: 820px;
}

.case-chapter {
  padding-top: clamp(2rem, 3.5vw, 2.75rem);
  border-top: 1px solid var(--color-border);

  &:first-child {
    padding-top: 0;
    border-top: none;
  }
}

.chapter-header {
  margin-bottom: 1.35rem;

  .chapter-eyebrow {
    display: inline-block;
    font-size: 0.72rem;
    font-weight: 600;
    letter-spacing: 0.14em;
    color: var(--color-laterite);
    margin-bottom: 0.65rem;
  }

  .chapter-title {
    font-size: clamp(1.75rem, 3vw, 2.45rem);
    font-weight: 400;
    line-height: 1.15;
    letter-spacing: -0.02em;
    color: var(--color-ink);
    margin: 0;
    text-wrap: balance;
  }
}

.chapter-paragraphs {
  display: flex;
  flex-direction: column;
  gap: 1.05rem;
  max-width: 68ch;

  .chapter-paragraph {
    font-size: clamp(1rem, 1.3vw, 1.08rem);
    line-height: 1.75;
    color: #3D3A36;
    margin: 0;
  }
}

.chapter-turn {
  margin: 2rem 0;
  padding: 1.35rem 0 1.35rem 1.75rem;
  border-left: 2px solid var(--color-laterite);
  font-size: clamp(1.3rem, 2.2vw, 1.72rem);
  line-height: 1.38;
  font-style: italic;
  font-weight: 400;
  color: var(--color-ink);
  max-width: 44ch;
}

.chapter-insights {
  list-style: none;
  margin: 1.75rem 0 0;
  padding: 0;
  display: flex;
  flex-direction: column;

  .insight-item {
    display: grid;
    grid-template-columns: 42px 1fr;
    gap: 1rem;
    padding: 1.05rem 0;
    border-bottom: 1px solid var(--color-border);
    align-items: baseline;

    &:first-child {
      border-top: 1px solid var(--color-border);
    }

    .insight-num {
      font-size: 0.8125rem;
      font-weight: 600;
      color: var(--color-laterite);
    }

    .insight-text {
      font-size: 0.96rem;
      line-height: 1.65;
      color: var(--color-ink);
    }
  }
}

.chapter-comparison {
  margin-top: 1.85rem;
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  border: 1px solid var(--color-border);
  border-radius: 14px;
  overflow: hidden;
  background-color: #FAF9F6;
}

.comparison-col {
  padding: clamp(1.35rem, 2.5vw, 1.85rem);
  border-right: 1px solid var(--color-border);

  &:last-child {
    border-right: none;
  }

  &.is-accent {
    background-color: #FFFFFF;

    .comp-badge {
      color: var(--color-laterite);
    }
  }

  .comp-badge {
    display: inline-block;
    font-size: 0.6875rem;
    font-weight: 600;
    letter-spacing: 0.12em;
    color: var(--color-muted);
    margin-bottom: 0.65rem;
  }

  .comp-title {
    font-size: 1.32rem;
    font-weight: 400;
    color: var(--color-ink);
    margin: 0 0 1rem;
  }

  .comp-points {
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-direction: column;
    gap: 0.65rem;

    li {
      position: relative;
      padding-left: 1rem;
      font-size: 0.9rem;
      line-height: 1.55;
      color: #46433E;

      &::before {
        content: '';
        position: absolute;
        left: 0;
        top: 0.55em;
        width: 5px;
        height: 5px;
        border-radius: 50%;
        background-color: currentColor;
        opacity: 0.5;
      }
    }
  }
}

.chapter-decisions {
  margin-top: 1.85rem;
  display: flex;
  flex-direction: column;
}

.decision-row {
  display: grid;
  grid-template-columns: 44px 1fr;
  gap: 1.25rem;
  padding: 1.4rem 0;
  border-bottom: 1px solid var(--color-border);
  align-items: baseline;

  &:first-child {
    border-top: 1px solid var(--color-border);
  }

  .decision-num {
    font-size: 0.875rem;
    font-weight: 600;
    color: var(--color-laterite);
  }

  .decision-title {
    font-size: 1.0625rem;
    font-weight: 600;
    color: var(--color-ink);
    margin: 0 0 0.45rem;
  }

  .decision-detail {
    font-size: 0.95rem;
    line-height: 1.65;
    color: var(--color-muted);
    margin: 0;
  }

  .decision-impact {
    font-size: 0.78rem;
    color: var(--color-ink);
    margin: 0.65rem 0 0;
  }
}

.chapter-deliverables {
  margin-top: 1.85rem;
  padding-top: 1.25rem;
  border-top: 1px solid var(--color-border);

  .deliverables-label {
    display: block;
    font-size: 0.6875rem;
    font-weight: 600;
    letter-spacing: 0.14em;
    color: var(--color-muted);
    margin-bottom: 0.75rem;
  }

  .deliverables-pills {
    display: flex;
    flex-wrap: wrap;
    gap: 0.55rem;

    .deliverable-pill {
      font-size: 0.8125rem;
      font-weight: 500;
      color: var(--color-ink);
      background-color: #EDEAE3;
      border: 1px solid rgba(20, 18, 16, 0.08);
      padding: 0.38rem 0.85rem;
      border-radius: 999px;
    }
  }
}

.case-reflection {
  .reflection-quote {
    margin: 0 0 1.25rem;
    padding: 1.65rem 1.85rem;
    background-color: #FAF9F6;
    border-left: 3px solid var(--color-laterite);
    border-radius: 0 12px 12px 0;
    font-size: clamp(1.25rem, 2.1vw, 1.65rem);
    line-height: 1.48;
    font-style: italic;
    color: var(--color-ink);
  }

  .reflection-note {
    font-size: 0.95rem;
    line-height: 1.65;
    color: var(--color-muted);
    margin: 0;
  }
}

// ------------------------------------------------------------
// Next Case Study Card & Bottom Return Links
// ------------------------------------------------------------
.next-case-band {
  margin-bottom: clamp(2.5rem, 4vw, 3.5rem);
}

.next-case-card {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 2rem;
  padding: clamp(1.75rem, 3.5vw, 2.65rem);
  background-color: var(--color-stone);
  border: 1px solid var(--color-border);
  border-radius: 16px;
  text-decoration: none;
  transition: border-color $transition-fast, transform $transition-fast;

  .next-label {
    display: inline-block;
    font-size: 0.6875rem;
    letter-spacing: 0.14em;
    color: var(--color-laterite);
    margin-bottom: 0.5rem;
  }

  .next-title {
    font-size: clamp(1.5rem, 2.8vw, 2.1rem);
    font-weight: 400;
    color: var(--color-ink);
    margin: 0 0 0.45rem;
  }

  .next-summary {
    font-size: 0.95rem;
    line-height: 1.55;
    color: var(--color-muted);
    margin: 0;
    max-width: 600px;
  }

  .next-arrow {
    font-size: 0.9375rem;
    font-weight: 500;
    color: var(--color-chalk);
    background-color: var(--color-ink);
    padding: 0.85rem 1.55rem;
    border-radius: var(--radius-full);
    white-space: nowrap;
    transition: background-color $transition-fast, transform $transition-fast;
  }

  &:hover {
    border-color: var(--color-ink);
    transform: translateY(-2px);

    .next-arrow {
      background-color: var(--color-laterite);
    }
  }
}

.case-bottom-nav {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding-top: 2.25rem;
  border-top: 1px solid var(--color-border);
  flex-wrap: wrap;
  gap: 1.25rem;

  .return-works-btn,
  .archive-btn {
    font-size: 0.9375rem;
    font-weight: 500;
    color: var(--color-ink);
    text-decoration: underline;
    text-underline-offset: 4px;
    transition: color $transition-fast;

    &:hover {
      color: var(--color-laterite);
    }
  }
}

.not-found-case {
  padding: 7rem 0;
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

// ------------------------------------------------------------
// Responsive Breakpoints
// ------------------------------------------------------------
@media (max-width: 1024px) {
  .facts-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }

  .fact-cell {
    &:nth-child(2n) {
      border-right: none;
    }

    &:nth-child(1),
    &:nth-child(2) {
      border-bottom: 1px solid var(--color-border);
    }

    &:nth-child(odd) {
      padding-left: 0;
    }
  }

  .outcomes-grid {
    grid-template-columns: 1fr;

    .outcome-card {
      border-right: none;
      border-bottom: 1px solid var(--color-border);

      &:last-child {
        border-bottom: none;
      }
    }
  }

  .case-split-body {
    grid-template-columns: 1fr;
    gap: 2.25rem;
  }

  .case-toc {
    .toc-sticky {
      position: static;
      border-right: none;
      border-bottom: 1px solid var(--color-border);
      padding-right: 0;
      padding-bottom: 1.25rem;
    }

    .toc-nav {
      flex-direction: row;
      flex-wrap: wrap;
      gap: 0.4rem 1.25rem;
    }
  }
}

@media (max-width: 720px) {
  .facts-grid {
    grid-template-columns: 1fr;
  }

  .fact-cell {
    padding: 1.1rem 0;
    border-right: none;
    border-bottom: 1px solid var(--color-border);

    &:last-child {
      border-bottom: none;
    }
  }

  .chapter-comparison {
    grid-template-columns: 1fr;

    .comparison-col {
      border-right: none;
      border-bottom: 1px solid var(--color-border);

      &:last-child {
        border-bottom: none;
      }
    }
  }

  .next-case-card {
    flex-direction: column;
    align-items: flex-start;
  }
}
</style>
