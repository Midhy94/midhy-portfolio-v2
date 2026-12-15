import { computed, ref, watch, type Ref } from 'vue';
import { useRoute, useRouter, type LocationQuery } from 'vue-router';
import { useAdminToast } from '@/admin/composables/useAdminToast';
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
import { formatShortRecordId, type CmsRecord } from '@/admin/services/adminContentService';

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

export function isValidUuid(value: unknown): value is string {
  return typeof value === 'string' && UUID_REGEX.test(value.trim());
}

function readSingleQueryParam(query: LocationQuery | Record<string, unknown>, key: string): string | null {
  const raw = query[key];
  if (Array.isArray(raw)) {
    const first = raw[0];
    return typeof first === 'string' && first.trim() ? first.trim() : null;
  }
  return typeof raw === 'string' && raw.trim() ? raw.trim() : null;
}

export interface UseAdminRecordSelectionOptions<TData = Record<string, unknown>> {
  records: Ref<CmsRecord<TData>[]>;
  isDirty: () => boolean;
  isBusy: () => boolean;
  queryParam?: string;
  itemNoun?: string;
  strictRecordParam?: boolean;
}

/**
 * Coordinates validated URL query-param selection (`?record=<uuid>`), browser
 * refresh/back/forward preservation, busy-state switching locks, and invalid-ID safety
 * across multi-record D.3 CMS editors.
 */
