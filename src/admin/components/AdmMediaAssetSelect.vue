<template>
  <div class="adm-media-select">
    <div class="adm-media-select__controls">
      <AdmSelect
        :model-value="modelValue ?? '__none__'"
        :label="label"
        :options="selectOptions"
        :disabled="disabled || loading"
        :hint="resolvedHint"
        :error="error ?? loadError ?? undefined"
        @update:model-value="handleSelect"
      />
      <AdmButton
        v-if="modelValue && allowClear"
        type="button"
        variant="ghost"
        size="sm"
        :disabled="disabled"
        @click="$emit('update:modelValue', null)"
      >
        <X :size="13" aria-hidden="true" />
        <span>Clear</span>
      </AdmButton>
    </div>

    <div v-if="loading" class="adm-media-select__state font-mono">
      Loading published media assets…
    </div>
    <div v-else-if="loadError" class="adm-media-select__state is-error">
      <span>{{ loadError }}</span>
      <AdmButton type="button" variant="ghost" size="sm" @click="$emit('retry')">
        Retry
      </AdmButton>
    </div>
    <div v-else-if="selectedAsset" class="adm-media-select__preview">
      <img
        :src="selectedAsset.publicUrl"
        :alt="selectedAsset.altText || selectedAsset.objectPath"
        class="adm-media-select__thumb"
        loading="lazy"
      />
      <div class="adm-media-select__meta">
        <strong class="adm-media-select__path font-mono">{{ selectedAsset.objectPath }}</strong>
        <span class="adm-media-select__sub">
          {{ selectedAsset.altText || 'No alt text' }} · {{ selectedAsset.folder }} · {{ selectedAsset.mimeType || 'image' }}
        </span>
        <span class="adm-media-select__id font-mono">Asset UUID: {{ selectedAsset.id }}</span>
      </div>
    </div>
    <div v-else-if="modelValue" class="adm-media-select__state is-warn font-mono">
      Referenced media UUID {{ modelValue }} is not in the currently eligible published media list. Preserving existing reference.
    </div>
    <div v-else-if="assets.length === 0" class="adm-media-select__state font-mono">
      No eligible published media assets found in portfolio-media-published.
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue';
import { X } from 'lucide-vue-next';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmSelect from '@/admin/components/ui/AdmSelect.vue';
import type { PublishedMediaOption } from '@/admin/services/adminContentService';

const props = withDefaults(
  defineProps<{
    modelValue: string | null;
    assets: PublishedMediaOption[];
    label?: string;
    loading?: boolean;
    loadError?: string | null;
    error?: string | null;
    disabled?: boolean;
    allowClear?: boolean;
  }>(),
  {
    label: 'Cover Media Asset',
    loading: false,
    loadError: null,
    error: null,
    disabled: false,
    allowClear: true,
  }
);

const emit = defineEmits<{
  (e: 'update:modelValue', value: string | null): void;
  (e: 'retry'): void;
}>();

const selectedAsset = computed(
  () => props.assets.find((a) => a.id === props.modelValue) ?? null
);

const selectOptions = computed(() => {
  const base = [{ value: '__none__', label: 'None (no cover image)' }];
  const mapped = props.assets.map((asset) => ({
    value: asset.id,
    label: `${asset.objectPath} (${asset.folder})`,
  }));
  if (props.modelValue && !props.assets.some((a) => a.id === props.modelValue)) {
    mapped.unshift({
      value: props.modelValue,
      label: `Current reference (${props.modelValue.slice(0, 8)}…)`,
    });
  }
  return [...base, ...mapped];
});

const resolvedHint = computed(
  () =>
    'Only published assets in portfolio-media-published (visibility_scope = published) are eligible. Media uploads/deletions are deferred to Phase D.5.'
);

function handleSelect(val: string) {
  emit('update:modelValue', val && val !== '__none__' ? val : null);
}
</script>

<style scoped lang="scss">
.adm-media-select {
  display: flex;
  flex-direction: column;
  gap: 10px;
}

.adm-media-select__controls {
  display: flex;
  align-items: flex-end;
  gap: 8px;

  > :first-child {
    flex: 1;
    min-width: 0;
  }
}

.adm-media-select__preview {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 10px;
  border-radius: 10px;
  border: 1px solid var(--adm-border-subtle);
  background: var(--adm-bg-elevated);
}

.adm-media-select__thumb {
  width: 68px;
  height: 48px;
  object-fit: cover;
  border-radius: 6px;
  border: 1px solid var(--adm-border-subtle);
  flex-shrink: 0;
}

.adm-media-select__meta {
  display: flex;
  flex-direction: column;
  gap: 3px;
  min-width: 0;
}

.adm-media-select__path {
  font-size: 0.76rem;
  color: var(--adm-text-primary);
  word-break: break-all;
}

.adm-media-select__sub,
.adm-media-select__id {
  font-size: 0.72rem;
  color: var(--adm-text-muted);
  word-break: break-all;
}

.adm-media-select__state {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  padding: 8px 10px;
  border-radius: 8px;
  border: 1px dashed var(--adm-border-subtle);
  font-size: 0.74rem;
  color: var(--adm-text-muted);

  &.is-error {
    color: var(--adm-danger-text);
    border-color: var(--adm-danger-border);
  }

  &.is-warn {
    color: var(--adm-warning-text);
    border-color: var(--adm-warning-border);
  }
}
</style>
