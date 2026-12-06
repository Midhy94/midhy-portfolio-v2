<template>
  <div class="media-gallery" :class="`layout-${media.layout}`">
    <figure
      v-for="(item, idx) in safeItems"
      :key="item.src + '-' + idx"
      class="media-figure"
    >
      <button
        type="button"
        class="media-frame"
        :style="{ aspectRatio: resolveAspect(item.aspect) }"
        :aria-label="`Inspect ${item.tag || 'screen'}: ${item.caption || item.alt}`"
        @click="openLightbox(item)"
      >
        <img
          :src="item.safeSrc"
          :alt="item.alt"
          loading="lazy"
          decoding="async"
          class="media-img"
        >
        <span v-if="item.tag" class="media-tag font-mono">{{ item.tag }}</span>
        <span class="media-zoom-hint font-mono" aria-hidden="true">Expand ↗</span>
      </button>

      <figcaption v-if="item.caption" class="media-caption font-sans">
        {{ item.caption }}
      </figcaption>
    </figure>

    <!-- Crisp Full-Resolution Lightbox Modal -->
    <Teleport to="body">
      <Transition name="lightbox-fade">
        <div
          v-if="lightboxItem"
          class="media-lightbox"
          role="dialog"
          aria-modal="true"
          :aria-label="lightboxItem.caption || lightboxItem.alt"
          @click.self="closeLightbox"
        >
          <div class="lightbox-inner">
            <header class="lightbox-bar">
              <span v-if="lightboxItem.tag" class="lightbox-tag font-mono">{{ lightboxItem.tag }}</span>
              <span class="lightbox-title font-sans">{{ lightboxItem.caption || lightboxItem.alt }}</span>
              <button
                type="button"
                class="lightbox-close font-mono"
                aria-label="Close fullscreen preview"
                @click="closeLightbox"
              >
                ESC / CLOSE ✕
              </button>
            </header>
            <div class="lightbox-stage">
              <img :src="lightboxItem.safeSrc" :alt="lightboxItem.alt" class="lightbox-img">
            </div>
          </div>
        </div>
      </Transition>
    </Teleport>
  </div>
</template>

<script setup lang="ts">
import { ref, computed, watch, onMounted, onUnmounted } from 'vue';
import { usePortfolioData } from '@/composables/usePortfolioData';
import type { CaseStudyMediaBlock, CaseStudyMediaItem } from '@/types/portfolio';

const props = defineProps<{
  media: CaseStudyMediaBlock;
}>();

const { safeUrl } = usePortfolioData();
const safeItems = computed(() =>
  props.media.items
    .map((item) => {
      const safeSrc = safeUrl(item.src, true);
      return safeSrc ? { ...item, safeSrc } : null;
    })
    .filter((item): item is CaseStudyMediaItem & { safeSrc: string } => item !== null)
);

const lightboxItem = ref<(CaseStudyMediaItem & { safeSrc: string }) | null>(null);

watch(safeItems, () => {
  if (lightboxItem.value) closeLightbox();
});

function resolveAspect(aspect?: CaseStudyMediaItem['aspect']): string {
  if (!aspect || aspect === 'auto') return 'auto';
  return aspect.replace('/', ' / ');
}

function openLightbox(item: CaseStudyMediaItem & { safeSrc: string }) {
  lightboxItem.value = item;
  document.body.style.overflow = 'hidden';
}

function closeLightbox() {
  lightboxItem.value = null;
  document.body.style.overflow = '';
}

function onKeyDown(e: KeyboardEvent) {
  if (e.key === 'Escape' && lightboxItem.value) {
    closeLightbox();
  }
}

onMounted(() => {
  window.addEventListener('keydown', onKeyDown);
});

onUnmounted(() => {
  window.removeEventListener('keydown', onKeyDown);
  document.body.style.overflow = '';
});
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.media-gallery {
  margin-top: 2rem;
  display: grid;
  gap: 1.5rem;

  &.layout-full {
    grid-template-columns: 1fr;
  }

  &.layout-two-up {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }

  &.layout-three-up {
    grid-template-columns: repeat(3, minmax(0, 1fr));
  }
}

.media-figure {
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 0.65rem;
}