export function useAdminRecordSelection<TData = Record<string, unknown>>(
  options: UseAdminRecordSelectionOptions<TData>
) {
  const route = useRoute();
  const router = useRouter();
  const { pushToast } = useAdminToast();
  const { confirm } = useConfirmDialog();

  const queryParam = options.queryParam ?? 'record';
  const itemNoun = options.itemNoun ?? 'record';

  function requestedRecord() {
    const raw = route.query[queryParam];
    if (options.strictRecordParam && raw !== undefined && (typeof raw !== 'string' || !raw.trim())) {
      return 'empty or repeated record parameter';
    }
    return readSingleQueryParam(route.query, queryParam);
  }

  const selectedId = ref<string | null>(null);
  const requestedMissingId = ref<string | null>(null);
  const isInitialAutoSelection = ref(false);
  const isSyncingRoute = ref(false);

  const selectedRecord = computed(
    () => options.records.value.find((r) => r.id === selectedId.value) ?? null
  );

  async function replaceQueryRecord(nextId: string | null) {
    const current = requestedRecord();
    if (current === nextId) return;

    const nextQuery: Record<string, unknown> = { ...route.query };
    if (nextId) {
      nextQuery[queryParam] = nextId;
    } else {
      delete nextQuery[queryParam];
    }

    isSyncingRoute.value = true;
    try {
      await router.replace({ query: nextQuery as LocationQuery });
    } finally {
      isSyncingRoute.value = false;
    }
  }

  /**
   * Resolves selection after loading/reloading records.
   * - Valid requested `?record=<uuid>` selects that exact record.
   * - Invalid or missing `?record=<...>` refuses silent fallback to another record
   *   and exposes `requestedMissingId` so the UI renders an explicit error notice.
   * - Absence of `?record` selects the first available record and marks `isInitialAutoSelection`.
   */
  async function syncSelectionWithRecords(fetched: CmsRecord<TData>[]): Promise<void> {
    const requested = requestedRecord();

    if (requested) {
      if (!isValidUuid(requested) || !fetched.some((r) => r.id === requested)) {
        selectedId.value = null;
        requestedMissingId.value = requested;
        isInitialAutoSelection.value = false;
        return;
      }
      requestedMissingId.value = null;
      isInitialAutoSelection.value = false;
      selectedId.value = requested;
      return;
    }

    requestedMissingId.value = null;
    if (selectedId.value && fetched.some((r) => r.id === selectedId.value)) {
      isInitialAutoSelection.value = false;
      await replaceQueryRecord(selectedId.value);
      return;
    }

    const firstId = fetched[0]?.id ?? null;
    selectedId.value = firstId;
    isInitialAutoSelection.value = Boolean(firstId);
    if (firstId) {
      await replaceQueryRecord(firstId);
    }
  }

  async function confirmDiscardLocalIfDirty(targetLabel: string): Promise<boolean> {
    if (!options.isDirty()) return true;
    return await confirm({
      title: 'Revert unsaved edits and switch?',
      description: `You have unsaved local edits on the current ${itemNoun}. Switching to ${targetLabel} will revert those unsaved edits.`,
      confirmLabel: 'Revert unsaved edits',
      cancelLabel: 'Keep editing',
      tone: 'danger',
    });
  }

  async function selectRecord(nextId: string): Promise<boolean> {
    if (options.isBusy()) {
      pushToast({
        title: 'Operation in progress',
        description: `Wait for the current action to finish before switching ${itemNoun}s.`,
        tone: 'warning',
      });
      return false;
    }

    if (nextId === selectedId.value && !requestedMissingId.value) {
      return true;
    }

    if (!isValidUuid(nextId) || !options.records.value.some((r) => r.id === nextId)) {
      pushToast({
        title: `Requested ${itemNoun} unavailable`,
        description: `Record ${formatShortRecordId(nextId)} was not found in the loaded inventory.`,
        tone: 'danger',
      });
      return false;
    }

    const allowed = await confirmDiscardLocalIfDirty(`the selected ${itemNoun}`);
    if (!allowed) return false;

    requestedMissingId.value = null;
    isInitialAutoSelection.value = false;
    selectedId.value = nextId;
    await replaceQueryRecord(nextId);
    return true;
  }

  async function clearMissingSelection(): Promise<void> {
    if (options.isBusy()) return;
    requestedMissingId.value = null;
    const firstId = options.records.value[0]?.id ?? null;
    selectedId.value = firstId;
    isInitialAutoSelection.value = Boolean(firstId);
    await replaceQueryRecord(firstId);
  }

  async function selectCreatedRecord(createdId: string): Promise<void> {
    requestedMissingId.value = null;
    isInitialAutoSelection.value = false;
    selectedId.value = createdId;
    await replaceQueryRecord(createdId);
  }

  async function handleRecordDeleted(deletedId: string): Promise<void> {
    const remaining = options.records.value.filter((r) => r.id !== deletedId);
    const nextId = remaining[0]?.id ?? null;
    if (selectedId.value === deletedId || requestedMissingId.value === deletedId) {
      requestedMissingId.value = null;
      selectedId.value = nextId;
      isInitialAutoSelection.value = Boolean(nextId);
      await replaceQueryRecord(nextId);
    }
  }

  // Keep browser Back/Forward history in sync safely
  watch(
    () => requestedRecord(),
    async (nextParam) => {
      if (isSyncingRoute.value) return;
      if (options.records.value.length === 0) return;

      if (options.isBusy()) {
        pushToast({
          title: 'Operation in progress',
          description: 'Navigation restored to the active record until the pending request completes.',
          tone: 'warning',
        });
        await replaceQueryRecord(selectedId.value);
        return;
      }

      if (!nextParam) {
        const firstId = options.records.value[0]?.id ?? null;
        if (firstId && selectedId.value !== firstId) {
          const allowed = await confirmDiscardLocalIfDirty(`the default ${itemNoun}`);
          if (!allowed) {
            await replaceQueryRecord(selectedId.value);
            return;
          }
          requestedMissingId.value = null;
          selectedId.value = firstId;
          isInitialAutoSelection.value = true;
        }
        return;
      }

      if (nextParam === selectedId.value && !requestedMissingId.value) return;

      if (!isValidUuid(nextParam) || !options.records.value.some((r) => r.id === nextParam)) {
        const allowed = await confirmDiscardLocalIfDirty('the requested URL');
        if (!allowed) {
          await replaceQueryRecord(selectedId.value);
          return;
        }
        selectedId.value = null;
        requestedMissingId.value = nextParam;
        isInitialAutoSelection.value = false;
        return;
      }

      const allowed = await confirmDiscardLocalIfDirty(`the requested ${itemNoun}`);
      if (!allowed) {
        await replaceQueryRecord(selectedId.value);
        return;
      }

      requestedMissingId.value = null;
      isInitialAutoSelection.value = false;
      selectedId.value = nextParam;
    }
  );

  return {
    selectedId,
    selectedRecord,
    requestedMissingId,
    isInitialAutoSelection,
    syncSelectionWithRecords,
    selectRecord,
    clearMissingSelection,
    selectCreatedRecord,
    handleRecordDeleted,
    replaceQueryRecord,
  };
}
