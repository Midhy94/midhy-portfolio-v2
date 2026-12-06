<template>
  <section
    id="who-i-am"
    ref="sectionRef"
    class="personal-identity"
    aria-labelledby="identity-heading"
  >
    <div class="identity-container container-editorial">
      <!-- Header Row: Eyebrow + Statement + Subtle Origin Tag -->
      <header class="identity-header">
        <div class="identity-header__main">
          <span class="identity-eyebrow font-mono">
            {{ identityData.sectionTag }}
          </span>
          <h2 id="identity-heading" class="identity-headline font-serif">
            <span class="headline-line">{{ identityData.headlineStart }}</span>
            <em class="headline-accent">{{ identityData.headlineAccent }}</em>
          </h2>
        </div>

        <div class="identity-header__meta font-mono" aria-hidden="true">
          <span class="meta-dot"></span>
          <span>{{ identityData.metaLabel }}</span>
        </div>
      </header>

      <!-- Staggered 4-Frame Portrait & Craft Deck (Tilted Organic Editorial Strip) -->
      <div
        v-if="sanitizedFrames.length"
        class="identity-deck"
        :class="{ 'has-active': hoveredIndex !== null }"
        @pointerleave="handleDeckLeave"
      >
        <figure
          v-for="(frame, idx) in sanitizedFrames"
          :key="frame.id"
          :ref="el => setFrameRef(el as HTMLElement | null, idx)"
          class="deck-card"
          :class="[
            `deck-card--${idx + 1}`,
            `is-tint-${frame.tint}`,
            { 'is-hovered': hoveredIndex === idx }
          ]"
          tabindex="0"
          :aria-label="`${frame.tag}: ${frame.caption}`"
          @pointerenter="handleCardEnter(idx)"
          @pointermove="handleCardMove($event, idx)"
          @pointerleave="handleCardLeave(idx)"
          @focus="handleCardEnter(idx)"
          @blur="handleDeckLeave"
        >
          <div class="deck-card__inner">
            <img
              v-if="frame.safeImage"
              :src="frame.safeImage"
              :alt="frame.alt"
              loading="lazy"
              decoding="async"
              class="deck-card__img"
              :style="{ objectPosition: frame.focus || 'center center' }"
            >

            <!-- Jithin-inspired fine halftone ink dot screen for lead portrait -->
            <span
              v-if="frame.tint === 'halftone'"
              class="deck-card__halftone"
              aria-hidden="true"
            ></span>

            <!-- Tactile soft studio sheen responding subtly to pointer -->
            <span class="deck-card__sheen" aria-hidden="true"></span>

            <!-- Grounded lower scrim + metadata reveal -->
            <figcaption class="deck-card__caption">
              <span class="caption-tag font-mono">{{ frame.tag }}</span>
              <span class="caption-text font-sans">{{ frame.caption }}</span>
            </figcaption>
          </div>
        </figure>
      </div>

      <!-- Candid Two-Column Human Narrative -->
      <div class="identity-story">
        <div class="story-lead-col">
          <p class="story-lead font-serif">
            {{ identityData.leadColumn }}
          </p>
        </div>

        <div class="story-detail-col">
          <p class="story-paragraph font-sans">
            {{ identityData.detailColumnPrimary }}
          </p>
          <p class="story-paragraph font-sans">
            {{ identityData.detailColumnSecondary }}
          </p>

          <RouterLink to="/about" class="story-cta font-sans">
            <span>{{ identityData.storyCtaLabel }}</span>
            <ArrowUpRight class="cta-icon" :size="16" :stroke-width="2" />
          </RouterLink>
        </div>
      </div>

      <!-- Hairline-Divided 4-Column Grounded Milestones Row -->
      <div class="identity-highlights" role="list" aria-label="Career milestones and craft highlights">
        <div
          v-for="item in identityData.highlights"
          :key="item.id"
          class="highlight-item"
          role="listitem"
        >
          <span class="highlight-badge" aria-hidden="true">
            <component
              :is="HIGHLIGHT_ICONS[item.icon]"
              :size="18"
              :stroke-width="1.75"
            />
          </span>
          <div class="highlight-copy">
            <div class="highlight-title font-sans">{{ item.title }}</div>
            <div class="highlight-subtitle font-sans">{{ item.subtitle }}</div>
          </div>
        </div>
      </div>
    </div>
  </section>
