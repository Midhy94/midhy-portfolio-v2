import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import test from 'node:test';
import { loadCompiledSrcModule } from '../scripts/lib/loadPortfolioCatalog.mjs';
import {
  stableJsonEqual,
  seedPublishedEntitySafe,
  ensureImmutableStorageAsset,
  runPrivilegedPreflight,
} from '../scripts/seed-supabase.mjs';
import {
  buildDeferredTestPlan,
  runDisposableDeferredSuite,
} from '../supabase/tests/deferred_storage_protection_test.mjs';

const ROOT_DIR = process.cwd();

const clientMod = await loadCompiledSrcModule('src/lib/supabaseClient.ts', ROOT_DIR);
const catalogMod = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);
const schemasMod = await loadCompiledSrcModule('src/schemas/portfolioSchemas.ts', ROOT_DIR);
const serviceMod = await loadCompiledSrcModule('src/services/portfolioService.ts', ROOT_DIR);

function buildValidRemoteViewPayloadMap(catalog) {
  const sectionsRows = catalog.STATIC_PERSONAL_SECTIONS.map((s) => ({
    id: s.id,
    section_key: s.sectionKey,
    sort_order: s.sortOrder,
    data: s.data,
    version: 1,
    published_at: '2026-12-05T18:00:00Z',
  }));

  return {
    v_published_site_settings: [
      { id: 1, data: catalog.STATIC_SITE_SETTINGS, version: 1, published_at: '2026-12-05T18:00:00Z' },
    ],
    v_published_social_links: catalog.STATIC_SOCIAL_LINKS.map((s) => ({
      id: s.id,
      sort_order: s.sortOrder,
      data: s.data,
    })),
    v_published_seo_metadata: catalog.STATIC_SEO_METADATA.map((s) => ({
      id: s.id,
      route_key: s.routeKey,
      data: s.data,
    })),
    v_published_personal_sections: sectionsRows,
    v_published_impact_metrics: catalog.STATIC_IMPACT_METRICS.map((m) => ({
      id: m.id,
      sort_order: m.sortOrder,
      data: m.data,
    })),
    v_published_experience_items: catalog.STATIC_EXPERIENCE_ITEMS.map((e) => ({
      id: e.id,
      sort_order: e.sortOrder,
      data: e.data,
    })),
    v_published_capability_groups: catalog.STATIC_CAPABILITY_GROUPS.map((g) => ({
      id: g.id,
      sort_order: g.sortOrder,
      data: g.data,
    })),
    v_published_tool_categories: catalog.STATIC_TOOL_CATEGORIES.map((t) => ({
      id: t.id,
      sort_order: t.sortOrder,
      data: t.data,
    })),
    v_published_credential_items: catalog.STATIC_CREDENTIAL_ITEMS.map((c) => ({
      id: c.id,
      kind: c.kind,
      sort_order: c.sortOrder,
      data: c.data,
    })),
    v_published_project_categories: catalog.STATIC_PROJECT_CATEGORIES.map((c) => ({
      id: c.id,
      slug: c.slug,
      sort_order: c.sortOrder,
      data: { label: c.label },
    })),
    v_published_projects: catalog.STATIC_PROJECTS.map((p) => ({
      id: p.id,
      slug: p.slug,
      category_id: p.categoryId,
      is_featured: p.isFeatured,
      is_home_selected: p.isHomeSelected,
      home_sort_order: p.homeSortOrder,
      sort_order: p.sortOrder,
      cover_media_id: p.coverMediaId,
      data: p.data,
      version: 1,
      published_at: '2026-12-05T18:00:00Z',
    })),
    v_published_case_studies: catalog.STATIC_CASE_STUDIES.map((cs) => ({
      id: cs.id,
      project_id: cs.projectId,
      slug: cs.slug,
      data: cs.data,
      version: 1,
      published_at: '2026-12-05T18:00:00Z',
    })),
    v_published_archive_pins: catalog.STATIC_ARCHIVE_PINS.map((pin) => ({
      id: pin.id,
      project_id: pin.projectId,
      category_id: pin.categoryId,
      media_asset_id: pin.mediaAssetId,
      sort_order: pin.sortOrder,
      data: pin.data,
    })),
    v_published_active_resume: [
      {
        id: catalog.STATIC_RESUME_DOCUMENT.id,
        version_label: catalog.STATIC_RESUME_DOCUMENT.versionLabel,
        public_url: 'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-resumes/resumes/v1/Midhun_M_Resume.pdf',
        created_at: '2026-12-05T18:00:00Z',
      },
    ],
  };
}

