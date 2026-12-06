<template>
  <section
    id="statement"
    ref="sectionRef"
    class="scroll-statement-section"
    aria-label="Design statement"
  >
    <div class="statement-sticky-viewport">
      <div class="statement-container container-editorial">
        <h2 class="statement-headline font-serif">
          <span
            v-for="(token, index) in words"
            :key="index"
            class="word-wrapper"
          >
            <span
              class="word-token"
              :class="{ 'token--highlighted': token.isHighlighted }"
              :style="getWordStyle(index)"
            >{{ token.text }}</span>
            <span class="word-spacer" aria-hidden="true">&nbsp;</span>
          </span>
        </h2>

        <!-- Refined Secondary Subtitle / Tagline in Editorial Serif -->
        <p
          class="statement-tagline font-serif"
          :style="taglineStyle"
        >
          {{ taglineText }}
        </p>
      </div>
    </div>
  </section>
</template>

<script setup lang="ts">
import { ref, computed, watch, onMounted, onUnmounted, nextTick } from 'vue';
import { usePortfolioData } from '@/composables/usePortfolioData';

const { sections } = usePortfolioData();

const props = withDefaults(
  defineProps<{
    text?: string;
    tagline?: string;
  }>(),
  {
    text: '',
    tagline: '',
  }
);

interface WordToken {
  text: string;
  isHighlighted: boolean;
}

const statementText = computed(() => {
  return (
    props.text ||
    sections.value.statement.text ||
    'We believe the strongest digital brands are built through *strategy,* not just aesthetics. Every interface is designed to capture attention, inspire action, and create lasting business *growth.*'
  );
});

const taglineText = computed(() => {
  return (
    props.tagline ||
    sections.value.statement.tagline ||
    'Performance-driven design & strategy, from vision to execution. Built for ambitious digital brands.'
  );
});

const words = computed<WordToken[]>(() => {
  const rawWords = statementText.value.trim().split(/\s+/).filter(Boolean);
  const defaultHighlights = new Set(['strategy,', 'strategy', 'growth.', 'growth']);

  return rawWords.map((raw) => {
    // Check if wrapped in markdown-style asterisks: *word*
    const hasAsterisks = raw.startsWith('*') && raw.endsWith('*');
    const cleanWord = hasAsterisks ? raw.slice(1, -1) : raw;
    const isHighlightMatch = defaultHighlights.has(cleanWord.toLowerCase());

    return {
      text: cleanWord,
      isHighlighted: hasAsterisks || isHighlightMatch,
    };
  });
});

const sectionRef = ref<HTMLElement | null>(null);

// Reactive progress state (0.0 -> 1.0)
const scrollProgress = ref(0);
let rafId: number | null = null;
let isUnmounted = false;

// Compute word style based on scroll progress
const getWordStyle = (index: number) => {
  const total = words.value.length;
  if (!total) return {};

  const token = words.value[index];
  const p = scrollProgress.value;
  // Reserve the first 82% of scroll distance for the headline words
  const headlineMax = 0.82;
  const wordStep = headlineMax / total;
  // Smooth overlap between neighboring words so the illuminate flows naturally
  const windowSize = wordStep * 1.8;
  const start = index * wordStep;
  const end = Math.min(headlineMax, start + windowSize);

  let wordProgress = 0;
  if (p >= end) {
    wordProgress = 1;
  } else if (p <= start) {
    wordProgress = 0;
  } else {
    wordProgress = (p - start) / (end - start);
  }

  const translateY = ((1 - wordProgress) * 2.5).toFixed(1);

  if (token.isHighlighted) {
    // Highlighted terracotta italic words (matching Auxia / Editorial reference)
    // Base muted state: opacity 0.30 with subtle terracotta glow
    // Active illuminated state: opacity 1.0, var(--color-laterite)
    const opacity = (0.28 + 0.72 * wordProgress).toFixed(3);
    const color = wordProgress > 0.45 ? 'var(--color-laterite)' : 'rgba(225, 75, 39, 0.45)';

    return {
      opacity,
      transform: `translateY(${translateY}px)`,
      color,
    };
  }

  // Standard words:
  // Base muted state: opacity 0.22, translateY 2.5px
  // Fully active state: opacity 1.0, translateY 0px, solid ink
  const opacity = (0.22 + 0.78 * wordProgress).toFixed(3);

  return {
    opacity,
    transform: `translateY(${translateY}px)`,
    color: wordProgress > 0.55 ? 'var(--color-ink)' : 'inherit',
  };
};

const taglineStyle = computed(() => {
  const p = scrollProgress.value;
  // Tagline gently emerges as the headline concludes (0.76 -> 0.96)
  const taglineProgress = Math.max(0, Math.min(1, (p - 0.76) / 0.20));
  const opacity = taglineProgress.toFixed(3);
  const translateY = ((1 - taglineProgress) * 6).toFixed(1);

  return {
    opacity,
    transform: `translateY(${translateY}px)`,
  };
});

// Update progress directly from pinned sticky scroll position
const updateProgressFromViewport = () => {
  if (!sectionRef.value || isUnmounted) return;

  const rect = sectionRef.value.getBoundingClientRect();
  const windowHeight = window.innerHeight || 800;
  const totalScroll = rect.height - windowHeight;

  if (totalScroll <= 0) {
    scrollProgress.value = 1;
    return;
  }

  const currentScroll = -rect.top;
  const rawProgress = currentScroll / totalScroll;
  const clamped = Math.max(0, Math.min(1, rawProgress));

  scrollProgress.value = clamped;
};

