import { computed, onScopeDispose, ref, shallowRef, watch, type Ref } from 'vue';
import { useRouter } from 'vue-router';
import { useAdminAuth } from '@/admin/composables/useAdminAuth';
import { useAdminToast } from '@/admin/composables/useAdminToast';
import { useConfirmDialog, type ConfirmMetaRow } from '@/admin/composables/useConfirmDialog';
import { useUnsavedChanges } from '@/admin/composables/useUnsavedChanges';
import { getAdminMutationGateState } from '@/admin/config/releaseGate';
import {
  archiveCmsRecord,
  classifyCmsError,
  computeRecordDiff,
  deleteCmsRecord,
  discardCmsDraft,
  fetchCmsRecordById,
  formatShortRecordId,
  getCmsRecordDisplayName,
  hasPublishableChanges,
  publishCmsRecord,
  saveCmsDraft,
  stableSerialize,
  unpublishCmsRecord,
  type CmsRecord,
  type CmsTableName,
  type CredentialKind,
  type DiffEntry,
  validateCmsPayload,
} from '@/admin/services/adminContentService';
import type { PersonalSectionKey } from '@/schemas/portfolioSchemas';

function cloneJsonPayload<T>(value: T): T {
  if (value === null || value === undefined || typeof value !== 'object') {
    return value;
  }
  return JSON.parse(JSON.stringify(value)) as T;
}

export type CmsEditorialState = 'clean' | 'unsaved' | 'saved_draft' | 'busy' | 'conflict';
export type CmsOperationKind =
  | 'save'
  | 'publish'
  | 'discard'
  | 'revert'
  | 'unpublish'
  | 'archive'
  | 'delete'
  | 'reconcile';

export interface CmsOperationContext<TData extends Record<string, unknown>> {
  opId: number;
  action: CmsOperationKind;
  table: CmsTableName;
  recordId: string;
  recordName: string;
  shortId: string;
  recordSnapshot: CmsRecord<TData>;
  startedGeneration: number;
  expectedVersion: number;
  expectedUpdatedAt: string | null;
  validatedDraft: TData;
  visible: boolean;
  sortOrder: number | null;
  kind: CredentialKind | null;
  slug: string | null;
  categoryId: string | null;
  coverMediaId: string | null;
  diffs: DiffEntry[];
}

export interface UseCmsEditorOptions<TData extends Record<string, unknown>> {
  table: CmsTableName;
  selectedRecord: Ref<CmsRecord<TData> | null>;
  onRecordUpdated: (updated: CmsRecord<TData>) => void;
  onRecordDeleted?: (deletedId: string) => void;
  writesLocked?: () => boolean;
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
  const localSlug = ref<string>('');
  const localCategoryId = ref<string | null>(null);
  const localCoverMediaId = ref<string | null>(null);

  const baselineSignature = ref('');
  const isSaving = shallowRef(false);
  const isPublishing = shallowRef(false);
  const isMutating = shallowRef(false);
  const activeOperation = shallowRef<CmsOperationContext<TData> | null>(null);
  const actionError = ref<string | null>(null);
  const hasConflict = shallowRef(false);
  const hasUncertainOutcome = shallowRef(false);
  const uncertainRecordId = ref<string | null>(null);
  const publishNote = ref('');
  const isUnmounted = shallowRef(false);

  let selectionGeneration = 0;
  let nextOpId = 0;

  onScopeDispose(() => {
    isUnmounted.value = true;
  });

  watch(
    () => options.selectedRecord.value?.id ?? null,
    () => {
      selectionGeneration += 1;
    }
  );

  const gateState = computed(() => getAdminMutationGateState());

  const computeSignature = (
    draft: unknown,
    visible: boolean,
    sortOrder: number,
    kind: CredentialKind | null,
    slug: string | null,
    categoryId: string | null = null,
    coverMediaId: string | null = null
  ) =>
    stableSerialize({
      draft,
      visible,
      sortOrder,
      kind,
      ...(slug !== null ? { slug } : {}),
      ...(options.table === 'projects' || options.table === 'archive_pins'
        ? { categoryId: categoryId ?? null }
        : {}),
      ...(options.table === 'projects'
        ? { coverMediaId: coverMediaId ?? null }
        : {}),
    });

