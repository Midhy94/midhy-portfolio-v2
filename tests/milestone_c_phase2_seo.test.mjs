import assert from 'node:assert/strict';
import test from 'node:test';
import { ref } from 'vue';
import { loadCompiledSrcModule } from '../scripts/lib/loadPortfolioCatalog.mjs';

const ROOT_DIR = process.cwd();

const catalogMod = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);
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

function createMockDocument() {
  const nodes = [];
  const createEl = (tagName) => {
    const attrs = new Map();
    const el = {
      tagName: tagName.toUpperCase(),
      parentNode: null,
      setAttribute(k, v) {
        attrs.set(k, String(v));
      },
      getAttribute(k) {
        return attrs.get(k) ?? null;
      },
      remove() {
        const idx = nodes.indexOf(el);
        if (idx >= 0) nodes.splice(idx, 1);
        el.parentNode = null;
      },
    };
    return el;
  };

  const doc = {
    title: '',
    head: {
      appendChild(el) {
        el.parentNode = doc.head;
        nodes.push(el);
      },
      querySelectorAll(selector) {
        const metaMatch = selector.match(/^meta\[(name|property)="([^"]+)"\]$/);
        if (metaMatch) {
          const [, k, v] = metaMatch;
          return nodes.filter((n) => n.tagName === 'META' && n.getAttribute(k) === v);
        }
        if (selector === 'link[rel="canonical"]') {
          return nodes.filter((n) => n.tagName === 'LINK' && n.getAttribute('rel') === 'canonical');
        }
        return [];
      },
    },
    createElement: createEl,
    _nodes: nodes,
  };
  return doc;
}