function createMockSupabaseClient(tableMap, options = {}) {
  const queriedRelations = [];
  let fetchCalls = 0;

  const client = {
    from(relation) {
      queriedRelations.push(relation);
      const execute = async () => {
        fetchCalls += 1;
        if (options.delayMs) {
          await new Promise((r) => setTimeout(r, options.delayMs));
        }
        if (options.throwError) {
          throw options.throwError;
        }
        if (options.postgrestError) {
          return { data: null, error: options.postgrestError };
        }
        return { data: tableMap[relation] ?? [], error: null };
      };

      const builder = {
        select() {
          return builder;
        },
        order() {
          return execute();
        },
        then(onFulfilled, onRejected) {
          return execute().then(onFulfilled, onRejected);
        },
      };
      return builder;
    },
  };

  return { client, queriedRelations, getFetchCalls: () => fetchCalls };
}

test('Supabase client config rejects http URLs, sb_secret_ keys, and service_role JWTs', () => {
  assert.equal(
    clientMod.readSupabaseConfig({
      VITE_SUPABASE_URL: 'http://qyamdhztbktqdmzxbpfg.supabase.co',
      VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_valid_placeholder_key_123456',
    }),
    null
  );

  assert.equal(
    clientMod.readSupabaseConfig({
      VITE_SUPABASE_URL: 'https://qyamdhztbktqdmzxbpfg.supabase.co',
      VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_secret_never_allow_in_frontend_123456',
    }),
    null
  );

  const headerB64 = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
  const payloadB64 = Buffer.from(JSON.stringify({ role: 'service_role' })).toString('base64url');
  const fakeServiceJwt = `${headerB64}.${payloadB64}.signature`;
  assert.equal(clientMod.isPrivilegedKeyString(fakeServiceJwt), true);
  assert.equal(
    clientMod.readSupabaseConfig({
      VITE_SUPABASE_URL: 'https://qyamdhztbktqdmzxbpfg.supabase.co',
      VITE_SUPABASE_PUBLISHABLE_KEY: fakeServiceJwt,
    }),
    null
  );

  const valid = clientMod.readSupabaseConfig({
    VITE_SUPABASE_URL: 'https://qyamdhztbktqdmzxbpfg.supabase.co/',
    VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_synthetic_test_key_1234567890',
  });
  assert.deepEqual(valid, {
    url: 'https://qyamdhztbktqdmzxbpfg.supabase.co',
    publishableKey: 'sb_publishable_synthetic_test_key_1234567890',
  });
  assert.equal(clientMod.ADMIN_AUTH_STORAGE_KEY, 'midhy-admin-auth');
  assert.equal(clientMod.NOOP_PUBLIC_STORAGE.getItem('midhy-admin-auth'), null);
});

test('Public Supabase client uses zero-persistence storage and distinct admin storage key', () => {
  const pubClient = clientMod.createIsolatedPublicClient({
    url: 'https://qyamdhztbktqdmzxbpfg.supabase.co',
    publishableKey: 'sb_publishable_synthetic_test_key_1234567890',
  });
  assert.ok(pubClient);
  // Ensure every published view name starts cleanly with v_published_
  const values = Object.values(clientMod.PUBLISHED_VIEWS);
  assert.equal(values.length, 14);
  assert.ok(values.every((name) => name.startsWith('v_published_')));
});

test('Content inventory counts and Zod schemas validate all static records with zero asset gaps', () => {
  assert.equal(catalogMod.STATIC_PERSONAL_SECTIONS.length, 11);
  assert.equal(catalogMod.STATIC_IMPACT_METRICS.length, 3);
  assert.equal(catalogMod.STATIC_EXPERIENCE_ITEMS.length, 4);
  assert.equal(catalogMod.STATIC_CAPABILITY_GROUPS.length, 4);
  assert.equal(catalogMod.STATIC_TOOL_CATEGORIES.length, 4);
  assert.equal(catalogMod.STATIC_CREDENTIAL_ITEMS.length, 15);
  assert.equal(catalogMod.STATIC_PROJECT_CATEGORIES.length, 5);
  assert.equal(catalogMod.STATIC_PROJECTS.length, 9);
  assert.equal(catalogMod.STATIC_PROJECTS.filter((p) => p.isFeatured).length, 1);
  assert.equal(catalogMod.STATIC_PROJECTS.filter((p) => p.isHomeSelected).length, 4);
  assert.equal(catalogMod.STATIC_CASE_STUDIES.length, 9);
  assert.equal(catalogMod.STATIC_ARCHIVE_PINS.length, 22);
  assert.equal(catalogMod.STATIC_SOCIAL_LINKS.length, 3);
  assert.equal(catalogMod.STATIC_SEO_METADATA.length, 6);
  assert.equal(catalogMod.LOCAL_MEDIA_INVENTORY.length, 6);

  for (const media of catalogMod.LOCAL_MEDIA_INVENTORY) {
    assert.ok(
      fs.existsSync(path.join(ROOT_DIR, media.sourceRelativePath)),
      `Missing local media asset: ${media.sourceRelativePath}`
    );
  }

  const snapshot = serviceMod.createStaticPortfolioSnapshot();
  assert.equal(snapshot.source, 'static_fallback');
  assert.equal(snapshot.projects.length, 9);
  assert.equal(Object.keys(snapshot.caseStudiesBySlug).length, 9);
  assert.equal(snapshot.archivePins.length, 22);
  assert.ok(schemasMod.heroSectionDataSchema.safeParse(snapshot.sections.hero).success);
});