  const syncFromRecord = (record: CmsRecord<TData> | null) => {
    actionError.value = null;
    hasConflict.value = false;
    hasUncertainOutcome.value = false;
    uncertainRecordId.value = null;
    publishNote.value = '';
    if (!record) {
      localDraft.value = {} as TData;
      localVisible.value = true;
      localSortOrder.value = 0;
      localKind.value = null;
      localSlug.value = '';
      localCategoryId.value = null;
      localCoverMediaId.value = null;
      baselineSignature.value = computeSignature({}, true, 0, null, null, null, null);
      return;
    }

    const cloned = cloneJsonPayload(record.draftData);
    const hasSlug = record.slug !== undefined && record.slug !== null;
    localDraft.value = cloned;
    localVisible.value = record.isVisible;
    localSortOrder.value = record.sortOrder ?? 0;
    localKind.value = record.kind ?? null;
    localSlug.value = record.slug ?? '';
    localCategoryId.value = record.categoryId ?? null;
    localCoverMediaId.value = record.coverMediaId ?? null;
    baselineSignature.value = computeSignature(
      cloned,
      record.isVisible,
      record.sortOrder ?? 0,
      record.kind ?? null,
      hasSlug ? (record.slug ?? '') : null,
      record.categoryId ?? null,
      record.coverMediaId ?? null
    );
  };

  const isDirty = computed(() => {
    const rec = options.selectedRecord.value;
    if (!rec) return false;
    const hasSlug = rec.slug !== undefined && rec.slug !== null;
    return (
      computeSignature(
        localDraft.value,
        localVisible.value,
        localSortOrder.value,
        localKind.value,
        hasSlug ? localSlug.value : null,
        localCategoryId.value,
        localCoverMediaId.value
      ) !== baselineSignature.value
    );
  });

  const isBusy = computed(
    () =>
      Boolean(activeOperation.value) ||
      isSaving.value ||
      isPublishing.value ||
      isMutating.value
  );

  useUnsavedChanges(isDirty, {
    isBusy,
    onBusyBlocked: () => {
      pushToast({
        title: 'Operation in progress',
        description: 'Wait for the active save or publication request to finish before leaving.',
        tone: 'warning',
      });
    },
  });

  const validation = computed(() => {
    const rec = options.selectedRecord.value;
    if (!rec) {
      return { valid: true, fieldErrors: {} as Record<string, string>, issueList: [] as string[] };
    }
    return validateCmsPayload(options.table, localDraft.value, {
      sectionKey: rec.sectionKey as PersonalSectionKey | null,
      kind: localKind.value ?? rec.kind,
      routeKey: rec.routeKey,
      ...(options.table === 'case_studies' ? { projectId: rec.projectId ?? null } : {}),
      ...(rec.slug !== undefined && rec.slug !== null ? { slug: localSlug.value } : {}),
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
        ...(rec.slug !== undefined ? { publishedSlug: rec.publishedSlug ?? null, draftSlug: localSlug.value } : {}),
        ...(options.table === 'projects'
          ? {
              publishedCategoryId: rec.publishedCategoryId ?? null,
              draftCategoryId: localCategoryId.value,
              publishedCoverMediaId: rec.publishedCoverMediaId ?? null,
              draftCoverMediaId: localCoverMediaId.value,
            }
          : {}),
      }
    );
  });

  const publishableSavedDraft = computed(() => {
    const rec = options.selectedRecord.value;
    if (!rec || isDirty.value) return false;
    return hasPublishableChanges(rec);
  });

  const canSaveDraft = computed(
    () =>
      !isBusy.value &&
      !hasConflict.value &&
      !hasUncertainOutcome.value &&
      !options.writesLocked?.() &&
      gateState.value.enabled &&
      Boolean(options.selectedRecord.value) &&
      isDirty.value &&
      validation.value.valid
  );

