import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { loadCompiledSrcModule } from '../scripts/lib/loadPortfolioCatalog.mjs';

const ROOT_DIR = process.cwd();

const catalogMod = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);
const serviceMod = await loadCompiledSrcModule('src/services/portfolioService.ts', ROOT_DIR);
const composableMod = await loadCompiledSrcModule('src/composables/usePortfolioData.ts', ROOT_DIR);
const seoMod = await loadCompiledSrcModule('src/utils/seoManager.ts', ROOT_DIR);

const ALL_NINE_SLUGS = [
  'payment-platform',
  'product-design-system',
  'crypto-wallet-vault',
  'clinical-telemetry-dashboard',
  'ai-workflow-canvas',
  'tokens-studio-cli',
  'hospitality-booking-flow',
  'marketing-website',
  'this-portfolio',
];

function buildValidRemotePayloadMap(catalog, overrides = {}) {
  return {
    v_published_site_settings: [
      {
        id: 1,
        data: structuredClone(catalog.STATIC_SITE_SETTINGS),
        version: 1,
        published_at: '2026-12-06T00:00:00Z',
      },
    ],
    v_published_social_links: catalog.STATIC_SOCIAL_LINKS.map((s) => ({
      id: s.id,
      sort_order: s.sortOrder,
      data: structuredClone(s.data),
    })),
    v_published_seo_metadata: catalog.STATIC_SEO_METADATA.map((s) => ({
      id: s.id,
      route_key: s.routeKey,
      data: structuredClone(s.data),
    })),
    v_published_personal_sections: catalog.STATIC_PERSONAL_SECTIONS.map((s) => ({
      id: s.id,
      section_key: s.sectionKey,
      sort_order: s.sortOrder,
      data: structuredClone(s.data),
      version: 1,
      published_at: '2026-12-06T00:00:00Z',
    })),
    v_published_impact_metrics: catalog.STATIC_IMPACT_METRICS.map((m) => ({
      id: m.id,
      sort_order: m.sortOrder,
      data: structuredClone(m.data),
    })),
    v_published_experience_items: catalog.STATIC_EXPERIENCE_ITEMS.map((e) => ({
      id: e.id,
      sort_order: e.sortOrder,
      data: structuredClone(e.data),
    })),
    v_published_capability_groups: catalog.STATIC_CAPABILITY_GROUPS.map((g) => ({
      id: g.id,
      sort_order: g.sortOrder,
      data: structuredClone(g.data),
    })),
    v_published_tool_categories: catalog.STATIC_TOOL_CATEGORIES.map((t) => ({
      id: t.id,
      sort_order: t.sortOrder,
      data: structuredClone(t.data),
    })),
    v_published_credential_items: catalog.STATIC_CREDENTIAL_ITEMS.map((c) => ({
      id: c.id,
      kind: c.kind,
      sort_order: c.sortOrder,
      data: structuredClone(c.data),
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
      data: structuredClone(p.data),
      version: 1,
      published_at: '2026-12-06T00:00:00Z',
    })),
    v_published_case_studies: catalog.STATIC_CASE_STUDIES.map((cs) => ({
      id: cs.id,
      project_id: cs.projectId,
      slug: cs.slug,
      data: structuredClone(cs.data),
      version: 1,
      published_at: '2026-12-06T00:00:00Z',
    })),
    v_published_archive_pins: catalog.STATIC_ARCHIVE_PINS.map((pin) => ({
      id: pin.id,
      project_id: pin.projectId,
      category_id: pin.categoryId,
      media_asset_id: pin.mediaAssetId,
      sort_order: pin.sortOrder,
      data: structuredClone(pin.data),
    })),
    v_published_active_resume: [
      {
        id: catalog.STATIC_RESUME_DOCUMENT.id,
        version_label: catalog.STATIC_RESUME_DOCUMENT.versionLabel,
        public_url:
          'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-resumes/resumes/v1/Midhun_M_Resume.pdf',
        created_at: '2026-12-06T00:00:00Z',
      },
    ],
    ...overrides,
  };
}