</template>

<script setup lang="ts">
import { ref, computed, watch, nextTick, onMounted, onUnmounted } from 'vue';
import gsap from 'gsap';
import { ScrollTrigger } from 'gsap/ScrollTrigger';
import { ArrowUpRight, Award, Compass, Layers, Terminal } from 'lucide-vue-next';
import { usePortfolioData } from '@/composables/usePortfolioData';
import type { IdentityHighlight } from '@/types/portfolio';

gsap.registerPlugin(ScrollTrigger);

const { sections, safeUrl } = usePortfolioData();
const identityData = computed(() => sections.value.identity);
const sanitizedFrames = computed(() =>
  identityData.value.frames.map((frame) => ({
    ...frame,
    safeImage: safeUrl(frame.image, true),
  }))
);

const HIGHLIGHT_ICONS: Record<IdentityHighlight['icon'], typeof Award> = {
  award: Award,
  compass: Compass,
  layers: Layers,
  terminal: Terminal
};

const sectionRef = ref<HTMLElement | null>(null);
const frameRefs = ref<(HTMLElement | null)[]>([]);
const hoveredIndex = ref<number | null>(null);
let ctx: gsap.Context | null = null;
const supportsHover = typeof window !== 'undefined'
  && window.matchMedia('(hover: hover) and (pointer: fine)').matches;

function setFrameRef(el: HTMLElement | null, idx: number) {
  frameRefs.value[idx] = el;
}

function handleCardEnter(idx: number) {
  hoveredIndex.value = idx;
}

function handleCardMove(e: PointerEvent, idx: number) {
  if (!supportsHover) return;
  const card = frameRefs.value[idx];
  if (!card) return;

  const rect = card.getBoundingClientRect();
  const nx = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
  const ny = Math.max(0, Math.min(1, (e.clientY - rect.top) / rect.height));

  const rotateY = (nx - 0.5) * 7;
  const rotateX = (0.5 - ny) * 6;

  card.style.setProperty('--tilt-rx', `${rotateX.toFixed(2)}deg`);
  card.style.setProperty('--tilt-ry', `${rotateY.toFixed(2)}deg`);
  card.style.setProperty('--glare-x', `${(nx * 100).toFixed(1)}%`);
  card.style.setProperty('--glare-y', `${(ny * 100).toFixed(1)}%`);
}

function handleCardLeave(idx: number) {
  const card = frameRefs.value[idx];
  if (card) {
    card.style.setProperty('--tilt-rx', '0deg');
    card.style.setProperty('--tilt-ry', '0deg');
  }
}

function handleDeckLeave() {
  hoveredIndex.value = null;
  frameRefs.value.forEach((card) => {
    if (!card) return;
    card.style.setProperty('--tilt-rx', '0deg');
    card.style.setProperty('--tilt-ry', '0deg');
  });
}

const initIdentityMotion = () => {
  if (!sectionRef.value) return;
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (reducedMotion) return;

  if (ctx) {
    ctx.revert();
    ctx = null;
  }

  ctx = gsap.context(() => {
    // Crisp editorial stagger reveal via CSS custom properties (avoids fighting CSS transform transitions)
    if (sectionRef.value?.querySelector('.deck-card')) {
      gsap.from('.deck-card', {
        '--enter-y': '36px',
        opacity: 0,
        duration: 0.85,
        stagger: 0.08,
        ease: 'power3.out',
        clearProps: 'opacity,--enter-y',
        scrollTrigger: {
          trigger: '.identity-deck',
          start: 'top 84%',
          once: true
        }
      });

      // Subtle counter-weighted depth drift between odd and even frames on scroll
      if (window.innerWidth > 900) {
        gsap.to('.deck-card--1, .deck-card--3', {
          '--scroll-drift': '-10px',
          ease: 'none',
          scrollTrigger: {
            trigger: '.identity-deck',
            start: 'top bottom',
            end: 'bottom top',
            scrub: 0.7
          }
        });
        gsap.to('.deck-card--2, .deck-card--4', {
          '--scroll-drift': '10px',
          ease: 'none',
          scrollTrigger: {
            trigger: '.identity-deck',
            start: 'top bottom',
            end: 'bottom top',
            scrub: 0.7
          }
        });
      }
    }

    // Quiet reveal for bottom highlight row
    if (sectionRef.value?.querySelector('.highlight-item')) {
      gsap.from('.highlight-item', {
        y: 16,
        opacity: 0,
        duration: 0.6,
        stagger: 0.07,
        ease: 'power2.out',
        clearProps: 'all',
        scrollTrigger: {
          trigger: '.identity-highlights',
          start: 'top 90%',
          once: true
        }
      });
    }
  }, sectionRef.value);
};