  const canPublish = computed(
    () =>
      !isBusy.value &&
      !hasConflict.value &&
      !hasUncertainOutcome.value &&
      !options.writesLocked?.() &&
      gateState.value.enabled &&
      Boolean(options.selectedRecord.value) &&
      !isDirty.value &&
      publishableSavedDraft.value &&
      validation.value.valid
  );

  const canDiscardDraft = computed(() => {
    const rec = options.selectedRecord.value;
    if (!rec) return false;
    return (
      !isBusy.value &&
      !hasConflict.value &&
      !hasUncertainOutcome.value &&
      !options.writesLocked?.() &&
      gateState.value.enabled &&
      !isDirty.value &&
      Boolean(rec.hasUnpublishedChanges && rec.publishedData !== null)
    );
  });

  const canRevertLocal = computed(
    () =>
      !isBusy.value &&
      Boolean(options.selectedRecord.value) &&
      isDirty.value
  );

  const editorialState = computed<CmsEditorialState>(() => {
    if (hasConflict.value || hasUncertainOutcome.value) return 'conflict';
    if (isBusy.value) return 'busy';
    if (isDirty.value) return 'unsaved';
    if (publishableSavedDraft.value) return 'saved_draft';
    return 'clean';
  });

  function isContextStillActive(ctx: CmsOperationContext<TData>): boolean {
    return (
      !isUnmounted.value &&
      options.selectedRecord.value?.id === ctx.recordId &&
      selectionGeneration === ctx.startedGeneration
    );
  }

  function captureOperationContext(
    action: CmsOperationKind,
    rec: CmsRecord<TData>
  ): CmsOperationContext<TData> {
    nextOpId += 1;
    const savedDiffs = computeRecordDiff(
      rec.publishedData as Record<string, unknown> | null,
      rec.draftData as Record<string, unknown>,
      {
        publishedVisible: rec.publishedIsVisible,
        draftVisible: rec.isVisible,
        publishedSortOrder: rec.publishedSortOrder,
        draftSortOrder: rec.sortOrder !== null ? rec.sortOrder : undefined,
        publishedKind: rec.publishedKind,
        draftKind: rec.kind,
        ...(rec.slug !== undefined ? { publishedSlug: rec.publishedSlug ?? null, draftSlug: rec.slug ?? null } : {}),
        ...(options.table === 'projects'
          ? {
              publishedCategoryId: rec.publishedCategoryId ?? null,
              draftCategoryId: rec.categoryId ?? null,
              publishedCoverMediaId: rec.publishedCoverMediaId ?? null,
              draftCoverMediaId: rec.coverMediaId ?? null,
            }
          : {}),
      }
    );

    return {
      opId: nextOpId,
      action,
      table: options.table,
      recordId: String(rec.id),
      recordName: getCmsRecordDisplayName(options.table, rec),
      shortId: formatShortRecordId(rec.id),
      recordSnapshot: cloneJsonPayload(rec),
      startedGeneration: selectionGeneration,
      expectedVersion: rec.version,
      expectedUpdatedAt: rec.updatedAt,
      validatedDraft: cloneJsonPayload(localDraft.value),
      visible: localVisible.value,
      sortOrder: rec.sortOrder !== null ? localSortOrder.value : null,
      kind: localKind.value,
      slug: rec.slug !== undefined && rec.slug !== null ? localSlug.value : null,
      categoryId: options.table === 'projects' || options.table === 'archive_pins' ? localCategoryId.value : null,
      coverMediaId: options.table === 'projects' ? localCoverMediaId.value : null,
      diffs: savedDiffs,
    };
  }

  function buildConfirmMeta(
    actionLabel: string,
    ctx: CmsOperationContext<TData>,
    extra: ConfirmMetaRow[] = []
  ): ConfirmMetaRow[] {
    return [
      { label: 'Action', value: actionLabel },
      { label: 'Record', value: ctx.recordName },
      { label: 'Entity type', value: ctx.table, mono: true },
      { label: 'Record ID', value: ctx.table === 'case_studies' ? ctx.recordId : ctx.shortId, title: ctx.recordId, mono: true },
      ...(ctx.table === 'case_studies' ? [
        { label: 'Parent project', value: String(ctx.recordSnapshot.projectId), mono: true },
        { label: 'Case study slug', value: String(ctx.recordSnapshot.slug) },
        { label: 'Expected version', value: String(ctx.expectedVersion) },
      ] : []),
      ...extra,
    ];
  }