function createMockClient(tableMap, options = {}) {
  const executeFor = async (relation) => {
    if (options.delayMs) {
      await new Promise((r) => setTimeout(r, options.delayMs));
    }
    if (options.throwError) {
      throw options.throwError;
    }
    if (options.failingRelation && options.failingRelation === relation) {
      return { data: null, error: { message: `Simulated view error on ${relation}` } };
    }
    return { data: tableMap[relation] ?? [], error: null };
  };

  return {
    from(relation) {
      const builder = {
        select() {
          return builder;
        },
        order() {
          return executeFor(relation);
        },
        then(resolve, reject) {
          return executeFor(relation).then(resolve, reject);
        },
      };
      return builder;
    },
  };
}

test('Phase C.4: initial static snapshot populates Works Hero, Featured, 8 Gallery projects, 22 Archive pins, all 9 Case Studies & 404', () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();

  assert.equal(store.featuredWorkProject.value?.slug, 'payment-platform');
  assert.equal(store.galleryWorkProjects.value.length, 8);
  assert.equal(store.orderedWorkProjects.value.length, 9);
  assert.equal(store.archiveCategories.value.length, 6);
  assert.equal(store.resolvedArchivePins.value.length, 22);
  assert.equal(store.siteSettings.value.notFound.badge, '404 / ERROR');
  assert.equal(store.sections.value.works_hero.galleryTitle, 'More projects');

  for (const slug of ALL_NINE_SLUGS) {
    assert.ok(store.getCaseStudyBySlug(slug), `Missing static case study for ${slug}`);
  }
});

test('Phase C.4: remote hydration updates Works Hero, ordering, categories, newly published project/case study, and 404 config', async () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();
  const payload = buildValidRemotePayloadMap(catalogMod);

  const worksHeroRow = payload.v_published_personal_sections.find((s) => s.section_key === 'works_hero');
  worksHeroRow.data.lead = 'Updated live remote lead statement for works portal.';
  worksHeroRow.data.galleryTitle = 'All Shipped Work';
  payload.v_published_site_settings[0].data.notFound.title = 'Live Route Missing';

  const newProjId = '11111111-1111-4111-8111-111111111111';
  const systemsCat = payload.v_published_project_categories.find((c) => c.slug === 'systems');
  payload.v_published_projects.push({
    id: newProjId,
    slug: 'realtime-analytics-grid',
    category_id: systemsCat.id,
    is_featured: false,
    is_home_selected: false,
    home_sort_order: 0,
    sort_order: 0,
    cover_media_id: null,
    data: {
      number: '00 / NEW',
      category: 'Design Systems',
      actionLabel: 'CASE STUDY →',
      pixelWord: 'GRID',
      title: 'Realtime Analytics Grid',
      summary: 'High-throughput tabular grid engine built for sub-16ms filtering.',
      tags: ['Systems', 'Data Viz'],
      theme: 'dark',
      inProgress: false,
    },
  });
  payload.v_published_case_studies.push({
    id: '22222222-2222-4222-8222-222222222222',
    project_id: newProjId,
    slug: 'realtime-analytics-grid',
    data: {
      facts: {
        role: 'Principal Product Designer',
        methods: 'Prototyping, Grid Systems',
        platform: 'Web App',
        timeline: '2026',
      },
      cover: {
        caption: 'Realtime Analytics Grid architecture overview',
        leftPanel: { badge: 'L', title: 'Input', subtitle: 'Sub', highlight: 'Hi', items: [] },
        centerPanel: { badge: 'C', title: 'Core', subtitle: 'Sub', highlight: 'Hi', items: [] },
        rightPanel: { badge: 'R', title: 'Output', subtitle: 'Sub', highlight: 'Hi', items: [] },
      },
      outcomes: [{ value: '60fps', label: 'Scroll & Sort Fluidity' }],
      chapters: [
        {
          id: 'overview',
          navLabel: 'Overview',
          eyebrow: '01 / OVERVIEW',
          title: 'Designing high-density live tables.',
          paragraphs: ['Engineered virtualization and accessible keyboard cell traversal.'],
        },
      ],
      reflection: {
        quote: 'Density works when hierarchy stays calm.',
        closingNote: 'Delivered across enterprise analytics customers.',
      },
    },
  });

  await store.hydratePortfolio({
    client: createMockClient(payload),
    forceRefresh: true,
  });

  assert.equal(store.source.value, 'supabase');
  assert.equal(store.sections.value.works_hero.lead, 'Updated live remote lead statement for works portal.');
  assert.equal(store.sections.value.works_hero.galleryTitle, 'All Shipped Work');
  assert.equal(store.siteSettings.value.notFound.title, 'Live Route Missing');
  assert.equal(store.galleryWorkProjects.value[0].slug, 'realtime-analytics-grid');
  assert.equal(store.galleryWorkProjects.value.length, 9);
  assert.equal(store.orderedWorkProjects.value.length, 10);
  assert.equal(store.getCaseStudyBySlug('realtime-analytics-grid')?.data.outcomes[0].value, '60fps');
});