const handleScroll = () => {
  if (rafId !== null) return;
  rafId = requestAnimationFrame(() => {
    updateProgressFromViewport();
    rafId = null;
  });
};

onMounted(() => {
  nextTick(() => {
    // Respect reduced motion
    const prefersReducedMotion =
      typeof window !== 'undefined' &&
      window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    if (prefersReducedMotion) {
      scrollProgress.value = 1;
      return;
    }

    // Initial measurement
    updateProgressFromViewport();

    // Attach passive scroll and resize listeners
    window.addEventListener('scroll', handleScroll, { passive: true });
    window.addEventListener('resize', handleScroll, { passive: true });

    // Recheck after layout / preloader settling
    setTimeout(() => {
      if (!isUnmounted) {
        updateProgressFromViewport();
      }
    }, 1000);
  });
});

watch(
  () => words.value.length,
  () => {
    if (isUnmounted) return;
    nextTick(() => updateProgressFromViewport());
  }
);

onUnmounted(() => {
  isUnmounted = true;
  if (rafId !== null) {
    cancelAnimationFrame(rafId);
    rafId = null;
  }
  if (typeof window !== 'undefined') {
    window.removeEventListener('scroll', handleScroll);
    window.removeEventListener('resize', handleScroll);
  }
});
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.scroll-statement-section {
  position: relative;
  width: 100%;
  height: 220vh;
  background-color: var(--color-paper);
  color: var(--color-muted-light);

  .statement-sticky-viewport {
    position: sticky;
    top: 0;
    height: 100vh;
    height: 100dvh;
    width: 100%;
    display: flex;
    align-items: center;
    justify-content: center;
    overflow: hidden;
    padding: 2rem 0;
  }

  .statement-container {
    max-width: 1040px;
    margin: 0 auto;
    width: 100%;
    display: flex;
    flex-direction: column;
    align-items: center;
    text-align: center;
    padding: 0 clamp(1.25rem, 4vw, 2.5rem);
  }

  // Display Typography in Literary Editorial Serif (Matching Newsreader reference)
  .statement-headline {
    font-family: var(--font-family-serif);
    font-size: clamp(2.35rem, 5.2vw, 4.25rem);
    font-weight: 400;
    line-height: 1.22;
    letter-spacing: -0.015em;
    color: var(--color-muted-light);
    margin: 0 auto clamp(2.25rem, 4vw, 3.5rem);
    text-align: center;
    text-wrap: balance;
    word-break: normal;
    user-select: text;
  }

  .word-wrapper {
    display: inline-flex;
    align-items: baseline;
    white-space: nowrap;
  }

  .word-token {
    display: inline-block;
    color: inherit;
    will-change: opacity, transform, color;
    transition: opacity 0.1s ease-out, transform 0.1s ease-out, color 0.14s ease-out;

    &.token--highlighted {
      font-style: italic;
      font-weight: 400;
    }
  }

  .word-spacer {
    display: inline;
    user-select: none;
  }

  // Refined Secondary Description in Editorial Serif
  .statement-tagline {
    font-family: var(--font-family-serif);
    font-size: clamp(1.15rem, 1.8vw, 1.45rem);
    font-weight: 400;
    line-height: 1.6;
    letter-spacing: -0.005em;
    color: var(--color-muted);
    max-width: 680px;
    margin: 0 auto;
    text-align: center;
    text-wrap: balance;
    will-change: opacity, transform;
    transition: opacity 0.18s ease-out, transform 0.18s ease-out;
  }
}

// Tablet adjustments
@media (max-width: 1024px) {
  .scroll-statement-section {
    height: 200vh;

    .statement-headline {
      font-size: clamp(2rem, 5.2vw, 3.25rem);
      line-height: 1.26;
    }

    .statement-tagline {
      font-size: clamp(1.05rem, 2vw, 1.25rem);
    }
  }
}

// Mobile adjustments
@media (max-width: 768px) {
  .scroll-statement-section {
    height: 180vh;

    .statement-headline {
      font-size: clamp(1.65rem, 6.4vw, 2.35rem);
      line-height: 1.32;
      letter-spacing: -0.015em;
      margin-bottom: 1.75rem;
    }

    .statement-tagline {
      font-size: 1rem;
      line-height: 1.55;
    }
  }
}

// Reduced motion override
@media (prefers-reduced-motion: reduce) {
  .scroll-statement-section {
    height: auto !important;
    padding: clamp(5rem, 10vw, 8rem) 0;

    .statement-sticky-viewport {
      position: relative !important;
      top: auto !important;
      height: auto !important;
      overflow: visible !important;
      padding: 0 !important;
    }

    .word-token {
      opacity: 1 !important;
      transform: none !important;
      color: var(--color-ink) !important;
      transition: none !important;

      &.token--highlighted {
        color: var(--color-laterite) !important;
      }
    }

    .statement-tagline {
      opacity: 1 !important;
      transform: none !important;
      transition: none !important;
    }
  }
}
</style>