  const handleFailure = (
    err: unknown,
    fallbackTitle: string,
    ctx: CmsOperationContext<TData>
  ) => {
    const cmsErr = classifyCmsError(err);

    if (!isUnmounted.value && isContextStillActive(ctx)) {
      actionError.value = cmsErr.message;
      if (cmsErr.category === 'conflict') {
        hasConflict.value = true;
      }
      if (cmsErr.category === 'network') {
        hasUncertainOutcome.value = true;
        uncertainRecordId.value = ctx.recordId;
        actionError.value =
          'Network response was interrupted before completion could be verified. Reload the exact record to inspect its saved state before retrying or publishing.';
      }
    }

    if (cmsErr.category === 'auth') {
      if (!isUnmounted.value) {
        pushToast({
          title: 'Session verification required',
          description: cmsErr.message,
          tone: 'danger',
        });
      }
      void router.replace('/admin/login');
      return;
    }

    if (!isUnmounted.value) {
      pushToast({
        title: fallbackTitle,
        description:
          cmsErr.category === 'network' && isContextStillActive(ctx)
            ? actionError.value || cmsErr.message
            : cmsErr.message,
        tone:
          cmsErr.category === 'release_gate' || cmsErr.category === 'conflict' || cmsErr.category === 'network'
            ? 'warning'
            : 'danger',
      });
    }
  };