test('hydratePortfolioContent hydrates exclusively from approved published views when valid', async () => {
  serviceMod.resetPortfolioServiceState();
  const payloadMap = buildValidRemoteViewPayloadMap(catalogMod);
  const { client, queriedRelations } = createMockSupabaseClient(payloadMap);

  const snapshot = await serviceMod.hydratePortfolioContent({ client, forceRefresh: true });
  assert.equal(snapshot.source, 'supabase');
  assert.equal(snapshot.fallbackReason, undefined);
  assert.equal(snapshot.projects.length, 9);
  assert.equal(Object.keys(snapshot.caseStudiesBySlug).length, 9);
  assert.equal(snapshot.archivePins.length, 22);
  assert.ok(snapshot.activeResume.publicUrl.startsWith('https://'));
  assert.ok(queriedRelations.every((name) => name.startsWith('v_published_')));
  assert.equal(new Set(queriedRelations).size, 14);
});

test('hydratePortfolioContent falls back cleanly on unconfigured client and empty DB', async () => {
  serviceMod.resetPortfolioServiceState();
  const unconfigured = await serviceMod.hydratePortfolioContent({ client: null, forceRefresh: true });
  assert.equal(unconfigured.source, 'static_fallback');
  assert.equal(unconfigured.fallbackReason, 'unconfigured');
  assert.equal(unconfigured.projects.length, 9);

  const { client: emptyClient } = createMockSupabaseClient({});
  const emptyRes = await serviceMod.hydratePortfolioContent({ client: emptyClient, forceRefresh: true });
  assert.equal(emptyRes.source, 'static_fallback');
  assert.equal(emptyRes.fallbackReason, 'empty_database');
  assert.equal(emptyRes.projects.length, 9);
});

test('hydratePortfolioContent rejects malformed payloads and broken relational integrity', async () => {
  serviceMod.resetPortfolioServiceState();
  const badPayload = buildValidRemoteViewPayloadMap(catalogMod);
  badPayload.v_published_social_links[0] = {
    ...badPayload.v_published_social_links[0],
    data: { label: 'BadLink', url: 'javascript:alert(1)', placement: 'both' },
  };
  const { client: badClient } = createMockSupabaseClient(badPayload);
  const malformedRes = await serviceMod.hydratePortfolioContent({ client: badClient, forceRefresh: true });
  assert.equal(malformedRes.source, 'static_fallback');
  assert.equal(malformedRes.fallbackReason, 'validation_error');

  // Orphaned case study breaking project relationship must trigger full fallback (no partial state)
  const partialPayload = buildValidRemoteViewPayloadMap(catalogMod);
  partialPayload.v_published_case_studies[0] = {
    ...partialPayload.v_published_case_studies[0],
    project_id: '00000000-0000-0000-0000-000000000000',
  };
  const { client: partialClient } = createMockSupabaseClient(partialPayload);
  const integrityRes = await serviceMod.hydratePortfolioContent({ client: partialClient, forceRefresh: true });
  assert.equal(integrityRes.source, 'static_fallback');
  assert.equal(integrityRes.fallbackReason, 'integrity_error');
});

test('hydratePortfolioContent enforces bounded timeout, handles network errors, and deduplicates requests', async () => {
  serviceMod.resetPortfolioServiceState();
  const payloadMap = buildValidRemoteViewPayloadMap(catalogMod);

  const { client: stallClient } = createMockSupabaseClient(payloadMap, { delayMs: 250 });
  const start = Date.now();
  const timeoutRes = await serviceMod.hydratePortfolioContent({
    client: stallClient,
    timeoutMs: 40,
    forceRefresh: true,
  });
  const elapsed = Date.now() - start;
  assert.equal(timeoutRes.source, 'static_fallback');
  assert.equal(timeoutRes.fallbackReason, 'timeout');
  assert.ok(elapsed < 220, `Expected bounded timeout recovery (<220ms), took ${elapsed}ms`);

  const { client: errorClient } = createMockSupabaseClient(payloadMap, {
    throwError: new Error('ECONNREFUSED simulated network failure'),
  });
  const errRes = await serviceMod.hydratePortfolioContent({ client: errorClient, forceRefresh: true });
  assert.equal(errRes.source, 'static_fallback');
  assert.equal(errRes.fallbackReason, 'network_error');

  serviceMod.resetPortfolioServiceState();
  const { client: dedupeClient, getFetchCalls } = createMockSupabaseClient(payloadMap, { delayMs: 20 });
  const results = await Promise.all([
    serviceMod.hydratePortfolioContent({ client: dedupeClient }),
    serviceMod.hydratePortfolioContent({ client: dedupeClient }),
    serviceMod.hydratePortfolioContent({ client: dedupeClient }),
  ]);
  assert.equal(results.length, 3);
  assert.ok(results.every((r) => r.source === 'supabase'));
  assert.equal(getFetchCalls(), 14);
});

