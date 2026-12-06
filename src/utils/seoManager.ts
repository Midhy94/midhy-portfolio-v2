import { watch, type Ref } from 'vue';
import type { RouteLocationNormalizedLoaded } from 'vue-router';
import type { PortfolioSnapshot } from '@/services/portfolioService';

const DRAFT_BUCKET_MARKERS = ['portfolio-media-drafts', 'portfolio-resumes-drafts'] as const;

export type ResolvedSeoRouteKey = '/' | '/about' | '/work' | '/work/archive' | '/work/:slug' | '/404' | '/admin';

export interface ResolvedSeoMetadata {
  routeKey: ResolvedSeoRouteKey;
  title: string;
  description: string | null;
  robots: 'index, follow' | 'noindex, nofollow';
  ogType: 'website' | 'article';
  ogTitle: string;
  ogDescription: string | null;
  ogImage: string | null;
  ogUrl: string | null;
  twitterCard: 'summary' | 'summary_large_image';
  twitterTitle: string;
  twitterDescription: string | null;
  twitterImage: string | null;
  canonicalUrl: string | null;
}

export interface SeoResolutionOptions {
  /**
   * Optional verified public HTTPS origin (e.g., future custom domain).
   * Undefined/empty preserves omitting canonical & og:url without fabricating a domain.
   */
  publicSiteOrigin?: string | null;
}

/**
 * Validates URLs placed into head metadata (`canonical`, `og:url`, `og:image`).
 * Strictly rejects `javascript:`, `data:`, `vbscript:`, protocol-relative `//`,
 * control characters, and private draft Storage buckets.
 */
export function sanitizeMetadataUrl(
  rawUrl: unknown,
  options: { allowRootRelative?: boolean } = {}
): string | null {
  if (typeof rawUrl !== 'string') return null;
  const trimmed = rawUrl.trim();
  if (!trimmed || trimmed.length > 2048) return null;
  if (/[\u0000-\u001F\u007F]/.test(trimmed)) return null;

  for (const marker of DRAFT_BUCKET_MARKERS) {
    if (trimmed.includes(marker)) return null;
  }

  if (options.allowRootRelative && trimmed.startsWith('/') && !trimmed.startsWith('//')) {
    return trimmed;
  }

  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol !== 'https:') {
      return null;
    }
    return parsed.toString();
  } catch {
    return null;
  }
}

export function normalizeSiteOrigin(rawOrigin: unknown): string | null {
  const safe = sanitizeMetadataUrl(rawOrigin, { allowRootRelative: false });
  if (!safe) return null;
  try {
    const parsed = new URL(safe);
    if (parsed.hostname === 'localhost' || parsed.hostname === '127.0.0.1') {
      return null;
    }
    return parsed.origin;
  } catch {
    return null;
  }
}

export function resolveSeoRouteKey(
  route: Pick<RouteLocationNormalizedLoaded, 'path' | 'name'>
): ResolvedSeoRouteKey {
  const path = route.path || '/';
  if (path === '/admin' || path.startsWith('/admin/')) {
    return '/admin';
  }
  if (route.name === 'personal-home' || path === '/') {
    return '/';
  }
  if (route.name === 'personal-about' || path === '/about') {
    return '/about';
  }
  if (route.name === 'works-selected' || path === '/work') {
    return '/work';
  }
  if (route.name === 'works-archive' || path === '/work/archive') {
    return '/work/archive';
  }
  if (route.name === 'works-case-study' || path.startsWith('/work/')) {
    return '/work/:slug';
  }
  return '/404';
}

function truncateDescription(rawText: string, maxLen = 200): string {
  const normalized = rawText.replace(/\s+/g, ' ').trim();
  if (normalized.length <= maxLen) return normalized;
  return `${normalized.slice(0, maxLen - 1).trimEnd()}…`;
}

/**
 * Resolves coherent, safe head metadata from the current route and active PortfolioSnapshot.
 * Never fabricates domains, exposes draft images, or emits undefined/null string values.
 */
