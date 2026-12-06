import { computed, ref, shallowRef, type Ref } from 'vue';
import { useRouter } from 'vue-router';
import { useAdminAuth } from '@/admin/composables/useAdminAuth';
import { useAdminToast } from '@/admin/composables/useAdminToast';
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
import { useUnsavedChanges } from '@/admin/composables/useUnsavedChanges';
import { getAdminMutationGateState } from '@/admin/config/releaseGate';
import {
  archiveCmsRecord,
  classifyCmsError,
  computeRecordDiff,
  deleteCmsRecord,
  discardCmsDraft,
  publishCmsRecord,
  saveCmsDraft,
  unpublishCmsRecord,
  validateCmsPayload,
  type CmsRecord,
  type CredentialKind,
  type D3ContentTable,
} from '@/admin/services/adminContentService';
import type { PersonalSectionKey } from '@/schemas/portfolioSchemas';

function cloneJsonPayload<T>(value: T): T {
  if (value === null || value === undefined || typeof value !== 'object') {
    return value;
  }
  return JSON.parse(JSON.stringify(value)) as T;
}

function stableSerialize(val: unknown): string {
  if (Array.isArray(val)) {
    return `[${val.map((item) => stableSerialize(item)).join(',')}]`;
  }
  if (val !== null && typeof val === 'object') {
    const entries = Object.entries(val as Record<string, unknown>)
      .filter(([, v]) => v !== undefined)
      .sort(([a], [b]) => a.localeCompare(b));
    return `{${entries.map(([k, v]) => `${JSON.stringify(k)}:${stableSerialize(v)}`).join(',')}}`;
  }
  return JSON.stringify(val);
}

export interface UseCmsEditorOptions<TData extends Record<string, unknown>> {
  table: D3ContentTable;
  selectedRecord: Ref<CmsRecord<TData> | null>;
  onRecordUpdated: (updated: CmsRecord<TData>) => void;
  onRecordDeleted?: (deletedId: string) => void;
  onReloadRequested?: () => Promise<void>;
}

