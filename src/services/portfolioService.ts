import type { SupabaseClient } from '@supabase/supabase-js';
import {
  getPublicSupabaseClient,
  PUBLISHED_VIEWS,
  DEFAULT_SUPABASE_REQUEST_TIMEOUT_MS,
} from '@/lib/supabaseClient';
import {
  createStaticPortfolioSnapshot,
  resetPortfolioServiceState,
  sharedHydrationState,
  type HydrationSource,
  type FallbackReason,
  type HydratedSectionsMap,
  type PortfolioSnapshot,
  type HydrateOptions,
} from '@/services/staticSnapshot';
import {
  PERSONAL_SECTION_KEYS,
  PERSONAL_SECTION_DATA_SCHEMAS,
  publishedSiteSettingsRowSchema,
  publishedSocialLinkRowSchema,
  publishedSeoMetadataRowSchema,
  publishedPersonalSectionRowSchema,
  publishedImpactMetricRowSchema,
  publishedExperienceItemRowSchema,
  publishedCapabilityGroupRowSchema,
  publishedToolCategoryRowSchema,
  publishedCredentialItemRowSchema,
  achievementCredentialDataSchema,
  educationCredentialDataSchema,
  certificationCredentialDataSchema,
  languageCredentialDataSchema,
  publishedProjectCategoryRowSchema,
  publishedProjectRowSchema,
  publishedCaseStudyRowSchema,
  publishedArchivePinRowSchema,
  publishedActiveResumeRowSchema,
  type HeroSectionData,
  type StatementSectionData,
  type IdentitySectionData,
  type PhilosophySectionData,
  type LegacySectionData,
  type BridgeSectionData,
  type AboutHeroSectionData,
  type AboutStorySectionData,
  type WorksHeroSectionData,
  type ArchiveHeroSectionData,
  type SeoMetadataData,
} from '@/schemas/portfolioSchemas';

export {
  createStaticPortfolioSnapshot,
  resetPortfolioServiceState,
  type HydrationSource,
  type FallbackReason,
  type HydratedSectionsMap,
  type PortfolioSnapshot,
  type HydrateOptions,
};

const MAX_CACHE_AGE_MS = 5 * 60 * 1000;

interface RawViewPayloads {
  siteSettings: unknown[];
  socialLinks: unknown[];
  seoMetadata: unknown[];
  personalSections: unknown[];
  impactMetrics: unknown[];
  experienceItems: unknown[];
  capabilityGroups: unknown[];
  toolCategories: unknown[];
  credentialItems: unknown[];
  projectCategories: unknown[];
  projects: unknown[];
  caseStudies: unknown[];
  archivePins: unknown[];
  activeResume: unknown[];
}

/**
 * Validates raw view arrays into an atomic PortfolioSnapshot.
 * Rejects partial/empty databases, schema violations, or broken relational links
 * so the caller cleanly falls back to bundled static data without partial UI state.
 */