onMounted(() => {
  initIdentityMotion();
});

watch(
  () => sanitizedFrames.value.map((f) => f.id).join('|'),
  (nextIds, prevIds) => {
    if (nextIds === prevIds) return;
    frameRefs.value = [];
    hoveredIndex.value = null;
    nextTick(() => {
      initIdentityMotion();
      ScrollTrigger.refresh();
    });
  }
);

onUnmounted(() => {
  if (ctx) ctx.revert();
});
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.personal-identity {
  padding: clamp(5rem, 8vw, 8rem) 0 clamp(4.5rem, 7vw, 6.5rem);
  background-color: var(--color-paper);
  border-top: 1px solid var(--color-border);
  position: relative;
  overflow: hidden;
}

.identity-container {
  width: 100%;
}

// ------------------------------------------------------------
// Header Split
// ------------------------------------------------------------
.identity-header {
  display: flex;
  align-items: flex-end;
  justify-content: space-between;
  gap: 2rem;
  margin-bottom: clamp(2.75rem, 5vw, 4.25rem);

  .identity-header__main {
    max-width: 780px;
  }

  .identity-eyebrow {
    display: inline-block;
    font-size: 0.72rem;
    font-weight: 500;
    letter-spacing: 0.14em;
    text-transform: uppercase;
    color: var(--color-muted);
    margin-bottom: 1rem;
  }

  .identity-headline {
    font-family: var(--font-family-serif);
    font-size: clamp(2.25rem, 4.4vw, 3.75rem);
    font-weight: 400;
    line-height: 1.08;
    letter-spacing: -0.025em;
    color: var(--color-ink);
    margin: 0;
    display: flex;
    flex-direction: column;

    .headline-line {
      display: block;
    }

    .headline-accent {
      display: block;
      font-style: italic;
      font-weight: 400;
      color: var(--color-laterite);
    }
  }

  .identity-header__meta {
    display: inline-flex;
    align-items: center;
    gap: 0.55rem;
    font-size: 0.72rem;
    letter-spacing: 0.08em;
    color: var(--color-muted);
    white-space: nowrap;
    padding-bottom: 0.45rem;

    .meta-dot {
      width: 6px;
      height: 6px;
      border-radius: 50%;
      background-color: var(--color-laterite);
      flex-shrink: 0;
    }
  }
}

// ------------------------------------------------------------
// 4-Card Staggered Tilted Portrait & Craft Deck
// ------------------------------------------------------------
.identity-deck {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: clamp(1rem, 1.85vw, 1.6rem);
  align-items: center;
  margin-bottom: clamp(3.25rem, 5.5vw, 4.75rem);
  padding: 1rem 0 1.25rem;

  &.has-active {
    .deck-card:not(.is-hovered) {
      opacity: 0.76;
    }
  }
}

