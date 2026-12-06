import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { loadCompiledSrcModule } from '../scripts/lib/loadPortfolioCatalog.mjs';

const ROOT_DIR = process.cwd();

const catalogMod = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);
const serviceMod = await loadCompiledSrcModule('src/services/portfolioService.ts', ROOT_DIR);
const composableMod = await loadCompiledSrcModule('src/composables/usePortfolioData.ts', ROOT_DIR);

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

test('Phase C.3: synchronous static initialization provides full Home, Chrome, and About selectors', () => {
  serviceMod.resetPortfolioServiceState();
  const storeA = composableMod.usePortfolioData();
  const storeB = composableMod.usePortfolioData();

  assert.equal(storeA.source.value, 'static_fallback');
  assert.equal(storeA.siteSettings.value.brandName, 'Midhun M.');
  assert.equal(storeA.sections.value.hero.roleLine1, 'Product');
  assert.equal(storeA.sections.value.about_hero.title, 'Designing for screens since 2012.');
  assert.equal(storeA.homeShowcaseCards.value.length, 4);
  assert.equal(storeA.homeShowcaseCards.value[0].slug, 'payment-platform');
  assert.equal(storeA.headerSocialLinks.value.length, 3);
  assert.equal(storeA.footerSocialLinks.value.length, 3);
  assert.equal(storeA.experienceItems.value.length, 4);
  assert.equal(storeA.capabilityGroups.value.length, 4);
  assert.equal(storeA.toolCategories.value.length, 4);
  assert.ok(storeA.safeResumeUrl.value);
  assert.equal(storeB.siteSettings.value.brandName, storeA.siteSettings.value.brandName);
});

test('Phase C.3: remote hydration updates Home, Navigation, Footer, and About selectors consistently', async () => {
  serviceMod.resetPortfolioServiceState();
  const storeHome = composableMod.usePortfolioData();
  const storeAbout = composableMod.usePortfolioData();

  const payload = buildValidRemotePayloadMap(catalogMod);
  payload.v_published_site_settings[0].data.brandName = 'Midhun Live.';
  payload.v_published_site_settings[0].data.availabilityLabel = 'Q4 BOOKINGS OPEN';
  payload.v_published_site_settings[0].data.footerPersonalHeadline = "Let's ship *something real*";

  const heroRow = payload.v_published_personal_sections.find((r) => r.section_key === 'hero');
  heroRow.data.statementTitle = 'Designing calm software systems from Kochi.';
  const aboutHeroRow = payload.v_published_personal_sections.find((r) => r.section_key === 'about_hero');
  aboutHeroRow.data.title = 'Live Career Record.';

  payload.v_published_projects = payload.v_published_projects.map((p) => {
    if (p.slug === 'payment-platform') {
      return {
        ...p,
        home_sort_order: 2,
        data: {
          ...p.data,
          homeShowcase: {
            ...p.data.homeShowcase,
            title: 'Payment Core V2',
          },
        },
      };
    }
    if (p.slug === 'ai-workflow-canvas') {
      return {
        ...p,
        is_home_selected: true,
        home_sort_order: 1,
      };
    }
    return p;
  });

  await storeHome.hydratePortfolio({
    client: createMockClient(payload),
    forceRefresh: true,
  });

  assert.equal(storeHome.source.value, 'supabase');
  assert.equal(storeAbout.source.value, 'supabase');
  assert.equal(storeHome.siteSettings.value.brandName, 'Midhun Live.');
  assert.equal(storeAbout.siteSettings.value.availabilityLabel, 'Q4 BOOKINGS OPEN');
  assert.equal(storeHome.sections.value.hero.statementTitle, 'Designing calm software systems from Kochi.');
  assert.equal(storeAbout.sections.value.about_hero.title, 'Live Career Record.');
  assert.equal(storeHome.homeShowcaseCards.value[0].slug, 'ai-workflow-canvas');
  assert.equal(storeHome.homeShowcaseCards.value[1].slug, 'payment-platform');
  assert.equal(storeHome.homeShowcaseCards.value[1].title, 'Payment Core V2');
  assert.match(storeHome.safeResumeUrl.value ?? '', /^https:\/\/qyamdhztbktqdmzxbpfg\.supabase\.co\/storage/);
});

test('Phase C.3: retired resume (activeResume = null) hides resume URLs even if legacy hero.resumeUrl exists', async () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();
  const payload = buildValidRemotePayloadMap(catalogMod, {
    v_published_active_resume: [],
  });
  const heroRow = payload.v_published_personal_sections.find((r) => r.section_key === 'hero');
  heroRow.data.resumeUrl = '/stale-legacy-resume.pdf';

  await store.hydratePortfolio({
    client: createMockClient(payload),
    forceRefresh: true,
  });

  assert.equal(store.source.value, 'supabase');
  assert.equal(store.activeResume.value, null);
  assert.equal(store.safeResumeUrl.value, null);
  assert.equal(store.sections.value.hero.resumeUrl, '/stale-legacy-resume.pdf');
});

