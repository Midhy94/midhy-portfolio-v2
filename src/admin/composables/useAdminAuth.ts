import { computed, readonly, shallowRef } from 'vue';
import type { Session, SupabaseClient } from '@supabase/supabase-js';
import { getAdminSupabaseClient } from '@/lib/supabaseClient';

export type AdminAuthStatus =
  | 'anonymous'
  | 'unauthorized'
  | 'inactive'
  | 'mfa_required'
  | 'mfa_missing_factor'
  | 'authenticated_aal2';

export interface AdminUserRecord {
  userId: string;
  email: string;
  displayName: string;
  role: string;
  isActive: boolean;
}

export interface SafeSessionSummary {
  userId: string;
  email: string;
  expiresAt: number | null;
}

export interface SafeTotpFactorSummary {
  id: string;
  friendlyName: string | null;
  status: 'verified' | 'unverified';
}

export interface AdminAuthStateSnapshot {
  isInitialized: boolean;
  isBusy: boolean;
  status: AdminAuthStatus;
  session: SafeSessionSummary | null;
  adminUser: AdminUserRecord | null;
  currentLevel: 'aal1' | 'aal2' | null;
  nextLevel: 'aal1' | 'aal2' | null;
  verifiedTotpFactors: SafeTotpFactorSummary[];
  safeError: string | null;
}

const isInitializedState = shallowRef(false);
const isBusyState = shallowRef(false);
const statusState = shallowRef<AdminAuthStatus>('anonymous');
const sessionState = shallowRef<SafeSessionSummary | null>(null);
const adminUserState = shallowRef<AdminUserRecord | null>(null);
const currentLevelState = shallowRef<'aal1' | 'aal2' | null>(null);
const nextLevelState = shallowRef<'aal1' | 'aal2' | null>(null);
const verifiedFactorsState = shallowRef<SafeTotpFactorSummary[]>([]);
const safeErrorState = shallowRef<string | null>(null);

let activeClient: SupabaseClient | null = null;
let initPromise: Promise<AdminAuthStatus> | null = null;
let latestEvalPromise: Promise<AdminAuthStatus> | null = null;
let evalSequence = 0;
let authSubscription: { unsubscribe: () => void } | null = null;
let storageListenerBound = false;

function isSessionExpired(session: Session | null): boolean {
  if (!session?.expires_at) return false;
  return session.expires_at * 1000 <= Date.now();
}

function toSafeSession(session: Session | null): SafeSessionSummary | null {
  if (!session?.user?.id) return null;
  return {
    userId: session.user.id,
    email: session.user.email ?? '',
    expiresAt: session.expires_at ?? null,
  };
}

function resetInMemoryAuthState(nextStatus: AdminAuthStatus = 'anonymous', errorMessage: string | null = null): AdminAuthStatus {
  statusState.value = nextStatus;
  sessionState.value = null;
  adminUserState.value = null;
  currentLevelState.value = null;
  nextLevelState.value = null;
  verifiedFactorsState.value = [];
  safeErrorState.value = errorMessage;
  return nextStatus;
}

function onWindowStorageChange(event: StorageEvent): void {
  if (event.key !== 'midhy-admin-auth' || !activeClient) return;
  void evaluateCurrentSession(activeClient);
}

function attachListeners(client: SupabaseClient): void {
  if (!authSubscription) {
    const { data } = client.auth.onAuthStateChange((event, nextSession) => {
      if (event === 'SIGNED_OUT') {
        ++evalSequence;
        latestEvalPromise = null;
        resetInMemoryAuthState('anonymous', null);
        return;
      }
      // `ensureInitialized()` already performs initial session resolution; skip redundant `INITIAL_SESSION` churn
      if (event === 'INITIAL_SESSION' && (isInitializedState.value || initPromise !== null || latestEvalPromise !== null)) {
        return;
      }
      // Defer async Supabase queries out of the synchronous onAuthStateChange hook
      queueMicrotask(() => {
        if (activeClient !== client) return;
        void evaluateCurrentSession(client, nextSession);
      });
    });
    authSubscription = data.subscription;
  }

  if (typeof window !== 'undefined' && !storageListenerBound) {
    window.addEventListener('storage', onWindowStorageChange);
    storageListenerBound = true;
  }
}

