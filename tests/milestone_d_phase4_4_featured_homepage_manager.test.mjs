import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';
import esbuild from 'esbuild';
import { parse } from '@vue/compiler-sfc';

const ROOT_DIR = process.cwd();

const PROJ_1 = '22222222-2222-5222-8222-222222222201';
const PROJ_2 = '22222222-2222-5222-8222-222222222202';
const PROJ_3 = '22222222-2222-5222-8222-222222222203';

async function loadD44Harness(options = {}) {
  const gateEnabled = options.gateEnabled ?? true;
  const tmpDir = fs.mkdtempSync(path.join(ROOT_DIR, 'node_modules', '.tmp', 'd44-harness-'));

  const stubPlugin = {
    name: 'd44-harness-stubs',
    setup(build) {
      build.onResolve({ filter: /^@\// }, (args) => {
        const sub = args.path.slice(2);
        if (sub === 'lib/supabaseClient') return { path: 'stub:supabaseClient', namespace: 'd44' };
        const abs = path.join(ROOT_DIR, 'src', sub);
        for (const ext of ['', '.ts', '.js']) {
          if (fs.existsSync(abs + ext) && fs.statSync(abs + ext).isFile()) return { path: abs + ext };
        }
        return { path: `${abs}.ts` };
      });
      build.onLoad({ filter: /^stub:supabaseClient$/, namespace: 'd44' }, () => ({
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
    },
  };

  const entryFile = path.join(tmpDir, 'entry.ts');
  fs.writeFileSync(
    entryFile,
    `
    import { setMockClient } from '@/lib/supabaseClient';
    import * as contentService from '@/admin/services/adminContentService';
    import * as releaseGate from '@/admin/config/releaseGate';
    export { setMockClient, contentService, releaseGate };
  `
  );

  if (options.withPage) {
    const filename = path.join(ROOT_DIR, 'src/admin/pages/AdminFeaturedPage.vue');
    const { descriptor } = parse(fs.readFileSync(filename, 'utf8'), { filename });
    const script = descriptor.scriptSetup.content
      .replace(/import [^\n]+ from ['"][^'"]+\.vue['"];\n/g, '')
      .replace("import { useRouter } from 'vue-router';", 'const useRouter = () => ({ push() {} });')
      .replace(/^import .*useAdminToast.*$/m, 'const useAdminToast = () => ({ pushToast() {} });')
      .replace(/^import .*useConfirmDialog.*$/m, 'const useConfirmDialog = () => ({ confirm: (...args) => confirmHandler(...args) });')
      .replace(/^import .*useUnsavedChanges.*$/m, 'const useUnsavedChanges = () => {};')
      .replace(/onMounted\(\(\) => \{\s*void loadAll\(false\);\s*\}\);/, '');
    fs.appendFileSync(entryFile, `
      ${script}
      let confirmHandler = async () => false;
      export const page = {
        loadAll, projects, actionError, conflictDetected, isMutating,
        handleToggleHomeSelected, handlePublishHomepageArrangement,
        setConfirm(handler) { confirmHandler = handler; },
      };
    `);
  }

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

function buildRows() {
  const makeData = (num, title, withShowcase = true) => ({
    number: num,
    actionLabel: 'Explore Case Study',
    pixelWord: 'WORK',
    title,
    summary: `${title} summary text.`,
    tags: ['Product Design'],
    theme: 'dark',
    inProgress: false,
    ...(withShowcase
      ? {
          homeShowcase: {
            number: num,
            title,
            summary: `${title} showcase summary.`,
            timeline: '2025',
            role: 'Lead Designer',
            accentColor: '#d97757',
            surfaceBg: '#1c1917',
            metrics: [{ value: '50%', label: 'Impact' }],
            tools: ['Figma'],
          },
        }
      : {}),
  });

  return [
    {
      id: PROJ_1,
      slug: 'proj-one',
      published_slug: 'proj-one',
      category_id: null,
      published_category_id: null,
      cover_media_id: null,
      published_cover_media_id: null,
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
      draft_data: makeData('01', 'Project One'),
      published_data: makeData('01', 'Project One'),
      published_at: '2026-01-01T00:00:00Z',
      updated_at: '2026-01-02T00:00:00Z',
    },
    {
      id: PROJ_2,
      slug: 'proj-two',
      published_slug: 'proj-two',
      category_id: null,
      published_category_id: null,
      cover_media_id: null,
      published_cover_media_id: null,
      is_featured: false,
      published_is_featured: false,
      is_home_selected: true,
      published_is_home_selected: true,
      home_sort_order: 2,
      published_home_sort_order: 2,
      sort_order: 2,
      published_sort_order: 2,
      status: 'published',
      is_visible: true,
      published_is_visible: true,
      has_unpublished_changes: true,
      version: 3,
      draft_data: makeData('02', 'Project Two (Unrelated Draft Edit)'),
      published_data: makeData('02', 'Project Two'),
      published_at: '2026-01-01T00:00:00Z',
      updated_at: '2026-01-03T00:00:00Z',
    },
    {
      id: PROJ_3,
      slug: 'proj-three',
      published_slug: null,
      category_id: null,
      published_category_id: null,
      cover_media_id: null,
      published_cover_media_id: null,
      is_featured: false,
      published_is_featured: false,
      is_home_selected: false,
      published_is_home_selected: false,
      home_sort_order: 0,
      published_home_sort_order: 0,
      sort_order: 3,
      published_sort_order: null,
      status: 'archived',
      is_visible: false,
      published_is_visible: null,
      has_unpublished_changes: false,
      version: 1,
      draft_data: makeData('03', 'Archived Project', false),
      published_data: null,
      published_at: null,
      updated_at: '2026-01-04T00:00:00Z',
    },
  ];
}

function createMockClient(initialRows = buildRows()) {
  const rows = structuredClone(initialRows);
  const rpcCalls = [];
  const directMutations = [];

  return {
    rows,
    rpcCalls,
    directMutations,
    from(table) {
      let filterId = null;
      const builder = {
        select() { return builder; },
        eq(col, val) { if (col === 'id') filterId = val; return builder; },
        order() { return builder; },
        insert() { directMutations.push(table); return Promise.resolve({ data: null, error: { code: '42501' } }); },
        update() { directMutations.push(table); return Promise.resolve({ data: null, error: { code: '42501' } }); },
        delete() { directMutations.push(table); return Promise.resolve({ data: null, error: { code: '42501' } }); },
        async single() {
          const found = rows.find((r) => r.id === filterId) ?? null;
          return found ? { data: structuredClone(found), error: null } : { data: null, error: { code: 'PGRST116' } };
        },
        then(resolve) {
          return Promise.resolve({
            data: table === 'projects' ? structuredClone(rows) : [],
            error: null,
          }).then(resolve);
        },
      };
      return builder;
    },
    async rpc(fnName, params) {
      rpcCalls.push({ fnName, params: structuredClone(params) });

      if (fnName === 'assign_featured_project_draft_guarded') {
        const target = rows.find((r) => r.id === params.p_target_project_id);
        const holder = rows.find((r) => r.is_featured);
        if (!target || target.status === 'archived') {
          return { data: null, error: { code: '22023', message: 'Archived projects cannot be featured' } };
        }
        if (target.is_featured) {
          return { data: null, error: { code: '22023', details: 'code=NO_OP_FEATURED', message: 'Already draft featured (code=NO_OP_FEATURED)' } };
        }
        if (target.version !== params.p_target_expected_version || target.updated_at !== params.p_target_expected_updated_at) {
          return { data: null, error: { code: '40001', message: 'Stale target token' } };
        }
        if ((holder?.id ?? null) !== params.p_expected_current_draft_featured_id) {
          return { data: null, error: { code: '40001', message: 'Stale draft holder' } };
        }
        if (holder && (holder.version !== params.p_expected_current_draft_featured_version || holder.updated_at !== params.p_expected_current_draft_featured_updated_at)) {
          return { data: null, error: { code: '40001', message: 'Stale draft holder version' } };
        }
        if (holder) {
          holder.is_featured = false;
          holder.has_unpublished_changes = true;
          holder.version += 1;
          holder.updated_at = `2026-02-01T00:00:0${holder.version}Z`;
        }
        target.is_featured = true;
        target.has_unpublished_changes = true;
        target.version += 1;
        target.updated_at = `2026-02-01T00:00:0${target.version}Z`;
        return { data: null, error: null };
      }

      if (fnName === 'publish_featured_project_guarded') {
        const next = rows.find((r) => r.id === params.p_new_featured_id);
        const pubHolder = rows.find((r) => r.published_is_featured);
        if (!next || !next.is_featured || next.status !== 'published' || !next.published_is_visible) {
          return { data: null, error: { code: '22023', message: 'Ineligible for featured publication' } };
        }
        if (next.version !== params.p_new_expected_version || next.updated_at !== params.p_new_expected_updated_at) {
          return { data: null, error: { code: '40001', message: 'Stale new featured token' } };
        }
        if ((pubHolder?.id ?? null) !== params.p_expected_published_featured_id) {
          return { data: null, error: { code: '40001', message: 'Stale published holder' } };
        }
        if (pubHolder) {
          pubHolder.published_is_featured = false;
          pubHolder.version += 1;
          pubHolder.updated_at = `2026-02-01T00:00:1${pubHolder.version}Z`;
        }
        next.published_is_featured = true;
        next.version += 1;
        next.updated_at = `2026-02-01T00:00:1${next.version}Z`;
        return { data: null, error: null };
      }

      if (fnName === 'save_draft_guarded') {
        const row = rows.find((r) => r.id === params.p_id);
        if (!row) return { data: null, error: { code: 'P0002' } };
        const extra = params.p_extra ?? {};
        if ('is_featured' in extra) {
          return { data: null, error: { code: '22023', message: 'is_featured forbidden in save_draft_guarded' } };
        }
        if ('is_home_selected' in extra) row.is_home_selected = extra.is_home_selected;
        if ('home_sort_order' in extra) row.home_sort_order = extra.home_sort_order;
        row.has_unpublished_changes = true;
        row.version += 1;
        row.updated_at = `2026-02-01T00:00:2${row.version}Z`;
        return { data: structuredClone(row), error: null };
      }

      if (fnName === 'reorder_items_guarded') {
        if (params.p_column === 'home_sort_order') {
          (params.p_ids ?? []).forEach((id, i) => {
            const row = rows.find((r) => r.id === id);
            if (row) {
              row.home_sort_order = i + 1;
              row.has_unpublished_changes = true;
              row.version += 1;
            }
          });
        }
        return { data: null, error: null };
      }

      return { data: null, error: { message: `Unexpected RPC ${fnName}` } };
    },
  };
}

test('1, 2 & 3. Featured draft assignment & atomic publication preserve unrelated draft_data and reject NO_OP_FEATURED / archived / stale tokens', async () => {
  const { mod, cleanup } = await loadD44Harness({ gateEnabled: true });
  try {
    const client = createMockClient();
    mod.setMockClient(client);

    const recs = await mod.contentService.fetchCmsRecords('projects');
    const p1 = recs.find((r) => r.id === PROJ_1);
    const p2 = recs.find((r) => r.id === PROJ_2);
    const p3 = recs.find((r) => r.id === PROJ_3);

    // Archived rejected
    await assert.rejects(
      () => mod.contentService.assignFeaturedProjectDraft(p3, p1),
      (err) => err.category === 'validation'
    );

    // NO_OP_FEATURED rejected when already draft featured
    await assert.rejects(
      () => mod.contentService.assignFeaturedProjectDraft(p1, p1),
      (err) => err.code === 'NO_OP_FEATURED'
    );

    // Draft assignment swaps is_featured ONLY without altering p2's unrelated draft_data
    const assigned = await mod.contentService.assignFeaturedProjectDraft(p2, p1);
    assert.equal(assigned.isFeatured, true);
    assert.equal(assigned.publishedIsFeatured, false);
    assert.equal(assigned.draftData.title, 'Project Two (Unrelated Draft Edit)');
    assert.equal(assigned.publishedData.title, 'Project Two');
    assert.equal(client.directMutations.length, 0);

    // Re-fetch refreshed tokens for p1 and publish atomic featured handoff
    const afterAssign = await mod.contentService.fetchCmsRecords('projects');
    const p1Fresh = afterAssign.find((r) => r.id === PROJ_1);
    const p2Fresh = afterAssign.find((r) => r.id === PROJ_2);

    const published = await mod.contentService.publishFeaturedProject(p2Fresh, p1Fresh, 'Promote Project Two');
    assert.equal(published.publishedIsFeatured, true);
    // Unrelated draft_data on p2 was NOT accidentally published!
    assert.equal(published.publishedData.title, 'Project Two');
    assert.equal(published.draftData.title, 'Project Two (Unrelated Draft Edit)');

    // Stale token rejected with 40001 conflict
    await assert.rejects(
      () => mod.contentService.assignFeaturedProjectDraft(p1, p2Fresh),
      (err) => err.category === 'conflict'
    );
  } finally {
    cleanup();
  }
});

test('4 & 5. Homepage selection, home_sort_order reordering, homeShowcase preservation, and unrelated draft publish protection', async () => {
  const { mod, cleanup } = await loadD44Harness({ gateEnabled: true });
  try {
    const client = createMockClient();
    mod.setMockClient(client);

    const recs = await mod.contentService.fetchCmsRecords('projects');
    const p1 = recs.find((r) => r.id === PROJ_1);
    const p2 = recs.find((r) => r.id === PROJ_2);

    // p1 has no homepage diff and no unrelated edits
    assert.equal(mod.contentService.hasHomepageMetadataChanges(p1), false);
    assert.equal(mod.contentService.hasUnrelatedNonHomepageChanges(p1), false);

    // p2 has unrelated draft_data edit -> must block generic homepage publication
    assert.equal(mod.contentService.hasUnrelatedNonHomepageChanges(p2), true);

    // Reorder homepage projects via home_sort_order
    await mod.contentService.reorderCmsRecords('projects', [p2, p1], { column: 'home_sort_order' });
    const afterReorder = await mod.contentService.fetchCmsRecords('projects');
    const p1Reordered = afterReorder.find((r) => r.id === PROJ_1);
    const p2Reordered = afterReorder.find((r) => r.id === PROJ_2);

    assert.equal(p2Reordered.homeSortOrder, 1);
    assert.equal(p1Reordered.homeSortOrder, 2);
    assert.equal(mod.contentService.hasHomepageMetadataChanges(p1Reordered), true);
    assert.equal(mod.contentService.hasUnrelatedNonHomepageChanges(p1Reordered), false);
    assert.ok(p1Reordered.draftData.homeShowcase);

    // Diff includes _meta.homeSortOrder
    const diffs = mod.contentService.computeRecordDiff(p1Reordered.publishedData, p1Reordered.draftData, {
      publishedHomeSelected: p1Reordered.publishedIsHomeSelected,
      draftHomeSelected: p1Reordered.isHomeSelected,
      publishedHomeSortOrder: p1Reordered.publishedHomeSortOrder,
      draftHomeSortOrder: p1Reordered.homeSortOrder,
    });
    assert.ok(diffs.some((d) => d.path === '_meta.homeSortOrder' && d.before === '1' && d.after === '2'));
  } finally {
    cleanup();
  }
});

test('6. Release gate (VITE_ENABLE_ADMIN_MUTATIONS=false) blocks featured and homepage mutations locally', async () => {
  const { mod, cleanup } = await loadD44Harness({ gateEnabled: false });
  try {
    const client = createMockClient();
    mod.setMockClient(client);
    const recs = await mod.contentService.fetchCmsRecords('projects');
    const p1 = recs[0];
    const p2 = recs[1];

    assert.equal(mod.releaseGate.isAdminMutationsEnabled(), false);
    await assert.rejects(
      () => mod.contentService.assignFeaturedProjectDraft(p2, p1),
      (err) => err.category === 'release_gate' && err.code === 'RELEASE_GATE_LOCKED'
    );
    await assert.rejects(
      () => mod.contentService.publishFeaturedProject(p1, null),
      (err) => err.category === 'release_gate' && err.code === 'RELEASE_GATE_LOCKED'
    );
    await assert.rejects(
      () => mod.contentService.reorderCmsRecords('projects', [p2, p1], { column: 'home_sort_order' }),
      (err) => err.category === 'release_gate' && err.code === 'RELEASE_GATE_LOCKED'
    );
    assert.equal(client.rpcCalls.length, 0);
  } finally {
    cleanup();
  }
});

test('7. SFC, Router & Layout wiring for /admin/featured preserves security, D.4/D.5 locks, and Projects layout fix', () => {
  const pageSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/pages/AdminFeaturedPage.vue'), 'utf8');
  const routerSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/router/index.ts'), 'utf8');
  const layoutSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/layouts/AdminLayout.vue'), 'utf8');

  assert.ok(routerSrc.includes("path: '/admin/featured'"));
  assert.ok(routerSrc.includes("name: 'admin-featured'"));
  assert.ok(routerSrc.includes('AdminFeaturedPage.vue'));

  assert.ok(layoutSrc.includes("id: 'featured', label: 'Featured & Homepage', activeRoute: '/admin/featured'"));
  assert.ok(layoutSrc.includes("id: 'archive', label: 'Archive Pins', phase: 'D.4'"));
  assert.ok(layoutSrc.includes("id: 'case-studies', label: 'Case Studies', phase: 'D.4'"));
  assert.ok(layoutSrc.includes("id: 'media', label: 'Media Library', phase: 'D.5'"));

  assert.ok(pageSrc.includes('assignFeaturedProjectDraft'));
  assert.ok(pageSrc.includes('publishFeaturedProject'));
  assert.ok(pageSrc.includes('saveHomepageArrangementDraft'));
  assert.ok(pageSrc.includes('publishHomepageArrangement'));
  assert.equal(pageSrc.includes('Publish Home<'), false);
  assert.equal(pageSrc.includes('Publish Removal'), false);
  assert.ok(pageSrc.includes('hasHomepageMetadataChanges'));
  assert.ok(pageSrc.includes('hasUnrelatedNonHomepageChanges'));
  assert.ok(pageSrc.includes('AdmReleaseGateBanner'));
  assert.ok(pageSrc.includes('AdmDiffPreviewDialog'));
  assert.equal(pageSrc.includes('v-html'), false);
  assert.equal(pageSrc.includes('.innerHTML'), false);
});

test('8. Atomic homepage service entry points enforce release gate, argument contracts, and NO_OP_HOMEPAGE_PUBLICATION', async () => {
  const { mod, cleanup } = await loadD44Harness({ gateEnabled: true });
  try {
    const rpcCalls = [];
    const previous = [{ id: PROJ_1, homeSortOrder: 5 }, { id: PROJ_2, homeSortOrder: 15 }];
    const saved = [{ id: PROJ_2, homeSortOrder: 7 }, { id: PROJ_1, homeSortOrder: 19 }];
    const tokens = { [PROJ_1]: { version: 2, updated_at: '2026-01-02T00:00:00.123456Z' } };
    mod.setMockClient({
      async rpc(fnName, params) {
        rpcCalls.push({ fnName, params });
        if (fnName === 'publish_homepage_arrangement_guarded' && params.p_note === 'noop') {
          return { data: null, error: { code: '22023', details: 'code=NO_OP_HOMEPAGE_PUBLICATION', message: 'No-op' } };
        }
        if (params.p_note === 'stale') return { error: { code: '40001', message: 'Arrangement changed' } };
        if (params.p_note === 'network') throw new TypeError('Failed to fetch');
        return { data: { changed_count: 2, published_ids: [PROJ_2, PROJ_1], draft_ids: [PROJ_2, PROJ_1] }, error: null };
      },
    });

    const serialized = (items) => items.map(({ id, homeSortOrder }) => ({ id, home_sort_order: homeSortOrder }));
    const draftRes = await mod.contentService.saveHomepageArrangementDraft(saved, previous, tokens);
    assert.equal(draftRes.changed_count, 2);
    assert.deepEqual(rpcCalls[0], {
      fnName: 'save_homepage_arrangement_draft_guarded',
      params: {
        p_items: serialized(saved),
        p_expected_current_draft: serialized(previous),
        p_expected_versions: tokens,
      },
    });

    const pubRes = await mod.contentService.publishHomepageArrangement(saved, saved, previous, tokens, 'Atomic update');
    assert.equal(pubRes.changed_count, 2);
    assert.deepEqual(rpcCalls[1], {
      fnName: 'publish_homepage_arrangement_guarded',
      params: {
        p_items: serialized(saved),
        p_expected_saved_draft: serialized(saved),
        p_expected_published: serialized(previous),
        p_expected_versions: tokens,
        p_note: 'Atomic update',
      },
    });

    for (const [note, category] of [['noop', 'no-op'], ['stale', 'conflict'], ['network', 'network']]) {
      const before = rpcCalls.length;
      await assert.rejects(
        () => mod.contentService.publishHomepageArrangement([], [], [], {}, note),
        (err) => note === 'noop' ? err.code === 'NO_OP_HOMEPAGE_PUBLICATION' : err.category === category
      );
      assert.equal(rpcCalls.length, before + 1);
      assert.deepEqual(rpcCalls.at(-1).params.p_expected_saved_draft, []);
      assert.deepEqual(rpcCalls.at(-1).params.p_expected_published, []);
    }
    const before = rpcCalls.length;
    await assert.rejects(() => mod.contentService.saveHomepageArrangementDraft([], null, {}));
    await assert.rejects(() => mod.contentService.publishHomepageArrangement([], undefined, [], {}));
    assert.equal(rpcCalls.length, before);
  } finally {
    cleanup();
  }

  const locked = await loadD44Harness({ gateEnabled: false });
  try {
    await assert.rejects(
      () => locked.mod.contentService.saveHomepageArrangementDraft([], [], {}),
      (err) => err.code === 'RELEASE_GATE_LOCKED'
    );
    await assert.rejects(
      () => locked.mod.contentService.publishHomepageArrangement([], [], [], {}, ''),
      (err) => err.code === 'RELEASE_GATE_LOCKED'
    );
  } finally {
    locked.cleanup();
  }
});


test('Homepage page saves explicitly, captures one publication, and reconciles stale or uncertain responses', async () => {
  const { mod, cleanup } = await loadD44Harness({ withPage: true });
  try {
    const client = createMockClient();
    client.rows[1].is_home_selected = false;
    client.rows[1].published_is_home_selected = false;
    client.rows[1].home_sort_order = 0;
    client.rows[1].published_home_sort_order = 0;
    let failure;
    client.rpc = async (fn, args) => {
      client.rpcCalls.push({ fn, args: structuredClone(args) });
      if (fn === 'save_homepage_arrangement_draft_guarded') {
        const row = client.rows[1];
        row.is_home_selected = true;
        row.home_sort_order = 2;
        row.updated_at = '2026-01-05T00:00:00.123456Z';
        return { data: { changed_count: 1 }, error: null };
      }
      return { data: null, error: failure };
    };
    mod.setMockClient(client);
    const { page } = mod;
    await page.loadAll();
    await page.handlePublishHomepageArrangement();
    assert.equal(client.rpcCalls.length, 0);
    const candidate = page.projects.value.find((row) => row.id === PROJ_2);
    await page.handleToggleHomeSelected(candidate, true);

    let resolveConfirmation;
    page.setConfirm(() => new Promise((resolve) => { resolveConfirmation = resolve; }));
    failure = { code: '40001', message: 'Saved draft homepage arrangement changed concurrently' };
    const publication = page.handlePublishHomepageArrangement();
    await page.handlePublishHomepageArrangement();
    assert.equal(client.rpcCalls.length, 1);
    const serverRow = client.rows[1];
    serverRow.home_sort_order = 9;
    page.projects.value.find((row) => row.id === PROJ_2).homeSortOrder = 9;
    resolveConfirmation(true);
    await publication;
    assert.equal(client.rpcCalls.length, 2);
    const [save, publish] = client.rpcCalls;
    assert.equal(save.fn, 'save_homepage_arrangement_draft_guarded');
    assert.equal(publish.fn, 'publish_homepage_arrangement_guarded');
    assert.deepEqual(publish.args.p_items, save.args.p_items);
    assert.deepEqual(publish.args.p_expected_saved_draft, save.args.p_items);
    assert.equal(publish.args.p_expected_versions[PROJ_2].updated_at, '2026-01-05T00:00:00.123456Z');
    assert.equal(page.conflictDetected.value, true);
    assert.equal(page.projects.value.find((row) => row.id === PROJ_2).homeSortOrder, 9);

    failure = { message: 'Failed to fetch' };
    page.setConfirm(async () => true);
    serverRow.updated_at = '2026-01-06T00:00:00.234567Z';
    await page.handlePublishHomepageArrangement();
    assert.equal(client.rpcCalls.length, 3);
    assert.match(page.actionError.value, /outcome is unknown/);
    assert.equal(page.projects.value.find((row) => row.id === PROJ_2).updatedAt, serverRow.updated_at);
    assert.equal(page.isMutating.value, false);
  } finally {
    cleanup();
  }
});
