import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { loadCompiledSrcModule } from '../scripts/lib/loadPortfolioCatalog.mjs';

const ROOT_DIR = process.cwd();

function createMockAdminCmsClient(options = {}) {
  const rpcCalls = [];
  const mutations = [];
  const rowsByTable = structuredClone(options.rowsByTable ?? {});

  return {
    rpcCalls,
    mutations,
    from(table) {
      let lookupId = null;
      const filters = [];

      const builder = {
        select() {
          return builder;
        },
        eq(col, val) {
          filters.push([col, val]);
          if (col === 'id') lookupId = val;
          return builder;
        },
        order() {
          return builder;
        },
        limit() {
          return builder;
        },
        insert(payload) {
          mutations.push({ op: 'insert', table, payload });
          const created = {
            id: payload.id ?? '33333333-3333-4333-8333-000000000099',
            status: 'draft',
            is_visible: payload.is_visible ?? true,
            published_is_visible: null,
            version: 1,
            has_unpublished_changes: true,
            created_at: '2026-12-06T12:00:00Z',
            updated_at: '2026-12-06T12:00:00Z',
            published_at: null,
            sort_order: payload.sort_order ?? 1,
            published_sort_order: null,
            section_key: payload.section_key ?? null,
            route_key: payload.route_key ?? null,
            kind: payload.kind ?? null,
            published_kind: null,
            draft_data: payload.draft_data,
            published_data: null,
          };
          rowsByTable[table] = [...(rowsByTable[table] ?? []), created];
          return {
            select() {
              return {
                single() {
                  return Promise.resolve({ data: created, error: null });
                },
              };
            },
          };
        },
        single() {
          const tableRows = rowsByTable[table] ?? [];
          const found = tableRows.find((r) => String(r.id) === String(lookupId)) ?? tableRows[0] ?? null;
          if (!found) {
            return Promise.resolve({ data: null, error: { code: 'PGRST116', message: 'Not found' } });
          }
          return Promise.resolve({ data: found, error: null });
        },
        then(resolve, reject) {
          let list = rowsByTable[table] ?? [];
          for (const [col, val] of filters) {
            list = list.filter((r) => r[col] === val);
          }
          return Promise.resolve({ data: list, error: null }).then(resolve, reject);
        },
      };
      return builder;
    },
    async rpc(fnName, params) {
      rpcCalls.push({ fnName, params });
      if (options.rpcError && options.rpcError.fnName === fnName) {
        return { data: null, error: options.rpcError.error };
      }

      const table = params.p_table;
      const id = params.p_id;
      const list = rowsByTable[table] ?? [];
      const idx = list.findIndex((r) => String(r.id) === String(id));

      if (idx >= 0) {
        const cur = list[idx];
        if (fnName === 'save_draft_guarded') {
          cur.draft_data = structuredClone(params.p_draft_data);
          if (params.p_is_visible !== null && params.p_is_visible !== undefined) {
            cur.is_visible = params.p_is_visible;
          }
          cur.has_unpublished_changes = true;
          cur.updated_at = '2026-12-06T12:05:00Z';
        } else if (fnName === 'publish_content_guarded') {
          cur.status = 'published';
          cur.published_data = structuredClone(cur.draft_data);
          cur.published_is_visible = cur.is_visible;
          cur.has_unpublished_changes = false;
          cur.version = (cur.version ?? 1) + 1;
          cur.published_at = '2026-12-06T12:06:00Z';
          cur.updated_at = '2026-12-06T12:06:00Z';
        } else if (fnName === 'discard_draft_guarded') {
          cur.draft_data = structuredClone(cur.published_data);
          cur.has_unpublished_changes = false;
        } else if (fnName === 'unpublish_content' || fnName === 'unpublish_content_guarded') {
          cur.status = 'draft';
          cur.published_is_visible = false;
        } else if (fnName === 'archive_content' || fnName === 'archive_content_guarded') {
          cur.status = 'archived';
          cur.published_is_visible = false;
        } else if (fnName === 'delete_content' || fnName === 'delete_content_guarded') {
          list.splice(idx, 1);
        } else if (fnName === 'restore_revision' || fnName === 'restore_revision_guarded') {
          cur.has_unpublished_changes = true;
        } else if (fnName === 'reorder_items' || fnName === 'reorder_items_guarded') {
          // batch reorder tracked via rpcCalls
        }
      }
      return { data: { ok: true }, error: null };
    },
  };
}

