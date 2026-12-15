<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue';
import { z } from 'zod';
import { ChevronUp, ChevronDown } from 'lucide-vue-next';
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
import {
  newField,
  insertChapter,
  minimumOne,
  removeStudyField,
  moveItem,
  safeStudyImage,
} from '@/admin/utils/caseStudyEditor';
import type { PublishedMediaOption } from '@/admin/services/adminContentService';
import AdmButton from '../ui/AdmButton.vue';
import AdmInput from '../ui/AdmInput.vue';
import AdmTextarea from '../ui/AdmTextarea.vue';
import AdmSelect from '../ui/AdmSelect.vue';
import AdmSwitch from '../ui/AdmSwitch.vue';
import AdmMediaUrlField from './AdmMediaUrlField.vue';

const props = defineProps<{
  schema: z.ZodType;
  name: string;
  path: string;
  modelValue: any;
  parent: unknown;
  errors: Record<string, string>;
  media: PublishedMediaOption[];
}>();
const emit = defineEmits<{ 'update:modelValue': [value: any] }>();
const { confirm } = useConfirmDialog();
const optional = computed(() => props.schema instanceof z.ZodOptional);
const node = computed<z.ZodType>(() =>
  props.schema instanceof z.ZodOptional ? (props.schema.unwrap() as z.ZodType) : props.schema,
);
const fields = computed(() =>
  node.value instanceof z.ZodObject ? (node.value.shape as Record<string, z.ZodType>) : null,
);
const array = computed(() => node.value instanceof z.ZodArray);
const tuple = computed(() => node.value instanceof z.ZodTuple);
const choices = computed(() =>
  node.value instanceof z.ZodEnum
    ? node.value.options.map(String).map((value: string) => ({ value, label: value }))
    : null,
);
const multiline = computed(() => node.value instanceof z.ZodString && (node.value.maxLength ?? 0) > 120);
const error = computed(() => props.errors[props.path]);
const labels: Record<string, string> = {
  id: 'Chapter ID',
  navLabel: 'Navigation label',
  heroAlt: 'Hero alternative text',
  alt: 'Alternative text',
  src: 'Image URL',
  num: 'Number',
  statsHighlight: 'Statistics',
  insights: 'Research insights',
  decisions: 'Design decisions',
  turnCallout: 'Turn callout',
  comparison: 'Comparison',
  journey: 'User journey',
};
const label = computed(
  () =>
    labels[props.name] ?? props.name.replace(/([A-Z])/g, ' $1').replace(/^./, (c) => c.toUpperCase()),
);
const chapters = computed(() => props.path === 'chapters');
const itemName = computed(() =>
  tuple.value ? 'column' : props.name === 'statsHighlight' ? 'statistic' : props.name.replace(/s$/, ''),
);
const ids = ref<string[]>([]);
const root = ref<HTMLElement>();
// Parallel keys also distinguish identical paragraphs. They never enter the payload.
watch(
  () => props.modelValue,
  (value) => {
    if (Array.isArray(value)) ids.value = value.map(() => crypto.randomUUID());
  },
  { immediate: true },
);

function childSchema(i: number): z.ZodType {
  const schema = node.value;
  if (schema instanceof z.ZodTuple) return schema.def.items[i] as z.ZodType;
  if (schema instanceof z.ZodArray) return schema.element as z.ZodType;
  throw new Error('Expected an ordered field');
}
function setChild(key: string, value: unknown) {
  if (value === undefined) delete props.modelValue[key];
  else props.modelValue[key] = value;
}
async function add(after?: number) {
  const index = after === undefined ? ids.value.length : after + 1;
  if (chapters.value) insertChapter(props.modelValue, after);
  else props.modelValue.push(newField(childSchema(index), itemName.value));
  ids.value.splice(index, 0, crypto.randomUUID());
  await nextTick();
  const details = root.value?.querySelector<HTMLDetailsElement>('#item-' + ids.value[index]);
  if (details) {
    details.open = true;
    details.querySelector('summary')?.focus();
  }
}
async function move(i: number, delta: number) {
  const focused = document.activeElement as HTMLElement;
  moveItem(ids.value, i, i + delta);
  moveItem(props.modelValue, i, i + delta);
  await nextTick();
  if (focused.matches(':disabled'))
    root.value?.querySelector<HTMLElement>('#item-' + ids.value[i + delta] + ' summary')?.focus();
  else focused.focus();
}
let epoch = 0;
function invalidateRemoval() { epoch++; }
watch([() => props.parent, () => props.modelValue], invalidateRemoval, { flush: 'sync' });
onBeforeUnmount(invalidateRemoval);

async function remove(i?: number) {
  const trigger = document.activeElement as HTMLElement;
  invalidateRemoval();
  const position = await removeStudyField(
    () => ({ parent: props.parent, value: props.modelValue, keys: ids.value, epoch }),
    i,
    props.name,
    async () => {
      if (!chapters.value && i !== undefined) return true;
      const accepted = await confirm({
        title: i === undefined ? 'Remove ' + label.value + '?' : 'Remove chapter ' + props.modelValue[i].id + '?',
        description: 'This removes the field and all its nested content from the local draft.',
        tone: 'danger',
        confirmLabel: 'Remove',
        cancelLabel: 'Keep',
      });
      await nextTick();
      return accepted;
    },
    () => emit('update:modelValue', undefined),
  );
  await nextTick();
  if (position === undefined) {
    if (trigger?.isConnected) trigger.focus();
    return;
  }
  const selector = i === undefined || position < 0 ? ':scope > button' : '#item-' + ids.value[position] + ' summary';
  root.value?.querySelector<HTMLElement>(selector)?.focus();
}
</script>