export function disposeAdminAuthListeners(): void {
  if (authSubscription) {
    try {
      authSubscription.unsubscribe();
    } catch {
      // ignore cleanup error
    }
    authSubscription = null;
  }
  if (typeof window !== 'undefined' && storageListenerBound) {
    window.removeEventListener('storage', onWindowStorageChange);
    storageListenerBound = false;
  }
}

async function evaluateCurrentSession(
  client: SupabaseClient,
  explicitSession?: Session | null
): Promise<AdminAuthStatus> {
  const seq = ++evalSequence;

  const resolveSuperseded = async (ownPromise: Promise<AdminAuthStatus>): Promise<AdminAuthStatus> => {
    if (latestEvalPromise && latestEvalPromise !== ownPromise) {
      return await latestEvalPromise;
    }
    return statusState.value;
  };

  let currentPromise!: Promise<AdminAuthStatus>;
  currentPromise = (async (): Promise<AdminAuthStatus> => {
    try {
      let resolvedSession = explicitSession;
      if (resolvedSession === undefined) {
        const { data, error } = await client.auth.getSession();
        if (seq !== evalSequence) return await resolveSuperseded(currentPromise);
        if (error) {
          return resetInMemoryAuthState('anonymous', 'Session verification failed.');
        }
        resolvedSession = data.session;
      }

      if (!resolvedSession || !resolvedSession.user?.id || isSessionExpired(resolvedSession)) {
        return resetInMemoryAuthState('anonymous', null);
      }

      const safeSession = toSafeSession(resolvedSession);

      // Query allowlist protected by RLS (`admin_users_select_self`: auth.uid() = user_id AND is_active = true)
      const { data: allowRow, error: allowErr } = await client
        .from('admin_users')
        .select('user_id, email, display_name, role, is_active')
        .eq('user_id', resolvedSession.user.id)
        .maybeSingle();

      if (seq !== evalSequence) return await resolveSuperseded(currentPromise);

      if (allowErr) {
        sessionState.value = safeSession;
        adminUserState.value = null;
        statusState.value = 'unauthorized';
        return 'unauthorized';
      }

      if (!allowRow) {
        sessionState.value = safeSession;
        adminUserState.value = null;
        statusState.value = 'unauthorized';
        return 'unauthorized';
      }

      if (allowRow.is_active === false) {
        sessionState.value = safeSession;
        adminUserState.value = {
          userId: allowRow.user_id,
          email: allowRow.email,
          displayName: allowRow.display_name,
          role: allowRow.role,
          isActive: false,
        };
        statusState.value = 'inactive';
        return 'inactive';
      }

      if (allowRow.role !== 'owner') {
        sessionState.value = safeSession;
        adminUserState.value = null;
        statusState.value = 'unauthorized';
        return 'unauthorized';
      }

      const [{ data: aalData, error: aalErr }, { data: factorsData, error: factorsErr }] = await Promise.all([
        client.auth.mfa.getAuthenticatorAssuranceLevel(),
        client.auth.mfa.listFactors(),
      ]);

      if (seq !== evalSequence) return await resolveSuperseded(currentPromise);

      if (aalErr || factorsErr) {
        sessionState.value = safeSession;
        adminUserState.value = null;
        statusState.value = 'unauthorized';
        return 'unauthorized';
      }

      const totpList = (factorsData?.totp ?? []).map((f) => ({
        id: f.id,
        friendlyName: f.friendly_name ?? null,
        status: f.status === 'verified' ? ('verified' as const) : ('unverified' as const),
      }));
      const verifiedFactors = totpList.filter((f) => f.status === 'verified');

      const curLvl = aalData?.currentLevel === 'aal2' ? 'aal2' : aalData?.currentLevel === 'aal1' ? 'aal1' : null;
      const nxtLvl = aalData?.nextLevel === 'aal2' ? 'aal2' : aalData?.nextLevel === 'aal1' ? 'aal1' : null;

      sessionState.value = safeSession;
      adminUserState.value = {
        userId: allowRow.user_id,
        email: allowRow.email,
        displayName: allowRow.display_name,
        role: allowRow.role,
        isActive: Boolean(allowRow.is_active),
      };
      currentLevelState.value = curLvl;
      nextLevelState.value = nxtLvl;
      verifiedFactorsState.value = verifiedFactors;

      if (verifiedFactors.length === 0) {
        statusState.value = 'mfa_missing_factor';
        return 'mfa_missing_factor';
      }

      if (curLvl !== 'aal2') {
        statusState.value = 'mfa_required';
        return 'mfa_required';
      }

      statusState.value = 'authenticated_aal2';
      safeErrorState.value = null;
      return 'authenticated_aal2';
    } catch {
      if (seq !== evalSequence) return await resolveSuperseded(currentPromise);
      return resetInMemoryAuthState('anonymous', 'Authentication service unavailable.');
    } finally {
      if (latestEvalPromise === currentPromise) {
        latestEvalPromise = null;
      }
    }
  })();

  latestEvalPromise = currentPromise;
  return currentPromise;
}

