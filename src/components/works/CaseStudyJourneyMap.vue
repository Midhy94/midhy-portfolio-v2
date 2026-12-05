<template>
  <div class="journey-map" role="region" :aria-label="journey.subtitle">
    <div class="journey-header">
      <p class="journey-subtitle font-sans">{{ journey.subtitle }}</p>
      <div class="journey-legend font-mono" aria-hidden="true">
        <span class="legend-item"><i class="dot dot--high" /> Confidence</span>
        <span class="legend-item"><i class="dot dot--low" /> Friction Point</span>
      </div>
    </div>

    <!-- Interactive SVG Sentiment Curve + Stage Selector Strip -->
    <div class="journey-plot-wrap">
      <svg
        class="journey-svg"
        :viewBox="`0 0 ${svgWidth} ${svgHeight}`"
        preserveAspectRatio="none"
        aria-hidden="true"
      >
        <!-- Neutral horizontal midpoint baseline -->
        <line
          :x1="padX"
          :y1="midY"
          :x2="svgWidth - padX"
          :y2="midY"
          stroke="rgba(20, 18, 16, 0.14)"
          stroke-dasharray="4 4"
          stroke-width="1"
        />

        <!-- Smooth cubic Bezier path across stage sentiments -->
        <path
          :d="curvePath"
          fill="none"
          stroke="rgba(20, 18, 16, 0.35)"
          stroke-width="2"
          stroke-linecap="round"
        />

        <!-- Stage Plot Vertices -->
        <g v-for="(pt, idx) in plotPoints" :key="idx">
          <circle
            :cx="pt.x"
            :cy="pt.y"
            :r="activeIndex === idx ? 7 : 5"
            :fill="activeIndex === idx ? '#E14B27' : (pt.sentiment < 0 ? '#141210' : '#FFFFFF')"
            :stroke="activeIndex === idx ? '#E14B27' : '#141210'"
            stroke-width="2"
          />
        </g>
      </svg>

      <div
        class="journey-stops"
        :style="{ gridTemplateColumns: `repeat(${journey.stages.length}, minmax(0, 1fr))` }"
        role="tablist"
        aria-label="Journey Stages"
      >
        <button
          v-for="(stage, idx) in journey.stages"
          :key="stage.step"
          type="button"
          role="tab"
          :aria-selected="activeIndex === idx"
          class="stop-btn"
          :class="{ 'is-active': activeIndex === idx, 'is-friction': stage.sentiment < 0 }"
          @click="activeIndex = idx"
        >
          <span class="stop-step font-mono">{{ stage.step }}</span>
          <span class="stop-label font-sans">{{ stage.stage }}</span>
        </button>
      </div>
    </div>

    <!-- Selected Stage Diagnostic Sheet (Inspired by jithinrp.com breakdown grid) -->
    <div class="journey-detail" v-if="activeStage" role="tabpanel">
      <div class="detail-row detail-row--top">
        <div class="detail-cell">
          <span class="cell-label font-mono">STAGE {{ activeStage.step }}</span>
          <h4 class="cell-heading font-serif">{{ activeStage.stage }}</h4>
          <span class="mood-tag font-mono">{{ activeStage.mood }}</span>
        </div>

        <div class="detail-cell">
          <span class="cell-label font-mono">FRICTION OBSERVED</span>
          <p class="cell-text font-sans is-strong">{{ activeStage.friction }}</p>
        </div>

        <div class="detail-cell">
          <span class="cell-label font-mono">DESIGN OPPORTUNITY</span>
          <p class="cell-text font-sans is-opportunity">{{ activeStage.opportunity }}</p>
        </div>
      </div>

      <div class="detail-row detail-row--bottom">
        <div class="detail-cell">
          <span class="cell-label font-mono">USER GOAL</span>
          <p class="cell-text font-sans">{{ activeStage.goal }}</p>
        </div>

        <div class="detail-cell">
          <span class="cell-label font-mono">USER ACTION</span>
          <p class="cell-text font-sans">{{ activeStage.action }}</p>
        </div>

        <div class="detail-cell">
          <span class="cell-label font-mono">TOUCHPOINT</span>
          <p class="cell-text font-sans">{{ activeStage.touchpoint }}</p>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { ref, computed } from 'vue';
import type { CaseStudyJourneyStage } from '@/types/portfolio';

const props = defineProps<{
  journey: {
    subtitle: string;
    stages: CaseStudyJourneyStage[];
  };
}>();

const activeIndex = ref(0);

const svgWidth = 800;
const svgHeight = 128;
const padX = 48;
const padY = 22;
const midY = svgHeight / 2;

const plotPoints = computed(() => {
  const count = props.journey.stages.length;
  if (count === 0) return [];
  const spanX = svgWidth - padX * 2;
  const ampY = svgHeight / 2 - padY;

  return props.journey.stages.map((s, idx) => {
    const x = count === 1 ? svgWidth / 2 : padX + (idx / (count - 1)) * spanX;
    // Positive sentiment renders upward (lower SVG Y)
    const y = midY - s.sentiment * ampY;
    return { x, y, sentiment: s.sentiment };
  });
});