.media-frame {
  appearance: none;
  position: relative;
  width: 100%;
  padding: 0;
  border-radius: 14px;
  overflow: hidden;
  border: 1px solid var(--color-border);
  background-color: #EFECE6;
  cursor: zoom-in;
  display: block;
  transition: transform 0.35s cubic-bezier(0.22, 1, 0.36, 1), border-color $transition-fast, box-shadow 0.35s ease;

  .media-img {
    width: 100%;
    height: 100%;
    object-fit: cover;
    display: block;
    transition: transform 0.55s cubic-bezier(0.22, 1, 0.36, 1);
  }

  .media-tag {
    position: absolute;
    top: 0.85rem;
    left: 0.85rem;
    font-size: 0.65rem;
    font-weight: 600;
    letter-spacing: 0.1em;
    text-transform: uppercase;
    background-color: rgba(20, 18, 16, 0.82);
    color: #FFFFFF;
    padding: 0.28rem 0.65rem;
    border-radius: 999px;
    backdrop-filter: blur(6px);
  }

  .media-zoom-hint {
    position: absolute;
    right: 0.85rem;
    bottom: 0.85rem;
    font-size: 0.65rem;
    letter-spacing: 0.08em;
    text-transform: uppercase;
    background-color: rgba(255, 255, 255, 0.92);
    color: #141210;
    padding: 0.3rem 0.65rem;
    border-radius: 999px;
    opacity: 0;
    transform: translateY(4px);
    transition: opacity $transition-fast, transform $transition-fast;
  }

  &:hover {
    border-color: var(--color-ink);
    transform: translateY(-2px);
    box-shadow: 0 20px 40px -18px rgba(20, 18, 16, 0.18);

    .media-img {
      transform: scale(1.02);
    }

    .media-zoom-hint {
      opacity: 1;
      transform: translateY(0);
    }
  }

  &:focus-visible {
    outline: 2px solid var(--color-laterite);
    outline-offset: 3px;
  }
}

.media-caption {
  font-size: 0.84rem;
  line-height: 1.5;
  color: var(--color-muted);
}

.media-lightbox {
  position: fixed;
  inset: 0;
  z-index: 120;
  background-color: rgba(16, 14, 12, 0.9);
  backdrop-filter: blur(8px);
  display: flex;
  align-items: center;
  justify-content: center;
  padding: clamp(1rem, 3vw, 2.5rem);
}

.lightbox-inner {
  width: 100%;
  max-width: 1240px;
  max-height: 92vh;
  display: flex;
  flex-direction: column;
  gap: 1rem;
}

.lightbox-bar {
  display: flex;
  align-items: center;
  gap: 1rem;
  color: #FFFFFF;

  .lightbox-tag {
    font-size: 0.68rem;
    letter-spacing: 0.1em;
    text-transform: uppercase;
    padding: 0.25rem 0.65rem;
    border-radius: 999px;
    background-color: var(--color-laterite);
    color: #FFFFFF;
    flex-shrink: 0;
  }

  .lightbox-title {
    font-size: 0.9375rem;
    color: rgba(255, 255, 255, 0.86);
    margin-right: auto;
  }

  .lightbox-close {
    appearance: none;
    background-color: rgba(255, 255, 255, 0.12);
    border: 1px solid rgba(255, 255, 255, 0.2);
    color: #FFFFFF;
    font-size: 0.72rem;
    letter-spacing: 0.08em;
    padding: 0.45rem 0.9rem;
    border-radius: 999px;
    cursor: pointer;

    &:hover {
      background-color: rgba(255, 255, 255, 0.22);
    }
  }
}

.lightbox-stage {
  border-radius: 14px;
  overflow: hidden;
  background-color: #141210;
  border: 1px solid rgba(255, 255, 255, 0.12);
  display: flex;
  align-items: center;
  justify-content: center;
  max-height: calc(92vh - 56px);

  .lightbox-img {
    max-width: 100%;
    max-height: calc(92vh - 60px);
    object-fit: contain;
    display: block;
  }
}

.lightbox-fade-enter-active,
.lightbox-fade-leave-active {
  transition: opacity 0.22s ease;
}

.lightbox-fade-enter-from,
.lightbox-fade-leave-to {
  opacity: 0;
}

@media (max-width: 820px) {
  .media-gallery {
    &.layout-two-up,
    &.layout-three-up {
      grid-template-columns: 1fr;
    }
  }
}
</style>