export function resolveAdminClient(injectedClient?: SupabaseClient | null): SupabaseClient | null {
  if (injectedClient !== undefined) return injectedClient;
  return getAdminSupabaseClient();
}

export function useAdminAuth(options: { client?: SupabaseClient | null } = {}) {
  const getClient = () => {
    const resolved = options.client !== undefined ? options.client : activeClient ?? getAdminSupabaseClient();
    if (resolved) activeClient = resolved;
    return resolved;
  };

  const ensureInitialized = async (force = false): Promise<AdminAuthStatus> => {
    const cachedExpired =
      sessionState.value?.expiresAt != null && sessionState.value.expiresAt * 1000 <= Date.now();

    if (!force && !cachedExpired) {
      if (latestEvalPromise) {
        return latestEvalPromise;
      }
      if (isInitializedState.value) {
        return statusState.value;
      }
    }
    if (initPromise && !force) {
      return initPromise;
    }

    const client = getClient();
    if (!client) {
      resetInMemoryAuthState('anonymous', 'Supabase configuration is missing or invalid.');
      isInitializedState.value = true;
      return 'anonymous';
    }

    attachListeners(client);

    initPromise = evaluateCurrentSession(client)
      .finally(() => {
        isInitializedState.value = true;
        initPromise = null;
      });

    return initPromise;
  };

  const signInWithPassword = async (email: string, password: string): Promise<AdminAuthStatus> => {
    const client = getClient();
    if (!client) {
      safeErrorState.value = 'Authentication service is not configured.';
      return 'anonymous';
    }

    attachListeners(client);
    isBusyState.value = true;
    safeErrorState.value = null;

    try {
      const { data, error } = await client.auth.signInWithPassword({
        email: email.trim(),
        password,
      });

      if (error || !data.session) {
        return resetInMemoryAuthState('anonymous', 'Invalid credentials or unauthorized account.');
      }

      const nextStatus = await evaluateCurrentSession(client, data.session);
      if (nextStatus === 'unauthorized' || nextStatus === 'inactive') {
        // Do not keep unauthorized browser sessions signed in and do not leak allowlist membership
        await client.auth.signOut().catch(() => {});
        return resetInMemoryAuthState(nextStatus, 'Invalid credentials or unauthorized account.');
      }

      return nextStatus;
    } catch {
      return resetInMemoryAuthState('anonymous', 'Unable to complete sign-in. Please check your connection.');
    } finally {
      isBusyState.value = false;
      isInitializedState.value = true;
    }
  };

  const verifyTotpCode = async (rawCode: string): Promise<AdminAuthStatus> => {
    const client = getClient();
    if (!client) {
      safeErrorState.value = 'Authentication service is not configured.';
      return 'anonymous';
    }

    const cleanCode = rawCode.replace(/\s+/g, '');
    if (!/^\d{6}$/.test(cleanCode)) {
      safeErrorState.value = 'Enter the 6-digit verification code from your authenticator app.';
      return statusState.value;
    }

    const factor = verifiedFactorsState.value[0];
    if (!factor) {
      statusState.value = 'mfa_missing_factor';
      safeErrorState.value = 'No verified TOTP authenticator factor is configured for this account.';
      return 'mfa_missing_factor';
    }

    isBusyState.value = true;
    safeErrorState.value = null;

    try {
      const { data: challengeData, error: challengeErr } = await client.auth.mfa.challenge({
        factorId: factor.id,
      });

      if (challengeErr || !challengeData?.id) {
        safeErrorState.value = 'Unable to initiate MFA challenge. Please try again.';
        return statusState.value;
      }

      const { error: verifyErr } = await client.auth.mfa.verify({
        factorId: factor.id,
        challengeId: challengeData.id,
        code: cleanCode,
      });

      if (verifyErr) {
        safeErrorState.value = 'Invalid or expired authenticator code. Check your clock and try again.';
        return statusState.value;
      }

      // Refresh session to guarantee fresh AAL2 JWT claims before evaluating authorization
      await client.auth.refreshSession().catch(() => {});
      const nextStatus = await evaluateCurrentSession(client);

      if (nextStatus === 'authenticated_aal2' && adminUserState.value?.userId) {
        // Best-effort client audit log via verified AAL2-gated log_admin_event RPC (non-blocking)
        void Promise.resolve(
          client.rpc('log_admin_event', {
            p_action: 'login',
            p_entity_type: 'admin_session',
            p_entity_id: adminUserState.value.userId,
            p_metadata: { source: 'admin_ui_mfa_aal2' },
          })
        ).catch(() => {});
      } else if (nextStatus === 'mfa_required') {
        safeErrorState.value = 'MFA assurance could not be elevated to AAL2. Please try again.';
      }

      return nextStatus;
    } catch {
      safeErrorState.value = 'Network error during MFA verification. Please try again.';
      return statusState.value;
    } finally {
      isBusyState.value = false;
    }
  };

  const signOut = async (): Promise<void> => {
    const client = getClient();
    const prevUserId = adminUserState.value?.userId ?? null;
    const wasAal2 = statusState.value === 'authenticated_aal2';

    isBusyState.value = true;
    ++evalSequence;
    latestEvalPromise = null;

    try {
      if (client && wasAal2 && prevUserId) {
        await Promise.resolve(
          client.rpc('log_admin_event', {
            p_action: 'logout',
            p_entity_type: 'admin_session',
            p_entity_id: prevUserId,
            p_metadata: { source: 'admin_ui_signout' },
          })
        ).catch(() => {});
      }
      if (client) {
        await client.auth.signOut().catch(() => {});
      }
    } finally {
      resetInMemoryAuthState('anonymous', null);
      isBusyState.value = false;
      isInitializedState.value = true;
    }
  };

  const clearError = () => {
    safeErrorState.value = null;
  };

  return {
    isInitialized: readonly(isInitializedState),
    isBusy: readonly(isBusyState),
    status: readonly(statusState),
    session: readonly(sessionState),
    adminUser: readonly(adminUserState),
    currentLevel: readonly(currentLevelState),
    nextLevel: readonly(nextLevelState),
    verifiedTotpFactors: readonly(verifiedFactorsState),
    safeError: readonly(safeErrorState),
    isAuthenticatedAal2: computed(() => statusState.value === 'authenticated_aal2'),
    ensureInitialized,
    refreshAuthStatus: () => ensureInitialized(true),
    signInWithPassword,
    verifyTotpCode,
    signOut,
    clearError,
  };
}

export function resetAdminAuthState(): void {
  ++evalSequence;
  latestEvalPromise = null;
  disposeAdminAuthListeners();
  activeClient = null;
  initPromise = null;
  isInitializedState.value = false;
  isBusyState.value = false;
  resetInMemoryAuthState('anonymous', null);
}
