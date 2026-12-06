import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { isReadonly } from 'vue';
import { loadCompiledSrcModule } from '../scripts/lib/loadPortfolioCatalog.mjs';

const ROOT_DIR = process.cwd();

const clientMod = await loadCompiledSrcModule('src/lib/supabaseClient.ts', ROOT_DIR);
const catalogMod = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);
const composableMod = await loadCompiledSrcModule('src/composables/usePortfolioData.ts', ROOT_DIR);

function buildValidRemotePayloadMap(catalog, overrides = {}) {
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

function createMockClient(tableMap, options = {}) {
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
        if (options.failingRelation && options.failingRelation === relation) {
          return { data: null, error: { message: `Simulated view error on ${relation}` } };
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
        then(resolve, reject) {
          return execute().then(resolve, reject);
        },
      };
      return builder;
    },
  };

  return { client, queriedRelations, getFetchCalls: () => fetchCalls };
}

test('usePortfolioData initializes synchronously from complete static snapshot', () => {
  composableMod.resetPortfolioDataState();
  const store = composableMod.usePortfolioData();

  assert.equal(store.source.value, 'static_fallback');
  assert.equal(store.isRemote.value, false);
  assert.equal(store.isHydrating.value, false);
  assert.equal(store.hasHydrated.value, false);
  assert.equal(store.lastError.value, null);
  assert.equal(store.projects.value.length, 9);
  assert.equal(store.featuredProject.value?.slug, 'payment-platform');
  assert.equal(store.homeSelectedProjects.value.length, 4);
  assert.equal(Object.keys(store.caseStudiesBySlug.value).length, 9);
  assert.equal(store.archivePins.value.length, 22);
  assert.equal(store.activeResume.value?.versionLabel, 'v1.0.0');
  assert.equal(store.getCaseStudyBySlug('payment-platform')?.slug, 'payment-platform');
  assert.ok(store.getSeoForRoute('/')?.meta_title);
  assert.equal(isReadonly(store.snapshot), true);
  assert.equal(isReadonly(store.isHydrating), true);
  assert.equal(isReadonly(store.hasHydrated), true);
  assert.equal(isReadonly(store.lastError), true);
});

test('usePortfolioData hydrates atomically from approved published views and deduplicates concurrent requests', async () => {
  composableMod.resetPortfolioDataState();
  const payload = buildValidRemotePayloadMap(catalogMod);
  payload.v_published_site_settings[0].data.brandName = 'Midhun M. Live';
  const { client, queriedRelations, getFetchCalls } = createMockClient(payload, { delayMs: 25 });

  const store = composableMod.usePortfolioData();
  const [snap1, snap2, snap3] = await Promise.all([
    store.hydratePortfolio({ client }),
    store.hydratePortfolio({ client }),
    store.hydratePortfolio({ client }),
  ]);

  assert.equal(getFetchCalls(), 14, 'Concurrent hydration calls must coalesce into one 14-view batch');
  assert.ok(queriedRelations.every((r) => r.startsWith('v_published_')));
  assert.equal(snap1.source, 'supabase');
  assert.equal(snap2.siteSettings.brandName, 'Midhun M. Live');
  assert.equal(snap3.siteSettings.brandName, 'Midhun M. Live');
  assert.equal(store.isRemote.value, true);
  assert.equal(store.hasHydrated.value, true);
  assert.equal(store.isHydrating.value, false);
  assert.equal(store.lastError.value, null);
  assert.equal(store.siteSettings.value.brandName, 'Midhun M. Live');
  assert.ok(store.activeResume.value?.publicUrl.startsWith('https://'));
});

test('usePortfolioData prevents stale slow responses from overwriting newer state', async () => {
  composableMod.resetPortfolioDataState();
  const stalePayload = buildValidRemotePayloadMap(catalogMod);
  stalePayload.v_published_site_settings[0].data.brandName = 'Stale Response Brand';
  const freshPayload = buildValidRemotePayloadMap(catalogMod);
  freshPayload.v_published_site_settings[0].data.brandName = 'Fresh Latest Brand';

  const { client: slowStaleClient } = createMockClient(stalePayload, { delayMs: 120 });
  const { client: fastFreshClient } = createMockClient(freshPayload, { delayMs: 15 });

  const store = composableMod.usePortfolioData();

  const pSlow = store.hydratePortfolio({ client: slowStaleClient, forceRefresh: true });
  await new Promise((r) => setTimeout(r, 10));
  const pFresh = store.hydratePortfolio({ client: fastFreshClient, forceRefresh: true });

  const freshResult = await pFresh;
  assert.equal(freshResult.siteSettings.brandName, 'Fresh Latest Brand');
  assert.equal(store.siteSettings.value.brandName, 'Fresh Latest Brand');

  const slowResult = await pSlow;
  assert.equal(slowResult.siteSettings.brandName, 'Fresh Latest Brand');
  assert.equal(store.siteSettings.value.brandName, 'Fresh Latest Brand');
  assert.equal(store.isHydrating.value, false);
});