test('Phase C.3: URL sanitization blocks javascript/data URIs in social links, sections, and safeUrl', async () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();

  assert.equal(store.safeUrl('javascript:alert(1)'), null);
  assert.equal(store.safeUrl('data:text/html,<script>alert(1)</script>'), null);
  assert.equal(store.safeUrl('//evil.example.com/payload'), null);
  assert.equal(store.safeUrl('/about'), '/about');
  assert.equal(store.safeUrl('/about', false), null);
  assert.equal(store.safeUrl('https://midhun.studio'), 'https://midhun.studio/');

  const payload = buildValidRemotePayloadMap(catalogMod);
  payload.v_published_social_links[0].data.url = 'javascript:alert(document.cookie)';
  payload.v_published_social_links[1].data.url = 'https://dribbble.com/midhun';

  await store.hydratePortfolio({
    client: createMockClient(payload),
    forceRefresh: true,
  });

  // Zod schema validation rejects the unsafe javascript: URI atomically and rolls back safely
  assert.equal(store.source.value, 'static_fallback');
  assert.ok(store.validationIssues.value.length > 0);
  assert.ok(store.headerSocialLinks.value.every((link) => !link.url.startsWith('javascript:')));
  assert.ok(store.footerSocialLinks.value.every((link) => !link.url.startsWith('javascript:')));
});

test('Phase C.3: empty remote optional collections stay empty and do not revert to static defaults', async () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();
  const payload = buildValidRemotePayloadMap(catalogMod, {
    v_published_social_links: [],
    v_published_experience_items: [],
    v_published_capability_groups: [],
    v_published_tool_categories: [],
    v_published_credential_items: [],
  });
  payload.v_published_projects = payload.v_published_projects.map((p) => ({
    ...p,
    is_featured: false,
    is_home_selected: false,
  }));

  await store.hydratePortfolio({
    client: createMockClient(payload),
    forceRefresh: true,
  });

  assert.equal(store.source.value, 'supabase');
  assert.equal(store.headerSocialLinks.value.length, 0);
  assert.equal(store.footerSocialLinks.value.length, 0);
  assert.equal(store.experienceItems.value.length, 0);
  assert.equal(store.capabilityGroups.value.length, 0);
  assert.equal(store.toolCategories.value.length, 0);
  assert.equal(store.credentials.value.languages.length, 0);
  assert.equal(store.featuredProject.value, null);
  assert.equal(store.homeShowcaseCards.value.length, 0);
});

test('Phase C.3: late/stale remote hydration cannot clobber a newer response or fail crash on error', async () => {
  serviceMod.resetPortfolioServiceState();
  const store = composableMod.usePortfolioData();

  const slowPayload = buildValidRemotePayloadMap(catalogMod);
  slowPayload.v_published_site_settings[0].data.brandName = 'Stale Slow';

  const fastPayload = buildValidRemotePayloadMap(catalogMod);
  fastPayload.v_published_site_settings[0].data.brandName = 'Fresh Fast';

  const slowPromise = store.hydratePortfolio({
    client: createMockClient(slowPayload, { delayMs: 40 }),
    forceRefresh: true,
  });
  const fastPromise = store.hydratePortfolio({
    client: createMockClient(fastPayload, { delayMs: 5 }),
    forceRefresh: true,
  });

  await Promise.all([slowPromise, fastPromise]);
  assert.equal(store.siteSettings.value.brandName, 'Fresh Fast');

  await store.hydratePortfolio({
    client: createMockClient(fastPayload, { failingRelation: 'v_published_projects' }),
    forceRefresh: true,
  });
  assert.equal(store.siteSettings.value.brandName, 'Midhun M.');
  assert.equal(store.source.value, 'static_fallback');
});

test('Phase C.3: all Global, Personal, and About SFCs use usePortfolioData without portfolioData or unsafe DOM APIs', () => {
  const wiredFiles = [
    'src/components/common/SiteHeader.vue',
    'src/components/common/MobileMenu.vue',
    'src/components/common/SiteFooter.vue',
    'src/components/personal/PersonalHero.vue',
    'src/components/personal/ScrollStatementSection.vue',
    'src/components/personal/PersonalSelectedWorks.vue',
    'src/components/personal/PersonalPhilosophy.vue',
    'src/components/personal/PersonalIdentity.vue',
    'src/components/personal/PersonalStats.vue',
    'src/components/personal/PersonalAbout.vue',
    'src/components/personal/PersonalCareer.vue',
    'src/components/personal/PersonalCapabilities.vue',
    'src/components/personal/PersonalCredentials.vue',
    'src/pages/PersonalPage.vue',
    'src/pages/AboutCareerPage.vue',
  ];

  for (const relPath of wiredFiles) {
    const content = fs.readFileSync(path.join(ROOT_DIR, relPath), 'utf8');
    assert.ok(!content.includes('@/data/portfolioData'), `${relPath} still imports @/data/portfolioData`);
    assert.ok(content.includes('usePortfolioData'), `${relPath} should wire usePortfolioData`);
    assert.ok(!content.includes('v-html'), `${relPath} must never use v-html`);
    assert.ok(!content.includes('innerHTML'), `${relPath} must never use innerHTML`);
  }

  const worksSelectedSrc = fs.readFileSync(
    path.join(ROOT_DIR, 'src/components/personal/PersonalSelectedWorks.vue'),
    'utf8'
  );
  assert.ok(
    !worksSelectedSrc.includes("project.id === 'payment-platform'"),
    'PersonalSelectedWorks.vue must branch mockup illustrations on project.slug rather than project.id UUID'
  );
  assert.ok(worksSelectedSrc.includes("project.slug === 'payment-platform'"));
  assert.ok(worksSelectedSrc.includes('cleanupHorizontalScroll'));

  for (const resumeFile of [
    'src/components/personal/PersonalHero.vue',
    'src/components/common/MobileMenu.vue',
    'src/pages/AboutCareerPage.vue',
  ]) {
    const content = fs.readFileSync(path.join(ROOT_DIR, resumeFile), 'utf8');
    assert.ok(content.includes('safeResumeUrl'), `${resumeFile} must bind safeResumeUrl`);
    assert.ok(!content.includes('hero.resumeUrl'), `${resumeFile} must not fall back to sections.hero.resumeUrl`);
  }
});