export function resolveRouteSeoMetadata(
  route: Pick<RouteLocationNormalizedLoaded, 'path' | 'name' | 'params' | 'meta'>,
  snapshot: PortfolioSnapshot,
  options: SeoResolutionOptions = {}
): ResolvedSeoMetadata {
  const routeKey = resolveSeoRouteKey(route);
  const brandName = snapshot.siteSettings.brandName.trim() || 'Midhun M.';
  const siteOrigin = normalizeSiteOrigin(options.publicSiteOrigin);
  const fallbackRouteTitle =
    typeof route.meta?.title === 'string' && route.meta.title.trim() ? route.meta.title.trim() : brandName;

  // Never index admin routes or expose dynamic CMS metadata on them
  if (routeKey === '/admin') {
    const title = `Admin — ${brandName}`;
    return {
      routeKey,
      title,
      description: null,
      robots: 'noindex, nofollow',
      ogType: 'website',
      ogTitle: title,
      ogDescription: null,
      ogImage: null,
      ogUrl: null,
      twitterCard: 'summary',
      twitterTitle: title,
      twitterDescription: null,
      twitterImage: null,
      canonicalUrl: null,
    };
  }

  // Dynamic /work/:slug case study metadata resolution
  if (routeKey === '/work/:slug') {
    const rawSlug = route.params?.slug;
    const slugParam = (Array.isArray(rawSlug) ? rawSlug[0] : rawSlug) ?? '';
    const normalizedSlug = typeof slugParam === 'string' ? slugParam.trim().toLowerCase() : '';

    const matchedProject = normalizedSlug
      ? snapshot.projects.find((p) => p.slug === normalizedSlug || p.id === normalizedSlug) ?? null
      : null;
    const matchedCaseStudy = matchedProject
      ? snapshot.caseStudiesBySlug[matchedProject.slug] ?? null
      : null;

    if (!matchedProject) {
      const notFoundSeo = snapshot.seoByRoute['/404'];
      const title = notFoundSeo?.meta_title?.trim() || `Case Study Not Found — ${brandName}`;
      const description =
        notFoundSeo && 'meta_description' in notFoundSeo
          ? notFoundSeo.meta_description.trim() || null
          : snapshot.source === 'static_fallback'
            ? 'The requested portfolio route could not be found.'
            : null;
      return {
        routeKey,
        title,
        description,
        robots: 'noindex, nofollow',
        ogType: 'website',
        ogTitle: title,
        ogDescription: description,
        ogImage: null,
        ogUrl: null,
        twitterCard: 'summary',
        twitterTitle: title,
        twitterDescription: description,
        twitterImage: null,
        canonicalUrl: null,
      };
    }

    const templateSeo = snapshot.seoByRoute['/work/:slug'];
    const caseTitle = matchedProject.data.caseStudy?.title?.trim() || matchedProject.data.title.trim();
    const title = `${caseTitle} — ${brandName}`;
    const rawDescription =
      matchedCaseStudy?.data.cover.caption ||
      matchedProject.data.caseStudy?.subtitle ||
      matchedProject.data.summary;
    const description = rawDescription ? truncateDescription(rawDescription) : null;
    const safeImage = sanitizeMetadataUrl(matchedCaseStudy?.data.cover.heroImage, {
      allowRootRelative: true,
    });
    const resolvedOgImage =
      safeImage && safeImage.startsWith('/') && siteOrigin ? `${siteOrigin}${safeImage}` : safeImage;
    const canonicalUrl = siteOrigin
      ? sanitizeMetadataUrl(`${siteOrigin}/work/${encodeURIComponent(matchedProject.slug)}`)
      : null;
    const robots = templateSeo?.noindex ? 'noindex, nofollow' : 'index, follow';

    return {
      routeKey,
      title,
      description,
      robots,
      ogType: 'article',
      ogTitle: title,
      ogDescription: description,
      ogImage: resolvedOgImage,
      ogUrl: canonicalUrl,
      twitterCard: resolvedOgImage ? 'summary_large_image' : 'summary',
      twitterTitle: title,
      twitterDescription: description,
      twitterImage: resolvedOgImage,
      canonicalUrl,
    };
  }

  // Standard routes (/, /about, /work, /work/archive) and /404
  const routeSeo = snapshot.seoByRoute[routeKey];
  const isNotFound = routeKey === '/404';
  const title = routeSeo?.meta_title?.trim() || fallbackRouteTitle;

  let description: string | null = null;
  if (routeSeo) {
    description = routeSeo.meta_description.trim() || null;
  } else if (snapshot.source === 'static_fallback' && isNotFound) {
    description = 'The requested portfolio route could not be found.';
  } else if (snapshot.source === 'supabase' && !isNotFound) {
    // When a specific route SEO row is intentionally absent in remote DB, do not restore deleted route copy
    description = null;
  }

  const robots: 'index, follow' | 'noindex, nofollow' =
    isNotFound || routeSeo?.noindex ? 'noindex, nofollow' : 'index, follow';

  const canonicalUrl =
    !isNotFound && siteOrigin
      ? sanitizeMetadataUrl(`${siteOrigin}${routeKey === '/' ? '/' : routeKey}`)
      : null;

  return {
    routeKey,
    title,
    description,
    robots,
    ogType: 'website',
    ogTitle: title,
    ogDescription: description,
    ogImage: null,
    ogUrl: canonicalUrl,
    twitterCard: 'summary',
    twitterTitle: title,
    twitterDescription: description,
    twitterImage: null,
    canonicalUrl,
  };
}