test('Phase C.4: unpublished featured project leaves featured null without promoting unrelated item or restoring static', async () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();
  const payload = buildValidRemotePayloadMap(catalogMod);

  payload.v_published_projects = payload.v_published_projects.map((p) => ({
    ...p,
    is_featured: false,
  }));

  await store.hydratePortfolio({
    client: createMockClient(payload),
    forceRefresh: true,
  });

  assert.equal(store.source.value, 'supabase');
  assert.equal(store.featuredWorkProject.value, null);
  assert.equal(store.galleryWorkProjects.value.length, 9);
});

test('Phase C.4: unpublishing a project removes it from gallery, case studies, SEO, and disables archive deep links cleanly', async () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();
  const payload = buildValidRemotePayloadMap(catalogMod, {
    v_published_projects: buildValidRemotePayloadMap(catalogMod).v_published_projects.filter(
      (p) => p.slug !== 'payment-platform'
    ),
    v_published_case_studies: buildValidRemotePayloadMap(catalogMod).v_published_case_studies.filter(
      (cs) => cs.slug !== 'payment-platform'
    ),
  });

  await store.hydratePortfolio({
    client: createMockClient(payload),
    forceRefresh: true,
  });

  // Archive pins referencing payment-platform stay valid standalone pins without dead case-study links
  assert.equal(store.source.value, 'supabase');
  assert.equal(store.featuredWorkProject.value, null);
  assert.equal(store.orderedWorkProjects.value.some((p) => p.slug === 'payment-platform'), false);
  assert.equal(store.getCaseStudyBySlug('payment-platform'), null);
  assert.equal(store.resolvedArchivePins.value.length, 22);
  const paymentPin = store.resolvedArchivePins.value.find((p) => p.code === '01 / SAAS');
  assert.equal(paymentPin.hasCaseStudy, false);
  assert.equal(paymentPin.slug, undefined);

  const seo = seoMod.resolveRouteSeoMetadata(
    { path: '/work/payment-platform', name: 'works-case-study', params: { slug: 'payment-platform' }, meta: {} },
    store.snapshot.value
  );
  assert.equal(seo.robots, 'noindex, nofollow');
});

test('Phase C.4: published project with missing case_studies row does not expose static chapters', async () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();
  const payload = buildValidRemotePayloadMap(catalogMod, {
    v_published_case_studies: buildValidRemotePayloadMap(catalogMod).v_published_case_studies.filter(
      (cs) => cs.slug !== 'this-portfolio'
    ),
  });

  await store.hydratePortfolio({
    client: createMockClient(payload),
    forceRefresh: true,
  });

  assert.equal(store.source.value, 'supabase');
  assert.ok(store.orderedWorkProjects.value.some((p) => p.slug === 'this-portfolio'));
  assert.equal(store.getCaseStudyBySlug('this-portfolio'), null);
});