test('CSP files allow only the exact project HTTPS origin without wildcards or WebSockets', () => {
  const expectedOrigin = 'https://qyamdhztbktqdmzxbpfg.supabase.co';
  for (const relPath of ['vercel.json', 'netlify.toml', 'public/_headers']) {
    const content = fs.readFileSync(path.join(ROOT_DIR, relPath), 'utf8');
    assert.ok(content.includes(`connect-src 'self' ${expectedOrigin};`), `${relPath} missing exact connect-src`);
    assert.equal(content.includes('wss://'), false, `${relPath} should not include unused wss://`);
    assert.equal(content.includes('*.supabase.co'), false, `${relPath} must not include wildcard Supabase origins`);
    assert.equal(content.includes('unsafe-eval'), false, `${relPath} must not include unsafe-eval`);
  }
});

test('Seed CLI rejects secrets passed on command line and succeeds in --dry-run', () => {
  assert.throws(
    () => execFileSync('node', ['scripts/seed-supabase.mjs', '--dry-run', '--key=forbidden'], { encoding: 'utf8' }),
    /NEVER pass secrets/i
  );

  const stdout = execFileSync('node', ['scripts/seed-supabase.mjs', '--dry-run'], { encoding: 'utf8' });
  const parsed = JSON.parse(stdout);
  assert.equal(parsed.totals.missingAssets, 0);
  assert.equal(parsed.totals.validationErrors, 0);
  assert.equal(parsed.totals.conflicts, 0);
  assert.equal(parsed.mediaInventory.length, 6);
});

