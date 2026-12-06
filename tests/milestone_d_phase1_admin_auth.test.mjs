import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { loadCompiledSrcModule } from '../scripts/lib/loadPortfolioCatalog.mjs';

const ROOT_DIR = process.cwd();

function createMockSupabaseClient(scenario = {}) {
  const state = {
    session: scenario.session ?? null,
    allowRow: scenario.allowRow ?? null,
    allowError: scenario.allowError ?? null,
    aalData: scenario.aalData ?? { currentLevel: 'aal1', nextLevel: 'aal2' },
    aalError: scenario.aalError ?? null,
    factors: scenario.factors ?? [{ id: 'factor-totp-1', friendly_name: '1Password', status: 'verified' }],
    factorsError: scenario.factorsError ?? null,
    signInResponse: scenario.signInResponse ?? null,
    challengeResponse: scenario.challengeResponse ?? { data: { id: 'challenge-1' }, error: null },
    verifyResponse: scenario.verifyResponse ?? { data: { access_token: 'mock' }, error: null },
    unsubscribed: false,
    authListeners: [],
    calls: {
      getSession: 0,
      signIn: 0,
      signOut: 0,
      challenge: 0,
      verify: 0,
      refreshSession: 0,
      rpc: [],
    },
  };

  const client = {
    auth: {
      async getSession() {
        state.calls.getSession += 1;
        if (scenario.getSessionDelayMs) {
          await new Promise((r) => setTimeout(r, scenario.getSessionDelayMs));
        }
        return { data: { session: state.session }, error: null };
      },
      async signInWithPassword(creds) {
        state.calls.signIn += 1;
        if (typeof state.signInResponse === 'function') {
          const res = state.signInResponse(creds, state);
          if (res?.data?.session) state.session = res.data.session;
          return res;
        }
        if (state.signInResponse) {
          if (state.signInResponse.data?.session) {
            state.session = state.signInResponse.data.session;
          }
          return state.signInResponse;
        }
        return { data: { session: state.session, user: state.session?.user ?? null }, error: null };
      },
      async signOut() {
        state.calls.signOut += 1;
        state.session = null;
        return { error: null };
      },
      async refreshSession() {
        state.calls.refreshSession += 1;
        if (scenario.onRefreshSession) {
          scenario.onRefreshSession(state);
        }
        return { data: { session: state.session }, error: null };
      },
      onAuthStateChange(cb) {
        state.authListeners.push(cb);
        if (scenario.emitInitialSessionDelayMs !== undefined) {
          setTimeout(() => {
            cb('INITIAL_SESSION', state.session);
          }, scenario.emitInitialSessionDelayMs);
        }
        return {
          data: {
            subscription: {
              unsubscribe() {
                state.unsubscribed = true;
              },
            },
          },
        };
      },
      mfa: {
        async getAuthenticatorAssuranceLevel() {
          return { data: state.aalData, error: state.aalError };
        },
        async listFactors() {
          return { data: { totp: state.factors }, error: state.factorsError };
        },
        async challenge({ factorId }) {
          state.calls.challenge += 1;
          assert.ok(factorId);
          return state.challengeResponse;
        },
        async verify({ factorId, challengeId, code }) {
          state.calls.verify += 1;
          assert.ok(factorId);
          assert.ok(challengeId);
          if (typeof state.verifyResponse === 'function') {
            return state.verifyResponse(code, state);
          }
          return state.verifyResponse;
        },
      },
    },
    from(table) {
      assert.equal(table, 'admin_users');
      const builder = {
        select() {
          return builder;
        },
        eq() {
          return builder;
        },
        async maybeSingle() {
          if (scenario.allowDelayMs) {
            await new Promise((r) => setTimeout(r, scenario.allowDelayMs));
          }
          return { data: state.allowRow, error: state.allowError };
        },
      };
      return builder;
    },
    async rpc(fnName, params) {
      state.calls.rpc.push({ fnName, params });
      return { data: null, error: null };
    },
  };

  return { client, state };
}

