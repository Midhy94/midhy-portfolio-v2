import { readonly, shallowRef } from 'vue';

export type AdminToastTone = 'neutral' | 'success' | 'warning' | 'danger';

export interface AdminToastItem {
  id: string;
  title: string;
  description?: string;
  tone: AdminToastTone;
  durationMs: number;
}

const toastsState = shallowRef<AdminToastItem[]>([]);
const activeTimers = new Map<string, ReturnType<typeof setTimeout>>();
let toastCounter = 0;

function dismissToast(id: string): void {
  const timer = activeTimers.get(id);
  if (timer) {
    clearTimeout(timer);
    activeTimers.delete(id);
  }
  toastsState.value = toastsState.value.filter((item) => item.id !== id);
}

function clearToasts(): void {
  for (const timer of activeTimers.values()) {
    clearTimeout(timer);
  }
  activeTimers.clear();
  toastsState.value = [];
}

function pushToast(options: {
  title: string;
  description?: string;
  tone?: AdminToastTone;
  durationMs?: number;
}): string {
  toastCounter += 1;
  const id = `adm-toast-${toastCounter}`;
  const durationMs = options.durationMs ?? 4500;
  const item: AdminToastItem = {
    id,
    title: options.title,
    description: options.description,
    tone: options.tone ?? 'neutral',
    durationMs,
  };

  toastsState.value = [...toastsState.value.slice(-3), item];

  if (durationMs > 0) {
    const timer = setTimeout(() => {
      dismissToast(id);
    }, durationMs);
    activeTimers.set(id, timer);
  }

  return id;
}

export function useAdminToast() {
  return {
    toasts: readonly(toastsState),
    pushToast,
    dismissToast,
    clearToasts,
  };
}