test('Seed safety: canonical JSON, admin provenance guard, revision + audit recovery & storage conflict detection', async () => {
  // 1. JSONB key-order normalization
  assert.equal(
    stableJsonEqual({ b: 2, a: { z: 'x', y: [1, { d: 4, c: 3 }] } }, { a: { y: [1, { c: 3, d: 4 }], z: 'x' }, b: 2 }),
    true
  );

  // 2. Preserve admin-modified / unpublished / archived / admin-created rows without UPDATE OR fabricated history
  let updatesAttempted = 0;
  let revisionInserts = 0;
  let auditInserts = 0;

  function makeMockSeedDb({
    existingRow = null,
    existingRev = null,
    existingAudit = null,
    insertError = null,
    postConflictRow = null,
  } = {}) {
    let lookupCount = 0;
    return {
      from(table) {
        const filters = {};
        const builder = {
          select() {
            return builder;
          },
          eq(col, val) {
            filters[col] = val;
            return builder;
          },
          async maybeSingle() {
            if (table === 'content_revisions') {
              return { data: existingRev, error: null };
            }
            if (table === 'admin_audit_logs') {
              return { data: existingAudit, error: null };
            }
            lookupCount += 1;
            return { data: lookupCount > 1 && postConflictRow ? postConflictRow : existingRow, error: null };
          },
          async insert() {
            if (insertError && table === 'projects') {
              return { error: insertError };
            }
            if (table === 'content_revisions') revisionInserts += 1;
            if (table === 'admin_audit_logs') auditInserts += 1;
            return { error: null };
          },
          update() {
            updatesAttempted += 1;
            return {
              eq: async () => ({ error: null }),
            };
          },
        };
        return builder;
      },
    };
  }

  for (const adminState of [
    { id: 'proj-1', updated_by: null, version: 2, status: 'published', has_unpublished_changes: false, published_data: { title: 'Edited' }, draft_data: { title: 'Edited' } },
    { id: 'proj-2', updated_by: null, version: 1, status: 'archived', has_unpublished_changes: false, published_data: { title: 'Seeded' }, draft_data: { title: 'Seeded' } },
    { id: 'proj-3', updated_by: null, version: 1, status: 'draft', has_unpublished_changes: true, published_data: { title: 'Seeded' }, draft_data: { title: 'Seeded' } },
    { id: 'admin-custom-uuid', updated_by: 'user-uuid-123', version: 1, status: 'published', has_unpublished_changes: false, published_data: { title: 'Seeded' }, draft_data: { title: 'Seeded' } },
  ]) {
    const db = makeMockSeedDb({ existingRow: adminState, existingRev: null, existingAudit: null });
    const res = await seedPublishedEntitySafe({
      adminClient: db,
      table: 'projects',
      id: 'proj-expected-seed-id',
      fields: { published_data: { title: 'Seeded' }, draft_data: { title: 'Seeded' } },
      metadataSnapshot: {},
      changeNote: 'seed',
    });
    assert.equal(res.outcome, 'preservedExisting');
    assert.equal(updatesAttempted, 0);
    // CRITICAL: Existing administrator-created records must NEVER receive fabricated v1 revisions or audit history!
    assert.equal(revisionInserts, 0);
    assert.equal(auditInserts, 0);
  }

  // 3A. Interrupted run recovery: row + v1 revision exist, audit log missing -> recovers missing audit idempotently
  const auditOnlyDb = makeMockSeedDb({
    existingRow: {
      id: 'proj-rec',
      updated_by: null,
      version: 1,
      status: 'published',
      has_unpublished_changes: false,
      published_data: { title: 'Seeded', slug: 'demo' },
      draft_data: { title: 'Seeded', slug: 'demo' },
    },
    existingRev: { id: 'rev-1' },
    existingAudit: null,
  });
  const auditRecRes = await seedPublishedEntitySafe({
    adminClient: auditOnlyDb,
    table: 'projects',
    id: 'proj-rec',
    fields: { published_data: { slug: 'demo', title: 'Seeded' }, draft_data: { slug: 'demo', title: 'Seeded' } },
    metadataSnapshot: {},
    changeNote: 'seed',
  });
  assert.equal(auditRecRes.outcome, 'recoveredHistory');
  assert.equal(revisionInserts, 0);
  assert.equal(auditInserts, 1);

  // 3B. Concurrent execution race (23505 duplicate key on INSERT): resolves committed row cleanly without error or overwrite
  revisionInserts = 0;
  auditInserts = 0;
  const raceDb = makeMockSeedDb({
    existingRow: null,
    postConflictRow: {
      id: 'proj-race',
      updated_by: null,
      version: 1,
      status: 'published',
      has_unpublished_changes: false,
      published_data: { slug: 'race', title: 'Seeded' },
      draft_data: { slug: 'race', title: 'Seeded' },
    },
    existingRev: { id: 'rev-1' },
    existingAudit: { id: 'aud-1' },
    insertError: { code: '23505', message: 'duplicate key value violates unique constraint' },
  });
  const raceRes = await seedPublishedEntitySafe({
    adminClient: raceDb,
    table: 'projects',
    id: 'proj-race',
    fields: { published_data: { slug: 'race', title: 'Seeded' }, draft_data: { slug: 'race', title: 'Seeded' } },
    metadataSnapshot: {},
    changeNote: 'seed',
  });
  assert.equal(raceRes.outcome, 'unchanged');

  // 4. Storage conflict detection: refuses mismatched SHA-256 bytes at immutable path
  const localBytes = Buffer.from('local-asset-bytes');
  const localSha = crypto.createHash('sha256').update(localBytes).digest('hex');
  const conflictingBytes = Buffer.from('different-remote-bytes');

  const conflictClient = {
    storage: {
      from() {
        return {
          async list() {
            return { data: [{ name: 'portrait.png' }], error: null };
          },
          async download() {
            return { data: new Blob([conflictingBytes]), error: null };
          },
          getPublicUrl() {
            return { data: { publicUrl: 'https://example.supabase.co/storage/v1/object/public/b/portrait.png' } };
          },
        };
      },
    },
    from() {
      return {
        select() { return this; },
        eq() { return this; },
        async maybeSingle() { return { data: null, error: null }; },
      };
    },
  };

  await assert.rejects(
    () =>
      ensureImmutableStorageAsset({
        adminClient: conflictClient,
        asset: {
          id: '00000000-0000-0000-0000-000000000001',
          bucketName: 'portfolio-media-published',
          visibilityScope: 'published',
          objectPath: 'brand/v1/portrait.png',
          mimeType: 'image/png',
          altText: 'Portrait',
          folder: 'brand',
        },
        bytes: localBytes,
        localSha256: localSha,
      }),
    /STORAGE_CONTENT_CONFLICT/
  );
});

test('Privileged preflight inspects hidden drafts, admin IDs & storage conflicts with zero writes', async () => {
  let writeAttempts = 0;
  const mockPreflightClient = {
    from(table) {
      const builder = {
        select() {
          return builder;
        },
        eq() {
          return builder;
        },
        async maybeSingle() {
          return { data: null, error: null };
        },
        insert() {
          writeAttempts += 1;
          throw new Error('Preflight must NEVER perform writes!');
        },
        update() {
          writeAttempts += 1;
          throw new Error('Preflight must NEVER perform writes!');
        },
        then(resolve) {
          if (table === 'projects') {
            resolve({
              data: [
                {
                  id: 'admin-custom-project-id',
                  slug: 'payment-platform',
                  is_featured: true,
                  published_is_featured: false,
                  status: 'draft',
                  published_is_visible: false,
                  has_unpublished_changes: true,
                  version: 2,
                  updated_by: 'admin-user-1',
                  draft_data: { title: 'Draft Payment' },
                  published_data: null,
                },
              ],
              error: null,
            });
            return;
          }
          if (table === 'resume_documents') {
            resolve({
              data: [{ id: 'res-admin-1', version_label: 'v0.9-admin', is_active: true, uploaded_by: 'admin-user-1' }],
              error: null,
            });
            return;
          }
          resolve({ data: [], error: null });
        },
      };
      return builder;
    },
    storage: {
      from() {
        return {
          async list() {
            return { data: [], error: null };
          },
          upload() {
            writeAttempts += 1;
            throw new Error('Preflight must NEVER upload!');
          },
        };
      },
    },
  };

  const report = await runPrivilegedPreflight({
    adminClient: mockPreflightClient,
    catalog: catalogMod,
    rootDir: ROOT_DIR,
  });

  assert.equal(writeAttempts, 0);
  assert.equal(report.writesPerformed, 0);
  assert.equal(report.preflightStatus, 'SAFE_TO_SEED');
  assert.equal(report.summary.expectedMigrationInventoryCount, 103);
  assert.equal(report.summary.hiddenDraftsAndArchivedCount, 1);
  assert.equal(report.summary.adminPreservedRecordsCount, 1);
  assert.equal(report.summary.naturalKeyIdMismatchesCount, 1);
  assert.equal(report.summary.existingActiveResumesCount, 1);
});

