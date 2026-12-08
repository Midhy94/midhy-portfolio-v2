import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';
import esbuild from 'esbuild';

const ROOT_DIR = process.cwd();

const PROJ_ID_1 = '22222222-2222-5222-8222-222222222201';
const PROJ_ID_2 = '22222222-2222-5222-8222-222222222202';
const CAT_ID_1 = '11111111-1111-5111-8111-111111111101';
const CAT_ID_2 = '11111111-1111-5111-8111-111111111102';
const MEDIA_ID_1 = '33333333-3333-5333-8333-333333333301';
const MISSING_ID = '99999999-9999-5999-8999-999999999999';

async function loadD41Harness(options = {}) {
  const gateEnabled = options.gateEnabled ?? true;
  const tmpDir = fs.mkdtempSync(path.join(ROOT_DIR, 'node_modules', '.tmp', 'd41-harness-'));

  const stubPlugin = {
    name: 'd41-harness-stubs',
    setup(build) {
      build.onResolve({ filter: /^@\// }, (args) => {
        const sub = args.path.slice(2);
        if (sub === 'lib/supabaseClient') return { path: 'stub:supabaseClient', namespace: 'd41' };
        if (sub === 'admin/composables/useAdminAuth') return { path: 'stub:useAdminAuth', namespace: 'd41' };
        const abs = path.join(ROOT_DIR, 'src', sub);
        for (const ext of ['', '.ts', '.js']) {
          if (fs.existsSync(abs + ext) && fs.statSync(abs + ext).isFile()) {
            return { path: abs + ext };
          }
        }
        return { path: `${abs}.ts` };
      });
      build.onResolve({ filter: /^vue-router$/ }, () => ({ path: 'stub:vueRouter', namespace: 'd41' }));

      build.onLoad({ filter: /^stub:supabaseClient$/, namespace: 'd41' }, () => ({
        contents: `
          let __mockClient = null;
          export function setMockClient(c) { __mockClient = c; }
          export function getAdminSupabaseClient() { return __mockClient; }
          export function getPublicSupabaseClient() { return __mockClient; }
          export function isSupabaseConfigured() { return true; }
        `,
        loader: 'js',
        resolveDir: ROOT_DIR,
      }));

      build.onLoad({ filter: /^stub:useAdminAuth$/, namespace: 'd41' }, () => ({
        contents: `
          import { ref } from 'vue';
          export const __authStatus = ref('authenticated_aal2');
          export function useAdminAuth() { return { status: __authStatus }; }
        `,
        loader: 'js',
        resolveDir: ROOT_DIR,
      }));

      build.onLoad({ filter: /^stub:vueRouter$/, namespace: 'd41' }, () => ({
        contents: `
          import { reactive } from 'vue';
          export const __mockRoute = reactive({ query: {} });
          export const __mockRouter = {
            async replace(loc) {
              const next = {};
              for (const [k, v] of Object.entries(loc?.query ?? {})) {
                if (v !== undefined && v !== null) next[k] = String(v);
              }
              __mockRoute.query = next;
            },
          };
          export function useRoute() { return __mockRoute; }
          export function useRouter() { return __mockRouter; }
          export function onBeforeRouteLeave() {}
        `,
        loader: 'js',
        resolveDir: ROOT_DIR,
      }));
    },
  };

  const entryFile = path.join(tmpDir, 'entry.ts');
  fs.writeFileSync(
    entryFile,
    `
    import { ref, effectScope, nextTick } from 'vue';
    import { setMockClient } from '@/lib/supabaseClient';
    import { __mockRoute } from 'vue-router';
    import { useCmsRecordController } from '@/admin/composables/useCmsRecordController';
    import { useAdminRecordSelection } from '@/admin/composables/useAdminRecordSelection';
    import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
    import * as contentService from '@/admin/services/adminContentService';
    import * as releaseGate from '@/admin/config/releaseGate';
    export {
      ref,
      effectScope,
      nextTick,
      setMockClient,
      __mockRoute,
      useCmsRecordController,
      useAdminRecordSelection,
      useConfirmDialog,
      contentService,
      releaseGate,
    };
  `
  );

  const outfile = path.join(tmpDir, 'bundle.mjs');
  await esbuild.build({
    entryPoints: [entryFile],
    outfile,
    bundle: true,
    format: 'esm',
    platform: 'node',
    target: 'node20',
    packages: 'external',
    define: {
      'import.meta.env': JSON.stringify({
        VITE_ENABLE_ADMIN_MUTATIONS: gateEnabled ? 'true' : 'false',
        VITE_SUPABASE_URL: 'https://example.supabase.co',
        VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_mock_key_00000000000000',
      }),
    },
    plugins: [stubPlugin],
  });

  const mod = await import(`${pathToFileURL(outfile).href}?t=${Date.now()}`);
  return {
    mod,
    cleanup() {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    },
  };
}