const curvePath = computed(() => {
  const pts = plotPoints.value;
  if (pts.length === 0) return '';
  if (pts.length === 1) return `M ${pts[0].x} ${pts[0].y}`;

  let d = `M ${pts[0].x.toFixed(1)} ${pts[0].y.toFixed(1)}`;
  for (let i = 0; i < pts.length - 1; i++) {
    const p0 = pts[i];
    const p1 = pts[i + 1];
    const cx = (p0.x + p1.x) / 2;
    d += ` C ${cx.toFixed(1)} ${p0.y.toFixed(1)}, ${cx.toFixed(1)} ${p1.y.toFixed(1)}, ${p1.x.toFixed(1)} ${p1.y.toFixed(1)}`;
  }
  return d;
});

const activeStage = computed(() => props.journey.stages[activeIndex.value] || props.journey.stages[0]);
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.journey-map {
  border: 1px solid var(--color-border);
  border-radius: 14px;
  background-color: #FAF9F6;
  overflow: hidden;
  margin-top: 1.75rem;
}

.journey-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 1rem;
  flex-wrap: wrap;
  padding: 1.15rem 1.4rem;
  border-bottom: 1px solid var(--color-border);

  .journey-subtitle {
    font-size: 0.8125rem;
    color: var(--color-muted);
    margin: 0;
  }

  .journey-legend {
    display: flex;
    align-items: center;
    gap: 1rem;
    font-size: 0.6875rem;
    color: var(--color-muted);

    .legend-item {
      display: inline-flex;
      align-items: center;
      gap: 0.4rem;
    }

    .dot {
      width: 8px;
      height: 8px;
      border-radius: 50%;
      display: inline-block;

      &--high {
        background-color: #FFFFFF;
        border: 2px solid #141210;
      }

      &--low {
        background-color: #141210;
      }
    }
  }
}

.journey-plot-wrap {
  padding: 1rem 1rem 0;
  border-bottom: 1px solid var(--color-border);
  background-color: #F6F5F2;
}

.journey-svg {
  width: 100%;
  height: 120px;
  display: block;
}

.journey-stops {
  display: grid;
  border-top: 1px solid var(--color-border);
}

.stop-btn {
  appearance: none;
  background: transparent;
  border: none;
  border-bottom: 2px solid transparent;
  padding: 0.85rem 0.35rem;
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.2rem;
  cursor: pointer;
  color: var(--color-muted);
  transition: color $transition-fast, background-color $transition-fast, border-color $transition-fast;

  .stop-step {
    font-size: 0.6875rem;
    letter-spacing: 0.08em;
  }

  .stop-label {
    font-size: 0.8125rem;
    font-weight: 500;
    line-height: 1.2;
    text-align: center;
  }

  &.is-friction .stop-step {
    color: var(--color-ink);
  }

  &:hover {
    background-color: rgba(20, 18, 16, 0.03);
    color: var(--color-ink);
  }

  &.is-active {
    background-color: #FAF9F6;
    color: var(--color-ink);
    border-bottom-color: var(--color-laterite);

    .stop-step {
      color: var(--color-laterite);
      font-weight: 700;
    }

    .stop-label {
      font-weight: 600;
    }
  }

  &:focus-visible {
    outline: 2px solid var(--color-laterite);
    outline-offset: -2px;
  }
}

.journey-detail {
  padding: 1.4rem;
  display: flex;
  flex-direction: column;
  gap: 1.25rem;
}

.detail-row {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 1.25rem 1.75rem;

  &--bottom {
    padding-top: 1.15rem;
    border-top: 1px solid var(--color-border);
  }
}

.detail-cell {
  display: flex;
  flex-direction: column;
  gap: 0.3rem;

  .cell-label {
    font-size: 0.65rem;
    font-weight: 600;
    letter-spacing: 0.12em;
    color: var(--color-muted);
  }

  .cell-heading {
    font-size: 1.25rem;
    font-weight: 400;
    color: var(--color-ink);
    margin: 0;
  }

  .mood-tag {
    font-size: 0.72rem;
    color: var(--color-laterite);
  }

  .cell-text {
    font-size: 0.875rem;
    line-height: 1.55;
    color: var(--color-muted);
    margin: 0;

    &.is-strong {
      color: var(--color-ink);
      font-weight: 500;
    }

    &.is-opportunity {
      color: var(--color-ink);
    }
  }
}

@media (max-width: 780px) {
  .detail-row {
    grid-template-columns: 1fr;
    gap: 1rem;
  }

  .journey-stops {
    overflow-x: auto;
  }

  .stop-btn {
    min-width: 72px;

    .stop-label {
      font-size: 0.75rem;
    }
  }
}
</style>
