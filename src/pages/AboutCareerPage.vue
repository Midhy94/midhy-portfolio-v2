<template>
  <div class="about-career-page">
    <!-- Editorial Page Header inside Living Mesh Hero Stage -->
    <InnerHeroStage mode="personal" :colors="[...siteSettings.heroStagePalettes.about]">
      <div class="intro-container">
        <h1 class="intro-title font-serif">
          {{ aboutHero.title }}
        </h1>
        <p class="intro-subtext font-sans">
          {{ aboutHero.subtext }}
        </p>

        <div class="intro-actions">
          <a
            v-if="safeResumeUrl"
            :href="safeResumeUrl"
            target="_blank"
            rel="noopener noreferrer"
            class="resume-download-btn font-sans"
          >
            {{ aboutHero.resumeCtaLabel }}
          </a>
          <RouterLink to="/work" class="view-works-link font-sans">
            {{ aboutHero.worksCtaLabel }}
          </RouterLink>
        </div>
      </div>
    </InnerHeroStage>

    <!-- Deep-dive About Statement -->
    <PersonalAbout />

    <!-- Dark Career Timeline: 10+ Years, Four Teams -->
    <PersonalCareer />

    <!-- Capabilities & Tool Matrix -->
    <PersonalCapabilities />

    <!-- Achievements, Education, Certifications & Languages -->
    <PersonalCredentials />
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue';
import { usePortfolioData } from '@/composables/usePortfolioData';
import InnerHeroStage from '@/components/common/InnerHeroStage.vue';
import PersonalAbout from '@/components/personal/PersonalAbout.vue';
import PersonalCareer from '@/components/personal/PersonalCareer.vue';
import PersonalCapabilities from '@/components/personal/PersonalCapabilities.vue';
import PersonalCredentials from '@/components/personal/PersonalCredentials.vue';

const { sections, siteSettings, safeResumeUrl } = usePortfolioData();
const aboutHero = computed(() => sections.value.about_hero);
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.about-career-page {
  width: 100%;
}

.intro-container {
  width: 100%;
  max-width: 920px;
  margin: 0;

  .intro-title {
    font-size: clamp(2.5rem, 4.8vw, 3.85rem);
    font-weight: 400;
    line-height: 1.12;
    letter-spacing: -0.02em;
    color: #FFFFFF;
    margin: 0 0 1.25rem;
  }

  .intro-subtext {
    font-size: clamp(1.0625rem, 1.8vw, 1.25rem);
    line-height: 1.65;
    color: rgba(255, 255, 255, 0.76);
    margin: 0 0 clamp(1.75rem, 3vw, 2.5rem);
    max-width: 720px;
    text-wrap: pretty;
  }

  .intro-actions {
    display: flex;
    align-items: center;
    gap: 1rem;
    flex-wrap: wrap;

    .resume-download-btn {
      display: inline-flex;
      align-items: center;
      gap: 0.5rem;
      background-color: var(--color-laterite);
      color: #FFFFFF;
      font-size: 0.9375rem;
      font-weight: 600;
      padding: 0.85rem 1.85rem;
      border-radius: var(--radius-full);
      border: none;
      text-decoration: none;
      transition: background-color $transition-fast, transform $transition-fast, box-shadow $transition-fast;

      &:hover {
        background-color: #C83B18;
        transform: translateY(-2px);
        box-shadow: 0 6px 20px rgba(225, 75, 39, 0.4);
      }

      &:focus-visible {
        outline: 2px solid #FFFFFF;
        outline-offset: 3px;
      }
    }

    .view-works-link {
      display: inline-flex;
      align-items: center;
      font-size: 0.9375rem;
      font-weight: 500;
      color: rgba(255, 255, 255, 0.85);
      text-decoration: none;
      padding: 0.85rem 1.65rem;
      border-radius: var(--radius-full);
      border: 1px solid rgba(255, 255, 255, 0.22);
      background-color: rgba(255, 255, 255, 0.04);
      backdrop-filter: blur(8px);
      transition: background-color $transition-fast, border-color $transition-fast, color $transition-fast, transform $transition-fast;

      &:hover {
        background-color: rgba(255, 255, 255, 0.12);
        border-color: rgba(255, 255, 255, 0.45);
        color: #FFFFFF;
        transform: translateY(-1px);
      }

      &:focus-visible {
        outline: 2px solid #FFFFFF;
        outline-offset: 3px;
      }
    }
  }
}
</style>