test('Phase D.3: Release gate defaults fail-closed and blocks all write operations', async () => {
  const gateMod = await loadCompiledSrcModule('src/admin/config/releaseGate.ts', ROOT_DIR);
  const svcMod = await loadCompiledSrcModule('src/admin/services/adminContentService.ts', ROOT_DIR);

  assert.equal(gateMod.isAdminMutationsEnabled({}), false);
  assert.equal(gateMod.isAdminMutationsEnabled({ VITE_ENABLE_ADMIN_MUTATIONS: 'false' }), false);
  assert.equal(gateMod.isAdminMutationsEnabled({ VITE_ENABLE_ADMIN_MUTATIONS: 'true' }), true);
  assert.throws(() => gateMod.assertAdminMutationsEnabled({}), /Migration 008/i);

  const client = createMockAdminCmsClient({
    rowsByTable: {
      impact_metrics: [
        {
          id: '11111111-1111-4111-8111-000000000001',
          status: 'published',
          is_visible: true,
          published_is_visible: true,
          version: 1,
          has_unpublished_changes: false,
          sort_order: 1,
          published_sort_order: 1,
          updated_at: '2026-12-06T10:00:00Z',
          draft_data: { value: '8+', label: 'Years Crafting Products' },
          published_data: { value: '8+', label: 'Years Crafting Products' },
        },
      ],
    },
  });

  // Read works cleanly even while release gate is locked
  const rows = await svcMod.fetchCmsRecords('impact_metrics', client);
  assert.equal(rows.length, 1);

  const lockedEnv = { VITE_ENABLE_ADMIN_MUTATIONS: 'false' };
  await assert.rejects(
    () =>
      svcMod.saveCmsDraft(
        'impact_metrics',
        rows[0],
        { draftData: { value: '9+', label: 'Years Crafting Products' } },
        { client, envOverride: lockedEnv }
      ),
    (err) => err.category === 'release_gate' && err.code === 'RELEASE_GATE_LOCKED'
  );
  await assert.rejects(
    () => svcMod.publishCmsRecord('impact_metrics', rows[0], '', { client, envOverride: lockedEnv }),
    (err) => err.category === 'release_gate'
  );
  await assert.rejects(
    () => svcMod.reorderCmsRecords('impact_metrics', [rows[0]], { client, envOverride: lockedEnv }),
    (err) => err.category === 'release_gate'
  );

  // Zero RPC calls or table mutations dispatched while locked
  assert.equal(client.rpcCalls.length, 0);
  assert.equal(client.mutations.length, 0);
});

test('Phase D.3: Zod validation covers all D.3 content schemas and rejects draft buckets & unsafe URLs', async () => {
  const svcMod = await loadCompiledSrcModule('src/admin/services/adminContentService.ts', ROOT_DIR);
  const catalog = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);

  // Valid catalog baseline across all 11 personal_sections
  for (const section of catalog.STATIC_PERSONAL_SECTIONS) {
    const res = svcMod.validateCmsPayload('personal_sections', section.data, {
      sectionKey: section.sectionKey,
    });
    assert.equal(res.valid, true, `Expected valid catalog section ${section.sectionKey}: ${res.issueList.join('; ')}`);
  }

  // Site settings valid & invalid email / palette checks
  assert.equal(svcMod.validateCmsPayload('site_settings', catalog.STATIC_SITE_SETTINGS).valid, true);
  const badSite = structuredClone(catalog.STATIC_SITE_SETTINGS);
  badSite.contactEmail = 'not-an-email';
  badSite.heroStagePalettes.home = ['#ffffff']; // min 2
  const siteErr = svcMod.validateCmsPayload('site_settings', badSite);
  assert.equal(siteErr.valid, false);
  assert.ok(siteErr.fieldErrors.contactEmail);
  assert.ok(siteErr.fieldErrors['heroStagePalettes.home']);

  // Draft storage bucket blocking
  const heroBad = structuredClone(catalog.STATIC_PERSONAL_SECTIONS.find((s) => s.sectionKey === 'hero').data);
  heroBad.portrait = 'https://example.supabase.co/storage/v1/object/public/portfolio-media-drafts/test.png';
  const heroDraftBucketRes = svcMod.validateCmsPayload('personal_sections', heroBad, { sectionKey: 'hero' });
  assert.equal(heroDraftBucketRes.valid, false);
  assert.ok(heroDraftBucketRes.issueList.some((m) => m.includes('Private draft storage bucket')));

  // Unsafe javascript / protocol-relative URLs
  const socialBad = { label: 'LinkedIn', url: 'javascript:alert(1)', placement: 'both' };
  assert.equal(svcMod.validateCmsPayload('social_links', socialBad).valid, false);

  // SEO limits
  assert.equal(
    svcMod.validateCmsPayload('seo_metadata', { meta_title: 'x'.repeat(81), meta_description: 'ok' }, { routeKey: '/' }).valid,
    false
  );

  // All 4 credential kinds
  for (const cred of catalog.STATIC_CREDENTIAL_ITEMS) {
    assert.equal(
      svcMod.validateCmsPayload('credential_items', cred.data, { kind: cred.kind }).valid,
      true,
      `Expected valid credential ${cred.kind}`
    );
  }
});

