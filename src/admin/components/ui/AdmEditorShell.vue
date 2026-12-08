<template>
  <section class="adm-editor-shell">
    <div class="adm-editor-shell__head">
      <div>
        <h1 class="adm-editor-shell__title">{{ title }}</h1>
        <p v-if="subtitle" class="adm-editor-shell__subtitle">{{ subtitle }}</p>
      </div>
      <div v-if="$slots.actions" class="adm-editor-shell__actions">
        <slot name="actions" />
      </div>
    </div>

    <div class="adm-editor-shell__grid" :class="{ 'has-inspector': Boolean($slots.inspector) }">
      <div class="adm-editor-shell__canvas">
        <slot />
      </div>

      <aside v-if="$slots.inspector" class="adm-editor-shell__inspector" aria-label="Item inspector">
        <slot name="inspector" />
      </aside>
    </div>
  </section>
</template>

<script setup lang="ts">
defineProps<{
  title: string;
  subtitle?: string;
}>();
</script>

<style scoped lang="scss">
.adm-editor-shell {
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-6);
}

.adm-editor-shell__head {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
  justify-content: space-between;
  gap: var(--adm-space-4);
}

.adm-editor-shell__title {
  margin: 0;
  font-size: 1.375rem;
  font-weight: 600;
  letter-spacing: -0.02em;
  color: var(--adm-text);
}

.adm-editor-shell__subtitle {
  margin: var(--adm-space-1) 0 0 0;
  font-size: 0.875rem;
  color: var(--adm-text-muted);
}

.adm-editor-shell__actions {
  display: inline-flex;
  align-items: center;
  gap: var(--adm-space-2);
}

.adm-editor-shell__grid {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: var(--adm-space-6);
  align-items: start;

  &.has-inspector {
    grid-template-columns: minmax(0, 1fr) 300px;
  }
}

.adm-editor-shell__canvas {
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-5);
  min-width: 0;
}

.adm-editor-shell__inspector {
  position: sticky;
  top: 72px;
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-4);
  background-color: var(--adm-surface);
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-lg);
  padding: var(--adm-space-4);
}

@media (max-width: 1024px) {
  .adm-editor-shell__grid {
    grid-template-columns: 1fr;
  }

  .adm-editor-shell__inspector {
    position: static;
  }
}
</style>