function futureEpoch(secondsAhead = 3600) {
  return Math.floor(Date.now() / 1000) + secondsAhead;
}

const VALID_OWNER_ROW = {
  user_id: '11111111-1111-1111-1111-111111111111',
  email: 'midhun@example.com',
  display_name: 'Midhun M.',
  role: 'owner',
  is_active: true,
};

test('Phase D.1: sanitizeAdminRedirect blocks open redirects, external origins, backslashes, and auth loops', async () => {
  const routesMod = await loadCompiledSrcModule('src/admin/router/adminRoutes.ts', ROOT_DIR);
  const { sanitizeAdminRedirect, ADMIN_DEFAULT_DESTINATION } = routesMod;

  assert.equal(sanitizeAdminRedirect('https://evil.com/steal'), null);
  assert.equal(sanitizeAdminRedirect('http://localhost:9999/admin'), null);
  assert.equal(sanitizeAdminRedirect('//evil.com/admin/dashboard'), null);
  assert.equal(sanitizeAdminRedirect('/admin\\evil.com'), null);
  assert.equal(sanitizeAdminRedirect('/work'), null);
  assert.equal(sanitizeAdminRedirect('/admin/login\r\nSet-Cookie: a=b'), null);
  assert.equal(sanitizeAdminRedirect('/admin'), ADMIN_DEFAULT_DESTINATION);
  assert.equal(sanitizeAdminRedirect('/admin/login'), ADMIN_DEFAULT_DESTINATION);
  assert.equal(sanitizeAdminRedirect('/admin/mfa'), ADMIN_DEFAULT_DESTINATION);
  assert.equal(sanitizeAdminRedirect('/admin/dashboard'), '/admin/dashboard');
  assert.equal(sanitizeAdminRedirect('/admin/dashboard?tab=overview'), '/admin/dashboard?tab=overview');
});

test('Phase D.1: anonymous access to protected admin routes fails closed and redirects to /admin/login', async () => {
  const authMod = await loadCompiledSrcModule('src/admin/composables/useAdminAuth.ts', ROOT_DIR);
  const routesMod = await loadCompiledSrcModule('src/admin/router/adminRoutes.ts', ROOT_DIR);
  authMod.resetAdminAuthState();

  const { client } = createMockSupabaseClient({ session: null });
  const auth = authMod.useAdminAuth({ client });
  const guard = routesMod.createAdminRouteGuard({ ensureInitialized: () => auth.ensureInitialized() });

  const dashboardDecision = await guard({
    path: '/admin/dashboard',
    fullPath: '/admin/dashboard',
    meta: { layout: 'admin', requiresAdminAuth: true },
    query: {},
  });
  assert.deepEqual(dashboardDecision, { path: '/admin/login' });

  const deepDecision = await guard({
    path: '/admin/dashboard',
    fullPath: '/admin/dashboard?section=hero',
    meta: { layout: 'admin', requiresAdminAuth: true },
    query: {},
  });
  assert.deepEqual(deepDecision, {
    path: '/admin/login',
    query: { redirect: '/admin/dashboard?section=hero' },
  });

  const mfaDecision = await guard({
    path: '/admin/mfa',
    fullPath: '/admin/mfa',
    meta: { layout: 'admin', adminAuthRoute: 'mfa' },
    query: {},
  });
  assert.deepEqual(mfaDecision, { path: '/admin/login' });

  const loginDecision = await guard({
    path: '/admin/login',
    fullPath: '/admin/login',
    meta: { layout: 'admin', adminAuthRoute: 'login' },
    query: {},
  });
  assert.equal(loginDecision, true);
  authMod.resetAdminAuthState();
});

test('Phase D.1: missing Supabase client fails closed cleanly', async () => {
  const authMod = await loadCompiledSrcModule('src/admin/composables/useAdminAuth.ts', ROOT_DIR);
  authMod.resetAdminAuthState();

  const auth = authMod.useAdminAuth({ client: null });
  const status = await auth.ensureInitialized();
  assert.equal(status, 'anonymous');
  assert.equal(auth.isAuthenticatedAal2.value, false);
  assert.ok(auth.safeError.value);
  authMod.resetAdminAuthState();
});