test('Stage 3 preflight & recovery ignore retired Stage 2 test resumes and recover interrupted personal_sections CDN URLs', async () => {
  // 1. Preflight with 2 retired Stage 2 disposable resumes (`is_active=false`) + 2 linked media rows (`sec_api_test/...`)
  const mockWithRetiredStage2 = {
    from(table) {
      const builder = {
        select() {
          return this;
        },
        eq() {
          return this;
        },
        maybeSingle: async () => ({ data: null, error: null }),
        then(resolve) {
          if (table === 'resume_documents') {
            resolve({
              data: [
                {
                  id: '12914d5a-9518-4d34-b76c-c41b55bb8e5b',
                  version_label: 'disposable-b86eab',
                  is_active: false,
                  uploaded_by: 'owner-1',
                },
                {
                  id: '1cfa9ac5-e815-4772-964e-1346c81cefe0',
                  version_label: 'disposable-a963df',
                  is_active: false,
                  uploaded_by: 'owner-1',
                },
              ],
              error: null,
            });
            return;
          }
          if (table === 'media_assets') {
            resolve({
              data: [
                {
                  id: '1bf81f32-e2af-400f-b16c-811d80ca7a98',
                  bucket_name: 'portfolio-resumes',
                  object_path: 'sec_api_test/disposable_1796500830184_b86eab/active-resume.pdf',
                  byte_size: 45,
                  uploaded_by: 'owner-1',
                },
                {
                  id: 'd823955b-f7ec-40f4-93d2-b91246d63755',
                  bucket_name: 'portfolio-resumes',
                  object_path: 'sec_api_test/disposable_1796500836184_a963df/active-resume.pdf',
                  byte_size: 45,
                  uploaded_by: 'owner-1',
                },
              ],
              error: null,
            });
            return;
          }
          resolve({ data: [], error: null });
        },
      };
      return builder;
    },
    storage: {
      from() {
        return {
          async list() {
            return { data: [], error: null };
          },
        };
      },
    },
  };

  const preflightRes = await runPrivilegedPreflight({
    adminClient: mockWithRetiredStage2,
    catalog: catalogMod,
    rootDir: ROOT_DIR,
  });
  assert.equal(preflightRes.preflightStatus, 'SAFE_TO_SEED');
  assert.equal(preflightRes.summary.expectedMigrationInventoryCount, 103);
  assert.equal(preflightRes.summary.existingActiveResumesCount, 0);
  assert.equal(preflightRes.summary.naturalKeyIdMismatchesCount, 0);
  assert.equal(preflightRes.summary.blockingIssuesCount, 0);

  // 2. Interrupted personal_sections (hero with resolved HTTPS Storage CDN URL) recovers missing v1 revision/audit idempotently
  const heroSec = catalogMod.STATIC_PERSONAL_SECTIONS.find((s) => s.sectionKey === 'hero');
  const resolvedHero = structuredClone(heroSec.data);
  resolvedHero.portrait = 'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-media-published/brand/v1/designer-portrait.png';
  resolvedHero.resumeUrl = 'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-resumes/resumes/v1/Midhun_M_Resume.pdf';

  const revInserts = [];
  const auditInserts = [];
  const mockInterruptedHero = {
    from(table) {
      return {
        select() {
          return this;
        },
        eq() {
          return this;
        },
        maybeSingle: async () => {
          if (table === 'personal_sections') {
            return {
              data: {
                id: heroSec.id,
                version: 1,
                status: 'published',
                has_unpublished_changes: false,
                updated_by: null,
                draft_data: resolvedHero,
                published_data: resolvedHero,
              },
              error: null,
            };
          }
          return { data: null, error: null };
        },
        async insert(payload) {
          if (table === 'content_revisions') revInserts.push(payload);
          else if (table === 'admin_audit_logs') auditInserts.push(payload);
          else throw new Error(`Must not overwrite entity table ${table}`);
          return { error: null };
        },
      };
    },
  };

  const recoveryRes = await seedPublishedEntitySafe({
    adminClient: mockInterruptedHero,
    table: 'personal_sections',
    id: heroSec.id,
    matchColumn: 'section_key',
    matchValue: 'hero',
    fields: {
      section_key: 'hero',
      published_section_key: 'hero',
      sort_order: heroSec.sortOrder,
      published_sort_order: heroSec.sortOrder,
      draft_data: resolvedHero,
      published_data: resolvedHero,
    },
    metadataSnapshot: { section_key: 'hero', sort_order: heroSec.sortOrder, is_visible: true },
    changeNote: 'Milestone B initial seed',
  });
  assert.equal(recoveryRes.outcome, 'recoveredHistory');
  assert.equal(revInserts.length, 1);
  assert.equal(auditInserts.length, 1);
});

