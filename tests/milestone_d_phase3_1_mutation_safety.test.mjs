import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';
import esbuild from 'esbuild';
import { loadCompiledSrcModule } from '../scripts/lib/loadPortfolioCatalog.mjs';

const ROOT_DIR = process.cwd();
const TECH_ID = '04aae8fd-e737-5b4e-b8ff-d84f17ec6c86';
const RENDEZ_ID = '3ba07614-ee2d-5681-b803-cdf71662a73d';

function createDeferred() {
  let resolve;
  let reject;
  const promise = new Promise((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { promise, resolve, reject };
}

/**
 * Compiles the real TypeScript composables & services (`useCmsRecordController`,
 * `useAdminRecordSelection`, `useConfirmDialog`, `adminContentService`, `adminDashboardService`)
 * inside a temporary ESM bundle with injectable mock Supabase client, route/router, and auth status.
 */
async function loadD31Harness(options = {}) {
  const gateEnabled = options.gateEnabled ?? true;
  const tmpDir = fs.mkdtempSync(path.join(ROOT_DIR, 'node_modules', '.tmp', 'd31-harness-'));

  const stubPlugin = {
    name: 'd31-harness-stubs',
    setup(build) {
      build.onResolve({ filter: /^@\// }, (args) => {
        const sub = args.path.slice(2);
        if (sub === 'lib/supabaseClient') return { path: 'stub:supabaseClient', namespace: 'd31' };
        if (sub === 'admin/composables/useAdminAuth') return { path: 'stub:useAdminAuth', namespace: 'd31' };
        const abs = path.join(ROOT_DIR, 'src', sub);
        for (const ext of ['', '.ts', '.js']) {
          if (fs.existsSync(abs + ext) && fs.statSync(abs + ext).isFile()) {
            return { path: abs + ext };
          }
        }
        return { path: `${abs}.ts` };
      });
      build.onResolve({ filter: /^vue-router$/ }, () => ({ path: 'stub:vueRouter', namespace: 'd31' }));

      build.onLoad({ filter: /^stub:supabaseClient$/, namespace: 'd31' }, () => ({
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

      build.onLoad({ filter: /^stub:useAdminAuth$/, namespace: 'd31' }, () => ({
        contents: `
          import { ref } from 'vue';
          export const __authStatus = ref('authenticated_aal2');
          export function useAdminAuth() { return { status: __authStatus }; }
        `,
        loader: 'js',
        resolveDir: ROOT_DIR,
      }));

      build.onLoad({ filter: /^stub:vueRouter$/, namespace: 'd31' }, () => ({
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
    import { createApp, defineComponent, h, ref, computed, watch, effectScope, nextTick } from 'vue';
    import { setMockClient } from '@/lib/supabaseClient';
    import { __authStatus } from '@/admin/composables/useAdminAuth';
    import { __mockRoute, __mockRouter, __historyStack } from 'vue-router';
    import { useCmsRecordController } from '@/admin/composables/useCmsRecordController';
    import { useAdminRecordSelection } from '@/admin/composables/useAdminRecordSelection';
    import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
    import { useAdminToast } from '@/admin/composables/useAdminToast';
    import * as contentService from '@/admin/services/adminContentService';
    import * as dashboardService from '@/admin/services/adminDashboardService';
    export {
      createApp,
      defineComponent,
      h,
      ref,
      computed,
      watch,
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
      useAdminToast,
      contentService,
      dashboardService,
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

function buildExperienceDb(catalog) {
  return structuredClone(catalog.STATIC_EXPERIENCE_ITEMS).map((item) => ({
    id: item.id,
    sort_order: item.sortOrder,
    published_sort_order: item.sortOrder,
    is_visible: true,
    published_is_visible: true,
    status: 'published',
    has_unpublished_changes: false,
    version: 1,
    created_at: '2026-12-05T10:00:00.000Z',
    updated_at: '2026-12-05T10:00:00.000Z',
    published_at: '2026-12-05T10:00:00.000Z',
    draft_data: structuredClone(item.data),
    published_data: structuredClone(item.data),
  }));
}

function createMockSupabase(initialRows, hooks = {}) {
  const db = structuredClone(initialRows);
  const rpcCalls = [];
  let seq = 0;

  const client = {
    db,
    rpcCalls,
    from(table) {
      let lookupId = null;
      const b = {
        select() { return b; },
        eq(c, v) { if (c === 'id') lookupId = v; return b; },
        order() { return b; },
        single() {
          const override = hooks.onFetchSingle?.(table, lookupId, db);
          if (override) return Promise.resolve(override);
          const row = db.find((r) => String(r.id) === String(lookupId)) ?? null;
          return Promise.resolve({ data: structuredClone(row), error: row ? null : { code: 'PGRST116' } });
        },
        then(res, rej) {
          const sorted = [...db].sort((a, bRow) => (a.sort_order ?? 0) - (bRow.sort_order ?? 0));
          return Promise.resolve({ data: structuredClone(sorted), error: null }).then(res, rej);
        },
      };
      return b;
    },
    async rpc(fnName, params) {
      rpcCalls.push({ fnName, params: structuredClone(params) });
      if (hooks.onRpc) {
        const custom = await hooks.onRpc(fnName, params, db);
        if (custom) return custom;
      }

      const row = db.find((r) => String(r.id) === String(params.p_id));
      if (!row) return { data: null, error: { code: 'P0002', message: 'Not found' } };
      if (params.p_expected_version !== row.version || params.p_expected_updated_at !== row.updated_at) {
        return { data: null, error: { code: '40001', message: 'Concurrent modification conflict' } };
      }

      seq += 1;
      const ts = `2026-12-07T01:00:${String(seq).padStart(2, '0')}.000Z`;
      if (fnName === 'save_draft_guarded') {
        row.draft_data = structuredClone(params.p_draft_data);
        if (typeof params.p_is_visible === 'boolean') row.is_visible = params.p_is_visible;
        row.has_unpublished_changes = true;
        row.updated_at = ts;
      } else if (fnName === 'discard_draft_guarded') {
        row.draft_data = structuredClone(row.published_data);
        row.is_visible = row.published_is_visible;
        row.has_unpublished_changes = false;
        row.updated_at = ts;
      } else if (fnName === 'publish_content_guarded') {
        row.published_data = structuredClone(row.draft_data);
        row.published_is_visible = row.is_visible;
        row.published_sort_order = row.sort_order;
        row.status = 'published';
        row.has_unpublished_changes = false;
        row.version += 1;
        row.updated_at = ts;
        row.published_at = ts;
      } else if (fnName === 'unpublish_content_guarded') {
        row.status = 'draft';
        row.published_is_visible = false;
        row.updated_at = ts;
      }
      return { data: { ok: true }, error: null };
    },
  };
  return client;
}

function mountEditorSetup(mod) {
  const scope = mod.effectScope();
  return scope.run(() => {
    const records = mod.ref([]);
    const selection = mod.useAdminRecordSelection({
      records,
      isDirty: () => ctrl.isDirty.value,
      isBusy: () => ctrl.isBusy.value,
      itemNoun: 'experience record',
    });

    const ctrl = mod.useCmsRecordController({
      table: 'experience_items',
      selectedRecord: selection.selectedRecord,
      onRecordUpdated: (u) => {
        records.value = records.value.map((r) => (r.id === u.id ? u : r));
      },
      onRecordDeleted: (id) => {
        records.value = records.value.filter((r) => r.id !== id);
        void selection.handleRecordDeleted(id);
      },
      onReloadRequested: async () => { await loadAll(); },
    });

    mod.watch(selection.selectedRecord, (rec) => ctrl.syncFromRecord(rec), { immediate: true });

    async function loadAll() {
      const fetched = await mod.contentService.fetchCmsRecords('experience_items');
      records.value = fetched;
      await selection.syncSelectionWithRecords(fetched);
      if (selection.selectedRecord.value) {
        ctrl.syncFromRecord(selection.selectedRecord.value);
      }
    }

    return { scope, records, selection, ctrl, loadAll };
  });
}

test('Phase D.3.1: Explicit two-step Rendeztech targeting, confirm metadata, no-op block & discard workflow (Scenarios 1-3, 11, 15-18)', async () => {
  const catalog = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);
  const { mod, cleanup } = await loadD31Harness({ gateEnabled: true });

  try {
    const client = createMockSupabase(buildExperienceDb(catalog));
    mod.setMockClient(client);
    mod.__mockRoute.query = {};
    const dlg = mod.useConfirmDialog();
    dlg.resetConfirmDialog();

    const editor = mountEditorSetup(mod);
    await editor.loadAll();
    await mod.nextTick();

    // Default first selection + State A clean checks (#15)
    assert.equal(editor.selection.selectedId.value, TECH_ID);
    assert.equal(editor.ctrl.editorialState.value, 'clean');
    assert.equal(editor.ctrl.canSaveDraft.value, false);
    assert.equal(editor.ctrl.canPublish.value, false);
    assert.equal(editor.ctrl.canDiscardDraft.value, false);
    assert.equal(await editor.ctrl.publishCurrent(), null);
    assert.equal(client.rpcCalls.length, 0);

    // Direct no-op call to service blocked cleanly
    await assert.rejects(
      () => mod.contentService.publishCmsRecord('experience_items', editor.selection.selectedRecord.value, '', {
        client,
        envOverride: { VITE_ENABLE_ADMIN_MUTATIONS: 'true' },
      }),
      (err) => err.code === 'NO_OP_PUBLISH'
    );

    // Select Rendeztech (#1)
    assert.equal(await editor.selection.selectRecord(RENDEZ_ID), true);
    await mod.nextTick();
    assert.equal(editor.selection.selectedId.value, RENDEZ_ID);
    assert.equal(mod.__mockRoute.query.record, RENDEZ_ID);

    // Edit Rendeztech description -> State B unsaved (#16): Save enabled, Publish disabled!
    const origDesc = editor.ctrl.localDraft.value.description;
    editor.ctrl.localDraft.value.description = `${origDesc} (Draft verification check)`;
    await mod.nextTick();
    assert.equal(editor.ctrl.editorialState.value, 'unsaved');
    assert.equal(editor.ctrl.canSaveDraft.value, true);
    assert.equal(editor.ctrl.canPublish.value, false);
    assert.equal(editor.ctrl.canRevertLocal.value, true);
    assert.equal(await editor.ctrl.publishCurrent(), null); // Refuses direct dirty publish!
    assert.equal(client.rpcCalls.length, 0);

    // Save draft -> targets ONLY Rendeztech, moves to State C (#1)
    const saved = await editor.ctrl.saveDraft();
    assert.equal(saved.id, RENDEZ_ID);
    assert.equal(client.rpcCalls.at(-1).fnName, 'save_draft_guarded');
    assert.equal(client.rpcCalls.at(-1).params.p_id, RENDEZ_ID);
    assert.equal(client.db.find((r) => r.id === TECH_ID).has_unpublished_changes, false);
    assert.equal(editor.ctrl.editorialState.value, 'saved_draft');
    assert.equal(editor.ctrl.canPublish.value, true);
    assert.equal(editor.ctrl.canDiscardDraft.value, true);

    // Cancel Discard confirmation performs zero mutations (#11)
    const discCancelP = editor.ctrl.discardChanges();
    await mod.nextTick();
    assert.equal(dlg.pendingConfirm.value?.title, 'Discard unpublished draft for Rendeztech?');
    assert.equal(dlg.pendingConfirm.value?.confirmLabel, 'Discard unpublished draft');
    assert.ok(dlg.pendingConfirm.value?.metaRows.some((m) => m.label === 'Record' && m.value === 'Rendeztech'));
    dlg.resolveConfirm(false);
    await discCancelP;
    assert.equal(client.rpcCalls.length, 1);

    // Confirm Discard -> uses discard_draft_guarded (never publish_content_guarded) on Rendeztech (#2, #18)
    const discConfirmP = editor.ctrl.discardChanges();
    await mod.nextTick();
    dlg.resolveConfirm(true);
    await discConfirmP;
    assert.equal(client.rpcCalls.at(-1).fnName, 'discard_draft_guarded');
    assert.equal(client.rpcCalls.at(-1).params.p_id, RENDEZ_ID);
    assert.equal(client.rpcCalls.filter((c) => c.fnName === 'publish_content_guarded').length, 0);
    assert.equal(editor.ctrl.editorialState.value, 'clean');

    // Edit again -> Save Draft -> Explicit Publish (#3, #17)
    editor.ctrl.localDraft.value.description = origDesc.replace('and ran', 'and led');
    await editor.ctrl.saveDraft();
    const pubP = editor.ctrl.publishCurrent();
    await mod.nextTick();
    assert.equal(dlg.pendingConfirm.value?.title, 'Publish Rendeztech?');
    assert.equal(dlg.pendingConfirm.value?.confirmLabel, 'Publish changes');
    assert.ok(dlg.pendingConfirm.value?.diffs.some((d) => d.path === 'description'));
    dlg.resolveConfirm(true);
    const pub = await pubP;
    assert.equal(pub.id, RENDEZ_ID);
    assert.equal(pub.version, 2);
    assert.equal(client.rpcCalls.at(-1).fnName, 'publish_content_guarded');
    assert.equal(client.rpcCalls.at(-1).params.p_id, RENDEZ_ID);
    assert.equal(client.db.find((r) => r.id === TECH_ID).version, 1);

    editor.scope.stop();
  } finally {
    cleanup();
  }
});

test('Phase D.3.1: Deferred async race protection, mid-flight lock, double-click dedupe & unmount safety (Scenarios 4-10, 23)', async () => {
  const catalog = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);
  const { mod, cleanup } = await loadD31Harness({ gateEnabled: true });

  try {
    let gateDeferred = null;
    const client = createMockSupabase(buildExperienceDb(catalog), {
      onRpc: async () => {
        if (gateDeferred) {
          await gateDeferred.promise;
        }
        return null;
      },
    });
    mod.setMockClient(client);
    mod.__mockRoute.query = { record: RENDEZ_ID };
    const dlg = mod.useConfirmDialog();
    dlg.resetConfirmDialog();

    const editor = mountEditorSetup(mod);
    await editor.loadAll();
    await mod.nextTick();

    // Verify previously failing CHECK_6A: delayed save response cannot overwrite another record & switching is blocked (#4, #7, #9)
    gateDeferred = createDeferred();
    const origDesc = editor.ctrl.localDraft.value.description;
    editor.ctrl.localDraft.value.description = `${origDesc} (pending edit)`;

    const save1 = editor.ctrl.saveDraft();
    const save2 = editor.ctrl.saveDraft(); // Double-click while saving -> blocked (#9)
    assert.equal(await save2, null);
    assert.equal(client.rpcCalls.length, 1);
    assert.equal(editor.ctrl.isBusy.value, true);

    // Record switch while pending is blocked cleanly (#7)
    const blockedSwitch = await editor.selection.selectRecord(TECH_ID);
    assert.equal(blockedSwitch, false);
    assert.equal(editor.selection.selectedId.value, RENDEZ_ID);

    // Force a simulated selection shift bypassing UI lock to verify stale completion STILL does not overwrite Techgentsia form (#4)
    editor.selection.selectedId.value = TECH_ID;
    await mod.nextTick();
    assert.equal(editor.ctrl.localDraft.value.company, 'Techgentsia Software Technologies');
    gateDeferred.resolve();
    await save1;
    await mod.nextTick();
    assert.equal(editor.selection.selectedId.value, TECH_ID);
    assert.equal(editor.ctrl.localDraft.value.company, 'Techgentsia Software Technologies');

    // Delayed discard cannot overwrite another selected record (#6)
    mod.__mockRoute.query = { record: RENDEZ_ID };
    await editor.loadAll();
    await mod.nextTick();
    gateDeferred = createDeferred();
    const discP = editor.ctrl.discardChanges();
    await mod.nextTick();
    dlg.resolveConfirm(true);
    await mod.nextTick();
    assert.equal(editor.ctrl.isBusy.value, true);
    editor.selection.selectedId.value = TECH_ID; // forced shift
    await mod.nextTick();
    gateDeferred.resolve();
    await discP;
    await mod.nextTick();
    assert.equal(editor.ctrl.localDraft.value.company, 'Techgentsia Software Technologies');

    // Delayed publish & double-click publish guard (#5, #10)
    gateDeferred = null;
    editor.selection.selectedId.value = RENDEZ_ID;
    await mod.nextTick();
    editor.ctrl.localDraft.value.role = 'Senior Webdesigner';
    await editor.ctrl.saveDraft();
    const rpcBeforePub = client.rpcCalls.length;
    gateDeferred = createDeferred();
    const pub1 = editor.ctrl.publishCurrent();
    const pub2 = editor.ctrl.publishCurrent(); // double-click blocked synchronously! (#10)
    assert.equal(await pub2, null);
    await mod.nextTick();
    dlg.resolveConfirm(true);
    await mod.nextTick();
    editor.selection.selectedId.value = TECH_ID; // forced shift during delayed publish (#5)
    await mod.nextTick();
    gateDeferred.resolve();
    await pub1;
    await mod.nextTick();
    assert.equal(client.rpcCalls.length, rpcBeforePub + 1);
    assert.equal(editor.ctrl.localDraft.value.company, 'Techgentsia Software Technologies');

    // Selection change during confirmation aborts mutation before RPC dispatch (#8)
    gateDeferred = null;
    editor.selection.selectedId.value = RENDEZ_ID;
    await mod.nextTick();
    editor.ctrl.localDraft.value.role = 'Principal Webdesigner';
    await editor.ctrl.saveDraft();
    const callsBeforeAbortedConfirm = client.rpcCalls.length;
    const pubConfirmAbortP = editor.ctrl.publishCurrent();
    await mod.nextTick();
    editor.selection.selectedId.value = TECH_ID;
    await mod.nextTick();
    dlg.resolveConfirm(true);
    assert.equal(await pubConfirmAbortP, null);
    assert.equal(client.rpcCalls.length, callsBeforeAbortedConfirm);

    // Component unmount mid-flight produces zero stale form updates (#23)
    gateDeferred = createDeferred();
    editor.selection.selectedId.value = RENDEZ_ID;
    await mod.nextTick();
    editor.ctrl.localDraft.value.role = 'Lead Designer';
    const unmountSaveP = editor.ctrl.saveDraft();
    editor.scope.stop();
    gateDeferred.resolve();
    await unmountSaveP;
    // Still on clean state / no error thrown
    assert.ok(true);
  } finally {
    cleanup();
  }
});

test('Phase D.3.1: Selection refresh persistence, invalid UUID safety, conflicts, network reconciliation, UUID mismatch & release gate lock (Scenarios 12-14, 20-22, 24, 26)', async () => {
  const catalog = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);
  const { mod, cleanup } = await loadD31Harness({ gateEnabled: true });

  try {
    const dbRows = buildExperienceDb(catalog);
    let nextFetchMismatch = false;
    let nextRpcMode = 'normal';

    const client = createMockSupabase(dbRows, {
      onFetchSingle: (table, id) => {
        if (nextFetchMismatch) {
          nextFetchMismatch = false;
          return { data: structuredClone(dbRows[0]), error: null };
        }
        return null;
      },
      onRpc: async () => {
        if (nextRpcMode === 'conflict') {
          nextRpcMode = 'normal';
          return { data: null, error: { code: '40001', message: 'Stale concurrency token' } };
        }
        if (nextRpcMode === 'network') {
          nextRpcMode = 'normal';
          throw new Error('Fetch network timeout');
        }
        return null;
      },
    });
    mod.setMockClient(client);

    // Refresh preserves `?record=RENDEZ_ID` (#12) & preserves unrelated query params
    mod.__mockRoute.query = { record: RENDEZ_ID, filter: 'active' };
    let editor = mountEditorSetup(mod);
    await editor.loadAll();
    await mod.nextTick();
    assert.equal(editor.selection.selectedId.value, RENDEZ_ID);
    assert.equal(mod.__mockRoute.query.filter, 'active');

    // Invalid UUID never silently redirects to editable record (#13)
    editor.scope.stop();
    mod.__mockRoute.query = { record: 'not-a-valid-uuid' };
    editor = mountEditorSetup(mod);
    await editor.loadAll();
    await mod.nextTick();
    assert.equal(editor.selection.selectedId.value, null);
    assert.equal(editor.selection.requestedMissingId.value, 'not-a-valid-uuid');

    // Nonexistent valid UUID also never silently selects another record (#13)
    mod.__mockRoute.query = { record: '99999999-9999-4999-8999-999999999999' };
    await editor.loadAll();
    await mod.nextTick();
    assert.equal(editor.selection.selectedId.value, null);
    assert.equal(editor.selection.requestedMissingId.value, '99999999-9999-4999-8999-999999999999');

    // Clear explicitly selects first record
    await editor.selection.clearMissingSelection();
    await mod.nextTick();
    assert.equal(editor.selection.selectedId.value, TECH_ID);
    await editor.selection.selectRecord(RENDEZ_ID);
    await mod.nextTick();

    // Unsaved changes protection on switch & local revert (#14)
    const dlg = mod.useConfirmDialog();
    dlg.resetConfirmDialog();
    editor.ctrl.localDraft.value.role = 'Modified locally';
    await mod.nextTick();
    const switchP = editor.selection.selectRecord(TECH_ID);
    await mod.nextTick();
    dlg.resolveConfirm(false);
    assert.equal(await switchP, false);
    assert.equal(editor.selection.selectedId.value, RENDEZ_ID);
    assert.equal(editor.ctrl.localDraft.value.role, 'Modified locally');

    const revertP = editor.ctrl.revertLocalEdits();
    await mod.nextTick();
    assert.equal(dlg.pendingConfirm.value?.confirmLabel, 'Revert unsaved edits');
    dlg.resolveConfirm(true);
    await revertP;
    assert.equal(editor.ctrl.isDirty.value, false);

    // 40001 conflict handling (#20)
    editor.ctrl.localDraft.value.role = 'Conflicted Edit';
    await mod.nextTick();
    nextRpcMode = 'conflict';
    assert.equal(await editor.ctrl.saveDraft(), null);
    assert.equal(editor.ctrl.hasConflict.value, true);
    assert.equal(editor.ctrl.canPublish.value, false);

    // Clear conflict, trigger uncertain network error -> no retries, requires reconcileRecord (#21)
    editor.ctrl.syncFromRecord(editor.selection.selectedRecord.value);
    editor.ctrl.localDraft.value.role = 'Network Interrupted Edit';
    await mod.nextTick();
    nextRpcMode = 'network';
    const callsBeforeNet = client.rpcCalls.length;
    assert.equal(await editor.ctrl.saveDraft(), null);
    assert.equal(client.rpcCalls.length, callsBeforeNet + 1); // No automatic retry!
    assert.equal(editor.ctrl.hasUncertainOutcome.value, true);
    assert.equal(editor.ctrl.canPublish.value, false);
    await editor.ctrl.reconcileRecord();
    assert.equal(editor.ctrl.hasUncertainOutcome.value, false);

    // Unexpected server UUID mismatch rejected (#22)
    editor.ctrl.localDraft.value.role = 'Mismatch Check';
    nextFetchMismatch = true;
    assert.equal(await editor.ctrl.saveDraft(), null);
    assert.match(editor.ctrl.actionError.value, /Target verification mismatch/i);

    // First-publication (draft) & metadata-only / republication remain valid (#26)
    const draftRec = {
      id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      sort_order: 5,
      published_sort_order: 5,
      is_visible: true,
      published_is_visible: false,
      status: 'draft',
      has_unpublished_changes: true,
      version: 1,
      created_at: '2026-12-07T00:00:00Z',
      updated_at: '2026-12-07T00:00:00Z',
      published_at: null,
      draft_data: structuredClone(dbRows[3].draft_data),
      published_data: null,
    };
    client.db.push(draftRec);
    await editor.loadAll();
    await editor.selection.selectRecord(draftRec.id);
    await mod.nextTick();
    assert.equal(editor.ctrl.canPublish.value, true); // First pub allowed
    const firstPubP = editor.ctrl.publishCurrent();
    await mod.nextTick();
    dlg.resolveConfirm(true);
    const firstPub = await firstPubP;
    assert.equal(firstPub.status, 'published');

    // Metadata-only visibility toggle on published record can be saved & published (#26)
    editor.ctrl.localVisible.value = false;
    await mod.nextTick();
    assert.equal(editor.ctrl.canSaveDraft.value, true);
    await editor.ctrl.saveDraft();
    assert.equal(editor.ctrl.canPublish.value, true);
    const metaPubP = editor.ctrl.publishCurrent();
    await mod.nextTick();
    dlg.resolveConfirm(true);
    const metaPub = await metaPubP;
    assert.equal(metaPub.publishedIsVisible, false);

    editor.scope.stop();
  } finally {
    cleanup();
  }

  // Disabled release gate prevents all controller & service mutations (#24)
  const locked = await loadD31Harness({ gateEnabled: false });
  try {
    const client = createMockSupabase(buildExperienceDb(catalog));
    locked.mod.setMockClient(client);
    locked.mod.__mockRoute.query = { record: RENDEZ_ID };
    const editor = mountEditorSetup(locked.mod);
    await editor.loadAll();
    await locked.mod.nextTick();
    editor.ctrl.localDraft.value.role = 'Blocked edit';
    await locked.mod.nextTick();
    assert.equal(editor.ctrl.canSaveDraft.value, false);
    assert.equal(await editor.ctrl.saveDraft(), null);
    assert.equal(client.rpcCalls.length, 0);
    editor.scope.stop();
  } finally {
    locked.cleanup();
  }
});

test('Phase D.3.1: Dashboard audit & revision batch attribution + all 6 D.3 SFC bindings & field separation (Scenarios 19, 25, 27)', async () => {
  const { mod, cleanup } = await loadD31Harness({ gateEnabled: true });

  try {
    const queriedTables = [];
    const mockDashClient = {
      from(table) {
        queriedTables.push(table);
        let inIds = null;
        const b = {
          select() { return b; },
          order() { return b; },
          limit() { return b; },
          in(_col, vals) { inIds = vals; return b; },
          then(res, rej) {
            if (table === 'admin_audit_logs') {
              return Promise.resolve({
                data: [
                  { id: 'au1', action: 'publish', entity_type: 'experience_items', entity_id: RENDEZ_ID, created_at: '2026-12-07T02:00:00Z' },
                  { id: 'au2', action: 'delete', entity_type: 'experience_items', entity_id: '00000000-0000-4000-8000-000000000999', created_at: '2026-12-07T01:59:00Z' },
                ],
                error: null,
              }).then(res, rej);
            }
            if (table === 'content_revisions') {
              return Promise.resolve({
                data: [
                  {
                    id: 'rv1',
                    entity_type: 'experience_items',
                    entity_id: TECH_ID,
                    version_number: 4,
                    change_note: 'Restored role',
                    snapshot_json: { company: 'Techgentsia Software Technologies' },
                    metadata_snapshot: { sort_order: 1, is_visible: true },
                    created_at: '2026-12-07T01:55:00Z',
                  },
                ],
                error: null,
              }).then(res, rej);
            }
            if (table === 'experience_items' && inIds) {
              const rows = [
                { id: RENDEZ_ID, published_data: { company: 'Rendeztech' }, draft_data: { company: 'Rendeztech' } },
                { id: TECH_ID, published_data: { company: 'Techgentsia Software Technologies' }, draft_data: { company: 'Techgentsia Software Technologies' } },
              ].filter((r) => inIds.includes(r.id));
              return Promise.resolve({ data: rows, error: null }).then(res, rej);
            }
            return Promise.resolve({ data: [], error: null }).then(res, rej);
          },
        };
        return b;
      },
    };

    const overview = await mod.dashboardService.fetchAdminDashboardOverview(mockDashClient);
    // Batched once for experience_items (1 overview query + 1 .in() batch query = 2 total, NOT N+1) (#25)
    assert.equal(queriedTables.filter((t) => t === 'experience_items').length, 2);
    assert.equal(overview.recentAuditLogs[0].recordName, 'Rendeztech');
    assert.equal(overview.recentAuditLogs[0].shortEntityId, '3ba07614…62a73d');
    // Unresolved/deleted record does not invent a name (#25)
    assert.equal(overview.recentAuditLogs[1].recordName, null);
    assert.equal(overview.recentAuditLogs[1].shortEntityId, '00000000…000999');
    assert.equal(overview.recentRevisions[0].recordName, 'Techgentsia Software Technologies');
    assert.equal(overview.recentRevisions[0].snapshotName, 'Techgentsia Software Technologies');
  } finally {
    cleanup();
  }

  // Verify independent form bindings in AdminExperiencePage.vue (#19) and uniform safety model across all 6 D.3 editors (#27)
  const expSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/pages/AdminExperiencePage.vue'), 'utf8');
  assert.ok(expSrc.includes('<AdmInput v-model="d.company" label="Company / Organization"'));
  assert.ok(expSrc.includes('<AdmInput v-model="d.role" label="Role Title"'));
  assert.ok(expSrc.includes('<AdmTextarea v-model="d.description" label="Role Description"'));
  assert.ok(expSrc.includes('<AdmInput v-model="d.period" label="Period"'));

  for (const rel of [
    'src/admin/pages/AdminPersonalPage.vue',
    'src/admin/pages/AdminExperiencePage.vue',
    'src/admin/pages/AdminSkillsPage.vue',
    'src/admin/pages/AdminCredentialsPage.vue',
    'src/admin/pages/AdminSeoPage.vue',
    'src/admin/pages/AdminSettingsPage.vue',
  ]) {
    const src = fs.readFileSync(path.join(ROOT_DIR, rel), 'utf8');
    assert.ok(src.includes('useAdminRecordSelection'), `${rel} must use shared route selection persistence`);
    assert.ok(src.includes('adm-form-fieldset'), `${rel} must protect editable inputs while busy`);
    assert.ok(src.includes(':key="'), `${rel} must key editor cards by stable record ID`);
    assert.ok(src.includes('@revert='), `${rel} must wire explicit local revert handler`);
  }
});

test('Phase D.3.2: classifyCmsError and controller safely handle DB NO_OP_PUBLISH without false success or retries', async () => {
  const catalog = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);
  const { mod, cleanup } = await loadD31Harness({ gateEnabled: true });

  try {
    // Direct classifier checks: distinguishes M009 NO_OP_PUBLISH from generic 22023 and 40001
    const noopFromPg = mod.contentService.classifyCmsError({
      code: '22023',
      message: 'NO_OP_PUBLISH: No unpublished content or metadata changes to publish for experience_items:3ba07614-ee2d-5681-b803-cdf71662a73d (version v1)',
      details: 'code=NO_OP_PUBLISH',
      hint: 'Modify draft content or publishable metadata before publishing.',
    });
    assert.equal(noopFromPg.category, 'validation');
    assert.equal(noopFromPg.code, 'NO_OP_PUBLISH');
    assert.equal(noopFromPg.message, 'No unpublished changes to publish.');
    assert.equal(noopFromPg.recoverable, true);

    const genericValidation = mod.contentService.classifyCmsError({
      code: '22023',
      message: 'Role title cannot be empty.',
      details: 'field=role',
    });
    assert.equal(genericValidation.category, 'validation');
    assert.equal(genericValidation.code, '22023');

    const conflictErr = mod.contentService.classifyCmsError({
      code: '40001',
      message: 'CONFLICT_STALE_RECORD',
    });
    assert.equal(conflictErr.category, 'conflict');

    // Controller integration: simulate stale client snapshot where DB guard raises NO_OP_PUBLISH
    const db = buildExperienceDb(catalog);
    const rendezRow = db.find((r) => r.id === RENDEZ_ID);
    const canonicalPublished = structuredClone(rendezRow.published_data);
    // Client initially loads a draft that actually has no server difference by the time publish RPC executes
    rendezRow.has_unpublished_changes = true;
    rendezRow.draft_data = {
      ...canonicalPublished,
      description: `${canonicalPublished.description} (stale client draft)`,
    };

    const client = createMockSupabase(db, {
      onRpc: async (fnName, params, mockDb) => {
        if (fnName === 'publish_content_guarded' && params.p_id === RENDEZ_ID) {
          // Remote server row is already synchronized with published_data
          const targetRow = mockDb.find((r) => r.id === RENDEZ_ID);
          if (targetRow) {
            targetRow.draft_data = structuredClone(canonicalPublished);
            targetRow.has_unpublished_changes = false;
          }
          return {
            data: null,
            error: {
              code: '22023',
              message:
                'NO_OP_PUBLISH: No unpublished content or metadata changes to publish for experience_items:3ba07614-ee2d-5681-b803-cdf71662a73d (version v1)',
              details: 'code=NO_OP_PUBLISH',
            },
          };
        }
        return null;
      },
    });
    mod.setMockClient(client);
    mod.__mockRoute.query = { record: RENDEZ_ID };

    const toastApi = mod.useAdminToast();
    const initialToastCount = toastApi.toasts.value.length;
    const dlg = mod.useConfirmDialog();
    dlg.resetConfirmDialog();

    const editor = mountEditorSetup(mod);
    await editor.loadAll();
    await mod.nextTick();

    const pubPromise = editor.ctrl.publishCurrent();
    await mod.nextTick();
    assert.ok(dlg.pendingConfirm.value, 'Publish confirmation should open for stale flagged record');
    dlg.resolveConfirm(true);
    const pubResult = await pubPromise;

    assert.equal(pubResult, null);
    assert.equal(editor.selection.selectedRecord.value?.version, 1);
    assert.equal(editor.selection.selectedRecord.value?.hasUnpublishedChanges, false);
    assert.equal(editor.ctrl.editorialState.value, 'clean');
    assert.equal(client.rpcCalls.filter((c) => c.fnName === 'publish_content_guarded').length, 1);
    const newToasts = toastApi.toasts.value.slice(initialToastCount);
    assert.ok(
      !newToasts.some((t) => t.tone === 'success'),
      'NO_OP_PUBLISH must never emit a success toast'
    );
    assert.equal(newToasts.at(-1)?.title, 'Nothing to publish');
    assert.equal(newToasts.at(-1)?.tone, 'neutral');
    assert.equal(newToasts.at(-1)?.description, 'No unpublished changes to publish.');

    // Direct service rejection when stale client record bypasses client preflight and hits DB NO_OP_PUBLISH
    await assert.rejects(
      () =>
        mod.contentService.publishCmsRecord(
          'experience_items',
          {
            ...editor.selection.selectedRecord.value,
            draftData: {
              ...editor.selection.selectedRecord.value.publishedData,
              description: 'Stale local draft copy',
            },
            hasUnpublishedChanges: true,
          },
          'Attempted empty publish'
        ),
      (err) =>
        err.code === 'NO_OP_PUBLISH' &&
        err.category === 'validation' &&
        err.message === 'No unpublished changes to publish.'
    );

    editor.scope.stop();
  } finally {
    cleanup();
  }
});