function buildRemotePayloads(catalog, overrides = {}) {
  return {
    v_published_site_settings: [
      { id: 1, data: structuredClone(catalog.STATIC_SITE_SETTINGS), version: 1, published_at: '2026-12-06T00:00:00Z' },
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

function createMockSupabase(tableMap, options = {}) {
  return {
    from(relation) {
      const execute = async () => {
        if (options.delayMs) await new Promise((r) => setTimeout(r, options.delayMs));
        if (options.throwError) throw options.throwError;
        return { data: tableMap[relation] ?? [], error: null };
      };
      const b = {
        select: () => b,
        order: () => execute(),
        then: (res, rej) => execute().then(res, rej),
      };
      return b;
    },
  };
}

function createMockRouter(initialRoute) {
  const hooks = [];
  const currentRoute = ref(initialRoute);
  return {
    currentRoute,
    afterEach(fn) {
      hooks.push(fn);
    },
    navigate(nextRoute) {
      currentRoute.value = nextRoute;
      for (const hook of hooks) hook(nextRoute);
    },
  };
}

test('Static metadata initialization covers all 6 SEO route keys, /404, unmatched & future admin routes', () => {
  composableMod.resetPortfolioDataState();
  const { snapshot } = composableMod.usePortfolioData();

  for (const [path, name, expectedRobots] of [
    ['/', 'personal-home', 'index, follow'],
    ['/about', 'personal-about', 'index, follow'],
    ['/work', 'works-selected', 'index, follow'],
    ['/work/archive', 'works-archive', 'index, follow'],
    ['/work/:slug', 'works-case-study', 'index, follow'],
    ['/unknown-xyz', 'not-found', 'noindex, nofollow'],
    ['/admin', undefined, 'noindex, nofollow'],
    ['/admin/projects', undefined, 'noindex, nofollow'],
  ]) {
    const resolved = seoMod.resolveRouteSeoMetadata(
      { path, name, params: path === '/work/:slug' ? { slug: 'payment-platform' } : {}, meta: {} },
      snapshot.value
    );
    assert.ok(resolved.title.includes('Midhun M.'));
    assert.equal(resolved.robots, expectedRobots);
    assert.equal(resolved.canonicalUrl, null, 'Must not fabricate a production domain');
    assert.equal(resolved.ogUrl, null, 'Must not fabricate og:url');
  }
});

test('All nine published case-study slugs resolve accurate article SEO metadata', () => {
  composableMod.resetPortfolioDataState();
  const { snapshot } = composableMod.usePortfolioData();

  for (const slug of ALL_NINE_SLUGS) {
    const resolved = seoMod.resolveRouteSeoMetadata(
      { path: `/work/${slug}`, name: 'works-case-study', params: { slug }, meta: {} },
      snapshot.value
    );
    const expectedProj = catalogMod.STATIC_PROJECTS.find((p) => p.slug === slug);
    const expectedCaseTitle = expectedProj.data.caseStudy?.title || expectedProj.data.title;
    assert.equal(resolved.title, `${expectedCaseTitle} — Midhun M.`);
    assert.ok(resolved.description && !resolved.description.includes('undefined') && !resolved.description.includes('null'));
    assert.equal(resolved.ogType, 'article');
    assert.equal(resolved.robots, 'index, follow');
    assert.equal(resolved.ogTitle, resolved.title);
    assert.equal(resolved.twitterTitle, resolved.title);
  }
});

test('Remote SEO hydration updates routes, prevents previous case study og:image leak, and deduplicates tags', async () => {
  composableMod.resetPortfolioDataState();
  const remoteMap = buildRemotePayloads(catalogMod);
  remoteMap.v_published_seo_metadata = remoteMap.v_published_seo_metadata.map((row) =>
    row.route_key === '/about'
      ? {
          ...row,
          data: {
            meta_title: 'About Midhun — Remote Live Title',
            meta_description: 'Remote synced about description.',
            noindex: false,
          },
        }
      : row
  );
  remoteMap.v_published_case_studies = remoteMap.v_published_case_studies.map((cs) => {
    if (cs.slug === 'payment-platform') {
      cs.data.cover.heroImage =
        'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-media-published/hero/v1/hero-gradient-blue.jpg';
    } else if (cs.slug === 'product-design-system') {
      delete cs.data.cover.heroImage;
    }
    return cs;
  });

  const store = composableMod.usePortfolioData();
  const doc = createMockDocument();
  // Pre-seed duplicate tags to confirm deduplication
  for (let i = 0; i < 2; i++) {
    const dupDesc = doc.createElement('meta');
    dupDesc.setAttribute('name', 'description');
    dupDesc.setAttribute('content', 'stale');
    doc.head.appendChild(dupDesc);

    const dupCan = doc.createElement('link');
    dupCan.setAttribute('rel', 'canonical');
    dupCan.setAttribute('href', 'https://old.example/dup');
    doc.head.appendChild(dupCan);
  }

  const router = createMockRouter({ path: '/about', name: 'personal-about', params: {}, meta: {} });
  const stop = seoMod.attachRouteSeoSync(router, store.snapshot, {
    doc,
    publicSiteOrigin: 'https://midhun.design',
  });

  await store.hydratePortfolio({ client: createMockSupabase(remoteMap), forceRefresh: true });
  assert.equal(doc.title, 'About Midhun — Remote Live Title');
  assert.equal(doc.head.querySelectorAll('meta[name="description"]').length, 1);
  assert.equal(doc.head.querySelectorAll('meta[name="description"]')[0].getAttribute('content'), 'Remote synced about description.');
  assert.equal(doc.head.querySelectorAll('link[rel="canonical"]').length, 1);
  assert.equal(doc.head.querySelectorAll('link[rel="canonical"]')[0].getAttribute('href'), 'https://midhun.design/about');

  // Navigate to payment-platform (has og:image + summary_large_image)
  router.navigate({ path: '/work/payment-platform', name: 'works-case-study', params: { slug: 'payment-platform' }, meta: {} });
  assert.equal(doc.head.querySelectorAll('meta[property="og:image"]')[0]?.getAttribute('content'), 'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-media-published/hero/v1/hero-gradient-blue.jpg');
  assert.equal(doc.head.querySelectorAll('meta[name="twitter:card"]')[0]?.getAttribute('content'), 'summary_large_image');

  // Navigate to product-design-system (missing heroImage -> must remove stale og:image & twitter:image!)
  router.navigate({ path: '/work/product-design-system', name: 'works-case-study', params: { slug: 'product-design-system' }, meta: {} });
  assert.equal(doc.head.querySelectorAll('meta[property="og:image"]').length, 0);
  assert.equal(doc.head.querySelectorAll('meta[name="twitter:image"]').length, 0);
  assert.equal(doc.head.querySelectorAll('meta[name="twitter:card"]')[0]?.getAttribute('content'), 'summary');

  stop();
});

test('Rapid navigation during late hydration never overwrites current active route with stale route metadata', async () => {
  composableMod.resetPortfolioDataState();
  const remoteMap = buildRemotePayloads(catalogMod);
  remoteMap.v_published_seo_metadata = remoteMap.v_published_seo_metadata.map((row) =>
    row.route_key === '/'
      ? { ...row, data: { meta_title: 'Home Remote Title', meta_description: 'Home desc', noindex: false } }
      : row
  );

  const store = composableMod.usePortfolioData();
  const doc = createMockDocument();
  const router = createMockRouter({ path: '/', name: 'personal-home', params: {}, meta: {} });
  const stop = seoMod.attachRouteSeoSync(router, store.snapshot, { doc });

  // Kick off hydration while on '/'
  const pending = store.hydratePortfolio({ client: createMockSupabase(remoteMap, { delayMs: 60 }), forceRefresh: true });
  // Rapidly navigate '/' -> '/work' -> '/work/ai-workflow-canvas' while in-flight
  router.navigate({ path: '/work', name: 'works-selected', params: {}, meta: { title: 'Selected Works — Midhun M.' } });
  router.navigate({ path: '/work/ai-workflow-canvas', name: 'works-case-study', params: { slug: 'ai-workflow-canvas' }, meta: {} });

  await pending;
  assert.equal(
    doc.title,
    'Generative AI Pipeline Studio — Midhun M.',
    'Late hydration resolving must apply metadata for the current active route (/work/ai-workflow-canvas), not initial /'
  );
  stop();
});

test('Handles absent SEO records, unpublished case studies, invalid slugs, network failure & unsafe URL rejection cleanly', async () => {
  composableMod.resetPortfolioDataState();
  const store = composableMod.usePortfolioData();
  const doc = createMockDocument();
  const router = createMockRouter({ path: '/about', name: 'personal-about', params: {}, meta: { title: 'About & Career — Midhun M.' } });
  const stop = seoMod.attachRouteSeoSync(router, store.snapshot, { doc });

  // 1. Legitimately absent route SEO row + intentionally unpublished project in Supabase
  const remoteMap = buildRemotePayloads(catalogMod, {
    v_published_seo_metadata: buildRemotePayloads(catalogMod).v_published_seo_metadata.filter((r) => r.route_key !== '/about'),
    v_published_projects: buildRemotePayloads(catalogMod).v_published_projects.filter((p) => p.slug !== 'payment-platform'),
    v_published_case_studies: buildRemotePayloads(catalogMod).v_published_case_studies.filter((cs) => cs.slug !== 'payment-platform'),
    v_published_archive_pins: [],
  });
  await store.hydratePortfolio({ client: createMockSupabase(remoteMap), forceRefresh: true });

  assert.equal(doc.title, 'About & Career — Midhun M.');
  assert.equal(doc.head.querySelectorAll('meta[name="description"]').length, 0, 'Deleted /about SEO must not silently restore static description');

  // Navigating to unpublished 'payment-platform' must NOT expose unpublished title/summary!
  router.navigate({ path: '/work/payment-platform', name: 'works-case-study', params: { slug: 'payment-platform' }, meta: { title: 'Case Study — Midhun M.' } });
  assert.equal(doc.title.includes('European Online Payment'), false);
  assert.equal(doc.head.querySelectorAll('meta[name="robots"]')[0]?.getAttribute('content'), 'noindex, nofollow');

  // Invalid slug
  router.navigate({ path: '/work/does-not-exist-xyz', name: 'works-case-study', params: { slug: 'does-not-exist-xyz' }, meta: {} });
  assert.equal(doc.head.querySelectorAll('meta[name="robots"]')[0]?.getAttribute('content'), 'noindex, nofollow');

  // 2. Network failure falls back safely to static metadata
  await store.hydratePortfolio({
    client: createMockSupabase({}, { throwError: new Error('Offline simulated') }),
    forceRefresh: true,
  });
  router.navigate({ path: '/work/payment-platform', name: 'works-case-study', params: { slug: 'payment-platform' }, meta: {} });
  assert.equal(doc.title, 'European Online Payment Platform — Midhun M.');
  assert.equal(doc.head.querySelectorAll('meta[name="robots"]')[0]?.getAttribute('content'), 'index, follow');

  // 3. Unsafe URL & draft storage bucket rejection
  assert.equal(seoMod.sanitizeMetadataUrl('javascript:alert(1)', { allowRootRelative: true }), null);
  assert.equal(seoMod.sanitizeMetadataUrl('data:text/html,<script>', { allowRootRelative: true }), null);
  assert.equal(seoMod.sanitizeMetadataUrl('//evil.example/a.png', { allowRootRelative: true }), null);
  assert.equal(
    seoMod.sanitizeMetadataUrl('https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/authenticated/portfolio-media-drafts/secret.png', {
      allowRootRelative: true,
    }),
    null
  );
  assert.equal(seoMod.normalizeSiteOrigin('http://localhost:5179'), null);
  assert.equal(seoMod.normalizeSiteOrigin('https://midhun.design'), 'https://midhun.design');

  stop();
});