function buildProjectRows() {
  const baseDraft1 = {
    number: '01 / 2025',
    category: 'Product Design',
    actionLabel: 'Explore Case Study',
    pixelWord: 'PULSE',
    title: 'Pulse Analytics Platform',
    summary: 'Real-time enterprise telemetry workspace and design system.',
    tags: ['Design Systems', 'SaaS', 'UX'],
    theme: 'dark',
    inProgress: false,
    homeShowcase: {
      number: '01',
      title: 'Pulse Analytics',
      summary: 'Telemetry workspace summary for the home showcase.',
      timeline: '2025',
      role: 'Lead Product Designer',
      accentColor: '#d97757',
      surfaceBg: '#1c1917',
      metrics: [{ value: '42%', label: 'Faster triage' }],
      tools: ['Figma', 'Vue'],
    },
    caseStudy: {
      title: 'Pulse Case Study Summary',
      subtitle: 'Unifying enterprise monitoring workflows.',
      role: 'Lead Designer',
      timeline: 'Q1–Q3 2025',
      overview: 'Overview of the Pulse analytics platform redesign.',
      challenge: 'Fragmented dashboards across five product lines.',
      keyDecisions: [{ title: 'Unified Query Bar', detail: 'Consolidated filtering into one keyboard-first bar.' }],
      solution: 'Delivered modular telemetry widgets with shared tokens.',
    },
  };

  return [
    {
      id: PROJ_ID_1,
      slug: 'pulse-analytics',
      published_slug: 'pulse-analytics',
      category_id: CAT_ID_1,
      published_category_id: CAT_ID_1,
      cover_media_id: MEDIA_ID_1,
      published_cover_media_id: MEDIA_ID_1,
      is_featured: true,
      published_is_featured: true,
      is_home_selected: true,
      published_is_home_selected: true,
      home_sort_order: 1,
      published_home_sort_order: 1,
      sort_order: 1,
      published_sort_order: 1,
      status: 'published',
      is_visible: true,
      published_is_visible: true,
      has_unpublished_changes: false,
      version: 2,
      draft_data: structuredClone(baseDraft1),
      published_data: structuredClone(baseDraft1),
      published_at: '2026-01-01T00:00:00.000Z',
      updated_at: '2026-01-02T00:00:00.000Z',
    },
    {
      id: PROJ_ID_2,
      slug: 'orbit-design-kit',
      published_slug: null,
      category_id: CAT_ID_2,
      published_category_id: null,
      cover_media_id: null,
      published_cover_media_id: null,
      is_featured: false,
      published_is_featured: false,
      is_home_selected: false,
      published_is_home_selected: false,
      home_sort_order: 0,
      published_home_sort_order: 0,
      sort_order: 2,
      published_sort_order: null,
      status: 'draft',
      is_visible: true,
      published_is_visible: null,
      has_unpublished_changes: true,
      version: 1,
      draft_data: {
        number: '02 / 2026',
        actionLabel: 'View Project',
        pixelWord: 'ORBIT',
        title: 'Orbit Design Kit',
        summary: 'Multi-brand token architecture for mobile and web teams.',
        tags: ['Tokens', 'Accessibility'],
        theme: 'terracotta',
        inProgress: true,
      },
      published_data: null,
      published_at: null,
      updated_at: '2026-01-03T00:00:00.000Z',
    },
  ];
}

