<template>
  <figure class="case-cover-stage">
    <div v-if="safeHeroImage" class="cover-stage-photo" :class="'theme-' + theme">
      <img
        :src="safeHeroImage"
        :alt="cover.heroAlt || cover.caption"
        class="cover-hero-img"
        loading="eager"
        decoding="async"
      >
    </div>
    <div v-else class="cover-stage-surface" :class="'theme-' + theme">
      <div class="cover-triptych">
        <!-- Left Context Screen -->
        <article class="screen-card screen-card--left">
          <header class="screen-top">
            <span class="screen-badge font-mono">{{ cover.leftPanel.badge }}</span>
            <span class="screen-highlight font-mono">{{ cover.leftPanel.highlight }}</span>
          </header>
          <div class="screen-heading">
            <h3 class="screen-title font-serif">{{ cover.leftPanel.title }}</h3>
            <p class="screen-sub font-sans">{{ cover.leftPanel.subtitle }}</p>
          </div>
          <ul class="screen-rows">
            <li v-for="row in cover.leftPanel.items" :key="row.label" class="screen-row">
              <span class="row-label font-sans">{{ row.label }}</span>
              <span class="row-val font-mono" :class="{ 'is-accent': row.accent }">{{ row.value }}</span>
            </li>
          </ul>
        </article>

        <!-- Center Primary Focus Screen -->
        <article class="screen-card screen-card--center">
          <header class="screen-top">
            <span class="screen-badge font-mono">{{ cover.centerPanel.badge }}</span>
            <span class="screen-highlight font-mono">{{ cover.centerPanel.highlight }}</span>
          </header>
          <div class="screen-heading">
            <h3 class="screen-title font-serif">{{ cover.centerPanel.title }}</h3>
            <p class="screen-sub font-sans">{{ cover.centerPanel.subtitle }}</p>
          </div>
          <ul class="screen-rows">
            <li v-for="row in cover.centerPanel.items" :key="row.label" class="screen-row">
              <span class="row-label font-sans">{{ row.label }}</span>
              <span class="row-val font-mono" :class="{ 'is-accent': row.accent }">{{ row.value }}</span>
            </li>
          </ul>
        </article>

        <!-- Right Outcome Screen -->
        <article class="screen-card screen-card--right">
          <header class="screen-top">
            <span class="screen-badge font-mono">{{ cover.rightPanel.badge }}</span>
            <span class="screen-highlight font-mono">{{ cover.rightPanel.highlight }}</span>
          </header>
          <div class="screen-heading">
            <h3 class="screen-title font-serif">{{ cover.rightPanel.title }}</h3>
            <p class="screen-sub font-sans">{{ cover.rightPanel.subtitle }}</p>
          </div>
          <ul class="screen-rows">
            <li v-for="row in cover.rightPanel.items" :key="row.label" class="screen-row">
              <span class="row-label font-sans">{{ row.label }}</span>
              <span class="row-val font-mono" :class="{ 'is-accent': row.accent }">{{ row.value }}</span>
            </li>
          </ul>
        </article>
      </div>
    </div>

    <figcaption v-if="cover.caption" class="cover-caption font-sans">
      {{ cover.caption }}
    </figcaption>
  </figure>
</template>

<script setup lang="ts">
import { computed } from 'vue';
import { usePortfolioData } from '@/composables/usePortfolioData';
import type { CaseStudyCover } from '@/types/portfolio';

const props = defineProps<{
  cover: CaseStudyCover;
  theme?: 'dark' | 'terracotta' | 'stone';
}>();

const { safeUrl } = usePortfolioData();
const safeHeroImage = computed(() => safeUrl(props.cover.heroImage, true));
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.case-cover-stage {
  margin: 0;
  width: 100%;
}

.cover-stage-photo {
  border-radius: 20px;
  overflow: hidden;
  border: 1px solid var(--color-border);
  background-color: #141210;

  .cover-hero-img {
    width: 100%;
    height: auto;
    display: block;
    object-fit: cover;
  }
}