test('Phase D.1: valid owner password sign-in reaches mfa_required (AAL1) and blocks dashboard until AAL2', async () => {
  const authMod = await loadCompiledSrcModule('src/admin/composables/useAdminAuth.ts', ROOT_DIR);
  const routesMod = await loadCompiledSrcModule('src/admin/router/adminRoutes.ts', ROOT_DIR);
  authMod.resetAdminAuthState();

  const ownerSession = {
    user: { id: VALID_OWNER_ROW.user_id, email: VALID_OWNER_ROW.email },
    expires_at: futureEpoch(3600),
  };
  const { client, state } = createMockSupabaseClient({
    session: null,
    allowRow: VALID_OWNER_ROW,
    aalData: { currentLevel: 'aal1', nextLevel: 'aal2' },
    factors: [{ id: 'totp-factor-1', friendly_name: 'Authenticator', status: 'verified' }],
    signInResponse: { data: { session: ownerSession, user: ownerSession.user }, error: null },
  });

  const auth = authMod.useAdminAuth({ client });
  const signInStatus = await auth.signInWithPassword('midhun@example.com', 'valid-password');

  assert.equal(signInStatus, 'mfa_required');
  assert.equal(auth.currentLevel.value, 'aal1');
  assert.equal(auth.verifiedTotpFactors.value.length, 1);
  assert.equal(state.calls.signOut, 0);
  assert.equal(auth.isAuthenticatedAal2.value, false);

  const guard = routesMod.createAdminRouteGuard({ ensureInitialized: () => auth.ensureInitialized() });
  const dashGuard = await guard({
    path: '/admin/dashboard',
    fullPath: '/admin/dashboard',
    meta: { layout: 'admin', requiresAdminAuth: true },
    query: {},
  });
  assert.deepEqual(dashGuard, { path: '/admin/mfa' });

  const loginGuard = await guard({
    path: '/admin/login',
    fullPath: '/admin/login',
    meta: { layout: 'admin', adminAuthRoute: 'login' },
    query: {},
  });
  assert.deepEqual(loginGuard, { path: '/admin/mfa' });

  const mfaGuard = await guard({
    path: '/admin/mfa',
    fullPath: '/admin/mfa',
    meta: { layout: 'admin', adminAuthRoute: 'mfa' },
    query: {},
  });
  assert.equal(mfaGuard, true);
  authMod.resetAdminAuthState();
});

test('Phase D.1: unauthorized and inactive accounts are signed out immediately with generic error', async () => {
  const authMod = await loadCompiledSrcModule('src/admin/composables/useAdminAuth.ts', ROOT_DIR);
  authMod.resetAdminAuthState();

  const intruderSession = {
    user: { id: '22222222-2222-2222-2222-222222222222', email: 'intruder@example.com' },
    expires_at: futureEpoch(3600),
  };

  // Case A: Authenticated user missing from admin_users allowlist
  const nonAllowlisted = createMockSupabaseClient({
    allowRow: null,
    signInResponse: { data: { session: intruderSession, user: intruderSession.user }, error: null },
  });
  const authA = authMod.useAdminAuth({ client: nonAllowlisted.client });
  const statusA = await authA.signInWithPassword('intruder@example.com', 'secret');
  assert.equal(statusA, 'unauthorized');
  assert.equal(nonAllowlisted.state.calls.signOut, 1);
  assert.equal(authA.safeError.value, 'Invalid credentials or unauthorized account.');
  assert.equal(authA.session.value, null);
  assert.equal(authA.adminUser.value, null);
  authMod.resetAdminAuthState();

  // Case B: Non-owner role rejected
  const nonOwner = createMockSupabaseClient({
    allowRow: { ...VALID_OWNER_ROW, role: 'editor' },
    signInResponse: { data: { session: intruderSession, user: intruderSession.user }, error: null },
  });
  const authB = authMod.useAdminAuth({ client: nonOwner.client });
  const statusB = await authB.signInWithPassword('editor@example.com', 'secret');
  assert.equal(statusB, 'unauthorized');
  assert.equal(nonOwner.state.calls.signOut, 1);
  authMod.resetAdminAuthState();

  // Case C: Inactive admin row rejected with same generic message
  const inactiveAdmin = createMockSupabaseClient({
    allowRow: { ...VALID_OWNER_ROW, is_active: false },
    signInResponse: { data: { session: intruderSession, user: intruderSession.user }, error: null },
  });
  const authC = authMod.useAdminAuth({ client: inactiveAdmin.client });
  const statusC = await authC.signInWithPassword('midhun@example.com', 'secret');
  assert.equal(statusC, 'inactive');
  assert.equal(inactiveAdmin.state.calls.signOut, 1);
  assert.equal(authC.safeError.value, 'Invalid credentials or unauthorized account.');
  assert.equal(authC.isAuthenticatedAal2.value, false);
  authMod.resetAdminAuthState();
});