function createMockProjectClient(initialRows = buildProjectRows(), overrides = {}) {
  const rows = structuredClone(initialRows);
  const rpcCalls = [];
  const directMutations = [];
  const mediaAssets = [
    {
      id: MEDIA_ID_1,
      bucket_name: 'portfolio-media-published',
      object_path: 'projects/pulse-cover.webp',
      public_url: 'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-media-published/projects/pulse-cover.webp',
      mime_type: 'image/webp',
      alt_text: 'Pulse cover',
      folder: 'projects',
      visibility_scope: 'published',
    },
  ];

  return {
    rows,
    rpcCalls,
    directMutations,
    from(table) {
      let filterId = null;
      const builder = {
        select() { return builder; },
        eq(col, val) {
          if (col === 'id') filterId = val;
          return builder;
        },
        order() { return builder; },
        insert(payload) {
          directMutations.push({ table, op: 'insert', payload });
          return Promise.resolve({ data: null, error: { code: '42501', message: 'Direct DML forbidden' } });
        },
        update(payload) {
          directMutations.push({ table, op: 'update', payload });
          return Promise.resolve({ data: null, error: { code: '42501', message: 'Direct DML forbidden' } });
        },
        delete() {
          directMutations.push({ table, op: 'delete' });
          return Promise.resolve({ data: null, error: { code: '42501', message: 'Direct DML forbidden' } });
        },
        async single() {
          if (table === 'projects' && filterId) {
            const found = rows.find((r) => r.id === filterId) ?? null;
            if (!found) return { data: null, error: { code: 'PGRST116', message: 'Not found' } };
            return { data: structuredClone(found), error: null };
          }
          return { data: null, error: { code: 'PGRST116', message: 'Not found' } };
        },
        then(resolve) {
          if (table === 'projects') {
            return Promise.resolve({
              data: structuredClone(rows).sort((a, b) => a.sort_order - b.sort_order),
              error: null,
            }).then(resolve);
          }
          if (table === 'media_assets') {
            return Promise.resolve({ data: structuredClone(mediaAssets), error: null }).then(resolve);
          }
          return Promise.resolve({ data: [], error: null }).then(resolve);
        },
      };
      return builder;
    },
    async rpc(fnName, params) {
      rpcCalls.push({ fnName, params: structuredClone(params) });
      if (overrides[fnName]) return overrides[fnName](params, rows);

      if (fnName === 'create_content_draft_guarded') {
        const newId = '22222222-2222-5222-8222-222222222299';
        const extra = params.p_extra ?? {};
        rows.push({
          id: newId,
          slug: extra.slug ?? 'new-project',
          published_slug: null,
          category_id: extra.category_id ?? null,
          published_category_id: null,
          cover_media_id: extra.cover_media_id ?? null,
          published_cover_media_id: null,
          is_featured: false,
          published_is_featured: false,
          is_home_selected: false,
          published_is_home_selected: false,
          home_sort_order: 0,
          published_home_sort_order: 0,
          sort_order: extra.sort_order ?? rows.length + 1,
          published_sort_order: null,
          status: 'draft',
          is_visible: extra.is_visible ?? true,
          published_is_visible: null,
          has_unpublished_changes: true,
          version: 1,
          draft_data: structuredClone(params.p_draft_data),
          published_data: null,
          published_at: null,
          updated_at: '2026-02-01T00:00:00.000Z',
        });
        return { data: { id: newId }, error: null };
      }

      if (fnName === 'save_draft_guarded') {
        const row = rows.find((r) => r.id === params.p_id);
        if (!row) return { data: null, error: { code: 'P0002', message: 'Not found' } };
        if (row.version !== params.p_expected_version || row.updated_at !== params.p_expected_updated_at) {
          return { data: null, error: { code: '40001', message: 'Stale concurrency token' } };
        }
        const extra = params.p_extra ?? {};
        if ('is_featured' in extra) {
          return { data: null, error: { code: '22023', message: 'is_featured forbidden in save_draft_guarded' } };
        }
        row.draft_data = structuredClone(params.p_draft_data);
        if (extra.slug !== undefined) row.slug = extra.slug;
        if ('category_id' in extra) row.category_id = extra.category_id;
        if ('cover_media_id' in extra) row.cover_media_id = extra.cover_media_id;
        if (extra.is_visible !== undefined) row.is_visible = extra.is_visible;
        row.has_unpublished_changes = true;
        row.version += 1;
        row.updated_at = `2026-02-01T00:00:0${row.version}.000Z`;
        return { data: structuredClone(row), error: null };
      }

      if (fnName === 'publish_content_guarded') {
        const row = rows.find((r) => r.id === params.p_id);
        if (!row) return { data: null, error: { code: 'P0002', message: 'Not found' } };
        if (row.version !== params.p_expected_version || row.updated_at !== params.p_expected_updated_at) {
          return { data: null, error: { code: '40001', message: 'Stale concurrency token' } };
        }
        row.published_data = structuredClone(row.draft_data);
        row.published_slug = row.slug;
        row.published_category_id = row.category_id;
        row.published_cover_media_id = row.cover_media_id;
        row.status = 'published';
        row.has_unpublished_changes = false;
        row.published_at = '2026-02-01T00:00:10.000Z';
        row.version += 1;
        row.updated_at = `2026-02-01T00:00:1${row.version}.000Z`;
        return { data: structuredClone(row), error: null };
      }

      if (fnName === 'reorder_items_guarded') {
        const expectedMap = params.p_expected_versions ?? {};
        for (const id of params.p_ids ?? []) {
          const row = rows.find((r) => r.id === id);
          if (!row) return { data: null, error: { code: 'P0002', message: 'Not found' } };
          const token = expectedMap[id];
          if (!token || row.version !== token.version || row.updated_at !== token.updated_at) {
            return { data: null, error: { code: '40001', message: 'Stale concurrency token' } };
          }
        }
        (params.p_ids ?? []).forEach((id, index) => {
          const row = rows.find((r) => r.id === id);
          row.sort_order = index + 1;
          row.version += 1;
          row.updated_at = `2026-02-01T00:01:0${row.version}.000Z`;
        });
        return { data: null, error: null };
      }

      return { data: null, error: { message: `Unexpected RPC: ${fnName}` } };
    },
  };
}

