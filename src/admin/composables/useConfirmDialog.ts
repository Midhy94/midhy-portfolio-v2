import { readonly, shallowRef } from 'vue';
import type { DiffEntry } from '@/admin/services/adminContentService';

export interface ConfirmMetaRow {
  label: string;
  value: string;
  mono?: boolean;
  title?: string;
}

export interface ConfirmDialogOptions {
  title: string;
  description: string;
  confirmLabel?: string;
  cancelLabel?: string;
  tone?: 'neutral' | 'danger';
  metaRows?: ConfirmMetaRow[];
  diffs?: DiffEntry[];
  warningNote?: string;
}

interface PendingConfirmRequest {
  title: string;
  description: string;
  confirmLabel: string;
  cancelLabel: string;
  tone: 'neutral' | 'danger';
  metaRows: ConfirmMetaRow[];
  diffs: DiffEntry[];
  warningNote: string | null;
  resolve: (accepted: boolean) => void;
}

const pendingRequest = shallowRef<PendingConfirmRequest | null>(null);

export function useConfirmDialog() {
  const confirm = (options: ConfirmDialogOptions): Promise<boolean> => {
    if (pendingRequest.value) {
      pendingRequest.value.resolve(false);
    }

    return new Promise<boolean>((resolve) => {
      pendingRequest.value = {
        title: options.title,
        description: options.description,
        confirmLabel: options.confirmLabel ?? 'Confirm action',
        cancelLabel: options.cancelLabel ?? 'Cancel',
        tone: options.tone ?? 'neutral',
        metaRows: options.metaRows ?? [],
        diffs: options.diffs ?? [],
        warningNote: options.warningNote ?? null,
        resolve,
      };
    });
  };

  const resolveConfirm = (accepted: boolean): void => {
    const current = pendingRequest.value;
    if (!current) return;
    pendingRequest.value = null;
    current.resolve(accepted);
  };

  const resetConfirmDialog = (): void => {
    if (pendingRequest.value) {
      pendingRequest.value.resolve(false);
      pendingRequest.value = null;
    }
  };

  return {
    pendingConfirm: readonly(pendingRequest),
    confirm,
    resolveConfirm,
    resetConfirmDialog,
  };
}
