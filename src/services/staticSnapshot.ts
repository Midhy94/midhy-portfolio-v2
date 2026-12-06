import type { SupabaseClient } from '@supabase/supabase-js';
import type {
  SiteSettingsData,
  SocialLinkData,
  SeoMetadataData,
  PersonalSectionKey,
  HeroSectionData,
  StatementSectionData,
  IdentitySectionData,
  PhilosophySectionData,
  LegacySectionData,
  BridgeSectionData,
  AboutHeroSectionData,
  AboutStorySectionData,
  WorksHeroSectionData,
  ArchiveHeroSectionData,
  ProjectData,
  CaseStudyData,
  ArchivePinData,
} from '@/schemas/portfolioSchemas';
import {
  STATIC_SITE_SETTINGS,
  STATIC_SOCIAL_LINKS,
  STATIC_SEO_METADATA,
  STATIC_PERSONAL_SECTIONS,
  STATIC_IMPACT_METRICS,
  STATIC_EXPERIENCE_ITEMS,
  STATIC_CAPABILITY_GROUPS,
  STATIC_TOOL_CATEGORIES,
  STATIC_CREDENTIAL_ITEMS,
  STATIC_PROJECT_CATEGORIES,
  STATIC_PROJECTS,
  STATIC_CASE_STUDIES,
  STATIC_ARCHIVE_PINS,
  STATIC_RESUME_DOCUMENT,
} from '@/data/staticContentCatalog';

export type HydrationSource = 'supabase' | 'static_fallback';

export type FallbackReason =
  | 'unconfigured'
  | 'empty_database'
  | 'timeout'
  | 'network_error'
  | 'validation_error'
  | 'integrity_error';

export interface HydratedSectionsMap {
  hero: HeroSectionData;
  statement: StatementSectionData;
  identity: IdentitySectionData;
  philosophy: PhilosophySectionData;
  legacy: LegacySectionData;
  career_bridge: BridgeSectionData;
  about_hero: AboutHeroSectionData;
  about_story: AboutStorySectionData;
  works_hero: WorksHeroSectionData;
  works_bridge: BridgeSectionData;
  archive_hero: ArchiveHeroSectionData;
}

export interface PortfolioSnapshot {
  source: HydrationSource;
  fallbackReason?: FallbackReason;
  validationIssues: string[];
  fetchedAt: string;
  siteSettings: SiteSettingsData;
  socialLinks: Array<{ id: string; sortOrder: number } & SocialLinkData>;
  seoByRoute: Record<string, SeoMetadataData>;
  sections: HydratedSectionsMap;
  impactMetrics: Array<{ id: string; sortOrder: number; value: string; label: string }>;
  experienceItems: Array<{
    id: string;
    sortOrder: number;
    slugKey: string;
    company: string;
    period: string;
    role: string;
    description: string;
    highlights: string[];
  }>;
  capabilityGroups: Array<{ id: string; sortOrder: number; category: string; details: string }>;
  toolCategories: Array<{ id: string; sortOrder: number; title: string; items: string[] }>;
  credentials: {
    achievements: Array<{ id: string; slugKey: string; metric: string; title: string; detail: string }>;
    education: Array<{ id: string; slugKey: string; degree: string; institution: string; year: string }>;
    certifications: Array<{
      id: string;
      slugKey: string;
      title: string;
      issuer: string;
      status: 'Completed' | 'In Progress';
    }>;
    languages: Array<{ id: string; name: string; proficiency: string }>;
  };
  projectCategories: Array<{ id: string; slug: string; sortOrder: number; label: string }>;
  projects: Array<{
    id: string;
    slug: string;
    categoryId: string | null;
    isFeatured: boolean;
    isHomeSelected: boolean;
    homeSortOrder: number;
    sortOrder: number;
    coverMediaId: string | null;
    data: ProjectData;
  }>;
  caseStudiesBySlug: Record<string, { id: string; projectId: string; slug: string; data: CaseStudyData }>;
  archivePins: Array<{
    id: string;
    projectId: string | null;
    categoryId: string | null;
    mediaAssetId: string | null;
    sortOrder: number;
    data: ArchivePinData;
  }>;
  activeResume: {
    id: string;
    versionLabel: string;
    publicUrl: string;
  } | null;
}

export interface HydrateOptions {
  client?: SupabaseClient | null;
  timeoutMs?: number;
  forceRefresh?: boolean;
}

/**
 * Shared generation/cache state kept zero-dependency so static initializers
 * and synchronous resets never pull Supabase or Zod into the initial entry bundle.
 */
export const sharedHydrationState: {
  cachedSnapshot: PortfolioSnapshot | null;
  cachedAtMs: number;
  inFlightHydration: Promise<PortfolioSnapshot> | null;
  latestGeneration: number;
} = {
  cachedSnapshot: null,
  cachedAtMs: 0,
  inFlightHydration: null,
  latestGeneration: 0,
};

export function resetPortfolioServiceState(): void {
  sharedHydrationState.latestGeneration += 1;
  sharedHydrationState.cachedSnapshot = null;
  sharedHydrationState.cachedAtMs = 0;
  sharedHydrationState.inFlightHydration = null;
}