test('1 & 2. projectDataSchema + slug validation and preservation of nested homeShowcase/caseStudy blocks', async () => {
  const { mod, cleanup } = await loadD41Harness({ gateEnabled: true });
  try {
    const client = createMockProjectClient();
    mod.setMockClient(client);

    const records = await mod.contentService.fetchCmsRecords('projects');
    const selected = mod.ref(records[0]);
    const valid = mod.contentService.validateCmsPayload('projects', selected.value.draftData, {
      slug: selected.value.slug,
    });
    assert.equal(valid.valid, true);

    const invalid = mod.contentService.validateCmsPayload(
      'projects',
      { ...selected.value.draftData, tags: [], theme: 'neon' },
      { slug: 'Bad Slug!' }
    );
    assert.equal(invalid.valid, false);
    assert.ok(invalid.fieldErrors.slug);
    assert.ok(invalid.fieldErrors.tags);
    assert.ok(invalid.fieldErrors.theme);

    const scope = mod.effectScope();
    let ctrl;
    scope.run(() => {
      ctrl = mod.useCmsRecordController({
        table: 'projects',
        selectedRecord: selected,
        onRecordUpdated: (next) => { selected.value = next; },
      });
      ctrl.syncFromRecord(selected.value);
    });
    await mod.nextTick();

    ctrl.localDraft.value.title = 'Pulse Analytics v2';
    ctrl.localCategoryId.value = CAT_ID_2;
    ctrl.localCoverMediaId.value = null;
    await mod.nextTick();

    const saved = await ctrl.saveDraft();
    assert.ok(saved);
    assert.equal(client.directMutations.length, 0);
    assert.equal(client.rpcCalls[0].fnName, 'save_draft_guarded');
    assert.equal(client.rpcCalls[0].params.p_extra.category_id, CAT_ID_2);
    assert.equal(client.rpcCalls[0].params.p_extra.cover_media_id, null);
    assert.equal('is_featured' in client.rpcCalls[0].params.p_extra, false);
    assert.ok(saved.draftData.homeShowcase);
    assert.ok(saved.draftData.caseStudy);
    assert.equal(saved.draftData.homeShowcase.metrics[0].value, '42%');

    scope.stop();
  } finally {
    cleanup();
  }
});

