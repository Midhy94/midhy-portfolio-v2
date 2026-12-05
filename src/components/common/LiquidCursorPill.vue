<template>
  <Teleport to="body">
    <svg class="liquid-cursor-svg-defs" width="0" height="0" aria-hidden="true">
      <defs>
        <filter id="liquid-cursor-goo">
          <feGaussianBlur stdDeviation="4" />
          <feColorMatrix values="1 0 0 0 0  0 1 0 0 0  0 0 1 0 0  0 0 0 22 -10" />
        </filter>
      </defs>
    </svg>

    <div
      ref="cursorPillRef"
      class="liquid-cursor-pill font-sans"
      aria-hidden="true"
    >
      <span class="cursor-pill__goo" aria-hidden="true">
        <i ref="cursorDropRef" class="cursor-pill__drop" />
        <i ref="cursorBodyRef" class="cursor-pill__body" />
      </span>
      <span ref="cursorLabelRef" class="cursor-pill__label">{{ cursorPillText }}</span>
    </div>
  </Teleport>
</template>

<script setup lang="ts">
import { ref, watch, onMounted, onUnmounted, nextTick } from 'vue';
import { gsap } from 'gsap';

const props = defineProps<{
  scope: HTMLElement | null;
  defaultLabel?: string;
}>();

const cursorPillRef = ref<HTMLElement | null>(null);
const cursorDropRef = ref<HTMLElement | null>(null);
const cursorBodyRef = ref<HTMLElement | null>(null);
const cursorLabelRef = ref<HTMLElement | null>(null);
const cursorPillText = ref(props.defaultLabel || 'View');

let cleanup: (() => void) | null = null;

function init() {
  cleanup?.();
  cleanup = null;

  if (typeof window === 'undefined') return;
  if (!window.matchMedia('(hover: hover) and (pointer: fine)').matches) return;

  const scope = props.scope;
  const pill = cursorPillRef.value;
  const drop = cursorDropRef.value;
  const body = cursorBodyRef.value;
  const label = cursorLabelRef.value;
  if (!scope || !pill || !drop || !body || !label) return;

  const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  gsap.set(pill, { autoAlpha: 0 });
  gsap.set(drop, { y: 12, scale: 0.5 });

  let drip: gsap.core.Timeline | null = null;
  let current: HTMLElement | null = null;
  let lastX = 0;
  let flipped = false;

  const xTo = gsap.quickTo(pill, 'x', { duration: 0.35, ease: 'power3' });
  const yTo = gsap.quickTo(pill, 'y', { duration: 0.35, ease: 'power3' });
  const lean = gsap.utils.clamp(-10, 10);

  const updateSide = (clientX: number) => {
    const shouldFlip = !!current && clientX + pill.offsetWidth + 16 > window.innerWidth;
    if (shouldFlip === flipped) return;
    flipped = shouldFlip;
    gsap.to(pill, { xPercent: shouldFlip ? -100 : 0, duration: 0.35, ease: 'power3.out' });
    pill.style.transformOrigin = shouldFlip ? '100% 0' : '0 0';
    pill.style.setProperty('--x', shouldFlip ? 'calc(100% - 16px)' : '16px');
  };

  const hidePill = (immediate = false) => {
    if (!current && !immediate) return;
    current = null;
    if (drip) drip.kill();
    gsap.to(pill, { skewX: 0, duration: immediate ? 0 : 0.3, overwrite: 'auto' });

    if (immediate || reduceMotion) {
      gsap.set(pill, { autoAlpha: 0 });
      gsap.set(label, { opacity: 0 });
      gsap.set(body, { scaleX: 0.08, scaleY: 0.3 });
      gsap.set(drop, { y: -18, scale: 0.6 });
      return;
    }

    drip = gsap.timeline({ onComplete: () => { gsap.set(pill, { autoAlpha: 0 }); } })
      .to(label, { opacity: 0, duration: 0.15 }, 0)
      .to(body, { scaleX: 0.08, scaleY: 0.3, duration: 0.35, ease: 'power3.in' }, 0.03)
      .to(drop, { y: -18, scale: 0.6, duration: 0.3, ease: 'power2.in' }, 0.18);
  };

  const showPill = (card: HTMLElement | null, clientX: number, clientY: number) => {
    if (card === current) return;
    if (!card) {
      hidePill();
      return;
    }

    cursorPillText.value = card.dataset.cursorPill || props.defaultLabel || 'View';
    const isFresh = !current;
    if (isFresh && Number(gsap.getProperty(pill, 'autoAlpha')) < 0.05) {
      gsap.set(pill, { x: clientX, y: clientY });
    }
    current = card;
    updateSide(clientX);

    if (!isFresh) return;
    if (drip) drip.kill();
    gsap.set(pill, { scale: 1, autoAlpha: 1 });
    drip = gsap.timeline()
      .fromTo(drop, { y: -18, scale: 0.6 }, { y: 4, scale: 1, duration: 0.3, ease: 'power2.in' }, 0)
      .fromTo(body, { scaleX: 0.08, scaleY: 0.3 }, { scaleX: 1, scaleY: 1, duration: 0.75, ease: 'expo.out' }, 0.2)
      .to(drop, { y: 12, scale: 0.5, duration: 0.5, ease: 'expo.out' }, 0.26)
      .fromTo(label, { opacity: 0, y: 4 }, { opacity: 1, y: 0, duration: 0.4, ease: 'power2.out' }, 0.36);
    if (reduceMotion) drip.progress(1);
  };

  const handlePointerMove = (e: PointerEvent) => {
    if (e.pointerType !== 'mouse') return;
    updateSide(e.clientX);
    xTo(e.clientX);
    yTo(e.clientY);
    if (current) {
      gsap.to(pill, {
        skewX: lean((lastX - e.clientX) * 0.6),
        duration: 0.5,
        ease: 'power3.out',
        overwrite: 'auto'
      });
    }
    lastX = e.clientX;
  };

  const handlePointerOver = (e: PointerEvent) => {
    if (e.pointerType !== 'mouse') return;
    const target = e.target as HTMLElement | null;
    if (!target) return;

    if (target.closest('[data-no-cursor-pill]')) {
      hidePill();
      return;
    }

    const card = target.closest<HTMLElement>('[data-cursor-pill]');
    showPill(card && scope.contains(card) ? card : null, e.clientX, e.clientY);
  };

  const handlePointerLeave = () => hidePill();

  window.addEventListener('pointermove', handlePointerMove, { passive: true });
  document.addEventListener('pointerover', handlePointerOver, { passive: true });
  document.documentElement.addEventListener('pointerleave', handlePointerLeave, { passive: true });

  cleanup = () => {
    window.removeEventListener('pointermove', handlePointerMove);
    document.removeEventListener('pointerover', handlePointerOver);
    document.documentElement.removeEventListener('pointerleave', handlePointerLeave);
    if (drip) drip.kill();
    hidePill(true);
  };
}

