import { createClient, type SupabaseClient, type SupportedStorage } from '@supabase/supabase-js';

/**
 * Exclusive allowlist of anonymous/public read-only SQL views exposed by migration 002.
 * Base tables MUST NEVER be queried from the public frontend.
 */
export const PUBLISHED_VIEWS = {
  siteSettings: 'v_published_site_settings',
  socialLinks: 'v_published_social_links',
  seoMetadata: 'v_published_seo_metadata',
  personalSections: 'v_published_personal_sections',
  impactMetrics: 'v_published_impact_metrics',
  experienceItems: 'v_published_experience_items',
  capabilityGroups: 'v_published_capability_groups',
  toolCategories: 'v_published_tool_categories',
  credentialItems: 'v_published_credential_items',
  projectCategories: 'v_published_project_categories',
  projects: 'v_published_projects',
  caseStudies: 'v_published_case_studies',
  archivePins: 'v_published_archive_pins',
  activeResume: 'v_published_active_resume',
} as const;

export type PublishedViewName = (typeof PUBLISHED_VIEWS)[keyof typeof PUBLISHED_VIEWS];

export const ADMIN_AUTH_STORAGE_KEY = 'midhy-admin-auth';
export const DEFAULT_SUPABASE_REQUEST_TIMEOUT_MS = 4500;

export interface SupabaseEnvConfig {
  url: string;
  publishableKey: string;
}

/**
 * Zero-persistence storage adapter used by the anonymous public client so it
 * NEVER reads, writes, or inherits any admin session from localStorage/sessionStorage.
 */
export const NOOP_PUBLIC_STORAGE: SupportedStorage = {
  getItem: () => null,
  setItem: () => {},
  removeItem: () => {},
};

const PRIVILEGED_KEY_PREFIXES = ['sb_secret_', 'service_role'];

function isLikelyJwtRoleSecret(key: string): boolean {
  if (!key.startsWith('eyJ')) return false;
  const parts = key.split('.');
  if (parts.length !== 3) return false;
  try {
    const payloadRaw =
      typeof atob === 'function'
        ? atob(parts[1].replace(/-/g, '+').replace(/_/g, '/'))
        : Buffer.from(parts[1], 'base64url').toString('utf8');
    const payload = JSON.parse(payloadRaw) as { role?: unknown };
    return payload.role === 'service_role';
  } catch {
    return false;
  }
}

export function isPrivilegedKeyString(key: string): boolean {
  const trimmed = key.trim();
  if (!trimmed) return false;
  if (PRIVILEGED_KEY_PREFIXES.some((prefix) => trimmed.startsWith(prefix))) {
    return true;
  }
  return isLikelyJwtRoleSecret(trimmed);
}

/**
 * Validates and extracts public Supabase configuration from Vite or injected env.
 * Returns null if unconfigured or unsafe (never throws during static fallback mode).
 */
export function readSupabaseConfig(
  envSource?: Record<string, string | undefined>
): SupabaseEnvConfig | null {
  const source =
    envSource ??
    (typeof import.meta !== 'undefined' && import.meta.env
      ? (import.meta.env as unknown as Record<string, string | undefined>)
      : {});

  const rawUrl = (source.VITE_SUPABASE_URL ?? '').trim();
  const rawKey = (source.VITE_SUPABASE_PUBLISHABLE_KEY ?? '').trim();

  if (!rawUrl || !rawKey) return null;

  try {
    const parsed = new URL(rawUrl);
    if (parsed.protocol !== 'https:') {
      return null;
    }
  } catch {
    return null;
  }

  // Fail closed if a service_role or secret key was ever accidentally placed in VITE_*
  if (isPrivilegedKeyString(rawKey) || rawKey.length < 20) {
    return null;
  }

  return {
    url: rawUrl.replace(/\/+$/, ''),
    publishableKey: rawKey,
  };
}