function upsertMetaTag(
  doc: Document,
  attrKey: 'name' | 'property',
  attrValue: string,
  content: string | null
): void {
  const existing = Array.from(doc.head.querySelectorAll(`meta[${attrKey}="${attrValue}"]`));

  if (!content) {
    for (const node of existing) {
      node.remove();
    }
    return;
  }

  const primary = existing[0] ?? doc.createElement('meta');
  primary.setAttribute(attrKey, attrValue);
  primary.setAttribute('content', content);
  if (!primary.parentNode) {
    doc.head.appendChild(primary);
  }

  for (let i = 1; i < existing.length; i++) {
    existing[i].remove();
  }
}

function upsertCanonicalLink(doc: Document, href: string | null): void {
  const existing = Array.from(doc.head.querySelectorAll('link[rel="canonical"]'));

  if (!href) {
    for (const node of existing) {
      node.remove();
    }
    return;
  }

  const primary = existing[0] ?? doc.createElement('link');
  primary.setAttribute('rel', 'canonical');
  primary.setAttribute('href', href);
  if (!primary.parentNode) {
    doc.head.appendChild(primary);
  }

  for (let i = 1; i < existing.length; i++) {
    existing[i].remove();
  }
}

/**
 * Safely mutates `document.title` and `<head>` meta/canonical tags using standard DOM APIs.
 * Deduplicates existing tags and strips optional tags when null/absent.
 */
export function applyDocumentSeoMetadata(seo: ResolvedSeoMetadata, doc: Document | undefined = globalThis.document): void {
  if (!doc || !doc.head) return;

  doc.title = seo.title;

  upsertMetaTag(doc, 'name', 'description', seo.description);
  upsertMetaTag(doc, 'name', 'robots', seo.robots);

  upsertMetaTag(doc, 'property', 'og:type', seo.ogType);
  upsertMetaTag(doc, 'property', 'og:title', seo.ogTitle);
  upsertMetaTag(doc, 'property', 'og:description', seo.ogDescription);
  upsertMetaTag(doc, 'property', 'og:image', seo.ogImage);
  upsertMetaTag(doc, 'property', 'og:url', seo.ogUrl);

  upsertMetaTag(doc, 'name', 'twitter:card', seo.twitterCard);
  upsertMetaTag(doc, 'name', 'twitter:title', seo.twitterTitle);
  upsertMetaTag(doc, 'name', 'twitter:description', seo.twitterDescription);
  upsertMetaTag(doc, 'name', 'twitter:image', seo.twitterImage);

  upsertCanonicalLink(doc, seo.canonicalUrl);
}

export interface RouterLike {
  currentRoute: Ref<RouteLocationNormalizedLoaded>;
  afterEach: (hook: (to: RouteLocationNormalizedLoaded) => unknown) => unknown;
}

/**
 * Coordinates route navigation transitions and atomic reactive snapshot updates
 * via one coherent DOM head updater, protecting against stale/late hydration.
 */
export function attachRouteSeoSync(
  targetRouter: RouterLike,
  snapshotRef: Ref<PortfolioSnapshot>,
  options: { doc?: Document; publicSiteOrigin?: string | null } = {}
): () => void {
  let latestNavSeq = 0;

  const syncRouteSeo = (route: RouteLocationNormalizedLoaded, expectedSeq: number) => {
    if (expectedSeq !== latestNavSeq) return;
    const targetDoc = options.doc ?? globalThis.document;
    if (!targetDoc) return;
    const resolved = resolveRouteSeoMetadata(route, snapshotRef.value, {
      publicSiteOrigin: options.publicSiteOrigin ?? null,
    });
    applyDocumentSeoMetadata(resolved, targetDoc);
  };

  targetRouter.afterEach((to) => {
    latestNavSeq += 1;
    syncRouteSeo(to, latestNavSeq);
  });

  // Single reactive watcher updates whichever route is currently active when hydration settles
  return watch(
    () => snapshotRef.value,
    () => {
      syncRouteSeo(targetRouter.currentRoute.value, latestNavSeq);
    },
    { flush: 'sync' }
  );
}
