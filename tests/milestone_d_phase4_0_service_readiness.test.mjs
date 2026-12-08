import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import esbuild from 'esbuild';

const ROOT = process.cwd();

async function bundleTsModule(entryRelPath) {
  const tmpRoot = path.join(ROOT, 'node_modules', '.tmp');
  fs.mkdirSync(tmpRoot, { recursive: true });
  const outDir = fs.mkdtempSync(path.join(tmpRoot, 'd4-0-svc-'));
  const outfile = path.join(outDir, 'bundle.mjs');
  await esbuild.build({
    entryPoints: [path.join(ROOT, entryRelPath)],
    outfile,
    bundle: true,
    format: 'esm',
    platform: 'node',
    target: 'node20',
    packages: 'external',
    alias: { '@': path.join(ROOT, 'src') },
  });
  return import(`${pathToFileURL(outfile).href}?t=${Date.now()}`);
}

const VALID_PROJECT = {
  number: '01 / Fintech',
  category: 'Fintech & Web3',
  actionLabel: 'Case study',
  pixelWord: 'PAY',
  title: 'European Online Payment Platform',
  summary: 'Three-state transaction clarity and high-contrast authorization flows.',
  tags: ['Fintech', 'Design System'],
  theme: 'dark',
  inProgress: false,
};

const VALID_CASE_STUDY = {
  facts: {
    role: 'Lead Product Designer',
    methods: 'User Interviews, Prototyping',
    platform: 'Web & Mobile',
    timeline: '6 Months',
  },
  cover: {
    caption: 'Transaction ledger overview',
    leftPanel: { badge: '01', title: 'Overview', subtitle: 'Sub', highlight: 'EUR', items: [{ label: 'Fee', value: '0%' }] },
    centerPanel: { badge: '02', title: 'Flow', subtitle: 'Sub', highlight: '3DS', items: [{ label: 'Auth', value: 'Fast' }] },
    rightPanel: { badge: '03', title: 'Result', subtitle: 'Sub', highlight: '99%', items: [{ label: 'Pass', value: 'Yes' }] },
  },
  outcomes: [{ value: '500K+', label: 'Active Users in Europe' }],
  chapters: [
    {
      id: 'discovery',
      navLabel: 'Discovery',
      eyebrow: 'Chapter 01',
      title: 'Uncovering Hidden Fee Anxiety',
      paragraphs: ['Users abandoned checkout when exchange rates shifted mid-flow.'],
    },
  ],
  reflection: {
    quote: 'Clarity at the moment of commitment builds durable financial trust.',
    closingNote: 'Shipped across 14 European markets.',
  },
};

const VALID_ARCHIVE_PIN = {
  pinNumber: 1,
  slug: 'payment-platform',
  code: 'ARC-01',
  title: 'Checkout Fee Breakdown',
  category: 'fintech',
  categoryLabel: 'Fintech & Web3',
  year: '2024',
  aspectClass: 'aspect-tall',
  theme: 'dark',
  gradient: 'linear-gradient(135deg, #0b1220, #1e293b)',
  pixelWord: 'LEDGER',
  mockupType: 'chart',
  hasCaseStudy: true,
  summary: 'Interactive currency fee breakdown component.',
  tags: ['Fintech', 'UI'],
};