test('Phase D.3: Optimistic save/publish/discard/reorder RPC workflows & 40001 conflict handling', async () => {
  const svcMod = await loadCompiledSrcModule('src/admin/services/adminContentService.ts', ROOT_DIR);
  const openEnv = { VITE_ENABLE_ADMIN_MUTATIONS: 'true' };

  const expRow = {
    id: '22222222-2222-4222-8222-000000000001',
    status: 'published',
    is_visible: true,
    published_is_visible: true,
    version: 3,
    has_unpublished_changes: false,
    sort_order: 1,
    published_sort_order: 1,
    created_at: '2026-12-06T09:00:00Z',
    updated_at: '2026-12-06T10:00:00Z',
    published_at: '2026-12-06T10:00:00Z',
    draft_data: {
      slugKey: 'acme',
      company: 'Acme Co',
      period: '2024',
      role: 'Staff Designer',
      description: 'Led design systems and core onboarding flows across flagship web apps.',
      highlights: ['Design system tokens', 'Accessibility uplift'],
    },
    published_data: {
      slugKey: 'acme',
      company: 'Acme Co',
      period: '2024',
      role: 'Staff Designer',
      description: 'Led design systems and core onboarding flows across flagship web apps.',
      highlights: ['Design system tokens', 'Accessibility uplift'],
    },
  };

  const client = createMockAdminCmsClient({ rowsByTable: { experience_items: [expRow] } });
  const initial = (await svcMod.fetchCmsRecords('experience_items', client))[0];

  const updatedDraftPayload = structuredClone(initial.draftData);
  updatedDraftPayload.role = 'Principal Product Designer';

  const saved = await svcMod.saveCmsDraft(
    'experience_items',
    initial,
    { draftData: updatedDraftPayload, isVisible: true, sortOrder: 1 },
    { client, envOverride: openEnv }
  );
  assert.equal(saved.hasUnpublishedChanges, true);
  assert.equal(client.rpcCalls[0].fnName, 'save_draft_guarded');
  assert.equal(client.rpcCalls[0].params.p_expected_version, 3);
  assert.equal(client.rpcCalls[0].params.p_expected_updated_at, '2026-12-06T10:00:00Z');

  const diffs = svcMod.computeRecordDiff(saved.publishedData, saved.draftData);
  assert.equal(diffs.length, 1);
  assert.equal(diffs[0].path, 'role');
  assert.equal(diffs[0].before, 'Staff Designer');
  assert.equal(diffs[0].after, 'Principal Product Designer');

  const published = await svcMod.publishCmsRecord('experience_items', saved, 'Role upgrade', {
    client,
    envOverride: openEnv,
  });
  assert.equal(published.version, 4);
  assert.equal(published.hasUnpublishedChanges, false);
  assert.equal(published.publishedData.role, 'Principal Product Designer');

  // Verify unpublish_content_guarded, archive_content_guarded, reorder_items_guarded, restore_revision_guarded, delete_content_guarded
  const unpublished = await svcMod.unpublishCmsRecord('experience_items', published, { client, envOverride: openEnv });
  assert.equal(unpublished.status, 'draft');
  assert.equal(client.rpcCalls.at(-1).fnName, 'unpublish_content_guarded');
  assert.equal(client.rpcCalls.at(-1).params.p_expected_version, 4);

  const archived = await svcMod.archiveCmsRecord('experience_items', unpublished, 'Retired role', {
    client,
    envOverride: openEnv,
  });
  assert.equal(archived.status, 'archived');
  assert.equal(client.rpcCalls.at(-1).fnName, 'archive_content_guarded');
  assert.equal(client.rpcCalls.at(-1).params.p_note, 'Retired role');

  await svcMod.reorderCmsRecords('experience_items', [archived], { client, envOverride: openEnv });
  const reorderCall = client.rpcCalls.at(-1);
  assert.equal(reorderCall.fnName, 'reorder_items_guarded');
  assert.deepEqual(reorderCall.params.p_ids, [archived.id]);
  assert.deepEqual(reorderCall.params.p_expected_versions[archived.id], {
    version: archived.version,
    updated_at: archived.updatedAt,
  });

  await svcMod.restoreCmsRevision('experience_items', '44444444-4444-4444-8444-000000000001', archived, {
    client,
    envOverride: openEnv,
  });
  assert.equal(client.rpcCalls.at(-1).fnName, 'restore_revision_guarded');

  await svcMod.deleteCmsRecord('experience_items', archived, { client, envOverride: openEnv });
  assert.equal(client.rpcCalls.at(-1).fnName, 'delete_content_guarded');
  assert.equal((await svcMod.fetchCmsRecords('experience_items', client)).length, 0);

  // 40001 conflict classification
  const conflictClient = createMockAdminCmsClient({
    rowsByTable: { experience_items: [expRow] },
    rpcError: { fnName: 'save_draft_guarded', error: { code: '40001', message: 'serialization_failure: concurrent edit' } },
  });
  await assert.rejects(
    () =>
      svcMod.saveCmsDraft(
        'experience_items',
        initial,
        { draftData: updatedDraftPayload },
        { client: conflictClient, envOverride: openEnv }
      ),
    (err) => err.category === 'conflict' && err.code === '40001'
  );
});

