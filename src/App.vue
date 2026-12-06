<template>
  <template v-if="!isAdminRoute">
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

  <!-- Isolated Admin Studio Route Host: zero public chrome, loader, curtains, cursor, or Lenis -->
  <div v-else class="admin-route-host">
    <RouterView />
  </div>
</template>

<script setup lang="ts">
import { computed, ref, nextTick, onMounted, onUnmounted, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { ScrollTrigger } from 'gsap/ScrollTrigger';
import { usePortfolioMode } from '@/composables/usePortfolioMode';
import { useCurtainsWipe } from '@/composables/useCurtainsWipe';
import { useSmoothScroll } from '@/composables/useSmoothScroll';
import { usePortfolioData } from '@/composables/usePortfolioData';

import PageLoader from '@/components/common/PageLoader.vue';
import CurtainsWipe from '@/components/common/CurtainsWipe.vue';
import GlowCursor from '@/components/common/GlowCursor.vue';
import SiteHeader from '@/components/common/SiteHeader.vue';
import SiteFooter from '@/components/common/SiteFooter.vue';

const currentRoute = useRoute();
const router = useRouter();
const { mode } = usePortfolioMode();
const { isActive: isCurtainActive } = useCurtainsWipe();
const { initSmoothScroll, destroySmoothScroll, scrollTo } = useSmoothScroll();
const { hydratePortfolio } = usePortfolioData();
const isPageLoaded = ref(false);
let isMounted = true;
let hasTriggeredPublicHydration = false;

const isAdminPath = (path: string) => path === '/admin' || path.startsWith('/admin/');

const isAdminRoute = computed(() => {
  if (currentRoute.meta?.layout === 'admin' || isAdminPath(currentRoute.path)) {
    return true;
  }
  if (
    typeof window !== 'undefined' &&
    currentRoute.matched.length === 0 &&
    isAdminPath(window.location.pathname)
  ) {
    return true;
  }
  return false;
});

const startPublicRuntime = () => {
  if (!isMounted || isAdminRoute.value) return;
  initSmoothScroll();

  if (!hasTriggeredPublicHydration) {
    hasTriggeredPublicHydration = true;
    // Start bounded remote hydration in parallel with PageLoader without blocking intro UI
    void hydratePortfolio().then(async (resolved) => {
      if (!isMounted || isAdminRoute.value || resolved.source !== 'supabase' || !isPageLoaded.value) return;
      await nextTick();
      ScrollTrigger.refresh();
    });
  }
};

const handleLoaded = () => {
  isPageLoaded.value = true;
};

onMounted(() => {
  isMounted = true;
  const startsOnAdminPath =
    typeof window !== 'undefined' && isAdminPath(window.location.pathname);

  if (!startsOnAdminPath && !isAdminRoute.value) {
    startPublicRuntime();
  }

  void router.isReady().then(() => {
    if (!isMounted) return;
    if (isAdminRoute.value) {
      destroySmoothScroll();
      return;
    }
    startPublicRuntime();
  });
});

onUnmounted(() => {
  isMounted = false;
  destroySmoothScroll();
});

watch(isAdminRoute, (enteringAdmin, wasAdmin) => {
  if (!isMounted || enteringAdmin === wasAdmin) return;
  if (enteringAdmin) {
    isPageLoaded.value = false;
    destroySmoothScroll();
    if (typeof document !== 'undefined') {
      document.body.style.overflow = '';
    }
    return;
  }
  startPublicRuntime();
});

watch(
  () => currentRoute.path,
  (nextPath) => {
    if (isAdminPath(nextPath)) {
      if (typeof window !== 'undefined') {
        window.scrollTo({ top: 0, behavior: 'auto' });
      }
      return;
    }
    scrollTo(0, { immediate: true });
  }
);
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.admin-route-host {
  min-height: 100vh;
}

.portfolio-shell {
  min-height: 100vh;
  display: flex;
  flex-direction: column;
  background-color: var(--color-paper);
  color: var(--color-ink);
  position: relative;

  .portfolio-main {
    flex: 1;
    min-height: 100vh;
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