.cover-stage-surface {
  position: relative;
  border-radius: 20px;
  padding: clamp(2rem, 4.5vw, 3.75rem) clamp(1.25rem, 3.5vw, 3rem);
  overflow: hidden;
  border: 1px solid rgba(20, 18, 16, 0.1);
  background: radial-gradient(circle at 50% 0%, #262320 0%, #141210 72%);

  &.theme-terracotta {
    background: radial-gradient(circle at 50% 0%, #3A221B 0%, #191210 75%);
  }

  &.theme-stone {
    background: radial-gradient(circle at 50% 0%, #ECE9E2 0%, #DFDCD3 100%);
    border-color: var(--color-border);

    .screen-card {
      background-color: #FFFFFF;
      border-color: rgba(20, 18, 16, 0.1);
      box-shadow: 0 22px 44px -20px rgba(20, 18, 16, 0.16);

      &.screen-card--center {
        border-color: rgba(20, 18, 16, 0.18);
      }

      .screen-badge {
        color: #78736A;
      }

      .screen-highlight {
        background-color: #F3F1EB;
        color: #141210;
      }

      .screen-title {
        color: #141210;
      }

      .screen-sub,
      .row-label {
        color: #6B665E;
      }

      .screen-row {
        border-color: rgba(20, 18, 16, 0.08);
      }

      .row-val {
        color: #141210;

        &.is-accent {
          color: var(--color-laterite);
        }
      }
    }
  }
}

.cover-triptych {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: clamp(0.85rem, 1.8vw, 1.5rem);
  align-items: center;
  max-width: 1120px;
  margin: 0 auto;
}

.screen-card {
  background-color: #1C1A18;
  border: 1px solid rgba(255, 255, 255, 0.1);
  border-radius: 14px;
  padding: clamp(1.15rem, 2vw, 1.55rem);
  display: flex;
  flex-direction: column;
  gap: 1rem;
  box-shadow: 0 24px 50px -24px rgba(0, 0, 0, 0.65);
  transition: transform 0.45s cubic-bezier(0.22, 1, 0.36, 1), border-color 0.3s ease;

  &.screen-card--left {
    transform: translateY(8px) rotate(-1.25deg);
    opacity: 0.92;
  }

  &.screen-card--center {
    transform: translateY(-8px) scale(1.03);
    border-color: rgba(225, 75, 39, 0.42);
    z-index: 2;
  }

  &.screen-card--right {
    transform: translateY(8px) rotate(1.25deg);
    opacity: 0.92;
  }

  &:hover {
    transform: translateY(-10px) rotate(0deg) scale(1.03);
    opacity: 1;
    border-color: rgba(225, 75, 39, 0.55);
  }
}

.screen-top {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
}

.screen-badge {
  font-size: 0.625rem;
  letter-spacing: 0.12em;
  color: rgba(255, 255, 255, 0.52);
  text-transform: uppercase;
}

.screen-highlight {
  font-size: 0.6875rem;
  font-weight: 500;
  color: #FFFFFF;
  background-color: rgba(255, 255, 255, 0.08);
  padding: 0.22rem 0.55rem;
  border-radius: 999px;
}

.screen-heading {
  .screen-title {
    font-size: clamp(1.15rem, 1.8vw, 1.45rem);
    font-weight: 400;
    color: #FFFFFF;
    margin: 0 0 0.2rem;
    line-height: 1.18;
  }

  .screen-sub {
    font-size: 0.8125rem;
    color: rgba(255, 255, 255, 0.6);
    margin: 0;
  }
}

.screen-rows {
  list-style: none;
  margin: 0.25rem 0 0;
  padding: 0;
  display: flex;
  flex-direction: column;
}

.screen-row {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 0.75rem;
  padding: 0.6rem 0;
  border-top: 1px solid rgba(255, 255, 255, 0.08);

  .row-label {
    font-size: 0.78rem;
    color: rgba(255, 255, 255, 0.58);
  }

  .row-val {
    font-size: 0.78rem;
    font-weight: 500;
    color: #FFFFFF;
    text-align: right;

    &.is-accent {
      color: #F48C72;
    }
  }
}

.cover-caption {
  margin-top: 0.95rem;
  font-size: 0.875rem;
  line-height: 1.5;
  color: var(--color-muted);
  text-align: center;
}

@media (max-width: 900px) {
  .cover-triptych {
    grid-template-columns: 1fr;
    max-width: 440px;
    gap: 1rem;
  }

  .screen-card {
    &.screen-card--left,
    &.screen-card--center,
    &.screen-card--right {
      transform: none;
      opacity: 1;
    }
  }
}
</style>
