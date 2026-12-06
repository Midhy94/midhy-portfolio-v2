<template>
  <div class="adm-field">
    <div v-if="label" class="adm-field__head">
      <Label :for="fieldId" class="adm-field__label">
        {{ label }}
        <span v-if="required" class="adm-field__req" aria-hidden="true">*</span>
      </Label>
      <span v-if="counterText" class="adm-field__counter font-mono">{{ counterText }}</span>
    </div>

    <textarea
      :id="fieldId"
      :rows="rows"
      :value="modelValue"
      :placeholder="placeholder"
      :disabled="disabled"
      :required="required"
      :maxlength="maxlength"
      class="adm-field__textarea"
      :class="{ 'is-invalid': Boolean(error) }"
      :aria-invalid="Boolean(error) || undefined"
      :aria-describedby="describedById"
      @input="onInput"
    />

    <p v-if="error" :id="`${fieldId}-error`" class="adm-field__error" role="alert">
      {{ error }}
    </p>
    <p v-else-if="hint" :id="`${fieldId}-hint`" class="adm-field__hint">
      {{ hint }}
    </p>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue';
import { Label } from 'reka-ui';

const props = withDefaults(
  defineProps<{
    id?: string;
    modelValue: string;
    label?: string;
    rows?: number;
    placeholder?: string;
    hint?: string;
    error?: string | null;
    required?: boolean;
    disabled?: boolean;
    maxlength?: number;
  }>(),
  {
    id: undefined,
    label: undefined,
    rows: 4,
    placeholder: '',
    hint: undefined,
    error: null,
    required: false,
    disabled: false,
    maxlength: undefined,
  }
);

const emit = defineEmits<{
  (e: 'update:modelValue', value: string): void;
}>();

const fallbackId = `adm-textarea-${Math.random().toString(36).slice(2, 8)}`;
const fieldId = computed(() => props.id || fallbackId);
const describedById = computed(() => {
  if (props.error) return `${fieldId.value}-error`;
  if (props.hint) return `${fieldId.value}-hint`;
  return undefined;
});
const counterText = computed(() =>
  props.maxlength ? `${props.modelValue.length}/${props.maxlength}` : null
);

const onInput = (event: Event) => {
  emit('update:modelValue', (event.target as HTMLTextAreaElement).value);
};
</script>

<style scoped lang="scss">
.adm-field {
  display: flex;
  flex-direction: column;
  gap: 6px;
}

.adm-field__head {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: var(--adm-space-2);
}

.adm-field__label {
  font-size: 0.8125rem;
  font-weight: 500;
  color: var(--adm-text);
}

.adm-field__req {
  color: var(--adm-brand-text);
  margin-left: 2px;
}

.adm-field__counter {
  font-size: 0.6875rem;
  color: var(--adm-text-subtle);
}

.adm-field__textarea {
  width: 100%;
  padding: 8px 11px;
  border-radius: var(--adm-radius-md);
  border: 1px solid var(--adm-border-strong);
  background-color: var(--adm-surface);
  color: var(--adm-text);
  font-size: 0.875rem;
  line-height: 1.5;
  resize: vertical;
  transition: border-color 140ms ease;

  &::placeholder {
    color: var(--adm-text-subtle);
  }

  &.is-invalid {
    border-color: var(--adm-danger-text);
  }

  &:disabled {
    opacity: 0.6;
    cursor: not-allowed;
    background-color: var(--adm-surface-subtle);
  }
}

.adm-field__hint {
  margin: 0;
  font-size: 0.75rem;
  color: var(--adm-text-subtle);
}

.adm-field__error {
  margin: 0;
  font-size: 0.75rem;
  color: var(--adm-danger-text);
}

@media (max-width: 767px) {
  .adm-field__textarea {
    font-size: 1rem;
  }
}
</style>