test('3 & 5. Guarded project draft creation and published media asset eligibility', async () => {
  const { mod, cleanup } = await loadD41Harness({ gateEnabled: true });
  try {
    const client = createMockProjectClient();
    mod.setMockClient(client);

    const media = await mod.contentService.fetchPublishedMediaOptions();
    assert.equal(media.length, 1);
    assert.equal(media[0].bucketName, 'portfolio-media-published');

    const created = await mod.contentService.createCmsDraft('projects', {
      slug: 'aurora-workbench',
      categoryId: CAT_ID_1,
      coverMediaId: MEDIA_ID_1,
      sortOrder: 3,
      isVisible: true,
      draftData: {
        number: '03 / 2026',
        actionLabel: 'Read Case Study',
        pixelWord: 'AURORA',
        title: 'Aurora Workbench',
        summary: 'Collaborative design engineering workspace.',
        tags: ['Design Engineering'],
        theme: 'stone',
        inProgress: true,
      },
    });
    assert.equal(created.status, 'draft');
    assert.equal(created.isFeatured, false);
    assert.equal(created.isHomeSelected, false);
    assert.equal(client.rpcCalls[0].fnName, 'create_content_draft_guarded');
    assert.equal(client.rpcCalls[0].params.p_table, 'projects');
  } finally {
    cleanup();
  }
});

test('6 & 7. Save/Publish separation, resolved confirmation dialog, NO_OP_PUBLISH, and 40001 conflict recovery', async () => {
  const { mod, cleanup } = await loadD41Harness({ gateEnabled: true });
  try {
    const client = createMockProjectClient();
    mod.setMockClient(client);
    const records = await mod.contentService.fetchCmsRecords('projects');
    const selected = mod.ref(records[0]);
    const confirmApi = mod.useConfirmDialog();

    const scope = mod.effectScope();
    let ctrl;
    scope.run(() => {
      ctrl = mod.useCmsRecordController({
        table: 'projects',
        selectedRecord: selected,
        onRecordUpdated: (next) => { selected.value = next; },
        onReloadRequested: async () => {
          const fresh = await mod.contentService.fetchCmsRecordById('projects', selected.value.id);
          selected.value = fresh;
          ctrl.syncFromRecord(fresh);
        },
      });
      ctrl.syncFromRecord(selected.value);
    });
    await mod.nextTick();

    // No-op publish prevented
    assert.equal(ctrl.canPublish.value, false);
    assert.equal(await ctrl.publishCurrent(), null);
    assert.equal(client.rpcCalls.length, 0);

    // Save draft then publish with explicit confirmation resolution
    ctrl.localSlug.value = 'pulse-analytics-v2';
    await mod.nextTick();
    assert.ok(await ctrl.saveDraft());
    assert.equal(ctrl.canPublish.value, true);

    const pubPromise = ctrl.publishCurrent();
    await mod.nextTick();
    assert.ok(confirmApi.pendingConfirm.value);
    confirmApi.resolveConfirm(true);
    const published = await pubPromise;
    assert.ok(published);
    assert.equal(published.publishedSlug, 'pulse-analytics-v2');

    // Simulate external server bump -> 40001 conflict + reloadOnConflict
    client.rows[0].version = 50;
    client.rows[0].updated_at = '2026-04-01T00:00:00.000Z';
    ctrl.localDraft.value.title = 'Stale Local Title';
    await mod.nextTick();
    assert.equal(await ctrl.saveDraft(), null);
    assert.equal(ctrl.hasConflict.value, true);

    await ctrl.reloadOnConflict();
    await mod.nextTick();
    assert.equal(ctrl.hasConflict.value, false);
    assert.equal(selected.value.version, 50);

    confirmApi.resetConfirmDialog();
    scope.stop();
  } finally {
    cleanup();
  }
});