.deck-card {
  --rest-rot: 0deg;
  --rest-y: 0px;
  --enter-y: 0px;
  --scroll-drift: 0px;
  --tilt-rx: 0deg;
  --tilt-ry: 0deg;
  --glare-x: 50%;
  --glare-y: 50%;

  margin: 0;
  position: relative;
  border-radius: 18px;
  cursor: default;
  outline: none;
  transform:
    perspective(900px)
    translate3d(0, calc(var(--rest-y) + var(--scroll-drift) + var(--enter-y)), 0)
    rotate(var(--rest-rot))
    rotateX(var(--tilt-rx))
    rotateY(var(--tilt-ry));
  transition:
    transform 0.55s cubic-bezier(0.22, 1, 0.36, 1),
    opacity 0.38s ease,
    box-shadow 0.55s cubic-bezier(0.22, 1, 0.36, 1);
  will-change: transform;

  &.deck-card--1 {
    --rest-rot: -2.4deg;
    --rest-y: 10px;
  }

  &.deck-card--2 {
    --rest-rot: 1.7deg;
    --rest-y: -12px;
  }

  &.deck-card--3 {
    --rest-rot: -1.5deg;
    --rest-y: 8px;
  }

  &.deck-card--4 {
    --rest-rot: 2.1deg;
    --rest-y: -10px;
  }

  &:hover,
  &:focus-visible,
  &.is-hovered {
    z-index: 4;
    --rest-rot: 0deg;
    --rest-y: -8px;
    transition:
      transform 0.18s cubic-bezier(0.22, 1, 0.36, 1),
      opacity 0.35s ease,
      box-shadow 0.45s cubic-bezier(0.22, 1, 0.36, 1);
    box-shadow: 0 26px 48px -18px rgba(20, 18, 16, 0.22);

    .deck-card__img {
      transform: scale(1.035);
      filter: grayscale(0%) contrast(1.03);
    }

    .deck-card__halftone {
      opacity: 0.14;
    }

    .deck-card__sheen {
      opacity: 1;
    }

    .deck-card__caption {
      transform: translateY(0);
      opacity: 1;
    }
  }

  &:focus-visible {
    outline: 2px solid var(--color-laterite);
    outline-offset: 4px;
  }
}

.deck-card__inner {
  position: relative;
  aspect-ratio: 3 / 4;
  width: 100%;
  border-radius: 18px;
  overflow: hidden;
  background-color: #1A1918;
  border: 1px solid rgba(20, 18, 16, 0.08);
  box-shadow: 0 12px 30px -14px rgba(20, 18, 16, 0.14);
}

.deck-card__img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  display: block;
  transition: transform 0.65s cubic-bezier(0.22, 1, 0.36, 1), filter 0.55s ease;
}

// Lead portrait uses authentic B&W contrast + fine halftone screen at rest (lifts smoothly on hover)
.is-tint-halftone {
  .deck-card__img {
    filter: grayscale(100%) contrast(1.16) brightness(0.98);
  }
}

.is-tint-mono {
  .deck-card__img {
    filter: grayscale(100%) contrast(1.08);
  }
}

.is-tint-warm {
  .deck-card__img {
    filter: sepia(10%) contrast(1.02) saturate(0.92);
  }
}

.is-tint-editorial {
  .deck-card__img {
    filter: saturate(0.86) contrast(1.05);
  }
}

.deck-card__halftone {
  position: absolute;
  inset: 0;
  pointer-events: none;
  background-image: radial-gradient(rgba(15, 14, 13, 0.52) 1px, transparent 1.1px);
  background-size: 4px 4px;
  mix-blend-mode: multiply;
  opacity: 0.72;
  transition: opacity 0.5s ease;
}

.deck-card__sheen {
  position: absolute;
  inset: 0;
  pointer-events: none;
  background: radial-gradient(
    circle 260px at var(--glare-x) var(--glare-y),
    rgba(255, 255, 255, 0.16),
    transparent 65%
  );
  opacity: 0;
  transition: opacity 0.35s ease;
}

.deck-card__caption {
  position: absolute;
  inset-inline: 0;
  bottom: 0;
  padding: 2.25rem 1.05rem 0.95rem;
  background: linear-gradient(
    to top,
    rgba(16, 14, 12, 0.86) 0%,
    rgba(16, 14, 12, 0.45) 55%,
    transparent 100%
  );
  display: flex;
  flex-direction: column;
  gap: 0.2rem;
  transform: translateY(4px);
  opacity: 0.92;
  transition: transform 0.35s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.35s ease;

  .caption-tag {
    font-size: 0.65rem;
    letter-spacing: 0.12em;
    color: rgba(255, 255, 255, 0.72);
    text-transform: uppercase;
  }

  .caption-text {
    font-size: 0.875rem;
    font-weight: 500;
    line-height: 1.3;
    color: #FFFFFF;
  }
}