  const ensureAuthenticatedAndUnlocked = (): CmsRecord<TData> | null => {
    if (isBusy.value || activeOperation.value !== null) {
      return null;
    }
    if (status.value !== 'authenticated_aal2') {
      void router.replace('/admin/login');
      return null;
    }
    const rec = options.selectedRecord.value;
    if (!rec) return null;
    if (options.writesLocked?.()) return null;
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

  function validateTargetAfterBoundary(ctx: CmsOperationContext<TData>): boolean {
    if (!isContextStillActive(ctx)) {
      return false;
    }
    const cur = options.selectedRecord.value;
    if (!cur || cur.id !== ctx.recordId) {
      return false;
    }
    return true;
  }

  function applyUpdatedRecord(ctx: CmsOperationContext<TData>, updated: CmsRecord<TData>) {
    if (updated.id !== ctx.recordId) {
      throw new Error(`Unexpected response UUID: expected ${ctx.recordId}, got ${updated.id}.`);
    }
    if (isUnmounted.value) return;

    options.onRecordUpdated(updated);
    if (isContextStillActive(ctx)) {
      syncFromRecord(updated);
    }
  }

  const saveDraft = async (): Promise<CmsRecord<TData> | null> => {
    const rec = ensureAuthenticatedAndUnlocked();
    if (!rec) return null;

    if (hasUncertainOutcome.value) {
      pushToast({
        title: 'Reconcile record first',
        description: 'Reload the record from Supabase before attempting another save.',
        tone: 'warning',
      });
      return null;
    }

    if (!isDirty.value) {
      return null;
    }

    if (!validation.value.valid) {
      actionError.value = validation.value.issueList[0] ?? 'Fix validation errors before saving.';
      pushToast({
        title: 'Validation check failed',
        description: actionError.value,
        tone: 'warning',
      });
      return null;
    }

    const ctx = captureOperationContext('save', rec);
    activeOperation.value = ctx;
    isSaving.value = true;
    actionError.value = null;
    hasConflict.value = false;

    try {
      const extra: Record<string, unknown> = {};
      if (ctx.table === 'credential_items' && ctx.kind) {
        extra.kind = ctx.kind;
      }
      if (ctx.slug !== null && (ctx.table === 'project_categories' || ctx.table === 'projects' || ctx.table === 'case_studies')) {
        extra.slug = ctx.slug.trim();
      }
      if (ctx.table === 'projects') {
        extra.category_id = ctx.categoryId ?? null;
        extra.cover_media_id = ctx.coverMediaId ?? null;
      }
      const updated = await saveCmsDraft(
        ctx.table,
        ctx.recordSnapshot,
        {
          draftData: ctx.validatedDraft,
          isVisible: ctx.visible,
          sortOrder: ctx.sortOrder,
          extra,
        }
      );
      applyUpdatedRecord(ctx, updated);
      if (!isUnmounted.value && isContextStillActive(ctx)) {
        pushToast({
          title: 'Draft saved',
          description: `${ctx.recordName} saved to draft (v${updated.version}). Live public site unchanged until published.`,
          tone: 'success',
        });
      }
      return updated;
    } catch (err) {
      handleFailure(err, 'Could not save draft', ctx);
      return null;
    } finally {
      isSaving.value = false;
      if (activeOperation.value?.opId === ctx.opId) {
        activeOperation.value = null;
      }
    }
  };

  const publishCurrent = async (noteOverride?: string): Promise<CmsRecord<TData> | null> => {
    const rec = ensureAuthenticatedAndUnlocked();
    if (!rec) return null;

    if (hasUncertainOutcome.value) {
      pushToast({
        title: 'Reconcile record first',
        description: 'Reload the record to verify remote state before publishing.',
        tone: 'warning',
      });
      return null;
    }

    if (isDirty.value) {
      actionError.value = 'Unsaved local edits must be saved to draft before publishing.';
      pushToast({
        title: 'Save draft before publishing',
        description: actionError.value,
        tone: 'warning',
      });
      return null;
    }

    if (!hasPublishableChanges(rec)) {
      actionError.value = 'No unpublished content or metadata changes to publish.';
      pushToast({
        title: 'Nothing to publish',
        description: actionError.value,
        tone: 'neutral',
      });
      return null;
    }

    if (!validation.value.valid) {
      actionError.value = validation.value.issueList[0] ?? 'Fix validation errors before publishing.';
      pushToast({
        title: 'Cannot publish invalid content',
        description: actionError.value,
        tone: 'warning',
      });
      return null;
    }

    const ctx = captureOperationContext('publish', rec);
    activeOperation.value = ctx;
    isPublishing.value = true;
    actionError.value = null;
    hasConflict.value = false;

    try {
      const nextVersionLabel =
        ctx.recordSnapshot.status === 'published'
          ? `v${ctx.expectedVersion} -> v${ctx.expectedVersion + 1}`
          : `Draft -> v${ctx.expectedVersion + 1}`;

      const approved = await confirm({
        title: `Publish ${ctx.recordName}?`,
        description:
          'This validates and promotes the saved draft to the live public portfolio view and records a new revision snapshot.',
        confirmLabel: 'Publish changes',
        cancelLabel: 'Keep as draft',
        tone: 'neutral',
        metaRows: buildConfirmMeta('Publish saved draft', ctx, [
          {
            label: 'Version',
            value:
              ctx.recordSnapshot.status === 'published'
                ? `Current v${ctx.expectedVersion} · Expected next ${nextVersionLabel}`
                : `Status ${ctx.recordSnapshot.status} · Target ${nextVersionLabel}`,
            mono: true,
          },
        ]),
        diffs: ctx.diffs,
        warningNote:
          'Publishing updates the hosted Supabase portfolio immediately and may affect the live website.',
      });

      if (!approved || !validateTargetAfterBoundary(ctx)) {
        return null;
      }

      const published = await publishCmsRecord(
        ctx.table,
        ctx.recordSnapshot,
        noteOverride ?? publishNote.value
      );
      applyUpdatedRecord(ctx, published);
      if (!isUnmounted.value && isContextStillActive(ctx)) {
        pushToast({
          title: 'Published to live portfolio',
          description: `${ctx.recordName} (v${published.version}) is now live.`,
          tone: 'success',
        });
      }
      return published;
    } catch (err) {
      const cmsErr = classifyCmsError(err);
      if (cmsErr.code === 'NO_OP_PUBLISH') {
        if (!isUnmounted.value && isContextStillActive(ctx)) {
          actionError.value = cmsErr.message;
          pushToast({
            title: 'Nothing to publish',
            description: cmsErr.message,
            tone: 'neutral',
          });
          if (!isDirty.value) {
            try {
              const latest = await fetchCmsRecordById<TData>(ctx.table, ctx.recordId);
              if (latest && !isUnmounted.value && isContextStillActive(ctx) && !isDirty.value) {
                applyUpdatedRecord(ctx, latest);
                actionError.value = cmsErr.message;
              }
            } catch {
              // Keep the explicit no-op notice if reconciliation fetch fails or is unavailable.
            }
          }
        }
        return null;
      }
      handleFailure(err, 'Publication failed', ctx);
      return null;
    } finally {
      isPublishing.value = false;
      if (activeOperation.value?.opId === ctx.opId) {
        activeOperation.value = null;
      }
    }
  };

  const revertLocalEdits = async (): Promise<boolean> => {
    if (isBusy.value || activeOperation.value !== null) return false;
    const rec = options.selectedRecord.value;
    if (!rec || !isDirty.value) return false;

    const ctx = captureOperationContext('revert', rec);
    activeOperation.value = ctx;
    isMutating.value = true;

    try {
      const approved = await confirm({
        title: `Revert unsaved edits for ${ctx.recordName}?`,
        description:
          'Discards unsaved in-browser edits and restores fields back to the last saved draft.',
        confirmLabel: 'Revert unsaved edits',
        cancelLabel: 'Keep editing',
        tone: 'danger',
        metaRows: buildConfirmMeta('Revert local edits', ctx),
      });

      if (!approved || !validateTargetAfterBoundary(ctx)) {
        return false;
      }

      syncFromRecord(rec);
      if (!isUnmounted.value) {
        pushToast({
          title: 'Local edits reverted',
          description: `Restored ${ctx.recordName} to the last saved draft.`,
          tone: 'neutral',
        });
      }
      return true;
    } finally {
      isMutating.value = false;
      if (activeOperation.value?.opId === ctx.opId) {
        activeOperation.value = null;
      }
    }
  };

  const discardChanges = async (): Promise<void> => {
    const rec = options.selectedRecord.value;
    if (!rec) return;

    if (!rec.hasUnpublishedChanges && isDirty.value) {
      await revertLocalEdits();
      return;
    }

    if (isDirty.value) {
      pushToast({
        title: 'Revert unsaved edits first',
        description: 'Revert or save your local edits before discarding the saved database draft.',
        tone: 'warning',
      });
      return;
    }

    const gated = ensureAuthenticatedAndUnlocked();
    if (!gated) return;

    if (hasUncertainOutcome.value) {
      pushToast({
        title: 'Reconcile record first',
        description: 'Reload the record from Supabase before discarding its draft.',
        tone: 'warning',
      });
      return;
    }

    if (!gated.hasUnpublishedChanges || gated.publishedData === null) {
      return;
    }

    const ctx = captureOperationContext('discard', gated);
    activeOperation.value = ctx;
    isMutating.value = true;
    actionError.value = null;
    hasConflict.value = false;

    try {
      const approved = await confirm({
        title: `Discard unpublished draft for ${ctx.recordName}?`,
        description:
          'Reverts the saved database draft back to the currently published snapshot without creating a publication revision.',
        confirmLabel: 'Discard unpublished draft',
        cancelLabel: 'Keep draft',
        tone: 'danger',
        metaRows: buildConfirmMeta('Discard saved draft', ctx, [
          { label: 'Published version', value: `v${ctx.expectedVersion} (unchanged)`, mono: true },
        ]),
        diffs: ctx.diffs,
        warningNote: 'Live public portfolio content remains unchanged.',
      });

      if (!approved || !validateTargetAfterBoundary(ctx)) {
        return;
      }

      const reverted = await discardCmsDraft(ctx.table, ctx.recordSnapshot);
      applyUpdatedRecord(ctx, reverted);
      if (!isUnmounted.value && isContextStillActive(ctx)) {
        pushToast({
          title: 'Unpublished draft discarded',
          description: `${ctx.recordName} draft reverted to live v${reverted.version}.`,
          tone: 'neutral',
        });
      }
    } catch (err) {
      handleFailure(err, 'Could not discard draft', ctx);
    } finally {
      isMutating.value = false;
      if (activeOperation.value?.opId === ctx.opId) {
        activeOperation.value = null;
      }
    }
  };

  const unpublishCurrent = async (): Promise<void> => {
    const rec = ensureAuthenticatedAndUnlocked();
    if (!rec) return;

    if (isDirty.value) {
      pushToast({
        title: 'Unsaved local edits present',
        description: 'Save or revert local edits before unpublishing.',
        tone: 'warning',
      });
      return;
    }

    const ctx = captureOperationContext('unpublish', rec);
    activeOperation.value = ctx;
    isMutating.value = true;
    actionError.value = null;

    try {
      const approved = await confirm({
        title: `Unpublish ${ctx.recordName}?`,
        description:
          'Removes this item from public views immediately while preserving its draft copy in Portfolio Studio.',
        confirmLabel: 'Unpublish record',
        cancelLabel: 'Keep published',
        tone: 'danger',
        metaRows: buildConfirmMeta('Unpublish live record', ctx, [
          { label: 'Current version', value: `v${ctx.expectedVersion}`, mono: true },
        ]),
        warningNote: 'Public visitors will no longer see this item until republished.',
      });
      if (!approved || !validateTargetAfterBoundary(ctx)) return;

      const updated = await unpublishCmsRecord(ctx.table, ctx.recordSnapshot);
      applyUpdatedRecord(ctx, updated);
      if (!isUnmounted.value && isContextStillActive(ctx)) {
        pushToast({ title: 'Unpublished cleanly', tone: 'neutral' });
      }
    } catch (err) {
      handleFailure(err, 'Could not unpublish item', ctx);
    } finally {
      isMutating.value = false;
      if (activeOperation.value?.opId === ctx.opId) {
        activeOperation.value = null;
      }
    }
  };

  const archiveCurrent = async (note = 'Archived via D.3 CMS editor'): Promise<void> => {
    const rec = ensureAuthenticatedAndUnlocked();
    if (!rec) return;

    if (isDirty.value) {
      pushToast({
        title: 'Unsaved local edits present',
        description: 'Save or revert local edits before archiving.',
        tone: 'warning',
      });
      return;
    }

    const ctx = captureOperationContext('archive', rec);
    activeOperation.value = ctx;
    isMutating.value = true;
    actionError.value = null;

    try {
      const approved = await confirm({
        title: `Archive ${ctx.recordName}?`,
        description:
          'Moves this item out of public views and sets its lifecycle status to archived while keeping draft data intact.',
        confirmLabel: 'Archive record',
        cancelLabel: 'Cancel',
        tone: 'danger',
        metaRows: buildConfirmMeta('Archive record', ctx, [
          { label: 'Current version', value: `v${ctx.expectedVersion}`, mono: true },
        ]),
      });
      if (!approved || !validateTargetAfterBoundary(ctx)) return;

      const updated = await archiveCmsRecord(ctx.table, ctx.recordSnapshot, note);
      applyUpdatedRecord(ctx, updated);
      if (!isUnmounted.value && isContextStillActive(ctx)) {
        pushToast({ title: 'Record archived', tone: 'neutral' });
      }
    } catch (err) {
      handleFailure(err, 'Could not archive record', ctx);
    } finally {
      isMutating.value = false;
      if (activeOperation.value?.opId === ctx.opId) {
        activeOperation.value = null;
      }
    }
  };

  const deleteCurrent = async (): Promise<void> => {
    const rec = ensureAuthenticatedAndUnlocked();
    if (!rec) return;

    const ctx = captureOperationContext('delete', rec);
    activeOperation.value = ctx;
    isMutating.value = true;
    actionError.value = null;

    try {
      const approved = await confirm({
        title: `Permanently delete ${ctx.recordName}?`,
        description:
          'Only unpublished or archived non-core records can be permanently deleted. This action cannot be undone.',
        confirmLabel: 'Delete permanently',
        cancelLabel: 'Cancel',
        tone: 'danger',
        metaRows: buildConfirmMeta('Permanent delete', ctx, [
          { label: 'Current status', value: `${ctx.recordSnapshot.status} · v${ctx.expectedVersion}`, mono: true },
        ]),
        warningNote: 'Permanent deletion cannot be reversed from the editor.',
      });
      if (!approved || !validateTargetAfterBoundary(ctx)) return;

      await deleteCmsRecord(ctx.table, ctx.recordSnapshot);
      if (!isUnmounted.value) {
        options.onRecordDeleted?.(ctx.recordId);
        pushToast({ title: 'Item deleted', tone: 'neutral' });
      }
    } catch (err) {
      handleFailure(err, 'Could not delete item', ctx);
    } finally {
      isMutating.value = false;
      if (activeOperation.value?.opId === ctx.opId) {
        activeOperation.value = null;
      }
    }
  };

  const reconcileRecord = async (): Promise<void> => {
    if (isBusy.value || activeOperation.value !== null) return;
    const targetId = uncertainRecordId.value ?? options.selectedRecord.value?.id ?? null;
    if (!targetId) {
      await reloadOnConflict();
      return;
    }

    const ctxRec = options.selectedRecord.value;
    const dummyCtx: CmsOperationContext<TData> = {
      opId: ++nextOpId,
      action: 'reconcile',
      table: options.table,
      recordId: String(targetId),
      recordName: getCmsRecordDisplayName(options.table, ctxRec),
      shortId: formatShortRecordId(targetId),
      recordSnapshot: ctxRec ? cloneJsonPayload(ctxRec) : ({} as CmsRecord<TData>),
      startedGeneration: selectionGeneration,
      expectedVersion: ctxRec?.version ?? 1,
      expectedUpdatedAt: ctxRec?.updatedAt ?? null,
      validatedDraft: cloneJsonPayload(localDraft.value),
      visible: localVisible.value,
      sortOrder: localSortOrder.value,
      kind: localKind.value,
      slug: localSlug.value,
      categoryId: localCategoryId.value,
      coverMediaId: localCoverMediaId.value,
      diffs: [],
    };

    activeOperation.value = dummyCtx;
    isMutating.value = true;

    try {
      const fresh = await fetchCmsRecordById<TData>(options.table, targetId);
      if (!isUnmounted.value) {
        options.onRecordUpdated(fresh);
        if (options.selectedRecord.value?.id === fresh.id) {
          syncFromRecord(fresh);
        }
        hasConflict.value = false;
        hasUncertainOutcome.value = false;
        uncertainRecordId.value = null;
        actionError.value = null;
        pushToast({
          title: 'Record reloaded',
          description: `${getCmsRecordDisplayName(options.table, fresh)} synchronized at v${fresh.version}.`,
          tone: 'success',
        });
      }
    } catch (err) {
      handleFailure(err, 'Could not reload record', dummyCtx);
    } finally {
      isMutating.value = false;
      if (activeOperation.value?.opId === dummyCtx.opId) {
        activeOperation.value = null;
      }
    }
  };

  const reloadOnConflict = async () => {
    if (hasUncertainOutcome.value && uncertainRecordId.value) {
      await reconcileRecord();
      return;
    }
    hasConflict.value = false;
    hasUncertainOutcome.value = false;
    uncertainRecordId.value = null;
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
    localSlug,
    localCategoryId,
    localCoverMediaId,
    isDirty,
    isSaving,
    isPublishing,
    isMutating,
    isBusy,
    activeOperation,
    editorialState,
    canSaveDraft,
    canPublish,
    canDiscardDraft,
    canRevertLocal,
    publishableSavedDraft,
    actionError,
    hasConflict,
    hasUncertainOutcome,
    publishNote,
    gateState,
    validation,
    diffEntries,
    syncFromRecord,
    saveDraft,
    publishCurrent,
    revertLocalEdits,
    discardChanges,
    unpublishCurrent,
    archiveCurrent,
    deleteCurrent,
    reconcileRecord,
    reloadOnConflict,
  };
}