test('Phase D.1: missing/unverified TOTP factor blocks access cleanly without altering or resetting MFA factors', async () => {
  const authMod = await loadCompiledSrcModule('src/admin/composables/useAdminAuth.ts', ROOT_DIR);
  const routesMod = await loadCompiledSrcModule('src/admin/router/adminRoutes.ts', ROOT_DIR);
  authMod.resetAdminAuthState();

  const ownerSession = {
    user: { id: VALID_OWNER_ROW.user_id, email: VALID_OWNER_ROW.email },
    expires_at: futureEpoch(3600),
  };
  const { client, state } = createMockSupabaseClient({
    session: ownerSession,
    allowRow: VALID_OWNER_ROW,
    aalData: { currentLevel: 'aal1', nextLevel: 'aal1' },
    factors: [{ id: 'unverified-factor', friendly_name: 'Old', status: 'unverified' }],
  });

  const auth = authMod.useAdminAuth({ client });
  const initStatus = await auth.ensureInitialized();
  assert.equal(initStatus, 'mfa_missing_factor');
  assert.equal(auth.verifiedTotpFactors.value.length, 0);

  const guard = routesMod.createAdminRouteGuard({ ensureInitialized: () => auth.ensureInitialized() });
  assert.deepEqual(
    await guard({ path: '/admin/dashboard', fullPath: '/admin/dashboard', meta: { layout: 'admin', requiresAdminAuth: true }, query: {} }),
    { path: '/admin/mfa' }
  );

  const verifyResult = await auth.verifyTotpCode('123456');
  assert.equal(verifyResult, 'mfa_missing_factor');
  assert.equal(state.calls.challenge, 0);
  assert.equal(state.calls.verify, 0);
  assert.ok(!('enroll' in client.auth.mfa), 'Auth composable must never attempt implicit factor enrollment');
  authMod.resetAdminAuthState();
});