test('usePortfolioData enforces atomic validation rollback, bounded timeouts, network failure & unconfigured fallback', async () => {
  composableMod.resetPortfolioDataState();
  const store = composableMod.usePortfolioData();

  // 1. Unconfigured client
  await store.hydratePortfolio({ client: null, forceRefresh: true });
  assert.equal(store.source.value, 'static_fallback');
  assert.equal(store.fallbackReason.value, 'unconfigured');
  assert.equal(store.projects.value.length, 9);

  // 2. Bounded timeout
  const validPayload = buildValidRemotePayloadMap(catalogMod);
  const { client: slowClient } = createMockClient(validPayload, { delayMs: 250 });
  const t0 = Date.now();
  await store.hydratePortfolio({ client: slowClient, timeoutMs: 35, forceRefresh: true });
  assert.ok(Date.now() - t0 < 200, 'Timeout recovery must stay tightly bounded');
  assert.equal(store.source.value, 'static_fallback');
  assert.equal(store.fallbackReason.value, 'timeout');
  assert.equal(store.projects.value.length, 9);

  // 3. Thrown network error
  const { client: errClient } = createMockClient(validPayload, {
    throwError: new Error('ECONNRESET simulated drop'),
  });
  await store.hydratePortfolio({ client: errClient, forceRefresh: true });
  assert.equal(store.source.value, 'static_fallback');
  assert.equal(store.fallbackReason.value, 'network_error');

  // 4. Invalid Zod payload (even if siteSettings looks customized, zero partial remote state applies!)
  const badPayload = buildValidRemotePayloadMap(catalogMod);
  badPayload.v_published_site_settings[0].data.brandName = 'Partial Corrupted Name';
  badPayload.v_published_social_links[0].data.url = 'javascript:alert(1)';
  const { client: badClient } = createMockClient(badPayload);
  await store.hydratePortfolio({ client: badClient, forceRefresh: true });
  assert.equal(store.source.value, 'static_fallback');
  assert.equal(store.fallbackReason.value, 'validation_error');
  assert.equal(store.siteSettings.value.brandName, catalogMod.STATIC_SITE_SETTINGS.brandName);
});

test('Distinguishes legitimate empty published collections from failed requests and does not silently restore unpublished content', async () => {
  composableMod.resetPortfolioDataState();
  const store = composableMod.usePortfolioData();

  // 1. Seeded DB where admin intentionally unpublished projects, case studies, archive pins, stats, career, skills, credentials, SEO routes & retired active resume
  const unpublishedPayload = buildValidRemotePayloadMap(catalogMod, {
    v_published_social_links: [],
    v_published_seo_metadata: [],
    v_published_impact_metrics: [],
    v_published_experience_items: [],
    v_published_capability_groups: [],
    v_published_tool_categories: [],
    v_published_credential_items: [],
    v_published_project_categories: [],
    v_published_projects: [],
    v_published_case_studies: [],
    v_published_archive_pins: [],
    v_published_active_resume: [],
  });
  const { client: unpublishedClient } = createMockClient(unpublishedPayload);
  await store.hydratePortfolio({ client: unpublishedClient, forceRefresh: true });

  assert.equal(store.source.value, 'supabase');
  assert.equal(store.isRemote.value, true);
  assert.equal(store.projects.value.length, 0);
  assert.equal(store.featuredProject.value, null);
  assert.equal(store.homeSelectedProjects.value.length, 0);
  assert.equal(Object.keys(store.caseStudiesBySlug.value).length, 0);
  assert.equal(store.archivePins.value.length, 0);
  assert.equal(store.impactMetrics.value.length, 0);
  assert.equal(store.experienceItems.value.length, 0);
  assert.equal(store.capabilityGroups.value.length, 0);
  assert.equal(store.toolCategories.value.length, 0);
  assert.equal(store.activeResume.value, null, 'Retired active resume must remain null, never silently restore static PDF');
  assert.equal(store.getSeoForRoute('/work'), null, 'Unpublished route SEO must not silently restore static SEO');

  // 2. Completely unseeded DB (all 14 views return []) triggers clean empty_database fallback
  const { client: unseededClient } = createMockClient({});
  await store.hydratePortfolio({ client: unseededClient, forceRefresh: true });
  assert.equal(store.source.value, 'static_fallback');
  assert.equal(store.fallbackReason.value, 'empty_database');
  assert.equal(store.projects.value.length, 9);

  // 3. HTTP/PostgREST error on a single view triggers network_error fallback even if other collections are []
  const { client: partialErrClient } = createMockClient(unpublishedPayload, {
    failingRelation: 'v_published_projects',
  });
  await store.hydratePortfolio({ client: partialErrClient, forceRefresh: true });
  assert.equal(store.source.value, 'static_fallback');
  assert.equal(store.fallbackReason.value, 'network_error');
});

test('Public client security isolation and App/composable boundaries remain intact', () => {
  assert.equal(
    clientMod.readSupabaseConfig({
      VITE_SUPABASE_URL: 'https://qyamdhztbktqdmzxbpfg.supabase.co',
      VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_secret_forbidden',
    }),
    null
  );
  assert.equal(
    clientMod.readSupabaseConfig({
      VITE_SUPABASE_URL: 'http://qyamdhztbktqdmzxbpfg.supabase.co',
      VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_valid_length_key_123456',
    }),
    null
  );
  assert.equal(clientMod.ADMIN_AUTH_STORAGE_KEY, 'midhy-admin-auth');

  const composableSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/composables/usePortfolioData.ts'), 'utf8');
  const appSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/App.vue'), 'utf8');
  assert.equal(/service_role|sb_secret_|getAdminSupabaseClient/.test(composableSrc), false);
  assert.equal(/service_role|sb_secret_|getAdminSupabaseClient/.test(appSrc), false);
});
