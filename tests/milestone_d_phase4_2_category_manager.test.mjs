import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';
import esbuild from 'esbuild';

const ROOT_DIR = process.cwd();

const CAT_ID_1 = '11111111-1111-5111-8111-111111111101';
const CAT_ID_2 = '11111111-1111-5111-8111-111111111102';
const CAT_ID_3 = '11111111-1111-5111-8111-111111111103';
const MISSING_ID = '99999999-9999-5999-8999-999999999999';

async function loadD42Harness(options = {}) {
  const gateEnabled = options.gateEnabled ?? true;
  const tmpDir = fs.mkdtempSync(path.join(ROOT_DIR, 'node_modules', '.tmp', 'd42-harness-'));

  const stubPlugin = {
    name: 'd42-harness-stubs',
    setup(build) {
      build.onResolve({ filter: /^@\// }, (args) => {
        const sub = args.path.slice(2);
        if (sub === 'lib/supabaseClient') return { path: 'stub:supabaseClient', namespace: 'd42' };
        if (sub === 'admin/composables/useAdminAuth') return { path: 'stub:useAdminAuth', namespace: 'd42' };
        const abs = path.join(ROOT_DIR, 'src', sub);
        for (const ext of ['', '.ts', '.js']) {
          if (fs.existsSync(abs + ext) && fs.statSync(abs + ext).isFile()) {
            return { path: abs + ext };
          }
        }
        return { path: `${abs}.ts` };
      });
      build.onResolve({ filter: /^vue-router$/ }, () => ({ path: 'stub:vueRouter', namespace: 'd42' }));

      build.onLoad({ filter: /^stub:supabaseClient$/, namespace: 'd42' }, () => ({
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

      build.onLoad({ filter: /^stub:useAdminAuth$/, namespace: 'd42' }, () => ({
        contents: `
          import { ref } from 'vue';
          export const __authStatus = ref('authenticated_aal2');
          export function useAdminAuth() { return { status: __authStatus }; }
        `,
        loader: 'js',
        resolveDir: ROOT_DIR,
      }));

      build.onLoad({ filter: /^stub:vueRouter$/, namespace: 'd42' }, () => ({
        contents: `
          import { reactive } from 'vue';
          export const __mockRoute = reactive({ query: {} });
          export const __historyStack = [];
          export const __mockRouter = {
            async replace(loc) {
              const next = {};
              for (const [k, v] of Object.entries(loc?.query ?? {})) {
                if (v !== undefined && v !== null) next[k] = String(v);
              }
              __mockRoute.query = next;
              __historyStack.push({ ...next });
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
    import { __authStatus } from '@/admin/composables/useAdminAuth';
    import { __mockRoute, __mockRouter, __historyStack } from 'vue-router';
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
      __authStatus,
      __mockRoute,
      __mockRouter,
      __historyStack,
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

function buildCategoryRows() {
  return [
    {
      id: CAT_ID_1,
      slug: 'product-design',
      published_slug: 'product-design',
      sort_order: 1,
      status: 'published',
      is_visible: true,
      version: 2,
      draft_data: { label: 'Product Design' },
      published_data: { label: 'Product Design' },
      has_unpublished_changes: false,
      published_at: '2026-01-01T00:00:00.000Z',
      archived_at: null,
      updated_at: '2026-01-02T00:00:00.000Z',
    },
    {
      id: CAT_ID_2,
      slug: 'design-systems',
      published_slug: 'design-systems',
      sort_order: 2,
      status: 'published',
      is_visible: true,
      version: 1,
      draft_data: { label: 'Design Systems (Draft)' },
      published_data: { label: 'Design Systems' },
      has_unpublished_changes: true,
      published_at: '2026-01-01T00:00:00.000Z',
      archived_at: null,
      updated_at: '2026-01-03T00:00:00.000Z',
    },
    {
      id: CAT_ID_3,
      slug: 'experiments',
      published_slug: null,
      sort_order: 3,
      status: 'draft',
      is_visible: true,
      version: 1,
      draft_data: { label: 'Experiments' },
      published_data: null,
      has_unpublished_changes: true,
      published_at: null,
      archived_at: null,
      updated_at: '2026-01-04T00:00:00.000Z',
    },
  ];
}

function createMockCategoryClient(initialRows = buildCategoryRows(), overrides = {}) {
  const rows = structuredClone(initialRows);
  const rpcCalls = [];
  const directMutations = [];

  const client = {
    rpcCalls,
    directMutations,
    rows,
    from(table) {
      let filterId = null;
      const builder = {
        select() {
          return builder;
        },
        eq(col, val) {
          if (col === 'id') filterId = val;
          return builder;
        },
        order() {
          return builder;
        },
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
          if (table === 'project_categories' && filterId) {
            const found = rows.find((r) => r.id === filterId) ?? null;
            if (!found) return { data: null, error: { code: 'PGRST116', message: 'Not found' } };
            return { data: structuredClone(found), error: null };
          }
          return { data: null, error: { code: 'PGRST116', message: 'Not found' } };
        },
        async maybeSingle() {
          if (table === 'project_categories' && filterId) {
            const found = rows.find((r) => r.id === filterId) ?? null;
            return { data: found ? structuredClone(found) : null, error: null };
          }
          return { data: null, error: null };
        },
        then(resolve) {
          if (table === 'project_categories') {
            return Promise.resolve({
              data: structuredClone(rows).sort((a, b) => a.sort_order - b.sort_order),
              error: null,
            }).then(resolve);
          }
          return Promise.resolve({ data: [], error: null }).then(resolve);
        },
      };
      return builder;
    },
    async rpc(fnName, params) {
      rpcCalls.push({ fnName, params: structuredClone(params) });
      if (overrides[fnName]) {
        return overrides[fnName](params, rows);
      }

      if (fnName === 'create_content_draft_guarded') {
        const newId = '11111111-1111-5111-8111-111111111199';
        const extra = params.p_extra ?? {};
        const row = {
          id: newId,
          slug: extra.slug ?? 'new-category',
          published_slug: null,
          sort_order: extra.sort_order ?? rows.length + 1,
          status: 'draft',
          is_visible: extra.is_visible ?? true,
          version: 1,
          draft_data: structuredClone(params.p_draft_data),
          published_data: null,
          has_unpublished_changes: true,
      published_at: null,
          archived_at: null,
          updated_at: '2026-02-01T00:00:00.000Z',
        };
        rows.push(row);
        return { data: { id: newId }, error: null };
      }

      if (fnName === 'save_draft_guarded') {
        const row = rows.find((r) => r.id === params.p_id);
        if (!row) return { data: null, error: { code: 'P0002', message: 'Not found' } };
        if (row.version !== params.p_expected_version || row.updated_at !== params.p_expected_updated_at) {
          return { data: null, error: { code: '40001', message: 'Stale concurrency token' } };
        }
        const extra = params.p_extra ?? {};
        row.draft_data = structuredClone(params.p_draft_data);
        if (extra.slug !== null && extra.slug !== undefined) row.slug = extra.slug;
        if (extra.is_visible !== null && extra.is_visible !== undefined) row.is_visible = extra.is_visible;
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
        row.status = 'published';
        row.has_unpublished_changes = false;
        row.published_at = '2026-02-01T00:00:10.000Z';
        row.version += 1;
        row.updated_at = `2026-02-01T00:00:1${row.version}.000Z`;
        return { data: structuredClone(row), error: null };
      }

      if (fnName === 'discard_draft_guarded') {
        const row = rows.find((r) => r.id === params.p_id);
        if (!row) return { data: null, error: { code: 'P0002', message: 'Not found' } };
        row.draft_data = structuredClone(row.published_data);
        row.slug = row.published_slug ?? row.slug;
        row.has_unpublished_changes = false;
        row.version += 1;
        row.updated_at = `2026-02-01T00:00:2${row.version}.000Z`;
        return { data: structuredClone(row), error: null };
      }

      if (fnName === 'unpublish_content_guarded') {
        const row = rows.find((r) => r.id === params.p_id);
        if (!row) return { data: null, error: { code: 'P0002', message: 'Not found' } };
        row.status = 'draft';
        row.published_data = null;
        row.published_slug = null;
        row.published_at = null;
        row.version += 1;
        row.updated_at = `2026-02-01T00:00:3${row.version}.000Z`;
        return { data: structuredClone(row), error: null };
      }

      if (fnName === 'archive_content_guarded') {
        const row = rows.find((r) => r.id === params.p_id);
        if (!row) return { data: null, error: { code: 'P0002', message: 'Not found' } };
        row.status = 'archived';
        row.archived_at = '2026-02-01T00:00:40.000Z';
        row.version += 1;
        row.updated_at = `2026-02-01T00:00:4${row.version}.000Z`;
        return { data: structuredClone(row), error: null };
      }

      if (fnName === 'delete_content_guarded') {
        const idx = rows.findIndex((r) => r.id === params.p_id);
        if (idx === -1) return { data: null, error: { code: 'P0002', message: 'Not found' } };
        rows.splice(idx, 1);
        return { data: null, error: null };
      }

      if (fnName === 'reorder_items_guarded') {
        const expectedMap = params.p_expected_versions ?? {};
        for (const id of params.p_ids ?? []) {
          const row = rows.find((r) => r.id === id);
          if (!row) return { data: null, error: { code: 'P0002', message: 'Not found' } };
          const token = expectedMap[id];
          if (!token || row.version !== token.version || row.updated_at !== token.updated_at) {
            return { data: null, error: { code: '40001', message: 'Stale concurrency token during reorder' } };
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

  return client;
}

test('1. projectCategoryDataSchema + slug validation accepts valid inputs and rejects malformed slugs/labels', async () => {
  const { mod, cleanup } = await loadD42Harness();
  try {
    const valid = mod.contentService.validateCmsPayload(
      'project_categories',
      { label: 'Product Design' },
      { slug: 'product-design' }
    );
    assert.equal(valid.valid, true);
    assert.deepEqual(valid.fieldErrors, {});

    const invalidSlug = mod.contentService.validateCmsPayload(
      'project_categories',
      { label: 'Product Design' },
      { slug: 'Product Design!' }
    );
    assert.equal(invalidSlug.valid, false);
    assert.ok(invalidSlug.fieldErrors.slug);

    const emptyLabel = mod.contentService.validateCmsPayload(
      'project_categories',
      { label: '' },
      { slug: 'valid-slug' }
    );
    assert.equal(emptyLabel.valid, false);
    assert.ok(emptyLabel.fieldErrors.label);
  } finally {
    cleanup();
  }
});

test('2 & 3. Category mutations route strictly through guarded RPCs (never direct DML) including draft creation', async () => {
  const { mod, cleanup } = await loadD42Harness({ gateEnabled: true });
  try {
    const client = createMockCategoryClient();
    mod.setMockClient(client);

    const created = await mod.contentService.createCmsDraft('project_categories', {
      slug: 'brand-strategy',
      draftData: { label: 'Brand Strategy' },
      sortOrder: 4,
      isVisible: true,
    });
    assert.equal(created.slug, 'brand-strategy');
    assert.equal(created.status, 'draft');
    assert.equal(client.directMutations.length, 0);
    assert.equal(client.rpcCalls[0].fnName, 'create_content_draft_guarded');
    assert.equal(client.rpcCalls[0].params.p_table, 'project_categories');
    assert.equal(client.rpcCalls[0].params.p_extra.slug, 'brand-strategy');
  } finally {
    cleanup();
  }
});

test('4 & 5. Explicit Save Draft before Publish separation and NO_OP_PUBLISH prevention', async () => {
  const { mod, cleanup } = await loadD42Harness({ gateEnabled: true });
  try {
    const client = createMockCategoryClient();
    mod.setMockClient(client);

    const records = await mod.contentService.fetchCmsRecords('project_categories');
    const selected = mod.ref(records[0]); // published, draft === published

    const scope = mod.effectScope();
    let ctrl;
    scope.run(() => {
      ctrl = mod.useCmsRecordController({
        table: 'project_categories',
        selectedRecord: selected,
        onRecordUpdated: (next) => {
          selected.value = next;
        },
      });
      ctrl.syncFromRecord(selected.value);
    });
    await mod.nextTick();

    // Unchanged published record cannot be published (NO_OP_PUBLISH)
    assert.equal(ctrl.canPublish.value, false);
    const noOpResult = await ctrl.publishCurrent();
    assert.equal(noOpResult, null);
    assert.equal(client.rpcCalls.length, 0);

    // Edit slug + label -> Save Draft calls save_draft_guarded only (not publish)
    ctrl.localSlug.value = 'product-design-v2';
    ctrl.localDraft.value.label = 'Product Design V2';
    await mod.nextTick();
    assert.equal(ctrl.isDirty.value, true);

    const saveResult = await ctrl.saveDraft();
    assert.ok(saveResult);
    assert.equal(client.rpcCalls.length, 1);
    assert.equal(client.rpcCalls[0].fnName, 'save_draft_guarded');
    assert.equal(client.rpcCalls[0].params.p_extra.slug, 'product-design-v2');
    assert.equal(selected.value.hasUnpublishedChanges, true);
    assert.equal(ctrl.canPublish.value, true);

    // Explicit Publish now opens confirmation dialog and succeeds via publish_content_guarded
    const confirmApi = mod.useConfirmDialog();
    const publishPromise = ctrl.publishCurrent();
    await mod.nextTick();
    assert.ok(confirmApi.pendingConfirm.value);
    confirmApi.resolveConfirm(true);
    const publishResult = await publishPromise;
    assert.ok(publishResult);
    assert.equal(client.rpcCalls[1].fnName, 'publish_content_guarded');
    assert.equal(selected.value.publishedSlug, 'product-design-v2');
    assert.equal(selected.value.hasUnpublishedChanges, false);

    scope.stop();
  } finally {
    cleanup();
  }
});

test('6 & 13. Stale 40001 concurrency tokens surface CONFLICT and reloadOnConflict reconciles state', async () => {
  const { mod, cleanup } = await loadD42Harness({ gateEnabled: true });
  try {
    const client = createMockCategoryClient();
    mod.setMockClient(client);

    const records = await mod.contentService.fetchCmsRecords('project_categories');
    const selected = mod.ref(records[0]);

    const scope = mod.effectScope();
    let ctrl;
    scope.run(() => {
      ctrl = mod.useCmsRecordController({
        table: 'project_categories',
        selectedRecord: selected,
        onRecordUpdated: (next) => {
          selected.value = next;
        },
        onReloadRequested: async () => {
          const fresh = await mod.contentService.fetchCmsRecordById('project_categories', selected.value.id);
          selected.value = fresh;
          ctrl.syncFromRecord(fresh);
        },
      });
      ctrl.syncFromRecord(selected.value);
    });
    await mod.nextTick();

    // Simulate external server update
    client.rows[0].version = 99;
    client.rows[0].updated_at = '2026-03-01T00:00:00.000Z';
    client.rows[0].draft_data = { label: 'Server Updated Label' };

    ctrl.localDraft.value.label = 'My Stale Edit';
    await mod.nextTick();

    const saveRes = await ctrl.saveDraft();
    assert.equal(saveRes, null);
    assert.equal(ctrl.hasConflict.value, true);
    assert.equal(ctrl.localDraft.value.label, 'My Stale Edit');

    await ctrl.reloadOnConflict();
    await mod.nextTick();
    assert.equal(ctrl.hasConflict.value, false);
    assert.equal(ctrl.localDraft.value.label, 'Server Updated Label');
    assert.equal(selected.value.version, 99);

    scope.stop();
  } finally {
    cleanup();
  }
});

test('7. Linked-record protection surfaces DB 23503/22023 dependency blocks cleanly', async () => {
  const { mod, cleanup } = await loadD42Harness({ gateEnabled: true });
  try {
    const client = createMockCategoryClient(buildCategoryRows(), {
      unpublish_content_guarded: async () => ({
        data: null,
        error: {
          code: '22023',
          message: 'Cannot unpublish category while linked published projects or archive pins exist.',
        },
      }),
      delete_content_guarded: async () => ({
        data: null,
        error: {
          code: '23503',
          message: 'Cannot delete category referenced by projects or archive pins.',
        },
      }),
    });
    mod.setMockClient(client);

    await assert.rejects(
      () =>
        mod.contentService.unpublishCmsRecord('project_categories', {
          id: CAT_ID_1,
          version: 2,
          updatedAt: '2026-01-02T00:00:00.000Z',
        }),
      (err) => err.category === 'validation' && err.code === '22023' && /linked/i.test(err.message)
    );

    await assert.rejects(
      () =>
        mod.contentService.deleteCmsRecord('project_categories', {
          id: CAT_ID_3,
          version: 1,
          updatedAt: '2026-01-04T00:00:00.000Z',
        }),
      (err) => err.category === 'validation' && err.code === '23503' && /referenced/i.test(err.message)
    );
  } finally {
    cleanup();
  }
});

test('8. Safe reordering sends expected version/updated_at tokens and rejects stale reorder conflicts', async () => {
  const { mod, cleanup } = await loadD42Harness({ gateEnabled: true });
  try {
    const client = createMockCategoryClient();
    mod.setMockClient(client);

    const records = await mod.contentService.fetchCmsRecords('project_categories');
    await mod.contentService.reorderCmsRecords('project_categories', [
      { id: records[1].id, version: records[1].version, updatedAt: records[1].updatedAt },
      { id: records[0].id, version: records[0].version, updatedAt: records[0].updatedAt },
    ]);
    assert.equal(client.rpcCalls[0].fnName, 'reorder_items_guarded');
    assert.equal(client.rpcCalls[0].params.p_table, 'project_categories');
    assert.equal(client.rows.find((r) => r.id === CAT_ID_2).sort_order, 1);
    assert.equal(client.rows.find((r) => r.id === CAT_ID_1).sort_order, 2);

    // Stale token on second reorder fails with conflict
    await assert.rejects(
      () =>
        mod.contentService.reorderCmsRecords('project_categories', [
          { id: CAT_ID_1, version: 1, updatedAt: '2026-01-02T00:00:00.000Z' },
        ]),
      (err) => err.category === 'conflict'
    );
  } finally {
    cleanup();
  }
});

test('9. Release gate (VITE_ENABLE_ADMIN_MUTATIONS=false) blocks all category mutations locally', async () => {
  const { mod, cleanup } = await loadD42Harness({ gateEnabled: false });
  try {
    const client = createMockCategoryClient();
    mod.setMockClient(client);

    assert.equal(mod.releaseGate.isAdminMutationsEnabled(), false);

    await assert.rejects(
      () =>
        mod.contentService.createCmsDraft('project_categories', {
          slug: 'blocked-cat',
          draftData: { label: 'Blocked' },
        }),
      (err) => err.category === 'release_gate' && err.code === 'RELEASE_GATE_LOCKED'
    );

    await assert.rejects(
      () =>
        mod.contentService.saveCmsDraft('project_categories', {
          recordId: CAT_ID_1,
          draftData: { label: 'Blocked' },
          slug: 'blocked',
          expectedVersion: 2,
          expectedUpdatedAt: '2026-01-02T00:00:00.000Z',
        }),
      (err) => err.category === 'release_gate' && err.code === 'RELEASE_GATE_LOCKED'
    );

    await assert.rejects(
      () =>
        mod.contentService.reorderCmsRecords('project_categories', [
          { id: CAT_ID_1, version: 2, updatedAt: '2026-01-02T00:00:00.000Z' },
        ]),
      (err) => err.category === 'release_gate' && err.code === 'RELEASE_GATE_LOCKED'
    );

    assert.equal(client.rpcCalls.length, 0);
  } finally {
    cleanup();
  }
});

test('10, 11, 12 & 14. Invalid UUID handling, ?record=<uuid> persistence, record-switch safety, and unsaved slug tracking', async () => {
  const { mod, cleanup } = await loadD42Harness({ gateEnabled: true });
  try {
    const client = createMockCategoryClient();
    mod.setMockClient(client);
    const records = mod.ref([]);

    // 10. Invalid UUID sets requestedMissingId and falls back cleanly
    mod.__mockRoute.query = { record: MISSING_ID };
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
        table: 'project_categories',
        selectedRecord: sel.selectedRecord,
        onRecordUpdated: () => {},
      });
    });
    records.value = await mod.contentService.fetchCmsRecords('project_categories');
    await sel.syncSelectionWithRecords(records.value);
    await mod.nextTick();

    assert.equal(sel.requestedMissingId.value, MISSING_ID);
    assert.equal(sel.selectedId.value, null);

    // 11. Selecting CAT_ID_2 persists ?record=<uuid>
    const switched = await sel.selectRecord(CAT_ID_2);
    assert.equal(switched, true);
    assert.equal(mod.__mockRoute.query.record, CAT_ID_2);
    assert.equal(sel.requestedMissingId.value, null);
    ctrl.syncFromRecord(sel.selectedRecord.value);
    await mod.nextTick();

    // 14. Editing localSlug alone marks controller dirty
    assert.equal(ctrl.isDirty.value, false);
    ctrl.localSlug.value = 'design-systems-updated';
    await mod.nextTick();
    assert.equal(ctrl.isDirty.value, true);

    // 12. Record-switching safety opens confirmation and blocks switch when cancelled
    const confirmApi = mod.useConfirmDialog();
    const switchPromise = sel.selectRecord(CAT_ID_1);
    await mod.nextTick();
    assert.ok(confirmApi.pendingConfirm.value);
    confirmApi.resolveConfirm(false);
    const blockedSwitch = await switchPromise;
    assert.equal(blockedSwitch, false);
    assert.equal(sel.selectedId.value, CAT_ID_2);

    scope.stop();
  } finally {
    cleanup();
  }
});

test('15. SFC, Router & Layout wiring for /admin/categories preserves security and planned D.4/D.5 gates', () => {
  const pageSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/pages/AdminCategoriesPage.vue'), 'utf8');
  const routerSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/router/index.ts'), 'utf8');
  const layoutSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/layouts/AdminLayout.vue'), 'utf8');

  assert.ok(routerSrc.includes("path: '/admin/categories'"));
  assert.ok(routerSrc.includes("name: 'admin-categories'"));
  assert.ok(routerSrc.includes("AdminCategoriesPage.vue"));

  assert.ok(layoutSrc.includes("id: 'categories', label: 'Categories', activeRoute: '/admin/categories'"));
  assert.ok(layoutSrc.includes("id: 'archive', label: 'Archive Pins', phase: 'D.4'"));
  assert.ok(layoutSrc.includes("id: 'case-studies', label: 'Case Studies', phase: 'D.4'"));
  assert.ok(layoutSrc.includes("id: 'media', label: 'Media Library', phase: 'D.5'"));

  assert.ok(pageSrc.includes('AdmReleaseGateBanner'));
  assert.ok(pageSrc.includes('AdmPublishToolbar'));
  assert.ok(pageSrc.includes('AdmDiffPreviewDialog'));
  assert.ok(pageSrc.includes('useCmsRecordController'));
  assert.ok(pageSrc.includes('useAdminRecordSelection'));
  assert.ok(pageSrc.includes('reorderCmsRecords'));
  assert.ok(pageSrc.includes('createCmsDraft'));
  assert.ok(!pageSrc.includes('v-html'));
  assert.ok(!pageSrc.includes('innerHTML'));
});