function buildStaticSectionsMap(): HydratedSectionsMap {
  const byKey = new Map<PersonalSectionKey, unknown>(
    STATIC_PERSONAL_SECTIONS.map((s) => [s.sectionKey, s.data])
  );
  return {
    hero: byKey.get('hero') as HeroSectionData,
    statement: byKey.get('statement') as StatementSectionData,
    identity: byKey.get('identity') as IdentitySectionData,
    philosophy: byKey.get('philosophy') as PhilosophySectionData,
    legacy: byKey.get('legacy') as LegacySectionData,
    career_bridge: byKey.get('career_bridge') as BridgeSectionData,
    about_hero: byKey.get('about_hero') as AboutHeroSectionData,
    about_story: byKey.get('about_story') as AboutStorySectionData,
    works_hero: byKey.get('works_hero') as WorksHeroSectionData,
    works_bridge: byKey.get('works_bridge') as BridgeSectionData,
    archive_hero: byKey.get('archive_hero') as ArchiveHeroSectionData,
  };
}

/**
 * Builds the guaranteed-complete static fallback snapshot synchronously from
 * bundled local data with zero runtime schema/network parser overhead.
 */
export function createStaticPortfolioSnapshot(
  fallbackReason?: FallbackReason,
  validationIssues: string[] = []
): PortfolioSnapshot {
  const seoByRoute: Record<string, SeoMetadataData> = {};
  for (const row of STATIC_SEO_METADATA) {
    seoByRoute[row.routeKey] = row.data;
  }

  const caseStudiesBySlug: PortfolioSnapshot['caseStudiesBySlug'] = {};
  for (const cs of STATIC_CASE_STUDIES) {
    caseStudiesBySlug[cs.slug] = cs;
  }

  const achievements: PortfolioSnapshot['credentials']['achievements'] = [];
  const education: PortfolioSnapshot['credentials']['education'] = [];
  const certifications: PortfolioSnapshot['credentials']['certifications'] = [];
  const languages: PortfolioSnapshot['credentials']['languages'] = [];

  for (const cred of STATIC_CREDENTIAL_ITEMS) {
    if (cred.kind === 'achievement') {
      achievements.push({
        id: cred.id,
        ...(cred.data as { slugKey: string; metric: string; title: string; detail: string }),
      });
    } else if (cred.kind === 'education') {
      education.push({
        id: cred.id,
        ...(cred.data as { slugKey: string; degree: string; institution: string; year: string }),
      });
    } else if (cred.kind === 'certification') {
      certifications.push({
        id: cred.id,
        ...(cred.data as {
          slugKey: string;
          title: string;
          issuer: string;
          status: 'Completed' | 'In Progress';
        }),
      });
    } else if (cred.kind === 'language') {
      languages.push({
        id: cred.id,
        ...(cred.data as { name: string; proficiency: string }),
      });
    }
  }

  return {
    source: 'static_fallback',
    ...(fallbackReason ? { fallbackReason } : {}),
    validationIssues,
    fetchedAt: new Date().toISOString(),
    siteSettings: STATIC_SITE_SETTINGS,
    socialLinks: STATIC_SOCIAL_LINKS.map((s) => ({
      id: s.id,
      sortOrder: s.sortOrder,
      ...s.data,
    })),
    seoByRoute,
    sections: buildStaticSectionsMap(),
    impactMetrics: STATIC_IMPACT_METRICS.map((m) => ({
      id: m.id,
      sortOrder: m.sortOrder,
      value: m.data.value,
      label: m.data.label,
    })),
    experienceItems: STATIC_EXPERIENCE_ITEMS.map((e) => ({
      id: e.id,
      sortOrder: e.sortOrder,
      slugKey: e.data.slugKey,
      company: e.data.company,
      period: e.data.period,
      role: e.data.role,
      description: e.data.description,
      highlights: [...(e.data.highlights ?? [])],
    })),
    capabilityGroups: STATIC_CAPABILITY_GROUPS.map((g) => ({
      id: g.id,
      sortOrder: g.sortOrder,
      category: g.data.category,
      details: g.data.details,
    })),
    toolCategories: STATIC_TOOL_CATEGORIES.map((t) => ({
      id: t.id,
      sortOrder: t.sortOrder,
      title: t.data.title,
      items: [...t.data.items],
    })),
    credentials: {
      achievements,
      education,
      certifications,
      languages,
    },
    projectCategories: [...STATIC_PROJECT_CATEGORIES],
    projects: STATIC_PROJECTS.map((p) => ({ ...p })),
    caseStudiesBySlug,
    archivePins: STATIC_ARCHIVE_PINS.map((pin) => ({ ...pin })),
    activeResume: {
      id: STATIC_RESUME_DOCUMENT.id,
      versionLabel: STATIC_RESUME_DOCUMENT.versionLabel,
      publicUrl: STATIC_RESUME_DOCUMENT.publicUrl,
    },
  };
}