test('Phase D.3: Router lazy isolation, sidebar gating (D.4/D.5 locked), public isolation, and Stage 5 artifacts', () => {
  const routerSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/router/index.ts'), 'utf8');
  for (const r of ['/admin/personal', '/admin/experience', '/admin/credentials', '/admin/skills', '/admin/seo', '/admin/settings']) {
    assert.ok(routerSrc.includes(`path: '${r}'`), `Missing lazy route ${r}`);
  }
  assert.equal(/import\s+.*from\s+['"]@\/admin/.test(routerSrc), false, 'Router must never eagerly import src/admin modules');

  const layoutSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/layouts/AdminLayout.vue'), 'utf8');
  assert.ok(layoutSrc.includes("id: 'archive', label: 'Archive Pins', phase: 'D.4'"));
  assert.ok(layoutSrc.includes("id: 'case-studies', label: 'Case Studies', phase: 'D.4'"));
  assert.ok(layoutSrc.includes("id: 'media', label: 'Media Library', phase: 'D.5'"));

  // Check zero v-html across all admin source files
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.name.endsWith('.vue') || entry.name.endsWith('.ts')) {
        const text = fs.readFileSync(full, 'utf8');
        assert.equal(text.includes('v-html'), false, `Unsafe v-html found in ${full}`);
        assert.equal(text.includes('.innerHTML'), false, `Unsafe innerHTML found in ${full}`);
      }
    }
  };
  walk(path.join(ROOT_DIR, 'src/admin'));

  // Stage 5 migration 008 files & review zip present
  for (const rel of [
    'supabase/migrations/008_publication_schema_integrity.sql',
    'supabase/operations/stage5_m008_validation/040_m008_preflight_verification.sql',
    'supabase/operations/stage5_m008_validation/041_m008_post_migration_verification.sql',
    'supabase/operations/stage5_m008_validation/042_m008_rollback.sql',
    'supabase/operations/stage5_m008_validation/HOSTED_EXECUTION_GUIDE.md',
    'supabase/tests/m008_publication_schema_integrity.test.sql',
    'supabase/tests/m008_concurrency_multi_connection.mjs',
    'docs/admin/STAGE5_M008_EXECUTION_REVIEW_PACKAGE.md',
    'docs/admin/STAGE5_M008_SCHEMA_PARITY_MATRIX.md',
    'stage5-m008-validation-review.zip',
  ]) {
    assert.ok(fs.existsSync(path.join(ROOT_DIR, rel)), `Missing Stage 5 deliverable: ${rel}`);
  }
});
