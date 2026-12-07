<template>
  <div class="adm-media-field">
    <div class="adm-media-field__head">
      <label :for="inputId" class="adm-media-field__label">{{ label }}</label>
      <AdmSelect
        v-if="mediaSelectOptions.length > 0"
        :model-value="selectedAssetUrl"
        :options="mediaSelectOptions"
        placeholder="Pick verified published media..."
        :aria-label="`Select published media for ${label}`"
        @update:model-value="onSelectAsset"
      />
    </div>

    <div class="adm-media-field__row">
      <div v-if="showThumbnail && isSafePreviewImage" class="adm-media-field__thumb">
        <img :src="modelValue" :alt="label" loading="lazy" />
      </div>

      <div class="adm-media-field__input-wrap">
        <AdmInput
          :id="inputId"
          :model-value="modelValue"
          :placeholder="placeholder"
          :error="combinedError"
          :hint="hint"
          mono
          @update:model-value="$emit('update:modelValue', $event)"
        />
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, useId } from 'vue';
import AdmInput from '@/admin/components/ui/AdmInput.vue';
import AdmSelect from '@/admin/components/ui/AdmSelect.vue';
import {
  hasDraftBucketReference,
  type PublishedMediaOption,
} from '@/admin/services/adminContentService';

const props = withDefaults(
  defineProps<{
    modelValue: string;
    label: string;
    mediaOptions?: PublishedMediaOption[];
    placeholder?: string;
    hint?: string;
    error?: string;
    showThumbnail?: boolean;
  }>(),
  {
    mediaOptions: () => [],
    placeholder: 'https://... or /images/...',
    hint: 'Only verified HTTPS URLs or relative assets; private draft buckets are blocked.',
    error: undefined,
    showThumbnail: true,
  }
);

const emit = defineEmits<{
  (e: 'update:modelValue', value: string): void;
}>();

const uid = useId();
const inputId = computed(() => `adm-media-${uid}`);

const mediaSelectOptions = computed(() =>
  props.mediaOptions
    .filter((m) => m.mimeType.startsWith('image/'))
    .map((m) => ({
      value: m.publicUrl,
      label: `${m.objectPath} (${m.folder})`,
    }))
);

const selectedAssetUrl = computed(() =>
  props.mediaOptions.some((m) => m.publicUrl === props.modelValue) ? props.modelValue : ''
);

const combinedError = computed(() => {
  if (hasDraftBucketReference(props.modelValue)) {
    return 'Private draft storage bucket URLs cannot be referenced.';
  }
  return props.error;
});

const isSafePreviewImage = computed(() => {
  const val = (props.modelValue || '').trim();
  if (!val || hasDraftBucketReference(val)) return false;
  return val.startsWith('https://') || (val.startsWith('/') && !val.startsWith('//'));
});

function onSelectAsset(url: string) {
  if (url) {
    emit('update:modelValue', url);
  }
}
</script>

<style scoped lang="scss">
.adm-media-field {
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-2);
}

.adm-media-field__head {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-2);
}

.adm-media-field__label {
  font-size: 0.78rem;
  font-weight: 500;
  color: var(--adm-text);
}

.adm-media-field__row {
  display: flex;
  align-items: flex-start;
  gap: var(--adm-space-3);
}

.adm-media-field__thumb {
  width: 48px;
  height: 48px;
  flex-shrink: 0;
  border-radius: var(--adm-radius-md);
  border: 1px solid var(--adm-border);
  overflow: hidden;
  background-color: var(--adm-surface-subtle);

  img {
    width: 100%;
    height: 100%;
    object-fit: cover;
    display: block;
  }
}

.adm-media-field__input-wrap {
  flex: 1 1 0;
  min-width: 0;
}
</style>