export function validateAndAssembleRemoteSnapshot(
  raw: RawViewPayloads
): { ok: true; snapshot: PortfolioSnapshot } | { ok: false; reason: FallbackReason; issues: string[] } {
  const issues: string[] = [];

  const allViewsEmpty =
    raw.siteSettings.length === 0 &&
    raw.socialLinks.length === 0 &&
    raw.seoMetadata.length === 0 &&
    raw.personalSections.length === 0 &&
    raw.impactMetrics.length === 0 &&
    raw.experienceItems.length === 0 &&
    raw.capabilityGroups.length === 0 &&
    raw.toolCategories.length === 0 &&
    raw.credentialItems.length === 0 &&
    raw.projectCategories.length === 0 &&
    raw.projects.length === 0 &&
    raw.caseStudies.length === 0 &&
    raw.archivePins.length === 0 &&
    raw.activeResume.length === 0;

  if (allViewsEmpty || raw.siteSettings.length === 0) {
    return {
      ok: false,
      reason: 'empty_database',
      issues: ['Required published views returned zero rows (unseeded database).'],
    };
  }

  // 1. Site settings (expects 1 row)
  const settingsParsed = publishedSiteSettingsRowSchema.safeParse(raw.siteSettings[0]);
  if (!settingsParsed.success) {
    issues.push(`site_settings: ${settingsParsed.error.issues[0]?.message ?? 'invalid payload'}`);
    return { ok: false, reason: 'validation_error', issues };
  }

  // 2. Social links
  const socialLinks: PortfolioSnapshot['socialLinks'] = [];
  for (const row of raw.socialLinks) {
    const parsed = publishedSocialLinkRowSchema.safeParse(row);
    if (!parsed.success) {
      issues.push(`social_links: ${parsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    socialLinks.push({ id: parsed.data.id, sortOrder: parsed.data.sort_order, ...parsed.data.data });
  }

  // 3. SEO metadata (never re-inject static SEO entries for intentionally unpublished remote routes)
  const seoByRoute: Record<string, SeoMetadataData> = {};
  for (const row of raw.seoMetadata) {
    const parsed = publishedSeoMetadataRowSchema.safeParse(row);
    if (!parsed.success) {
      issues.push(`seo_metadata: ${parsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    seoByRoute[parsed.data.route_key] = parsed.data.data;
  }

  // 4. Personal sections (require every canonical sectionKey present & valid)
  const sectionsRawMap = new Map<PersonalSectionKey, unknown>();
  for (const row of raw.personalSections) {
    const envelope = publishedPersonalSectionRowSchema.safeParse(row);
    if (!envelope.success) {
      issues.push(`personal_sections: ${envelope.error.issues[0]?.message ?? 'invalid envelope'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    const innerSchema = PERSONAL_SECTION_DATA_SCHEMAS[envelope.data.section_key];
    const innerParsed = innerSchema.safeParse(envelope.data.data);
    if (!innerParsed.success) {
      issues.push(
        `personal_sections.${envelope.data.section_key}: ${innerParsed.error.issues[0]?.message ?? 'invalid payload'}`
      );
      return { ok: false, reason: 'validation_error', issues };
    }
    sectionsRawMap.set(envelope.data.section_key, innerParsed.data);
  }

  const missingSections = PERSONAL_SECTION_KEYS.filter((k) => !sectionsRawMap.has(k));
  if (missingSections.length > 0) {
    return {
      ok: false,
      reason: 'integrity_error',
      issues: [`Missing required published sections: ${missingSections.join(', ')}`],
    };
  }

  // 5. Impact metrics, Experience, Capabilities, Tools
  const impactMetrics: PortfolioSnapshot['impactMetrics'] = [];
  for (const row of raw.impactMetrics) {
    const parsed = publishedImpactMetricRowSchema.safeParse(row);
    if (!parsed.success) {
      issues.push(`impact_metrics: ${parsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    impactMetrics.push({
      id: parsed.data.id,
      sortOrder: parsed.data.sort_order,
      value: parsed.data.data.value,
      label: parsed.data.data.label,
    });
  }

  const experienceItems: PortfolioSnapshot['experienceItems'] = [];
  for (const row of raw.experienceItems) {
    const parsed = publishedExperienceItemRowSchema.safeParse(row);
    if (!parsed.success) {
      issues.push(`experience_items: ${parsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    experienceItems.push({
      id: parsed.data.id,
      sortOrder: parsed.data.sort_order,
      slugKey: parsed.data.data.slugKey,
      company: parsed.data.data.company,
      period: parsed.data.data.period,
      role: parsed.data.data.role,
      description: parsed.data.data.description,
      highlights: [...(parsed.data.data.highlights ?? [])],
    });
  }

  const capabilityGroups: PortfolioSnapshot['capabilityGroups'] = [];
  for (const row of raw.capabilityGroups) {
    const parsed = publishedCapabilityGroupRowSchema.safeParse(row);
    if (!parsed.success) {
      issues.push(`capability_groups: ${parsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    capabilityGroups.push({
      id: parsed.data.id,
      sortOrder: parsed.data.sort_order,
      category: parsed.data.data.category,
      details: parsed.data.data.details,
    });
  }

  const toolCategories: PortfolioSnapshot['toolCategories'] = [];
  for (const row of raw.toolCategories) {
    const parsed = publishedToolCategoryRowSchema.safeParse(row);
    if (!parsed.success) {
      issues.push(`tool_categories: ${parsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    toolCategories.push({
      id: parsed.data.id,
      sortOrder: parsed.data.sort_order,
      title: parsed.data.data.title,
      items: [...parsed.data.data.items],
    });
  }

  // 6. Credentials
  const achievements: PortfolioSnapshot['credentials']['achievements'] = [];
  const education: PortfolioSnapshot['credentials']['education'] = [];
  const certifications: PortfolioSnapshot['credentials']['certifications'] = [];
  const languages: PortfolioSnapshot['credentials']['languages'] = [];

  for (const row of raw.credentialItems) {
    const envelope = publishedCredentialItemRowSchema.safeParse(row);
    if (!envelope.success) {
      issues.push(`credential_items: ${envelope.error.issues[0]?.message ?? 'invalid envelope'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    if (envelope.data.kind === 'achievement') {
      const inner = achievementCredentialDataSchema.safeParse(envelope.data.data);
      if (!inner.success) {
        issues.push(`credential_items.achievement: ${inner.error.issues[0]?.message ?? 'invalid'}`);
        return { ok: false, reason: 'validation_error', issues };
      }
      achievements.push({ id: envelope.data.id, ...inner.data });
    } else if (envelope.data.kind === 'education') {
      const inner = educationCredentialDataSchema.safeParse(envelope.data.data);
      if (!inner.success) {
        issues.push(`credential_items.education: ${inner.error.issues[0]?.message ?? 'invalid'}`);
        return { ok: false, reason: 'validation_error', issues };
      }
      education.push({ id: envelope.data.id, ...inner.data });
    } else if (envelope.data.kind === 'certification') {
      const inner = certificationCredentialDataSchema.safeParse(envelope.data.data);
      if (!inner.success) {
        issues.push(`credential_items.certification: ${inner.error.issues[0]?.message ?? 'invalid'}`);
        return { ok: false, reason: 'validation_error', issues };
      }
      certifications.push({ id: envelope.data.id, ...inner.data });
    } else {
      const inner = languageCredentialDataSchema.safeParse(envelope.data.data);
      if (!inner.success) {
        issues.push(`credential_items.language: ${inner.error.issues[0]?.message ?? 'invalid'}`);
        return { ok: false, reason: 'validation_error', issues };
      }
      languages.push({ id: envelope.data.id, ...inner.data });
    }
  }

  // 7. Project categories, projects & case studies (enforce relational integrity!)
  const projectCategories: PortfolioSnapshot['projectCategories'] = [];
  for (const row of raw.projectCategories) {
    const parsed = publishedProjectCategoryRowSchema.safeParse(row);
    if (!parsed.success) {
      issues.push(`project_categories: ${parsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    projectCategories.push({
      id: parsed.data.id,
      slug: parsed.data.slug,
      sortOrder: parsed.data.sort_order,
      label: parsed.data.data.label,
    });
  }

  const projects: PortfolioSnapshot['projects'] = [];
  const projectIds = new Set<string>();
  const projectSlugs = new Set<string>();

  for (const row of raw.projects) {
    const parsed = publishedProjectRowSchema.safeParse(row);
    if (!parsed.success) {
      issues.push(`projects: ${parsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    projects.push({
      id: parsed.data.id,
      slug: parsed.data.slug,
      categoryId: parsed.data.category_id,
      isFeatured: parsed.data.is_featured,
      isHomeSelected: parsed.data.is_home_selected,
      homeSortOrder: parsed.data.home_sort_order,
      sortOrder: parsed.data.sort_order,
      coverMediaId: parsed.data.cover_media_id,
      data: parsed.data.data,
    });
    projectIds.add(parsed.data.id);
    projectSlugs.add(parsed.data.slug);
  }

  if (projects.filter((p) => p.isFeatured).length > 1) {
    return {
      ok: false,
      reason: 'integrity_error',
      issues: ['Multiple featured projects returned by v_published_projects.'],
    };
  }

  const caseStudiesBySlug: PortfolioSnapshot['caseStudiesBySlug'] = {};
  for (const row of raw.caseStudies) {
    const parsed = publishedCaseStudyRowSchema.safeParse(row);
    if (!parsed.success) {
      issues.push(`case_studies: ${parsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    if (!projectIds.has(parsed.data.project_id) || !projectSlugs.has(parsed.data.slug)) {
      return {
        ok: false,
        reason: 'integrity_error',
        issues: [`Orphaned case study "${parsed.data.slug}" without matching published project.`],
      };
    }
    caseStudiesBySlug[parsed.data.slug] = {
      id: parsed.data.id,
      projectId: parsed.data.project_id,
      slug: parsed.data.slug,
      data: parsed.data.data,
    };
  }

  const archivePins: PortfolioSnapshot['archivePins'] = [];
  for (const row of raw.archivePins) {
    const parsed = publishedArchivePinRowSchema.safeParse(row);
    if (!parsed.success) {
      issues.push(`archive_pins: ${parsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    const targetSlug = parsed.data.data.slug;
    const hasPublishedTarget =
      Boolean(parsed.data.data.hasCaseStudy && targetSlug && projectSlugs.has(targetSlug) && caseStudiesBySlug[targetSlug]) &&
      (!parsed.data.project_id || projectIds.has(parsed.data.project_id));
    archivePins.push({
      id: parsed.data.id,
      projectId: parsed.data.project_id && projectIds.has(parsed.data.project_id) ? parsed.data.project_id : null,
      categoryId: parsed.data.category_id,
      mediaAssetId: parsed.data.media_asset_id,
      sortOrder: parsed.data.sort_order,
      data: {
        ...parsed.data.data,
        hasCaseStudy: hasPublishedTarget,
        ...(hasPublishedTarget && targetSlug ? { slug: targetSlug } : { slug: undefined }),
      },
    });
  }

  // 8. Active resume (null if no active résumé is published; never silently restore retired static PDF)
  let activeResume: PortfolioSnapshot['activeResume'] = null;
  if (raw.activeResume.length > 0) {
    const resumeParsed = publishedActiveResumeRowSchema.safeParse(raw.activeResume[0]);
    if (!resumeParsed.success) {
      issues.push(`active_resume: ${resumeParsed.error.issues[0]?.message ?? 'invalid payload'}`);
      return { ok: false, reason: 'validation_error', issues };
    }
    activeResume = {
      id: resumeParsed.data.id,
      versionLabel: resumeParsed.data.version_label,
      publicUrl: resumeParsed.data.public_url,
    };
  }

  return {
    ok: true,
    snapshot: {
      source: 'supabase',
      validationIssues: [],
      fetchedAt: new Date().toISOString(),
      siteSettings: settingsParsed.data.data,
      socialLinks,
      seoByRoute,
      sections: {
        hero: sectionsRawMap.get('hero') as HeroSectionData,
        statement: sectionsRawMap.get('statement') as StatementSectionData,
        identity: sectionsRawMap.get('identity') as IdentitySectionData,
        philosophy: sectionsRawMap.get('philosophy') as PhilosophySectionData,
        legacy: sectionsRawMap.get('legacy') as LegacySectionData,
        career_bridge: sectionsRawMap.get('career_bridge') as BridgeSectionData,
        about_hero: sectionsRawMap.get('about_hero') as AboutHeroSectionData,
        about_story: sectionsRawMap.get('about_story') as AboutStorySectionData,
        works_hero: sectionsRawMap.get('works_hero') as WorksHeroSectionData,
        works_bridge: sectionsRawMap.get('works_bridge') as BridgeSectionData,
        archive_hero: sectionsRawMap.get('archive_hero') as ArchiveHeroSectionData,
      },
      impactMetrics,
      experienceItems,
      capabilityGroups,
      toolCategories,
      credentials: { achievements, education, certifications, languages },
      projectCategories,
      projects,
      caseStudiesBySlug,
      archivePins,
      activeResume,
    },
  };
}

async function queryApprovedViews(client: SupabaseClient): Promise<RawViewPayloads> {
  const [
    siteSettingsRes,
    socialLinksRes,
    seoMetadataRes,
    personalSectionsRes,
    impactMetricsRes,
    experienceItemsRes,
    capabilityGroupsRes,
    toolCategoriesRes,
    credentialItemsRes,
    projectCategoriesRes,
    projectsRes,
    caseStudiesRes,
    archivePinsRes,
    activeResumeRes,
  ] = await Promise.all([
    client.from(PUBLISHED_VIEWS.siteSettings).select('id, data, version, published_at'),
    client.from(PUBLISHED_VIEWS.socialLinks).select('id, sort_order, data').order('sort_order', { ascending: true }),
    client.from(PUBLISHED_VIEWS.seoMetadata).select('id, route_key, data'),
    client
      .from(PUBLISHED_VIEWS.personalSections)
      .select('id, section_key, sort_order, data, version, published_at')
      .order('sort_order', { ascending: true }),
    client.from(PUBLISHED_VIEWS.impactMetrics).select('id, sort_order, data').order('sort_order', { ascending: true }),
    client
      .from(PUBLISHED_VIEWS.experienceItems)
      .select('id, sort_order, data')
      .order('sort_order', { ascending: true }),
    client
      .from(PUBLISHED_VIEWS.capabilityGroups)
      .select('id, sort_order, data')
      .order('sort_order', { ascending: true }),
    client.from(PUBLISHED_VIEWS.toolCategories).select('id, sort_order, data').order('sort_order', { ascending: true }),
    client
      .from(PUBLISHED_VIEWS.credentialItems)
      .select('id, kind, sort_order, data')
      .order('sort_order', { ascending: true }),
    client
      .from(PUBLISHED_VIEWS.projectCategories)
      .select('id, slug, sort_order, data')
      .order('sort_order', { ascending: true }),
    client
      .from(PUBLISHED_VIEWS.projects)
      .select(
        'id, slug, category_id, is_featured, is_home_selected, home_sort_order, sort_order, cover_media_id, data, version, published_at'
      )
      .order('sort_order', { ascending: true }),
    client.from(PUBLISHED_VIEWS.caseStudies).select('id, project_id, slug, data, version, published_at'),
    client
      .from(PUBLISHED_VIEWS.archivePins)
      .select('id, project_id, category_id, media_asset_id, sort_order, data')
      .order('sort_order', { ascending: true }),
    client.from(PUBLISHED_VIEWS.activeResume).select('id, version_label, public_url, created_at'),
  ]);

  const responses = [
    siteSettingsRes,
    socialLinksRes,
    seoMetadataRes,
    personalSectionsRes,
    impactMetricsRes,
    experienceItemsRes,
    capabilityGroupsRes,
    toolCategoriesRes,
    credentialItemsRes,
    projectCategoriesRes,
    projectsRes,
    caseStudiesRes,
    archivePinsRes,
    activeResumeRes,
  ];

  const firstError = responses.find((r) => r.error)?.error;
  if (firstError) {
    throw new Error(firstError.message || 'Supabase view query failed');
  }

  return {
    siteSettings: siteSettingsRes.data ?? [],
    socialLinks: socialLinksRes.data ?? [],
    seoMetadata: seoMetadataRes.data ?? [],
    personalSections: personalSectionsRes.data ?? [],
    impactMetrics: impactMetricsRes.data ?? [],
    experienceItems: experienceItemsRes.data ?? [],
    capabilityGroups: capabilityGroupsRes.data ?? [],
    toolCategories: toolCategoriesRes.data ?? [],
    credentialItems: credentialItemsRes.data ?? [],
    projectCategories: projectCategoriesRes.data ?? [],
    projects: projectsRes.data ?? [],
    caseStudies: caseStudiesRes.data ?? [],
    archivePins: archivePinsRes.data ?? [],
    activeResume: activeResumeRes.data ?? [],
  };
}

function isTimeoutError(err: unknown): boolean {
  if (!(err instanceof Error)) return false;
  return err.name === 'AbortError' || /timed out/i.test(err.message);
}

/**
 * Fetches and Zod-validates published content from Supabase within a bounded timeout.
 * Always resolves cleanly (never throws, never returns partial state, deduplicates concurrent calls).
 */
export async function hydratePortfolioContent(options: HydrateOptions = {}): Promise<PortfolioSnapshot> {
  const timeoutMs = options.timeoutMs ?? DEFAULT_SUPABASE_REQUEST_TIMEOUT_MS;
  const now = Date.now();

  if (
    !options.forceRefresh &&
    sharedHydrationState.cachedSnapshot &&
    now - sharedHydrationState.cachedAtMs < MAX_CACHE_AGE_MS
  ) {
    return sharedHydrationState.cachedSnapshot;
  }

  if (!options.forceRefresh && sharedHydrationState.inFlightHydration) {
    return sharedHydrationState.inFlightHydration;
  }

  const generation = ++sharedHydrationState.latestGeneration;

  const commitIfLatest = (nextSnapshot: PortfolioSnapshot): PortfolioSnapshot => {
    if (generation !== sharedHydrationState.latestGeneration) {
      return sharedHydrationState.cachedSnapshot ?? nextSnapshot;
    }
    sharedHydrationState.cachedSnapshot = nextSnapshot;
    sharedHydrationState.cachedAtMs = Date.now();
    return sharedHydrationState.cachedSnapshot;
  };

  const run = async (): Promise<PortfolioSnapshot> => {
    const client = options.client !== undefined ? options.client : getPublicSupabaseClient();
    if (!client) {
      return commitIfLatest(createStaticPortfolioSnapshot('unconfigured'));
    }

    let timeoutHandle: ReturnType<typeof setTimeout> | undefined;
    try {
      const timeoutPromise = new Promise<never>((_, reject) => {
        timeoutHandle = setTimeout(() => {
          reject(new Error(`Supabase request timed out after ${timeoutMs}ms`));
        }, timeoutMs);
      });

      const rawPayloads = await Promise.race([queryApprovedViews(client), timeoutPromise]);
      const validated = validateAndAssembleRemoteSnapshot(rawPayloads);

      if (!validated.ok) {
        return commitIfLatest(createStaticPortfolioSnapshot(validated.reason, validated.issues));
      }

      return commitIfLatest(validated.snapshot);
    } catch (err) {
      const reason: FallbackReason = isTimeoutError(err) ? 'timeout' : 'network_error';
      const detail = err instanceof Error ? err.message : String(err);
      return commitIfLatest(createStaticPortfolioSnapshot(reason, [detail]));
    } finally {
      if (timeoutHandle !== undefined) {
        clearTimeout(timeoutHandle);
      }
      if (generation === sharedHydrationState.latestGeneration) {
        sharedHydrationState.inFlightHydration = null;
      }
    }
  };

  sharedHydrationState.inFlightHydration = run();
  return sharedHydrationState.inFlightHydration;
}
