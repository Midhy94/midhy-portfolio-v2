import { onUnmounted, ref, watch, type Ref } from 'vue';
import { onBeforeRouteLeave } from 'vue-router';
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';

export interface UnsavedChangesOptions {
  title?: string;
  description?: string;
  confirmLabel?: string;
  cancelLabel?: string;
}

/**
 * Computes a deterministic JSON snapshot digest to track form dirty state
 * across structured CMS drafts in Phase D.2+.
 */
export function computeDraftDigest(payload: unknown): string {
  try {
    return JSON.stringify(payload) ?? '';
  } catch {
    return String(payload);
  }
}

export function createUnsavedBeforeUnloadHandler(isDirtyRef: Ref<boolean>) {
  return (event: BeforeUnloadEvent): string | undefined => {
    if (!isDirtyRef.value) return undefined;
    event.preventDefault();
    event.returnValue = '';
    return '';
  };
}

/**
 * Registers tab-close `beforeunload` + Vue Router leave protection whenever `isDirty` is true.
 */
export function useUnsavedChanges(
  isDirty: Ref<boolean>,
  options: UnsavedChangesOptions = {}
) {
  const isLeavingConfirmed = ref(false);
  const { confirm } = useConfirmDialog();
  const handleBeforeUnload = createUnsavedBeforeUnloadHandler(isDirty);

  const syncUnloadListener = (dirty: boolean) => {
    if (typeof window === 'undefined') return;
    if (dirty) {
      window.addEventListener('beforeunload', handleBeforeUnload);
    } else {
      window.removeEventListener('beforeunload', handleBeforeUnload);
    }
  };

  watch(isDirty, (dirty) => syncUnloadListener(dirty), { immediate: true });

  onUnmounted(() => {
    if (typeof window !== 'undefined') {
      window.removeEventListener('beforeunload', handleBeforeUnload);
    }
  });

  onBeforeRouteLeave(async () => {
    if (!isDirty.value || isLeavingConfirmed.value) {
      return true;
    }

    const accepted = await confirm({
      title: options.title ?? 'Discard unsaved changes?',
      description:
        options.description ??
        'You have unpublished edits on this screen. Leaving now will discard your unsaved changes.',
      confirmLabel: options.confirmLabel ?? 'Discard changes',
      cancelLabel: options.cancelLabel ?? 'Keep editing',
      tone: 'danger',
    });

    if (accepted) {
      isLeavingConfirmed.value = true;
      return true;
    }

    return false;
  });

  const allowNextNavigation = () => {
    isLeavingConfirmed.value = true;
  };

  return {
    allowNextNavigation,
  };
}