<template>
  <div ref="root" class="study-field">
    <AdmButton
      v-if="modelValue === undefined"
      variant="secondary"
      size="sm"
      @click="emit('update:modelValue', newField(node, name))"
      >Add {{ label }}</AdmButton
    >
    <template v-else>
      <span v-if="error && (array || fields || tuple)" role="alert">{{ error }}</span>
      <template v-if="fields">
        <strong v-if="!path.match(/\.\d+$/)">{{ label }}</strong>
        <CaseStudyField
          v-for="(child, key) in fields"
          :key="key"
          :parent="modelValue"
          :schema="child"
          :name="String(key)"
          :path="path + '.' + String(key)"
          :model-value="modelValue[key]"
          :errors="errors"
          :media="media"
          @update:model-value="setChild(String(key), $event)"
        />
      </template>
      <template v-else-if="array || tuple">
        <strong>{{ label }}</strong>
        <details
          v-for="(item, i) in modelValue as any[]"
          :key="ids[i]"
          :id="'item-' + ids[i]"
          :open="!chapters"
          class="study-item"
        >
          <summary>
            {{ tuple ? ['Before', 'After'][i] : itemName + ' ' + (i + 1) }}
            {{ item?.navLabel || item?.stage || item?.label || item?.title || '' }}
            <span
              v-if="
                Object.keys(errors).some(
                  (k) => k.startsWith(path + '.' + i + '.') || k === path + '.' + i,
                )
              "
            >
              · Check fields</span
            >
          </summary>
          <div class="actions">
            <template v-if="array">
              <AdmButton
                v-for="delta in [-1, 1]"
                :key="delta"
                size="sm"
                variant="secondary"
                :disabled="i + delta < 0 || i + delta >= modelValue.length"
                :aria-label="'Move ' + itemName + ' ' + (i + 1) + (delta < 0 ? ' up' : ' down')"
                @click="move(i, delta)"
              >
                <component :is="delta < 0 ? ChevronUp : ChevronDown" :size="16" />
              </AdmButton>
              <AdmButton v-if="chapters" size="sm" variant="secondary" @click="add(i)"
                >Duplicate</AdmButton
              >
              <AdmButton
                size="sm"
                variant="ghost"
                :disabled="minimumOne.has(name) && modelValue.length === 1"
                @click="remove(i)"
                >Remove {{ itemName }}</AdmButton
              >
            </template>
          </div>
          <CaseStudyField
            v-model="modelValue[i]"
            :name="itemName"
            :parent="modelValue"
            :schema="childSchema(i)"
            :path="path + '.' + i"
            :errors="errors"
            :media="media"
          />
        </details>
        <AdmButton v-if="array" variant="secondary" size="sm" @click="add()"
          >Add {{ itemName }}</AdmButton
        >
      </template>
      <AdmMediaUrlField
        v-else-if="name === 'heroImage' || name === 'src'"
        :label="label"
        :media-options="media"
        :model-value="modelValue"
        :show-thumbnail="safeStudyImage(modelValue)"
        :error="error"
        @update:model-value="emit('update:modelValue', $event)"
      />
      <AdmSelect
        v-else-if="choices"
        :label="label"
        :model-value="modelValue"
        :options="choices"
        :error="error"
        @update:model-value="emit('update:modelValue', $event)"
      />
      <AdmSwitch
        v-else-if="name === 'accent'"
        :label="label"
        :model-value="modelValue"
        @update:model-value="emit('update:modelValue', $event)"
      />
      <label v-else-if="name === 'sentiment'"
        >Sentiment (−1 to 1)
        <input
          type="number"
          min="-1"
          max="1"
          step="any"
          :value="modelValue"
          @input="emit('update:modelValue', ($event.target as HTMLInputElement).valueAsNumber)"
        />
        <span role="alert">{{ error }}</span>
      </label>
      <component
        v-else
        :is="multiline ? AdmTextarea : AdmInput"
        :model-value="modelValue"
        :label="label"
        :error="error"
        :hint="name === 'id' ? 'Public anchor. Use lowercase letters, digits and hyphens.' : undefined"
        @update:model-value="emit('update:modelValue', $event)"
      />
      <AdmButton v-if="optional" size="sm" variant="ghost" @click="remove()"
        >Remove {{ label }}</AdmButton
      >
    </template>
  </div>
</template>

<style scoped lang="scss">
.study-field {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: 14px;
  min-width: 0;
}
.study-field > :deep(button) {
  justify-self: start;
}
.study-item {
  border-block-start: 1px solid var(--adm-border);
  min-width: 0;
}
summary {
  cursor: pointer;
  padding: 14px 0;
  font-weight: 600;
}
summary::first-letter {
  text-transform: uppercase;
}
.actions {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  margin-bottom: 12px;
}
input {
  display: block;
  padding: 10px;
  background: var(--adm-surface);
  color: inherit;
  border: 1px solid var(--adm-border);
  max-width: 100%;
}
span {
  color: var(--adm-text-secondary);
}
:deep(.adm-media-field__head),
:deep(.adm-media-field__row) {
  flex-wrap: wrap;
}
</style>