test('Phase D.1: TOTP validation rejects malformed/wrong codes and upgrades AAL1 -> AAL2 + logs login on valid code', async () => {
  const authMod = await loadCompiledSrcModule('src/admin/composables/useAdminAuth.ts', ROOT_DIR);
  const routesMod = await loadCompiledSrcModule('src/admin/router/adminRoutes.ts', ROOT_DIR);
  authMod.resetAdminAuthState();

  const ownerSession = {
    user: { id: VALID_OWNER_ROW.user_id, email: VALID_OWNER_ROW.email },
    expires_at: futureEpoch(3600),
  };
  const { client, state } = createMockSupabaseClient({
    session: ownerSession,
    allowRow: VALID_OWNER_ROW,
    aalData: { currentLevel: 'aal1', nextLevel: 'aal2' },
    factors: [{ id: 'totp-factor-1', friendly_name: 'Studio TOTP', status: 'verified' }],
    verifyResponse(code, internalState) {
      if (code === '654321') {
        internalState.aalData = { currentLevel: 'aal2', nextLevel: 'aal2' };
        return { data: { access_token: 'mock-aal2' }, error: null };
      }
      return { data: null, error: { message: 'Invalid TOTP code' } };
    },
  });

  const auth = authMod.useAdminAuth({ client });
  await auth.ensureInitialized();
  assert.equal(auth.status.value, 'mfa_required');

  // Non-6-digit code
  const badFormat = await auth.verifyTotpCode('12ab');
  assert.equal(badFormat, 'mfa_required');
  assert.equal(state.calls.verify, 0);
  assert.ok(auth.safeError.value?.includes('6-digit'));

  // Wrong 6-digit code
  const wrongCode = await auth.verifyTotpCode('000000');
  assert.equal(wrongCode, 'mfa_required');
  assert.equal(state.calls.verify, 1);
  assert.equal(auth.isAuthenticatedAal2.value, false);
  assert.ok(auth.safeError.value?.includes('Invalid or expired authenticator code'));

  // Valid 6-digit code elevates session to AAL2 and logs audit event
  const validCode = await auth.verifyTotpCode('654 321');
  assert.equal(validCode, 'authenticated_aal2');
  assert.equal(auth.isAuthenticatedAal2.value, true);
  assert.equal(auth.currentLevel.value, 'aal2');
  assert.equal(state.calls.refreshSession, 1);
  assert.ok(state.calls.rpc.some((c) => c.fnName === 'log_admin_event' && c.params.p_action === 'login'));

  // Guard now grants /admin/dashboard and bounces /admin/login or /admin/mfa
  const guard = routesMod.createAdminRouteGuard({ ensureInitialized: () => auth.ensureInitialized() });
  assert.equal(
    await guard({ path: '/admin/dashboard', fullPath: '/admin/dashboard', meta: { layout: 'admin', requiresAdminAuth: true }, query: {} }),
    true
  );
  assert.equal(
    await guard({ path: '/admin/login', fullPath: '/admin/login', meta: { layout: 'admin', adminAuthRoute: 'login' }, query: { redirect: 'https://evil.com' } }),
    '/admin/dashboard'
  );
  assert.equal(
    await guard({ path: '/admin/mfa', fullPath: '/admin/mfa', meta: { layout: 'admin', adminAuthRoute: 'mfa' }, query: { redirect: '/admin/dashboard?tab=security' } }),
    '/admin/dashboard?tab=security'
  );
  authMod.resetAdminAuthState();
});

test('Phase D.1: expired sessions are rejected, AAL2 sessions restore, concurrent init shares one call, and signOut clears state + listeners', async () => {
  const authMod = await loadCompiledSrcModule('src/admin/composables/useAdminAuth.ts', ROOT_DIR);
  authMod.resetAdminAuthState();

  // Expired session rejected
  const expiredClient = createMockSupabaseClient({
    session: {
      user: { id: VALID_OWNER_ROW.user_id, email: VALID_OWNER_ROW.email },
      expires_at: Math.floor(Date.now() / 1000) - 60,
    },
    allowRow: VALID_OWNER_ROW,
  });
  const expiredAuth = authMod.useAdminAuth({ client: expiredClient.client });
  assert.equal(await expiredAuth.ensureInitialized(), 'anonymous');
  authMod.resetAdminAuthState();

  // Concurrent initialization calls deduplicate & AAL2 restores cleanly
  const liveClient = createMockSupabaseClient({
    session: {
      user: { id: VALID_OWNER_ROW.user_id, email: VALID_OWNER_ROW.email },
      expires_at: futureEpoch(3600),
    },
    allowRow: VALID_OWNER_ROW,
    aalData: { currentLevel: 'aal2', nextLevel: 'aal2' },
    getSessionDelayMs: 25,
  });
  const auth = authMod.useAdminAuth({ client: liveClient.client });
  const results = await Promise.all([
    auth.ensureInitialized(),
    auth.ensureInitialized(),
    auth.ensureInitialized(),
  ]);
  assert.deepEqual(results, ['authenticated_aal2', 'authenticated_aal2', 'authenticated_aal2']);
  assert.equal(liveClient.state.calls.getSession, 1);

  // Sign-out logs logout, calls signOut, clears memory
  await auth.signOut();
  assert.equal(auth.status.value, 'anonymous');
  assert.equal(auth.session.value, null);
  assert.equal(auth.adminUser.value, null);
  assert.equal(auth.verifiedTotpFactors.value.length, 0);
  assert.equal(liveClient.state.calls.signOut, 1);
  assert.ok(liveClient.state.calls.rpc.some((c) => c.fnName === 'log_admin_event' && c.params.p_action === 'logout'));

  // Listener cleanup works without throwing
  authMod.disposeAdminAuthListeners();
  assert.equal(liveClient.state.unsubscribed, true);
  authMod.resetAdminAuthState();
});