test('Phase D.4.0: Zod validation & draft-bucket guards cover all 4 D.4 portfolio tables', async () => {
  const svc = await bundleTsModule('src/admin/services/adminContentService.ts');

  assert.equal(svc.validateCmsPayload('project_categories', { label: 'Fintech & Web3' }, { slug: 'fintech' }).valid, true);
  assert.equal(svc.validateCmsPayload('project_categories', { label: 'Bad' }, { slug: 'INVALID SLUG' }).valid, false);

  assert.equal(svc.validateCmsPayload('projects', VALID_PROJECT, { slug: 'payment-platform' }).valid, true);
  assert.equal(svc.validateCmsPayload('projects', { ...VALID_PROJECT, title: '' }, { slug: 'payment-platform' }).valid, false);

  const projUuid = '11111111-1111-4111-8111-111111111111';
  assert.equal(
    svc.validateCmsPayload('case_studies', VALID_CASE_STUDY, { slug: 'payment-platform', projectId: projUuid }).valid,
    true
  );
  assert.equal(
    svc.validateCmsPayload('case_studies', VALID_CASE_STUDY, { slug: 'payment-platform', projectId: 'not-a-uuid' }).valid,
    false
  );

  const csWithDraftUrl = JSON.parse(JSON.stringify(VALID_CASE_STUDY));
  csWithDraftUrl.cover.heroImage = 'https://example.supabase.co/storage/v1/object/public/portfolio-media-drafts/secret.png';
  assert.equal(svc.validateCmsPayload('case_studies', csWithDraftUrl, { slug: 'payment-platform', projectId: projUuid }).valid, false);

  assert.equal(svc.validateCmsPayload('archive_pins', VALID_ARCHIVE_PIN).valid, true);
});

test('Phase D.4.0: hasPublishableChanges detects D.4 metadata & relationship diffs and blocks clean no-ops', async () => {
  const svc = await bundleTsModule('src/admin/services/adminContentService.ts');

  const cleanProject = {
    id: '22222222-2222-4222-8222-222222222222',
    table: 'projects',
    status: 'published',
    isVisible: true,
    publishedIsVisible: true,
    version: 1,
    hasUnpublishedChanges: false,
    createdAt: null,
    updatedAt: '2026-12-07T00:00:00Z',
    publishedAt: '2026-12-07T00:00:00Z',
    sortOrder: 1,
    publishedSortOrder: 1,
    sectionKey: null,
    routeKey: null,
    kind: null,
    publishedKind: null,
    slug: 'payment-platform',
    publishedSlug: 'payment-platform',
    categoryId: '33333333-3333-4333-8333-333333333333',
    publishedCategoryId: '33333333-3333-4333-8333-333333333333',
    coverMediaId: null,
    publishedCoverMediaId: null,
    isFeatured: false,
    publishedIsFeatured: false,
    isHomeSelected: true,
    publishedIsHomeSelected: true,
    homeSortOrder: 1,
    publishedHomeSortOrder: 1,
    draftData: VALID_PROJECT,
    publishedData: VALID_PROJECT,
  };

  assert.equal(svc.hasPublishableChanges(cleanProject), false);
  assert.equal(svc.hasPublishableChanges(cleanProject, { isHomeSelected: false }), true);
  assert.equal(svc.hasPublishableChanges(cleanProject, { homeSortOrder: 2 }), true);
  assert.equal(svc.hasPublishableChanges(cleanProject, { isFeatured: true }), true);
  assert.equal(svc.hasPublishableChanges(cleanProject, { slug: 'payment-platform-v2' }), true);
});