export function useCmsRecordController<TData extends Record<string, unknown>>(
  options: UseCmsEditorOptions<TData>
) {
  const router = useRouter();
  const { status } = useAdminAuth();
  const { pushToast } = useAdminToast();
  const { confirm } = useConfirmDialog();

  const localDraft = ref<TData>({} as TData) as Ref<TData>;
  const localVisible = ref(true);
  const localSortOrder = ref<number>(0);
  const localKind = ref<CredentialKind | null>(null);

  const baselineSignature = ref('');
  const isSaving = shallowRef(false);
  const isPublishing = shallowRef(false);
  const isMutating = shallowRef(false);
  const actionError = ref<string | null>(null);
  const hasConflict = shallowRef(false);
  const publishNote = ref('');

  const gateState = computed(() => getAdminMutationGateState());

  const computeSignature = (
    draft: unknown,
    visible: boolean,
    sortOrder: number,
    kind: CredentialKind | null
  ) => stableSerialize({ draft, visible, sortOrder, kind });

  const syncFromRecord = (record: CmsRecord<TData> | null) => {
    actionError.value = null;
    hasConflict.value = false;
    publishNote.value = '';
    if (!record) {
      localDraft.value = {} as TData;
      localVisible.value = true;
      localSortOrder.value = 0;
      localKind.value = null;
      baselineSignature.value = computeSignature({}, true, 0, null);
      return;
    }

    const cloned = cloneJsonPayload(record.draftData);
    localDraft.value = cloned;
    localVisible.value = record.isVisible;
    localSortOrder.value = record.sortOrder ?? 0;
    localKind.value = record.kind ?? null;
    baselineSignature.value = computeSignature(
      cloned,
      record.isVisible,
      record.sortOrder ?? 0,
      record.kind ?? null
    );
  };

  const isDirty = computed(() => {
    if (!options.selectedRecord.value) return false;
    return (
      computeSignature(
        localDraft.value,
        localVisible.value,
        localSortOrder.value,
        localKind.value
      ) !== baselineSignature.value
    );
  });

  useUnsavedChanges(isDirty);

  const validation = computed(() => {
    const rec = options.selectedRecord.value;
    if (!rec) {
      return { valid: true, fieldErrors: {} as Record<string, string>, issueList: [] as string[] };
    }
    return validateCmsPayload(options.table, localDraft.value, {
      sectionKey: rec.sectionKey as PersonalSectionKey | null,
      kind: localKind.value ?? rec.kind,
      routeKey: rec.routeKey,
    });
  });

  const diffEntries = computed(() => {
    const rec = options.selectedRecord.value;
    if (!rec) return [];
    return computeRecordDiff(
      rec.publishedData as Record<string, unknown> | null,
      localDraft.value as Record<string, unknown>,
      {
        publishedVisible: rec.publishedIsVisible,
        draftVisible: localVisible.value,
        publishedSortOrder: rec.publishedSortOrder,
        draftSortOrder: rec.sortOrder !== null ? localSortOrder.value : undefined,
        publishedKind: rec.publishedKind,
        draftKind: localKind.value,
      }
    );
  });

  const handleFailure = (err: unknown, fallbackTitle: string) => {
    const cmsErr = classifyCmsError(err);
    actionError.value = cmsErr.message;

    if (cmsErr.category === 'conflict') {
      hasConflict.value = true;
    }
    if (cmsErr.category === 'auth') {
      pushToast({
        title: 'Session verification required',
        description: cmsErr.message,
        tone: 'danger',
      });
      void router.replace('/admin/login');
      return;
    }

    pushToast({
      title: fallbackTitle,
      description: cmsErr.message,
      tone: cmsErr.category === 'release_gate' || cmsErr.category === 'conflict' ? 'warning' : 'danger',
    });
  };

  const ensureAuthenticatedAndUnlocked = (): CmsRecord<TData> | null => {
    if (status.value !== 'authenticated_aal2') {
      void router.replace('/admin/login');
      return null;
    }
    const rec = options.selectedRecord.value;
    if (!rec) return null;
    if (!gateState.value.enabled) {
      pushToast({
        title: gateState.value.bannerTitle,
        description: gateState.value.bannerMessage,
        tone: 'warning',
      });
      return null;
    }
    return rec;
  };

  const saveDraft = async (): Promise<CmsRecord<TData> | null> => {
    const rec = ensureAuthenticatedAndUnlocked();
    if (!rec) return null;

    if (!validation.value.valid) {
      actionError.value = validation.value.issueList[0] ?? 'Fix validation errors before saving.';
      pushToast({
        title: 'Validation check failed',
        description: actionError.value,
        tone: 'warning',
      });
      return null;
    }

    isSaving.value = true;
    actionError.value = null;
    hasConflict.value = false;
    try {
      const extra: Record<string, unknown> = {};
      if (options.table === 'credential_items' && localKind.value) {
        extra.kind = localKind.value;
      }
      const updated = await saveCmsDraft(
        options.table,
        rec,
        {
          draftData: localDraft.value,
          isVisible: localVisible.value,
          sortOrder: rec.sortOrder !== null ? localSortOrder.value : null,
          extra,
        }
      );
      options.onRecordUpdated(updated);
      syncFromRecord(updated);
      pushToast({
        title: 'Draft saved',
        description: `Draft updated cleanly (v${updated.version}). Public site unchanged until published.`,
        tone: 'success',
      });
      return updated;
    } catch (err) {
      handleFailure(err, 'Could not save draft');
      return null;
    } finally {
      isSaving.value = false;
    }
  };

  const publishCurrent = async (noteOverride?: string): Promise<CmsRecord<TData> | null> => {
    const rec = ensureAuthenticatedAndUnlocked();
    if (!rec) return null;

    if (!validation.value.valid) {
      actionError.value = validation.value.issueList[0] ?? 'Fix validation errors before publishing.';
      pushToast({
        title: 'Cannot publish invalid content',
        description: actionError.value,
        tone: 'warning',
      });
      return null;
    }

    const approved = await confirm({
      title: 'Publish changes live?',
      description: isDirty.value
        ? 'Your unsaved local edits will be saved to draft first, validated on the server, and published to the public portfolio.'
        : 'This will validate and promote the current draft to the public portfolio view and record a snapshot revision.',
      confirmLabel: 'Publish live',
      cancelLabel: 'Cancel',
    });
    if (!approved) return null;

    isPublishing.value = true;
    actionError.value = null;
    hasConflict.value = false;
    try {
      let target = rec;
      if (isDirty.value) {
        const saved = await saveDraft();
        if (!saved) return null;
        target = saved;
      }

      const published = await publishCmsRecord(
        options.table,
        target,
        noteOverride ?? publishNote.value
      );
      options.onRecordUpdated(published);
      syncFromRecord(published);
      pushToast({
        title: 'Published to live portfolio',
        description: `Revision v${published.version} is now live.`,
        tone: 'success',
      });
      return published;
    } catch (err) {
      handleFailure(err, 'Publication failed');
      return null;
    } finally {
      isPublishing.value = false;
    }
  };

  const discardChanges = async (): Promise<void> => {
    const rec = options.selectedRecord.value;
    if (!rec) return;

    if (!rec.hasUnpublishedChanges && isDirty.value) {
      syncFromRecord(rec);
      pushToast({ title: 'Local edits reverted', tone: 'neutral' });
      return;
    }

    const gated = ensureAuthenticatedAndUnlocked();
    if (!gated) return;

    const approved = await confirm({
      title: 'Discard unpublished draft?',
      description:
        'Reverts the draft back to the currently published payload and clears local unsaved changes.',
      confirmLabel: 'Discard draft',
      cancelLabel: 'Keep editing',
      danger: true,
    });
    if (!approved) return;

    isMutating.value = true;
    actionError.value = null;
    hasConflict.value = false;
    try {
      const reverted = await discardCmsDraft(options.table, rec);
      options.onRecordUpdated(reverted);
      syncFromRecord(reverted);
      pushToast({ title: 'Draft discarded cleanly', tone: 'neutral' });
    } catch (err) {
      handleFailure(err, 'Could not discard draft');
    } finally {
      isMutating.value = false;
    }
  };

  const unpublishCurrent = async (): Promise<void> => {
    const rec = ensureAuthenticatedAndUnlocked();
    if (!rec) return;

    const approved = await confirm({
      title: 'Unpublish from live site?',
      description:
        'Hides this item from public views immediately while keeping its draft copy intact in the CMS.',
      confirmLabel: 'Unpublish',
      cancelLabel: 'Cancel',
      danger: true,
    });
    if (!approved) return;

    isMutating.value = true;
    actionError.value = null;
    try {
      const updated = await unpublishCmsRecord(options.table, rec);
      options.onRecordUpdated(updated);
      syncFromRecord(updated);
      pushToast({ title: 'Unpublished cleanly', tone: 'neutral' });
    } catch (err) {
      handleFailure(err, 'Could not unpublish item');
    } finally {
      isMutating.value = false;
    }
  };

  const archiveCurrent = async (note = 'Archived via D.3 CMS editor'): Promise<void> => {
    const rec = ensureAuthenticatedAndUnlocked();
    if (!rec) return;

    const approved = await confirm({
      title: 'Archive record?',
      description:
        'Moves this item out of public views and sets status to archived. Draft data stays preserved.',
      confirmLabel: 'Archive',
      cancelLabel: 'Cancel',
      danger: true,
    });
    if (!approved) return;

    isMutating.value = true;
    actionError.value = null;
    try {
      const updated = await archiveCmsRecord(options.table, rec, note);
      options.onRecordUpdated(updated);
      syncFromRecord(updated);
      pushToast({ title: 'Record archived', tone: 'neutral' });
    } catch (err) {
      handleFailure(err, 'Could not archive record');
    } finally {
      isMutating.value = false;
    }
  };

  const deleteCurrent = async (): Promise<void> => {
    const rec = ensureAuthenticatedAndUnlocked();
    if (!rec) return;

    const approved = await confirm({
      title: 'Permanently delete archived/draft item?',
      description:
        'Only unpublished or archived non-core records can be permanently removed. This cannot be undone.',
      confirmLabel: 'Delete permanently',
      cancelLabel: 'Cancel',
      danger: true,
    });
    if (!approved) return;

    isMutating.value = true;
    actionError.value = null;
    try {
      await deleteCmsRecord(options.table, rec);
      options.onRecordDeleted?.(rec.id);
      pushToast({ title: 'Item deleted', tone: 'neutral' });
    } catch (err) {
      handleFailure(err, 'Could not delete item');
    } finally {
      isMutating.value = false;
    }
  };

  const reloadOnConflict = async () => {
    hasConflict.value = false;
    actionError.value = null;
    if (options.onReloadRequested) {
      await options.onReloadRequested();
    }
  };

  return {
    localDraft,
    localVisible,
    localSortOrder,
    localKind,
    isDirty,
    isSaving,
    isPublishing,
    isMutating,
    isBusy: computed(() => isSaving.value || isPublishing.value || isMutating.value),
    actionError,
    hasConflict,
    publishNote,
    gateState,
    validation,
    diffEntries,
    syncFromRecord,
    saveDraft,
    publishCurrent,
    discardChanges,
    unpublishCurrent,
    archiveCurrent,
    deleteCurrent,
    reloadOnConflict,
  };
}
