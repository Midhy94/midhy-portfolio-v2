import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { loadCompiledSrcModule } from '../scripts/lib/loadPortfolioCatalog.mjs';

const ROOT_DIR = process.cwd();

test('Phase C.5: Zod jitless mode is active to prevent runtime script-src eval CSP violations', async () => {
  const schemasSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/schemas/portfolioSchemas.ts'), 'utf8');
  assert.ok(schemasSrc.includes('z.config({ jitless: true })'), 'portfolioSchemas.ts must enforce jitless: true');

  const schemasMod = await loadCompiledSrcModule('src/schemas/portfolioSchemas.ts', ROOT_DIR);
  const sample = schemasMod.siteSettingsDataSchema.safeParse({
    brandName: 'Test Brand',
    availabilityLabel: 'Available',
    availabilityActive: true,
    locationShort: 'Kochi, IN',
    locationFull: 'Kochi, Kerala, India',
    contactEmail: 'test@example.com',
    contactPhone: '+91 99999 99999',
    shortBio: 'Senior designer bio sample text here.',
    footerOverline: 'CONTACT',
    footerPersonalHeadline: 'Let us collaborate.',
    footerPersonalSubtext: 'Open to design roles and projects.',
    footerWorksHeadline: 'Selected work.',
    footerWorksSubtext: 'Open to design engineering.',
    copyrightText: '© 2026 Midhun',
    roleLabel: 'Product Designer',
    heroStagePalettes: {
      home: ['#111111', '#222222'],
      about: ['#111111', '#222222'],
      works: ['#111111', '#222222'],
      archive: ['#111111', '#222222'],
      caseStudy: ['#111111', '#222222'],
      minimal: ['#111111', '#222222'],
    },
    notFound: {
      badge: '404',
      title: 'Not Found',
      description: 'Route missing description.',
      ctaLabel: 'Return home',
    },
  });
  assert.equal(sample.success, true);
});

test('Phase C.5: synchronous static initializer decouples Supabase SDK & Zod runtime code from Frame-0 bundle', () => {
  const staticSnapshotSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/services/staticSnapshot.ts'), 'utf8');
  // Type-only imports are erased completely by TypeScript; ensure zero runtime imports from Supabase SDK or Zod
  assert.ok(!/^import\s+(?!type\b).*['"]@supabase\/supabase-js['"]/m.test(staticSnapshotSrc));
  assert.ok(!/^import\s+(?!type\b).*['"]zod['"]/m.test(staticSnapshotSrc));
  assert.ok(!/^import\s+(?!type\b)[^;]*from\s+['"]@\/schemas\/portfolioSchemas['"]/m.test(staticSnapshotSrc));

  const composableSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/composables/usePortfolioData.ts'), 'utf8');
  assert.ok(composableSrc.includes("from '@/services/staticSnapshot'"));
  assert.ok(composableSrc.includes("import('@/services/portfolioService')"));
  assert.ok(!composableSrc.includes("from '@/services/portfolioService'"));
});

test('Phase C.5: Vite manualChunks and DOM/CLS/asset optimizations remain cleanly configured', () => {
  const viteSrc = fs.readFileSync(path.join(ROOT_DIR, 'vite.config.ts'), 'utf8');
  for (const chunkName of ['vendor-supabase', 'vendor-zod', 'vendor-motion', 'vendor-vue']) {
    assert.ok(viteSrc.includes(chunkName), `vite.config.ts missing ${chunkName} manualChunk`);
  }

  const appSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/App.vue'), 'utf8');
  assert.ok(appSrc.includes('min-height: 100vh;'), 'App.vue .portfolio-main must reserve 100vh to avoid Footer CLS');

  const indexHtml = fs.readFileSync(path.join(ROOT_DIR, 'index.html'), 'utf8');
  assert.ok(indexHtml.includes('href="https://qyamdhztbktqdmzxbpfg.supabase.co"'));

  const heroSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/components/personal/PersonalHero.vue'), 'utf8');
  assert.ok(heroSrc.includes('fetchpriority="high"'));

  const philosophySrc = fs.readFileSync(path.join(ROOT_DIR, 'src/components/personal/PersonalPhilosophy.vue'), 'utf8');
  assert.ok(philosophySrc.includes('IntersectionObserver'));
  assert.ok(philosophySrc.includes('preloadObserver?.disconnect()'));
});

test('Phase C.5: hosting security headers enforce strict CSP without unsafe-eval & cache immutable assets', () => {
  const vercelJson = fs.readFileSync(path.join(ROOT_DIR, 'vercel.json'), 'utf8');
  const netlifyToml = fs.readFileSync(path.join(ROOT_DIR, 'netlify.toml'), 'utf8');
  const cfHeaders = fs.readFileSync(path.join(ROOT_DIR, 'public/_headers'), 'utf8');

  for (const content of [vercelJson, netlifyToml, cfHeaders]) {
    assert.ok(content.includes("script-src 'self'"));
    assert.ok(!content.includes('unsafe-eval'));
    assert.ok(content.includes("object-src 'none'"));
    assert.ok(content.includes("frame-ancestors 'none'"));
    assert.ok(content.includes('https://qyamdhztbktqdmzxbpfg.supabase.co'));
    assert.ok(content.includes('max-age=31536000, immutable'));
  }
});

test('Phase C.5: production dist chunks respect 500 kB limit and leak zero secrets or draft tables', () => {
  const assetsDir = path.join(ROOT_DIR, 'dist/assets');
  if (!fs.existsSync(assetsDir)) return;

  const jsFiles = fs.readdirSync(assetsDir).filter((f) => f.endsWith('.js'));
  assert.ok(jsFiles.length >= 6, 'Expected split vendor and route chunks in dist/assets');

  const adminChunkPattern = /^(Admin|admin|useAdmin|useCmsRecordController|useUnsavedChanges|releaseGate|vendor-admin-ui)/;
  const html = fs.readFileSync(path.join(ROOT_DIR, 'dist/index.html'), 'utf8');

  for (const f of jsFiles) {
    const content = fs.readFileSync(path.join(assetsDir, f), 'utf8');
    assert.ok(content.length < 500_000, `Chunk ${f} exceeds 500 kB limit (${content.length} bytes)`);
    if (!adminChunkPattern.test(f)) {
      assert.ok(!content.includes('draft_data'), `Private column draft_data leaked into public chunk ${f}`);
    } else {
      assert.equal(html.includes(f), false, `Lazy admin chunk ${f} must never be preloaded in dist/index.html`);
    }
  }

  const entryFile = jsFiles.find((f) => f.startsWith('index-'));
  assert.ok(entryFile, 'Entry index-*.js chunk missing');
  const entrySize = fs.statSync(path.join(assetsDir, entryFile)).size;
  assert.ok(entrySize < 250_000, `Entry chunk ${entryFile} expected under 250 kB, got ${entrySize}`);
});
