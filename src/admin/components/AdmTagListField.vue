<template>
  <div class="adm-tag-field" :class="{ 'is-disabled': disabled || readonly, 'has-error': Boolean(error) }">
    <div class="adm-tag-field__head">
      <label :for="inputId" class="adm-tag-field__label">
        {{ label }}
        <span v-if="required" class="adm-tag-field__req" aria-hidden="true">*</span>
      </label>
      <span class="adm-tag-field__count font-mono">{{ modelValue.length }} {{ modelValue.length === 1 ? 'tag' : 'tags' }}</span>
    </div>

    <div class="adm-tag-field__chips" role="list" :aria-label="`${label} list`">
      <span
        v-for="(tag, idx) in modelValue"
        :key="`${tag}-${idx}`"
        class="adm-tag-chip"
        role="listitem"
      >
        <span class="adm-tag-chip__text">{{ tag }}</span>
        <button
          v-if="!readonly"
          type="button"
          class="adm-tag-chip__remove"
          :disabled="disabled || (minItems > 0 && modelValue.length <= minItems)"
          :aria-label="`Remove tag ${tag}`"
          :title="minItems > 0 && modelValue.length <= minItems ? `At least ${minItems} tag is required` : `Remove ${tag}`"
          @click="removeTag(idx)"
        >
          <X :size="12" aria-hidden="true" />
        </button>
      </span>
      <span v-if="modelValue.length === 0" class="adm-tag-field__empty">No tags added yet.</span>
    </div>

    <div v-if="!readonly" class="adm-tag-field__input-row">
      <input
        :id="inputId"
        v-model="draftTag"
        type="text"
        class="adm-tag-field__input"
        :placeholder="placeholder"
        :maxlength="maxLength"
        :disabled="disabled"
        :aria-invalid="Boolean(error || localWarning)"
        :aria-describedby="hint || error || localWarning ? `${inputId}-msg` : undefined"
        @keydown.enter.prevent="addTag"
        @keydown="handleKeydown"
      />
      <AdmButton
        type="button"
        variant="secondary"
        size="sm"
        :disabled="disabled || !draftTag.trim()"
        @click="addTag"
      >
        <Plus :size="13" aria-hidden="true" />
        <span>Add Tag</span>
      </AdmButton>
    </div>

    <p v-if="error || localWarning || hint" :id="`${inputId}-msg`" class="adm-tag-field__msg" :class="{ 'is-error': Boolean(error || localWarning) }">
      {{ error || localWarning || hint }}
    </p>
  </div>
</template>

<script setup lang="ts">
import { ref, useId } from 'vue';
import { Plus, X } from 'lucide-vue-next';
import AdmButton from '@/admin/components/ui/AdmButton.vue';

const props = withDefaults(
  defineProps<{
    modelValue: string[];
    label?: string;
    placeholder?: string;
    hint?: string;
    error?: string | null;
    disabled?: boolean;
    readonly?: boolean;
    required?: boolean;
    minItems?: number;
    maxLength?: number;
  }>(),
  {
    label: 'Tags',
    placeholder: 'Add a tag and press Enter…',
    hint: '',
    error: null,
    disabled: false,
    readonly: false,
    required: false,
    minItems: 1,
    maxLength: 50,
  }
);

const emit = defineEmits<{
  (e: 'update:modelValue', value: string[]): void;
}>();

const inputId = useId();
const draftTag = ref('');
const localWarning = ref<string | null>(null);

function addTag() {
  if (props.disabled || props.readonly) return;
  localWarning.value = null;
  const candidate = draftTag.value.trim();
  if (!candidate) return;

  if (candidate.length > props.maxLength) {
    localWarning.value = `Tag must be ${props.maxLength} characters or fewer.`;
    return;
  }

  const duplicate = props.modelValue.some(
    (existing) => existing.trim().toLowerCase() === candidate.toLowerCase()
  );
  if (duplicate) {
    localWarning.value = `"${candidate}" is already in the tag list.`;
    return;
  }

  emit('update:modelValue', [...props.modelValue, candidate]);
  draftTag.value = '';
}

function removeTag(index: number) {
  if (props.disabled || props.readonly) return;
  if (props.minItems > 0 && props.modelValue.length <= props.minItems) return;
  localWarning.value = null;
  emit(
    'update:modelValue',
    props.modelValue.filter((_, idx) => idx !== index)
  );
}

function handleKeydown(event: KeyboardEvent) {
  if (event.key === ',') {
    event.preventDefault();
    addTag();
  } else {
    localWarning.value = null;
  }
}
</script>

<style scoped lang="scss">
.adm-tag-field {
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.adm-tag-field__head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
}

.adm-tag-field__label {
  font-size: 0.78rem;
  font-weight: 600;
  color: var(--adm-text-primary);
}

.adm-tag-field__req {
  color: var(--adm-danger-text);
  margin-left: 2px;
}

.adm-tag-field__count {
  font-size: 0.7rem;
  color: var(--adm-text-muted);
}

.adm-tag-field__chips {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  padding: 8px 10px;
  min-height: 42px;
  border-radius: 10px;
  border: 1px solid var(--adm-border-subtle);
  background: var(--adm-bg-surface);
}

.adm-tag-field.has-error .adm-tag-field__chips {
  border-color: var(--adm-danger-border);
}

.adm-tag-chip {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 4px 8px;
  border-radius: 999px;
  background: var(--adm-bg-elevated);
  border: 1px solid var(--adm-border-subtle);
  font-size: 0.76rem;
  color: var(--adm-text-primary);
}

.adm-tag-chip__remove {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 16px;
  height: 16px;
  border-radius: 50%;
  border: 0;
  background: transparent;
  color: var(--adm-text-muted);
  cursor: pointer;
  padding: 0;

  &:hover:not(:disabled) {
    color: var(--adm-danger-text);
    background: var(--adm-danger-bg);
  }

  &:disabled {
    opacity: 0.4;
    cursor: not-allowed;
  }
}

.adm-tag-field__empty {
  font-size: 0.78rem;
  color: var(--adm-text-muted);
}

.adm-tag-field__input-row {
  display: flex;
  align-items: center;
  gap: 8px;
}

.adm-tag-field__input {
  flex: 1;
  min-width: 0;
  height: 36px;
  padding: 0 10px;
  border-radius: 9px;
  border: 1px solid var(--adm-border-subtle);
  background: var(--adm-bg-surface);
  color: var(--adm-text-primary);
  font-size: 0.82rem;

  &:focus-visible {
    outline: 2px solid var(--adm-brand-ring);
    outline-offset: 1px;
  }

  &:disabled {
    opacity: 0.65;
    cursor: not-allowed;
  }
}

.adm-tag-field__msg {
  margin: 0;
  font-size: 0.75rem;
  color: var(--adm-text-muted);

  &.is-error {
    color: var(--adm-danger-text);
  }
}
</style>