// ------------------------------------------------------------
// Two-Column Candid Story
// ------------------------------------------------------------
.identity-story {
  display: grid;
  grid-template-columns: 1.12fr 1fr;
  gap: clamp(2rem, 5.5vw, 5rem);
  align-items: flex-start;
  padding-bottom: clamp(3rem, 5vw, 4.25rem);

  .story-lead {
    font-family: var(--font-family-serif);
    font-size: clamp(1.3rem, 2.05vw, 1.72rem);
    font-weight: 400;
    line-height: 1.4;
    letter-spacing: -0.015em;
    color: var(--color-ink);
    margin: 0;
    text-wrap: pretty;
  }

  .story-detail-col {
    display: flex;
    flex-direction: column;
    gap: 1.1rem;
    align-items: flex-start;
  }

  .story-paragraph {
    font-size: clamp(0.95rem, 1.25vw, 1.05rem);
    line-height: 1.72;
    color: var(--color-muted);
    margin: 0;
    text-wrap: pretty;
  }

  .story-cta {
    margin-top: 0.45rem;
    display: inline-flex;
    align-items: center;
    gap: 0.45rem;
    font-size: 0.9375rem;
    font-weight: 500;
    color: var(--color-ink);
    text-decoration: none;
    padding-bottom: 0.25rem;
    border-bottom: 1px solid rgba(20, 18, 16, 0.25);
    transition: color $transition-fast, border-color $transition-fast;

    .cta-icon {
      transition: transform 0.28s cubic-bezier(0.22, 1, 0.36, 1);
    }

    &:hover {
      color: var(--color-laterite);
      border-color: var(--color-laterite);

      .cta-icon {
        transform: translate(2px, -2px);
      }
    }

    &:focus-visible {
      outline: 2px solid var(--color-laterite);
      outline-offset: 4px;
      border-radius: 3px;
    }
  }
}

// ------------------------------------------------------------
// Bottom Hairline-Divided 4-Column Highlights Strip
// ------------------------------------------------------------
.identity-highlights {
  border-top: 1px solid var(--color-border);
  padding-top: clamp(2.25rem, 3.8vw, 3rem);
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: clamp(1.5rem, 3vw, 2.5rem);
}

.highlight-item {
  display: flex;
  align-items: center;
  gap: 0.95rem;
  min-width: 0;
}

.highlight-badge {
  width: 44px;
  height: 44px;
  border-radius: 50%;
  background-color: #ECEAE4;
  border: 1px solid rgba(20, 18, 16, 0.08);
  color: #4D4A44;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
}

.highlight-copy {
  min-width: 0;

  .highlight-title {
    font-size: 0.9375rem;
    font-weight: 600;
    line-height: 1.3;
    color: var(--color-ink);
  }

  .highlight-subtitle {
    font-size: 0.8125rem;
    line-height: 1.4;
    color: var(--color-muted);
    margin-top: 0.15rem;
  }
}

// ------------------------------------------------------------
// Responsive Breakpoints
// ------------------------------------------------------------
@media (max-width: 1024px) {
  .identity-deck {
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 1.35rem;
    padding: 0.75rem 0.35rem 1.25rem;

    .deck-card--1 {
      --rest-rot: -1.6deg;
      --rest-y: 0px;
    }

    .deck-card--2 {
      --rest-rot: 1.4deg;
      --rest-y: 8px;
    }

    .deck-card--3 {
      --rest-rot: 1.2deg;
      --rest-y: -4px;
    }

    .deck-card--4 {
      --rest-rot: -1.5deg;
      --rest-y: 6px;
    }
  }

  .identity-highlights {
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 1.5rem 2rem;
  }
}

@media (max-width: 768px) {
  .personal-identity {
    padding: 3.75rem 0 3.5rem;
  }

  .identity-header {
    flex-direction: column;
    align-items: flex-start;
    gap: 1rem;
    margin-bottom: 2.25rem;

    .identity-header__meta {
      padding-bottom: 0;
    }
  }

  .identity-deck {
    gap: 0.85rem;
    padding: 0.5rem 0 1rem;
    margin-bottom: 2.5rem;
  }

  .deck-card__inner {
    border-radius: 14px;
  }

  .deck-card__caption {
    padding: 1.65rem 0.75rem 0.75rem;

    .caption-tag {
      font-size: 0.58rem;
    }

    .caption-text {
      font-size: 0.78rem;
    }
  }

  .identity-story {
    grid-template-columns: 1fr;
    gap: 1.5rem;
    padding-bottom: 2.5rem;
  }

  .identity-highlights {
    grid-template-columns: 1fr;
    gap: 1.15rem;
    padding-top: 2rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .deck-card,
  .deck-card__img,
  .deck-card__halftone,
  .deck-card__caption {
    transition: none;
  }
}
</style>