export function isSupabaseConfigured(
  envSource?: Record<string, string | undefined>
): boolean {
  return readSupabaseConfig(envSource) !== null;
}

/**
 * Creates a fetch wrapper with bounded AbortController timeouts so network stalls
 * never hang initial loader/hydration execution.
 */
export function createTimeoutFetch(
  timeoutMs = DEFAULT_SUPABASE_REQUEST_TIMEOUT_MS,
  baseFetch: typeof fetch = fetch
): typeof fetch {
  return async (input: RequestInfo | URL, init?: RequestInit): Promise<Response> => {
    const controller = new AbortController();
    const externalSignal = init?.signal;

    if (externalSignal?.aborted) {
      controller.abort(externalSignal.reason);
    }

    const onExternalAbort = () => controller.abort(externalSignal?.reason);
    externalSignal?.addEventListener('abort', onExternalAbort, { once: true });

    const timer = setTimeout(() => {
      controller.abort(new Error(`Supabase request timed out after ${timeoutMs}ms`));
    }, timeoutMs);

    try {
      return await baseFetch(input, {
        ...init,
        signal: controller.signal,
      });
    } finally {
      clearTimeout(timer);
      externalSignal?.removeEventListener('abort', onExternalAbort);
    }
  };
}

export function createIsolatedPublicClient(
  config: SupabaseEnvConfig,
  options: { timeoutMs?: number; fetchImpl?: typeof fetch } = {}
): SupabaseClient {
  const timeoutFetch = createTimeoutFetch(
    options.timeoutMs ?? DEFAULT_SUPABASE_REQUEST_TIMEOUT_MS,
    options.fetchImpl ?? fetch
  );

  return createClient(config.url, config.publishableKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
      storage: NOOP_PUBLIC_STORAGE,
      storageKey: 'midhy-public-anon-noop',
    },
    global: {
      fetch: timeoutFetch,
      headers: {
        'X-Client-Info': 'midhy-portfolio-public/1.0',
      },
    },
  });
}

let cachedPublicClient: SupabaseClient | null = null;
let cachedPublicConfigSignature = '';

/**
 * Returns the lazily instantiated, anonymous read-only public Supabase client.
 * Returns null cleanly when env vars are missing/invalid so the app uses static fallback.
 */
export function getPublicSupabaseClient(): SupabaseClient | null {
  const config = readSupabaseConfig();
  if (!config) return null;

  const signature = `${config.url}::${config.publishableKey.slice(0, 12)}`;
  if (!cachedPublicClient || cachedPublicConfigSignature !== signature) {
    cachedPublicClient = createIsolatedPublicClient(config);
    cachedPublicConfigSignature = signature;
  }

  return cachedPublicClient;
}

let cachedAdminClient: SupabaseClient | null = null;
let cachedAdminConfigSignature = '';

/**
 * Lazy-initialized future Admin client (Milestone C/D/E only).
 * Isolated under storageKey `midhy-admin-auth` so public views remain unauthenticated.
 */
export function getAdminSupabaseClient(): SupabaseClient | null {
  const config = readSupabaseConfig();
  if (!config) return null;

  const signature = `${config.url}::${config.publishableKey.slice(0, 12)}`;
  if (!cachedAdminClient || cachedAdminConfigSignature !== signature) {
    cachedAdminClient = createClient(config.url, config.publishableKey, {
      auth: {
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: false,
        flowType: 'pkce',
        storageKey: ADMIN_AUTH_STORAGE_KEY,
      },
      global: {
        fetch: createTimeoutFetch(8000),
        headers: {
          'X-Client-Info': 'midhy-portfolio-admin/1.0',
        },
      },
    });
    cachedAdminConfigSignature = signature;
  }

  return cachedAdminClient;
}

export function resetSupabaseClientCaches(): void {
  cachedPublicClient = null;
  cachedPublicConfigSignature = '';
  cachedAdminClient = null;
  cachedAdminConfigSignature = '';
}