test('Phase D.4.0: createCmsDraft, saveCmsDraft, two-step featured RPCs & home_sort_order reorder enforce gate and guarded RPCs', async () => {
  const svc = await bundleTsModule('src/admin/services/adminContentService.ts');
  const rpcCalls = [];
  const createdId = '44444444-4444-4444-8444-444444444444';
  const prevHolder = { id: '55555555-5555-4555-8555-555555555555', version: 2, updatedAt: '2026-12-07T00:30:00Z' };

  const mockRow = {
    id: createdId,
    slug: 'new-d4-project',
    category_id: null,
    is_featured: false,
    is_home_selected: true,
    home_sort_order: 2,
    sort_order: 5,
    is_visible: true,
    published_is_visible: false,
    cover_media_id: null,
    status: 'draft',
    has_unpublished_changes: true,
    version: 1,
    updated_at: '2026-12-07T01:00:00Z',
    published_at: null,
    draft_data: VALID_PROJECT,
    published_data: null,
  };

  const mockClient = {
    async rpc(fn, args) {
      rpcCalls.push({ fn, args });
      if (fn === 'create_content_draft_guarded') {
        return { data: { id: createdId, version: 1 }, error: null };
      }
      if (fn === 'assign_featured_project_draft_guarded' && args.p_target_project_id === 'already-featured') {
        return { data: null, error: { code: '22023', message: 'NO_OP_FEATURED', details: 'code=NO_OP_FEATURED' } };
      }
      return { data: { ok: true }, error: null };
    },
    from() {
      return {
        select() { return this; },
        eq() { return this; },
        async single() { return { data: mockRow, error: null }; },
      };
    },
  };

  // Release gate default-off blocks D.4 writes
  await assert.rejects(
    () => svc.createCmsDraft('projects', { draftData: VALID_PROJECT, slug: 'new-d4-project' }, { client: mockClient, envOverride: { VITE_ENABLE_ADMIN_MUTATIONS: 'false' } }),
    (err) => err.category === 'release_gate'
  );

  // Enabled env creates via create_content_draft_guarded
  const created = await svc.createCmsDraft(
    'projects',
    { draftData: VALID_PROJECT, slug: 'new-d4-project', isHomeSelected: true, homeSortOrder: 2, sortOrder: 5 },
    { client: mockClient, envOverride: { VITE_ENABLE_ADMIN_MUTATIONS: 'true' } }
  );
  assert.equal(created.id, createdId);
  assert.equal(created.slug, 'new-d4-project');
  assert.equal(rpcCalls[0].fn, 'create_content_draft_guarded');

  // saveCmsDraft blocks direct is_featured mutation
  await assert.rejects(
    () => svc.saveCmsDraft('projects', created, { draftData: VALID_PROJECT, extra: { is_featured: true } }, { client: mockClient, envOverride: { VITE_ENABLE_ADMIN_MUTATIONS: 'true' } }),
    (err) => err.category === 'validation' && err.message.includes('assignFeaturedProjectDraft')
  );

  // Step 1: assignFeaturedProjectDraft calls assign_featured_project_draft_guarded
  await svc.assignFeaturedProjectDraft(created, prevHolder, { client: mockClient, envOverride: { VITE_ENABLE_ADMIN_MUTATIONS: 'true' } });
  assert.equal(rpcCalls.at(-1).fn, 'assign_featured_project_draft_guarded');
  assert.equal(rpcCalls.at(-1).args.p_expected_current_draft_featured_id, prevHolder.id);

  // Step 2: publishFeaturedProject calls publish_featured_project_guarded
  await svc.publishFeaturedProject({ ...created, isFeatured: true }, prevHolder, 'Featured swap', { client: mockClient, envOverride: { VITE_ENABLE_ADMIN_MUTATIONS: 'true' } });
  assert.equal(rpcCalls.at(-1).fn, 'publish_featured_project_guarded');
  assert.equal(rpcCalls.at(-1).args.p_expected_published_featured_id, prevHolder.id);

  // NO_OP_FEATURED classified cleanly
  await assert.rejects(
    () => svc.assignFeaturedProjectDraft({ ...created, id: 'already-featured' }, prevHolder, { client: mockClient, envOverride: { VITE_ENABLE_ADMIN_MUTATIONS: 'true' } }),
    (err) => err.code === 'NO_OP_FEATURED'
  );

  // home_sort_order reorder works on projects and rejects non-projects
  await svc.reorderCmsRecords('projects', [created], { client: mockClient, envOverride: { VITE_ENABLE_ADMIN_MUTATIONS: 'true' }, column: 'home_sort_order' });
  assert.equal(rpcCalls.at(-1).fn, 'reorder_items_guarded');
  assert.equal(rpcCalls.at(-1).args.p_column, 'home_sort_order');

  await assert.rejects(
    () => svc.reorderCmsRecords('archive_pins', [created], { client: mockClient, envOverride: { VITE_ENABLE_ADMIN_MUTATIONS: 'true' }, column: 'home_sort_order' }),
    (err) => err.category === 'validation'
  );
});