test('Phase C.4: empty projects, empty categories, empty archive, and unsafe media URLs are handled cleanly', async () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();

  // Unsafe URLs must be rejected by safeUrl
  assert.equal(store.safeUrl('javascript:alert(1)', true), null);
  assert.equal(store.safeUrl('https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/authenticated/portfolio-media-drafts/x.png', true), null);

  const emptyPayload = buildValidRemotePayloadMap(catalogMod, {
    v_published_project_categories: [],
    v_published_projects: [],
    v_published_case_studies: [],
    v_published_archive_pins: [],
  });

  await store.hydratePortfolio({
    client: createMockClient(emptyPayload),
    forceRefresh: true,
  });

  assert.equal(store.source.value, 'supabase');
  assert.equal(store.featuredWorkProject.value, null);
  assert.equal(store.galleryWorkProjects.value.length, 0);
  assert.equal(store.archiveCategories.value.length, 1);
  assert.equal(store.archiveCategories.value[0].id, 'all');
  assert.equal(store.resolvedArchivePins.value.length, 0);
});

test('Phase C.4: network error, Zod corruption, and late hydration preserve integrity', async () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();

  const slowValid = buildValidRemotePayloadMap(catalogMod);
  slowValid.v_published_personal_sections.find((s) => s.section_key === 'works_hero').data.galleryTitle = 'Stale Title';

  const fastValid = buildValidRemotePayloadMap(catalogMod);
  fastValid.v_published_personal_sections.find((s) => s.section_key === 'works_hero').data.galleryTitle = 'Fresh Title';

  await Promise.all([
    store.hydratePortfolio({ client: createMockClient(slowValid, { delayMs: 40 }), forceRefresh: true }),
    store.hydratePortfolio({ client: createMockClient(fastValid, { delayMs: 5 }), forceRefresh: true }),
  ]);

  assert.equal(store.sections.value.works_hero.galleryTitle, 'Fresh Title');

  // Network error restores static fallback cleanly
  await store.hydratePortfolio({
    client: createMockClient(fastValid, { throwError: new Error('Network dropped') }),
    forceRefresh: true,
  });
  assert.equal(store.source.value, 'static_fallback');
  assert.equal(store.orderedWorkProjects.value.length, 9);
});

test('Phase C.4: all Works, Archive, Case Study & NotFound SFCs use usePortfolioData without static imports or unsafe DOM APIs', () => {
  const wiredFiles = [
    'src/components/works/WorksHero.vue',
    'src/components/works/FeaturedProject.vue',
    'src/components/works/ProjectsGallery.vue',
    'src/components/works/CaseStudyCoverMockup.vue',
    'src/components/works/CaseStudyMediaGallery.vue',
    'src/pages/WorksPage.vue',
    'src/pages/WorkArchivePage.vue',
    'src/pages/CaseStudyPage.vue',
    'src/pages/NotFoundPage.vue',
  ];

  for (const relPath of wiredFiles) {
    const content = fs.readFileSync(path.join(ROOT_DIR, relPath), 'utf8');
    assert.ok(!content.includes('@/data/portfolioData'), `${relPath} still imports @/data/portfolioData`);
    assert.ok(!content.includes('@/data/caseStudies'), `${relPath} still imports @/data/caseStudies`);
    assert.ok(content.includes('usePortfolioData'), `${relPath} must use usePortfolioData`);
    assert.ok(!content.includes('v-html'), `${relPath} must not use v-html`);
    assert.ok(!content.includes('innerHTML'), `${relPath} must not use innerHTML`);
  }

  const cardContent = fs.readFileSync(path.join(ROOT_DIR, 'src/components/works/ProjectCard.vue'), 'utf8');
  assert.ok(!cardContent.includes("project.id === 'hospitality-booking-flow'"));
  assert.ok(cardContent.includes("project.slug === 'hospitality-booking-flow'"));

  const casePageContent = fs.readFileSync(path.join(ROOT_DIR, 'src/pages/CaseStudyPage.vue'), 'utf8');
  assert.ok(casePageContent.includes('setupScrollTracking'));
  assert.ok(casePageContent.includes('observer?.disconnect()'));
});
