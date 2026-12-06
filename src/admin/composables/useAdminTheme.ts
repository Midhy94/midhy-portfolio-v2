import { readonly, shallowRef } from 'vue';

export type AdminTheme = 'light' | 'dark';

const ADMIN_THEME_STORAGE_KEY = 'midhy-admin-theme';
const themeState = shallowRef<AdminTheme>('light');
let isThemeLoaded = false;

function readStoredAdminTheme(): AdminTheme {
  if (typeof window === 'undefined') return 'light';
  try {
    const saved = window.localStorage.getItem(ADMIN_THEME_STORAGE_KEY);
    return saved === 'dark' ? 'dark' : 'light';
  } catch {
    return 'light';
  }
}

export function useAdminTheme() {
  if (!isThemeLoaded) {
    themeState.value = readStoredAdminTheme();
    isThemeLoaded = true;
  }

  const setAdminTheme = (next: AdminTheme) => {
    themeState.value = next;
    if (typeof window !== 'undefined') {
      try {
        window.localStorage.setItem(ADMIN_THEME_STORAGE_KEY, next);
      } catch {
        // Ignore private browsing storage restriction
      }
    }
  };

  const toggleAdminTheme = () => {
    setAdminTheme(themeState.value === 'light' ? 'dark' : 'light');
  };

  return {
    adminTheme: readonly(themeState),
    setAdminTheme,
    toggleAdminTheme,
  };
}