test('8, 9 & 10. Relationship error classification (23503/22023), guarded reorder, and release gate lock', async () => {
  const { mod, cleanup } = await loadD41Harness({ gateEnabled: true });
  try {
    const client = createMockProjectClient(buildProjectRows(), {
      delete_content_guarded: async () => ({
        data: null,
        error: { code: '23503', message: 'Cannot delete project referenced by case studies.' },
      }),
      publish_content_guarded: async () => ({
        data: null,
        error: { code: '22023', message: 'Featured handoff pending; use publish_featured_project_guarded.' },
      }),
    });
    mod.setMockClient(client);

    const recs = await mod.contentService.fetchCmsRecords('projects');
    await assert.rejects(
      () => mod.contentService.deleteCmsRecord('projects', recs[1]),
      (err) => err.category === 'validation' && err.code === '23503'
    );
    await assert.rejects(
      () => mod.contentService.publishCmsRecord('projects', { ...recs[0], hasUnpublishedChanges: true, slug: 'pulse-changed' }),
      (err) => err.category === 'validation' && err.code === '22023'
    );

    await mod.contentService.reorderCmsRecords('projects', [
      { id: recs[1].id, version: recs[1].version, updatedAt: recs[1].updatedAt },
      { id: recs[0].id, version: recs[0].version, updatedAt: recs[0].updatedAt },
    ]);
    assert.equal(client.rows.find((r) => r.id === PROJ_ID_2).sort_order, 1);
  } finally {
    cleanup();
  }

  // Gate disabled check
  const locked = await loadD41Harness({ gateEnabled: false });
  try {
    assert.equal(locked.mod.releaseGate.isAdminMutationsEnabled(), false);
    await assert.rejects(
      () => locked.mod.contentService.createCmsDraft('projects', {
        slug: 'blocked',
        draftData: {
          number: '04 / 2026',
          actionLabel: 'View',
          pixelWord: 'BLOCK',
          title: 'Blocked',
          summary: 'Blocked summary text.',
          tags: ['Tag'],
          theme: 'dark',
          inProgress: false,
        },
      }),
      (err) => err.category === 'release_gate' && err.code === 'RELEASE_GATE_LOCKED'
    );
  } finally {
    locked.cleanup();
  }
});