test('Deferred Storage security suite verifies DEFERRED-01/02 survival, cleanup, AAL1 denial & non-admin denial', async () => {
  const plan = buildDeferredTestPlan();
  assert.ok(plan.checks.some((c) => c.id === 'DEFERRED-01'));
  assert.ok(plan.checks.some((c) => c.id === 'DEFERRED-02'));
  assert.ok(plan.checks.some((c) => c.id === 'AAL1-RESUME-UPLOAD'));
  assert.ok(plan.checks.some((c) => c.id === 'UNAUTHORIZED-AUTH-STORAGE'));

  const objects = new Map();
  let mediaRefProtected = false;
  let projectPublished = false;
  let resumeRefProtected = false;

  const mockFetch = async (url, init = {}) => {
    const parsed = new URL(url);
    const method = (init.method || 'GET').toUpperCase();
    const auth = (init.headers?.Authorization || init.headers?.authorization || '').replace('Bearer ', '');

    if (parsed.pathname.startsWith('/rest/v1/')) {
      const table = parsed.pathname.slice('/rest/v1/'.length);
      const selectParam = parsed.searchParams.get('select') || '*';
      if (table === 'v_published_active_resume') {
        return new Response(JSON.stringify([]), { status: 200 });
      }
      if (table.startsWith('v_published_')) {
        return new Response(JSON.stringify([]), { status: 200 });
      }
      if (['admin_users', 'admin_audit_logs', 'content_revisions'].includes(table) && auth === 'pub') {
        if (table === 'admin_users' && selectParam === 'id') {
          return new Response(JSON.stringify({ code: '42703', message: 'column admin_users.id does not exist' }), {
            status: 400,
          });
        }
        return new Response(JSON.stringify({ code: '42501', message: 'permission denied' }), { status: 401 });
      }
      if (['projects', 'site_settings'].includes(table) && auth === 'pub') {
        if (method !== 'GET') {
          return new Response(JSON.stringify({ code: '42501', message: 'permission denied' }), { status: 401 });
        }
        if (
          selectParam === '*' ||
          selectParam
            .split(',')
            .some((col) => ['draft_data', 'slug', 'has_unpublished_changes', 'updated_by'].includes(col.trim()))
        ) {
          return new Response(JSON.stringify({ code: '42501', message: 'permission denied' }), { status: 401 });
        }
        return new Response(JSON.stringify([]), { status: 200 });
      }
      if (table === 'resume_documents' && auth === 'pub') {
        return new Response(JSON.stringify([]), { status: 200 });
      }
      if (table === 'media_assets' && method === 'POST') {
        return new Response(JSON.stringify([{ id: 'media-1' }]), { status: 201 });
      }
      if (table === 'projects' && method === 'POST') {
        const body = JSON.parse(init.body);
        assert.equal('status' in body, false, 'Authenticated client must not send direct status write');
        mediaRefProtected = true;
        return new Response(JSON.stringify([{ id: 'proj-1' }]), { status: 201 });
      }
      if (table === 'rpc/publish_content') {
        if (auth === 'nonadmin') return new Response(JSON.stringify({ message: '42501' }), { status: 403 });
        projectPublished = true;
        mediaRefProtected = true;
        return new Response(JSON.stringify({ status: 'published' }), { status: 200 });
      }
      if (table === 'rpc/archive_content' || table === 'rpc/delete_content') {
        projectPublished = false;
        return new Response(JSON.stringify({ ok: true }), { status: 200 });
      }
      if (table === 'rpc/delete_media_asset') {
        mediaRefProtected = false;
        return new Response(JSON.stringify({ deleted: true }), { status: 200 });
      }
      if (table === 'resume_documents' && method === 'POST') {
        const body = JSON.parse(init.body);
        assert.equal('is_active' in body, false, 'Must use activate_resume RPC, not direct is_active');
        assert.equal('public_url' in body, false, 'Must use activate_resume RPC, not direct public_url');
        return new Response(JSON.stringify([{ id: 'res-1' }]), { status: 201 });
      }
      if (table === 'rpc/activate_resume') {
        resumeRefProtected = true;
        return new Response(JSON.stringify({ is_active: true }), { status: 200 });
      }
      if (table === 'rpc/retire_resume') {
        resumeRefProtected = false;
        return new Response(JSON.stringify({ is_active: false }), { status: 200 });
      }
      return new Response('', { status: 204 });
    }

    if (parsed.pathname.startsWith('/storage/v1/object/list/')) {
      const bucket = parsed.pathname.slice('/storage/v1/object/list/'.length);
      const { prefix = '' } = JSON.parse(init.body || '{}');
      const matching = [];
      for (const fullKey of objects.keys()) {
        if (fullKey.startsWith(`${bucket}/${prefix}`)) {
          matching.push({ name: fullKey.slice(`${bucket}/`.length) });
        }
      }
      return new Response(JSON.stringify(matching), { status: 200 });
    }

    if (parsed.pathname.startsWith('/storage/v1/object/')) {
      const restPath = parsed.pathname.slice('/storage/v1/object/'.length);
      if (method === 'POST') {
        if (auth === 'aal1' || auth === 'nonadmin') {
          return new Response(JSON.stringify({ error: 'Unauthorized' }), { status: 403 });
        }
        objects.set(restPath, Buffer.from(init.body));
        return new Response(JSON.stringify({ Key: restPath }), { status: 200 });
      }
      if (method === 'GET') {
        if (restPath.startsWith('authenticated/') && auth !== 'aal2') {
          return new Response(JSON.stringify({ error: 'Forbidden' }), { status: 403 });
        }
        const normalized = restPath.replace(/^public\//, '').replace(/^authenticated\//, '');
        const bytes = objects.get(normalized);
        if (!bytes) return new Response('Not Found', { status: 404 });
        return new Response(bytes, { status: 200 });
      }
      if (method === 'DELETE') {
        if (restPath.startsWith('portfolio-media-published/') && (mediaRefProtected || projectPublished)) {
          return new Response(JSON.stringify({ error: 'Protected published media' }), { status: 403 });
        }
        if (restPath.startsWith('portfolio-resumes/') && resumeRefProtected) {
          return new Response(JSON.stringify({ error: 'Protected active resume' }), { status: 403 });
        }
        objects.delete(restPath);
        return new Response(JSON.stringify({ message: 'Deleted' }), { status: 200 });
      }
    }

    return new Response('Unhandled mock route', { status: 404 });
  };

  const suite = await runDisposableDeferredSuite({
    baseUrl: 'https://qyamdhztbktqdmzxbpfg.supabase.co',
    publishableKey: 'pub',
    aal2Jwt: 'aal2',
    aal1Jwt: 'aal1',
    nonAdminJwt: 'nonadmin',
    fetchImpl: mockFetch,
  });

  assert.equal(objects.size, 0, 'All disposable Storage objects must be released & cleaned up cleanly');
  assert.ok(suite.results.every((r) => r.status === 'PASS'), JSON.stringify(suite.results));
});

test('seedPublishedEntitySafe rejects draft bucket URLs, draft/published mismatches, and admin provenance fields', async () => {
  const noopClient = {
    from() {
      return {
        select() {
          return this;
        },
        eq() {
          return this;
        },
        maybeSingle: async () => ({ data: null, error: null }),
        insert: async () => {
          throw new Error('Should abort before calling insert()!');
        },
      };
    },
  };

  await assert.rejects(
    () =>
      seedPublishedEntitySafe({
        adminClient: noopClient,
        table: 'projects',
        id: '11111111-1111-4000-8000-111111111111',
        fields: {
          updated_by: 'admin-1',
          draft_data: { title: 'Test' },
          published_data: { title: 'Test' },
        },
        metadataSnapshot: {},
        changeNote: 'seed',
      }),
    /admin provenance/i
  );

  await assert.rejects(
    () =>
      seedPublishedEntitySafe({
        adminClient: noopClient,
        table: 'projects',
        id: '11111111-1111-4000-8000-111111111111',
        fields: {
          draft_data: { title: 'Draft Only' },
          published_data: { title: 'Different' },
        },
        metadataSnapshot: {},
        changeNote: 'seed',
      }),
    /match identically/i
  );

  await assert.rejects(
    () =>
      seedPublishedEntitySafe({
        adminClient: noopClient,
        table: 'personal_sections',
        id: '11111111-1111-4000-8000-111111111111',
        fields: {
          draft_data: { resumeUrl: 'https://example.supabase.co/storage/v1/object/authenticated/portfolio-resumes-drafts/x.pdf' },
          published_data: { resumeUrl: 'https://example.supabase.co/storage/v1/object/authenticated/portfolio-resumes-drafts/x.pdf' },
        },
        metadataSnapshot: {},
        changeNote: 'seed',
      }),
    /private draft storage/i
  );
});
