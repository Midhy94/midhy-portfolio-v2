<template>
  <!-- Full-Screen Initial Page Loader with Logo Animation -->
  <PageLoader @loaded="handleLoaded" />

  <!-- Full-Screen Motion Curtains: Wipe Overlay (Profile <-> Work switch) -->
  <CurtainsWipe />

  <!-- Global Interactive React Bits Glow Cursor Overlay -->
  <GlowCursor
    :fullscreen="true"
    color="#5F8BFF"
    secondary-color="#2E6BE6"
    theme="light"
    :intensity="0.48"
    :trail-width="1.8"
    :linger="0.72"
    :glow="0.65"
    :hotspot="0.25"
    :follow-speed="0.58"
    :click-burst="true"
  />

  <div class="portfolio-shell" :class="['portal-' + mode, { 'is-loaded': isPageLoaded }]">
    <!-- Single Morphing Navigation: Wide inside Hero at top, shrinks into Floating Center Pill on scroll -->
    <SiteHeader :mode="mode" :is-loaded="isPageLoaded" />

    <!-- Main View with Page Content -->
    <main class="portfolio-main" role="main">
      <RouterView v-slot="{ Component, route }">
        <Transition :name="isCurtainActive ? '' : 'page-fade'" :mode="isCurtainActive ? 'default' : 'out-in'">
          <component :is="Component" :key="route.path" />
        </Transition>
      </RouterView>
    </main>

    <!-- Shared Dark Editorial Footer -->
    <SiteFooter :mode="mode" :is-loaded="isPageLoaded" />
  </div>
</template>

<script setup lang="ts">
import { ref, onMounted, onUnmounted, watch } from 'vue';
import { useRoute } from 'vue-router';
import { usePortfolioMode } from '@/composables/usePortfolioMode';
import { useCurtainsWipe } from '@/composables/useCurtainsWipe';
import { useSmoothScroll } from '@/composables/useSmoothScroll';

import PageLoader from '@/components/common/PageLoader.vue';
import CurtainsWipe from '@/components/common/CurtainsWipe.vue';
import GlowCursor from '@/components/common/GlowCursor.vue';
import SiteHeader from '@/components/common/SiteHeader.vue';
import SiteFooter from '@/components/common/SiteFooter.vue';

const currentRoute = useRoute();
const { mode } = usePortfolioMode();
const { isActive: isCurtainActive } = useCurtainsWipe();
const { initSmoothScroll, destroySmoothScroll, scrollTo } = useSmoothScroll();
const isPageLoaded = ref(false);

const handleLoaded = () => {
  isPageLoaded.value = true;
};

onMounted(() => {
  initSmoothScroll();
});

onUnmounted(() => {
  destroySmoothScroll();
});

watch(
  () => currentRoute.path,
  () => {
    scrollTo(0, { immediate: true });
  }
);
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.portfolio-shell {
  min-height: 100vh;
  display: flex;
  flex-direction: column;
  background-color: var(--color-paper);
  color: var(--color-ink);
  position: relative;

  .portfolio-main {
    flex: 1;
    display: flex;
    flex-direction: column;
    position: relative;
    overflow-x: clip;
  }
}

// Restrained Page Transition
.page-fade-enter-active,
.page-fade-leave-active {
  transition: opacity 220ms ease, transform 220ms cubic-bezier(0.16, 1, 0.3, 1);
}

.page-fade-enter-from {
  opacity: 0;
  transform: translateY(6px);
}

.page-fade-leave-to {
  opacity: 0;
  transform: translateY(-6px);
}

@media (prefers-reduced-motion: reduce) {
  .page-fade-enter-active,
  .page-fade-leave-active {
    transition: none;
  }
  .page-fade-enter-from,
  .page-fade-leave-to {
    opacity: 1;
    transform: none;
  }
}
</style>
