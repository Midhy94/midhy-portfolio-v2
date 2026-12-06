<template>
  <aside
    v-if="!gate.enabled"
    class="adm-gate-banner"
    role="status"
    aria-label="Hosted mutation release gate notice"
  >
    <div class="adm-gate-banner__icon" aria-hidden="true">
      <Lock :size="16" />
    </div>
    <div class="adm-gate-banner__copy">
      <p class="adm-gate-banner__title">{{ gate.bannerTitle }}</p>
      <p class="adm-gate-banner__msg">
        {{ gate.bannerMessage }}
        <span class="font-mono">({{ gate.requiredMigration }})</span>
      </p>
    </div>
    <AdmBadge tone="warning" mono>Read-Only Gate</AdmBadge>
  </aside>
</template>

<script setup lang="ts">
import { computed } from 'vue';
import { Lock } from 'lucide-vue-next';
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import { getAdminMutationGateState } from '@/admin/config/releaseGate';

const gate = computed(() => getAdminMutationGateState());
</script>

<style scoped lang="scss">
.adm-gate-banner {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--adm-space-3);
  padding: var(--adm-space-3) var(--adm-space-4);
  background-color: var(--adm-warn-bg);
  border: 1px solid var(--adm-warn-border);
  border-radius: var(--adm-radius-lg);
  color: var(--adm-warn-text);
  margin-bottom: var(--adm-space-5);
}

.adm-gate-banner__icon {
  display: grid;
  place-items: center;
  flex-shrink: 0;
}

.adm-gate-banner__copy {
  flex: 1 1 260px;
  min-width: 0;
}

.adm-gate-banner__title {
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
}

.adm-gate-banner__msg {
  margin: 2px 0 0;
  font-size: 0.75rem;
  line-height: 1.45;
}
</style>