test('Phase D.1: admin auth storage isolation, bundle decoupling, layout isolation, noindex SEO, and zero secret leakage', async () => {
  const clientSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/lib/supabaseClient.ts'), 'utf8');
  assert.ok(clientSrc.includes("ADMIN_AUTH_STORAGE_KEY = 'midhy-admin-auth'"));
  assert.ok(clientSrc.includes('persistSession: false'));
  assert.ok(clientSrc.includes('persistSession: true'));

  const routerSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/router/index.ts'), 'utf8');
  assert.ok(!/^import\s+.*from\s+['"]@\/admin\//m.test(routerSrc), 'router/index.ts must NOT statically import @/admin/*');
  assert.ok(routerSrc.includes("import('@/admin/router/adminRoutes')"));
  assert.ok(routerSrc.includes("import('@/admin/pages/AdminLoginPage.vue')"));
  assert.ok(routerSrc.includes("import('@/admin/pages/AdminMfaPage.vue')"));
  assert.ok(routerSrc.includes("import('@/admin/pages/AdminDashboardPage.vue')"));
  assert.ok(routerSrc.includes('if (isAdminLocation(to) || isAdminLocation(from)) return;'));

  const appSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/App.vue'), 'utf8');
  assert.ok(appSrc.includes('v-if="!isAdminRoute"'));
  assert.ok(appSrc.includes('admin-route-host'));
  assert.ok(appSrc.includes('destroySmoothScroll()'));

  // Check SEO manager serves noindex, nofollow for all /admin* routes
  const seoMod = await loadCompiledSrcModule('src/utils/seoManager.ts', ROOT_DIR);
  const snapMod = await loadCompiledSrcModule('src/services/staticSnapshot.ts', ROOT_DIR);
  const snap = snapMod.createStaticPortfolioSnapshot();
  for (const adminPath of ['/admin', '/admin/login', '/admin/mfa', '/admin/dashboard']) {
    const meta = seoMod.resolveRouteSeoMetadata({ path: adminPath, name: 'admin', params: {}, meta: { layout: 'admin' } }, snap);
    assert.equal(meta.robots, 'noindex, nofollow');
    assert.equal(meta.canonicalUrl, null);
    assert.equal(meta.ogImage, null);
  }

  // Zero secrets/tokens/unsafe patterns across src/admin/
  const adminFiles = [
    'src/admin/composables/useAdminAuth.ts',
    'src/admin/composables/useAdminTheme.ts',
    'src/admin/router/adminRoutes.ts',
    'src/admin/components/AdminAuthShell.vue',
    'src/admin/components/AdminBrandLogo.vue',
    'src/admin/pages/AdminLoginPage.vue',
    'src/admin/pages/AdminMfaPage.vue',
    'src/admin/pages/AdminDashboardPage.vue',
  ];
  for (const relPath of adminFiles) {
    const content = fs.readFileSync(path.join(ROOT_DIR, relPath), 'utf8');
    assert.ok(!content.includes('v-html'), `${relPath} must never use v-html`);
    assert.ok(!content.includes('innerHTML'), `${relPath} must never use innerHTML`);
    assert.ok(!content.includes('qr_code'), `${relPath} must never access TOTP qr_code`);
    assert.ok(!content.includes('sb_secret'), `${relPath} must never include secret key prefixes`);
    assert.ok(!content.includes('localStorage.getItem(\'midhy-admin-auth\')'), `${relPath} should never manually parse raw tokens`);
  }

  const loginSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/pages/AdminLoginPage.vue'), 'utf8');
  assert.ok(loginSrc.includes("passwordInput.value = ''"), 'AdminLoginPage must clear passwordInput immediately on submit');

  // Verify Phase D.0 SQL safeguards files exist locally
  const d0Sql = fs.readFileSync(path.join(ROOT_DIR, 'supabase/migrations/007_d0_core_publishing_safeguards.sql'), 'utf8');
  for (const coreKey of [
    'hero',
    'statement',
    'identity',
    'philosophy',
    'legacy',
    'career_bridge',
    'about_hero',
    'about_story',
    'works_hero',
    'works_bridge',
    'archive_hero',
  ]) {
    assert.ok(d0Sql.includes(`'${coreKey}'`), `007 migration must protect core section_key '${coreKey}'`);
  }
  assert.ok(d0Sql.includes("'loaded_into', 'draft'"), '007 restore_revision must preserve 004 JSON payload shape');
  assert.ok(fs.existsSync(path.join(ROOT_DIR, 'supabase/tests/d0_core_publishing_safeguards.test.sql')));
});

test('Phase D.1 regression: browser refresh with INITIAL_SESSION + concurrent TOKEN_REFRESHED preserves AAL2 /admin/dashboard without stale anonymous bounce', async () => {
  const authMod = await loadCompiledSrcModule('src/admin/composables/useAdminAuth.ts', ROOT_DIR);
  const routesMod = await loadCompiledSrcModule('src/admin/router/adminRoutes.ts', ROOT_DIR);
  authMod.resetAdminAuthState();

  const validAal2Session = {
    user: { id: VALID_OWNER_ROW.user_id, email: VALID_OWNER_ROW.email },
    expires_at: futureEpoch(3600),
  };

  // Reproduces real GoTrue async INITIAL_SESSION firing while seq=1 is awaiting admin_users
  const { client, state } = createMockSupabaseClient({
    session: validAal2Session,
    allowRow: VALID_OWNER_ROW,
    aalData: { currentLevel: 'aal2', nextLevel: 'aal2' },
    allowDelayMs: 35,
    emitInitialSessionDelayMs: 5,
  });

  const auth = authMod.useAdminAuth({ client });
  const guard = routesMod.createAdminRouteGuard({ ensureInitialized: () => auth.ensureInitialized() });

  // Simulate concurrent TOKEN_REFRESHED right during route resolution too
  const guardPromise = guard({
    path: '/admin/dashboard',
    fullPath: '/admin/dashboard',
    meta: { layout: 'admin', requiresAdminAuth: true },
    query: {},
  });
  setTimeout(() => {
    state.authListeners.forEach((cb) => cb('TOKEN_REFRESHED', validAal2Session));
  }, 15);

  const decision = await guardPromise;
  assert.equal(decision, true);
  assert.equal(auth.status.value, 'authenticated_aal2');
  assert.equal(auth.isAuthenticatedAal2.value, true);
  authMod.resetAdminAuthState();
});

test('Phase D.1 regression: visiting public portfolio and returning to /admin/dashboard preserves valid session, while expired sessions force re-check', async () => {
  const authMod = await loadCompiledSrcModule('src/admin/composables/useAdminAuth.ts', ROOT_DIR);
  const routesMod = await loadCompiledSrcModule('src/admin/router/adminRoutes.ts', ROOT_DIR);
  const clientMod = await loadCompiledSrcModule('src/lib/supabaseClient.ts', ROOT_DIR);
  authMod.resetAdminAuthState();

  const mutableSession = {
    user: { id: VALID_OWNER_ROW.user_id, email: VALID_OWNER_ROW.email },
    expires_at: futureEpoch(3600),
  };
  const { client, state } = createMockSupabaseClient({
    session: mutableSession,
    allowRow: VALID_OWNER_ROW,
    aalData: { currentLevel: 'aal2', nextLevel: 'aal2' },
  });

  const auth = authMod.useAdminAuth({ client });
  const guard = routesMod.createAdminRouteGuard({ ensureInitialized: () => auth.ensureInitialized() });

  // 1. Authenticated AAL2 on /admin/dashboard
  assert.equal(
    await guard({ path: '/admin/dashboard', fullPath: '/admin/dashboard', meta: { layout: 'admin', requiresAdminAuth: true }, query: {} }),
    true
  );

  // 2. User navigates to public "/" -> public guard returns true without touching admin auth, public client remains isolated
  assert.equal(
    await guard({ path: '/', fullPath: '/', meta: {}, query: {} }),
    true
  );
  const publicClient = clientMod.createIsolatedPublicClient({
    url: 'https://qyamdhztbktqdmzxbpfg.supabase.co',
    publishableKey: 'sb_publishable_demo_key_1234567890',
  });
  assert.ok(publicClient);
  assert.equal(auth.status.value, 'authenticated_aal2');
  assert.equal(state.calls.signOut, 0);

  // 3. Returning to /admin/dashboard immediately preserves access without re-login/MFA
  assert.equal(
    await guard({ path: '/admin/dashboard', fullPath: '/admin/dashboard', meta: { layout: 'admin', requiresAdminAuth: true }, query: {} }),
    true
  );

  // 4. Subsequent hard reload / fresh initialization restores AAL2 cleanly from persisted session
  authMod.resetAdminAuthState();
  const reloadedAuth = authMod.useAdminAuth({ client });
  const reloadedGuard = routesMod.createAdminRouteGuard({ ensureInitialized: () => reloadedAuth.ensureInitialized() });
  assert.equal(
    await reloadedGuard({ path: '/admin/dashboard', fullPath: '/admin/dashboard', meta: { layout: 'admin', requiresAdminAuth: true }, query: {} }),
    true
  );
  assert.equal(reloadedAuth.status.value, 'authenticated_aal2');

  // 5. If session expires in memory and backend session is now expired, next navigation fails closed
  const { client: expiredBackendClient } = createMockSupabaseClient({
    session: { ...mutableSession, expires_at: Math.floor(Date.now() / 1000) - 10 },
    allowRow: VALID_OWNER_ROW,
    aalData: { currentLevel: 'aal2', nextLevel: 'aal2' },
  });
  authMod.resetAdminAuthState();
  const expiredCheckAuth = authMod.useAdminAuth({ client: expiredBackendClient });
  assert.equal(await expiredCheckAuth.ensureInitialized(), 'anonymous');
  authMod.resetAdminAuthState();
});

test('Phase D.1: original portfolio SVG logo artwork is restored in Login, MFA, Dashboard header & sidebar foundation', () => {
  const brandLogoSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/components/AdminBrandLogo.vue'), 'utf8');
  const authShellSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/components/AdminAuthShell.vue'), 'utf8');
  const layoutSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/layouts/AdminLayout.vue'), 'utf8');
  const dashSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/pages/AdminDashboardPage.vue'), 'utf8');

  // Must embed the exact Logo.svg (1915x317) and icon.svg (754x277) viewBoxes & terracotta dot #B84A27
  assert.ok(brandLogoSrc.includes('viewBox="0 0 1915 317"'));
  assert.ok(brandLogoSrc.includes('viewBox="0 0 754 277"'));
  assert.ok(brandLogoSrc.includes('#B84A27'));
  assert.ok(brandLogoSrc.includes('currentColor'));

  // Auth shell (shared by /admin/login and /admin/mfa) and AdminLayout (wrapping dashboard) must use AdminBrandLogo
  assert.ok(authShellSrc.includes('AdminBrandLogo'));
  assert.ok(!authShellSrc.includes('>M.<'));
  assert.ok(layoutSrc.includes('AdminBrandLogo'));
  assert.ok(!layoutSrc.includes('>M.<'));
  assert.ok(dashSrc.includes('AdminLayout'));
  assert.ok(!dashSrc.includes('>M.<'));
});
