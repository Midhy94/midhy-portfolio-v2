<template>
  <span class="adm-badge" :class="[`adm-badge--${tone}`, { 'adm-badge--mono': mono }]">
    <span v-if="dot" class="adm-badge__dot" aria-hidden="true" />
    <slot />
  </span>
</template>

<script setup lang="ts">
withDefaults(
  defineProps<{
    tone?: 'published' | 'draft' | 'warning' | 'danger' | 'neutral' | 'brand';
    dot?: boolean;
    mono?: boolean;
  }>(),
  {
    tone: 'neutral',
    dot: false,
    mono: false,
  }
);
</script>

<style scoped lang="scss">
.adm-badge {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 2px 8px;
  border-radius: var(--adm-radius-full);
  font-size: 0.75rem;
  font-weight: 500;
  line-height: 1.4;
  white-space: nowrap;
  border: 1px solid var(--adm-border);
  background-color: var(--adm-surface-subtle);
  color: var(--adm-text-muted);
}

.adm-badge--mono {
  font-family: var(--adm-font-mono);
  font-size: 0.6875rem;
}

.adm-badge__dot {
  width: 6px;
  height: 6px;
  border-radius: 9999px;
  background-color: currentColor;
  flex-shrink: 0;
}

.adm-badge--published {
  background-color: var(--adm-success-bg);
  border-color: var(--adm-success-border);
  color: var(--adm-success-text);
}

.adm-badge--draft,
.adm-badge--warning {
  background-color: var(--adm-warn-bg);
  border-color: var(--adm-warn-border);
  color: var(--adm-warn-text);
}

.adm-badge--danger {
  background-color: var(--adm-danger-bg);
  border-color: var(--adm-danger-border);
  color: var(--adm-danger-text);
}

.adm-badge--brand {
  background-color: var(--adm-brand-subtle);
  border-color: var(--adm-brand-border);
  color: var(--adm-brand-text);
}
</style>