onMounted(() => {
  nextTick(init);
});

watch(
  () => props.scope,
  async () => {
    await nextTick();
    init();
  }
);

onUnmounted(() => {
  cleanup?.();
});
</script>

<style lang="scss">
.liquid-cursor-svg-defs {
  position: fixed;
  width: 0;
  height: 0;
  pointer-events: none;
  overflow: hidden;
}

.liquid-cursor-pill {
  position: fixed;
  top: 0;
  left: 0;
  z-index: 95;
  pointer-events: none;
  padding: 10px 15px 9px;
  border-radius: 999px;
  color: #f8f7f4;
  font-size: 0.72rem;
  font-weight: 600;
  line-height: 1;
  letter-spacing: 0.08em;
  text-transform: uppercase;
  white-space: nowrap;
  transform-origin: 0 0;
  will-change: transform;
  visibility: hidden;
  filter:
    drop-shadow(0 0 1px rgba(255, 255, 255, 0.45))
    drop-shadow(0 12px 26px rgba(0, 0, 0, 0.45));

  .cursor-pill__goo {
    position: absolute;
    inset: -16px -6px -6px;
    z-index: -1;
    filter: url(#liquid-cursor-goo);
  }

  .cursor-pill__drop {
    position: absolute;
    top: 0;
    left: calc(var(--x, 16px) - 1px);
    width: 14px;
    height: 14px;
    border-radius: 50%;
    background: #141210;
  }

  .cursor-pill__body {
    position: absolute;
    inset: 16px 6px 6px;
    border-radius: 999px;
    background: #141210;
    transform-origin: var(--x, 16px) 0;
  }

  .cursor-pill__label {
    position: relative;
    display: block;
  }
}
</style>