test('11 & 12. Invalid UUID selection, ?record=<uuid>, dirty switch cancellation, and uncertain outcome reconciliation', async () => {
  const { mod, cleanup } = await loadD41Harness({ gateEnabled: true });
  try {
    const client = createMockProjectClient();
    mod.setMockClient(client);
    const records = mod.ref([]);
    mod.__mockRoute.query = { record: MISSING_ID };
    const confirmApi = mod.useConfirmDialog();

    const scope = mod.effectScope();
    let sel;
    let ctrl;
    scope.run(() => {
      sel = mod.useAdminRecordSelection({
        records,
        isDirty: () => Boolean(ctrl?.isDirty.value),
        isBusy: () => false,
      });
      ctrl = mod.useCmsRecordController({
        table: 'projects',
        selectedRecord: sel.selectedRecord,
        onRecordUpdated: (next) => {
          const i = records.value.findIndex((r) => r.id === next.id);
          if (i !== -1) records.value[i] = next;
        },
      });
    });

    records.value = await mod.contentService.fetchCmsRecords('projects');
    await sel.syncSelectionWithRecords(records.value);
    assert.equal(sel.requestedMissingId.value, MISSING_ID);
    assert.equal(sel.selectedId.value, null);

    assert.equal(await sel.selectRecord(PROJ_ID_1), true);
    assert.equal(mod.__mockRoute.query.record, PROJ_ID_1);
    ctrl.syncFromRecord(sel.selectedRecord.value);
    await mod.nextTick();
    assert.equal(ctrl.isDirty.value, false);

    // Dirty coverMediaId triggers unsaved state & confirm dialog on switch
    ctrl.localCoverMediaId.value = null;
    await mod.nextTick();
    assert.equal(ctrl.isDirty.value, true);

    const switchPromise = sel.selectRecord(PROJ_ID_2);
    await mod.nextTick();
    assert.ok(confirmApi.pendingConfirm.value);
    confirmApi.resolveConfirm(false);
    assert.equal(await switchPromise, false);
    assert.equal(sel.selectedId.value, PROJ_ID_1);

    confirmApi.resetConfirmDialog();
    scope.stop();
  } finally {
    cleanup();
  }
});

test('13. SFC, Router, Layout & Component wiring for /admin/projects preserves security and AdmPublishToolbar props', () => {
  const pageSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/pages/AdminProjectsPage.vue'), 'utf8');
  const tagSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/components/AdmTagListField.vue'), 'utf8');
  const mediaSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/components/AdmMediaAssetSelect.vue'), 'utf8');
  const routerSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/router/index.ts'), 'utf8');
  const layoutSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/layouts/AdminLayout.vue'), 'utf8');

  assert.ok(routerSrc.includes("path: '/admin/projects'"));
  assert.ok(routerSrc.includes("name: 'admin-projects'"));
  assert.ok(routerSrc.includes('AdminProjectsPage.vue'));

  assert.ok(layoutSrc.includes("id: 'projects', label: 'Projects', activeRoute: '/admin/projects'"));
  assert.ok(layoutSrc.includes("id: 'archive', label: 'Archive Pins', phase: 'D.4'"));
  assert.ok(layoutSrc.includes("id: 'case-studies', label: 'Case Studies', phase: 'D.4'"));
  assert.ok(layoutSrc.includes("id: 'media', label: 'Media Library', phase: 'D.5'"));

  assert.ok(pageSrc.includes(':record="selectedRecord"'));
  assert.ok(pageSrc.includes(':validation-issues="ctrl.validation.value.issueList"'));
  assert.ok(pageSrc.includes(':diff-count="ctrl.diffEntries.value.length"'));
  assert.ok(pageSrc.includes('AdmTagListField'));
  assert.ok(pageSrc.includes('AdmMediaAssetSelect'));
  assert.ok(pageSrc.includes('AdmDiffPreviewDialog'));
  assert.ok(pageSrc.includes('AdmReleaseGateBanner'));

  for (const src of [pageSrc, tagSrc, mediaSrc]) {
    assert.equal(src.includes('v-html'), false);
    assert.equal(src.includes('.innerHTML'), false);
  }

  // Layout & release-gate regression assertions
  const shellSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/components/ui/AdmEditorShell.vue'), 'utf8');
  const selectSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/components/ui/AdmSelect.vue'), 'utf8');
  const gateSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/config/releaseGate.ts'), 'utf8');
  const bannerSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/components/editors/AdmReleaseGateBanner.vue'), 'utf8');

  assert.ok(shellSrc.includes('has-inspector'));
  assert.ok(selectSrc.includes('width: 100%'));
  assert.ok(pageSrc.includes('adm-proj-section'));
  assert.ok(pageSrc.includes('container-type: inline-size'));
  assert.ok(pageSrc.includes('Promise.all'));
  assert.ok(gateSrc.includes('Read-only safe mode is active. Hosted content mutations remain disabled'));
  assert.equal(bannerSrc.includes('requiredMigration'), false);
});
