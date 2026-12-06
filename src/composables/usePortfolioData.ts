import { computed, readonly, shallowRef } from 'vue';
import {
  createStaticPortfolioSnapshot,
  resetPortfolioServiceState,
  type HydrateOptions,
  type PortfolioSnapshot,
} from '@/services/staticSnapshot';
import type { Project } from '@/types/portfolio';
import { sanitizeMetadataUrl } from '@/utils/seoManager';

const snapshotState = shallowRef<PortfolioSnapshot>(createStaticPortfolioSnapshot());
const isHydratingState = shallowRef(false);
const hasHydratedState = shallowRef(false);
const lastErrorState = shallowRef<string | null>(null);

let inFlightPromise: Promise<PortfolioSnapshot> | null = null;
let latestRequestSeq = 0;

/**
 * Coordinates shared reactive portfolio state initialized synchronously with bundled
 * static data and atomically upgraded once approved Supabase views pass Zod validation.
 */
export function usePortfolioData() {
  const snapshot = readonly(snapshotState);
  const isHydrating = readonly(isHydratingState);
  const hasHydrated = readonly(hasHydratedState);
  const lastError = readonly(lastErrorState);

  const source = computed(() => snapshotState.value.source);
  const isRemote = computed(() => snapshotState.value.source === 'supabase');
  const fallbackReason = computed(() => snapshotState.value.fallbackReason);
  const validationIssues = computed(() => snapshotState.value.validationIssues);

  const siteSettings = computed(() => snapshotState.value.siteSettings);
  const socialLinks = computed(() => snapshotState.value.socialLinks);
  const seoByRoute = computed(() => snapshotState.value.seoByRoute);
  const sections = computed(() => snapshotState.value.sections);
  const impactMetrics = computed(() => snapshotState.value.impactMetrics);
  const experienceItems = computed(() => snapshotState.value.experienceItems);
  const capabilityGroups = computed(() => snapshotState.value.capabilityGroups);
  const toolCategories = computed(() => snapshotState.value.toolCategories);
  const credentials = computed(() => snapshotState.value.credentials);
  const projectCategories = computed(() => snapshotState.value.projectCategories);
  const projects = computed(() => snapshotState.value.projects);
  const featuredProject = computed(
    () => snapshotState.value.projects.find((project) => project.isFeatured) ?? null
  );
  const homeSelectedProjects = computed(() =>
    snapshotState.value.projects
      .filter((project) => project.isHomeSelected)
      .slice()
      .sort((a, b) => a.homeSortOrder - b.homeSortOrder)
  );
  const caseStudiesBySlug = computed(() => snapshotState.value.caseStudiesBySlug);
  const archivePins = computed(() => snapshotState.value.archivePins);
  const activeResume = computed(() => snapshotState.value.activeResume);

  const safeUrl = (rawUrl: unknown, allowRootRelative = true) =>
    sanitizeMetadataUrl(rawUrl, { allowRootRelative });

  const safeResumeUrl = computed(() =>
    sanitizeMetadataUrl(snapshotState.value.activeResume?.publicUrl, { allowRootRelative: true })
  );

  const headerSocialLinks = computed(() =>
    snapshotState.value.socialLinks.filter(
      (link) => (link.placement === 'header' || link.placement === 'both') && sanitizeMetadataUrl(link.url) !== null
    )
  );

  const footerSocialLinks = computed(() =>
    snapshotState.value.socialLinks.filter(
      (link) => (link.placement === 'footer' || link.placement === 'both') && sanitizeMetadataUrl(link.url) !== null
    )
  );

  const homeShowcaseCards = computed(() =>
    homeSelectedProjects.value.map((project) => {
      const hs = project.data.homeShowcase;
      return {
        id: project.id,
        slug: project.slug,
        number: hs?.number || project.data.number,
        title: hs?.title || project.data.title,
        summary: hs?.summary || project.data.summary,
        timeline: hs?.timeline || project.data.caseStudy?.timeline || 'Featured',
        role: hs?.role || project.data.caseStudy?.role || 'UI/UX Designer',
        accentColor: hs?.accentColor || '#1A3326',
        surfaceBg: hs?.surfaceBg || '#0E1C15',
        theme: project.data.theme,
        metrics: hs?.metrics || project.data.caseStudy?.metrics || [],
        tools: hs?.tools || project.data.tags || [],
      };
    })
  );

  const orderedProjectCategories = computed(() =>
    snapshotState.value.projectCategories.slice().sort((a, b) => a.sortOrder - b.sortOrder)
  );

  const projectCategoryById = computed(
    () => new Map(orderedProjectCategories.value.map((cat) => [cat.id, cat]))
  );

  const mapSnapshotProject = (project: PortfolioSnapshot['projects'][number]): Project & { categoryId: string | null } => ({
    id: project.id,
    slug: project.slug,
    categoryId: project.categoryId,
    number: project.data.number,
    category:
      (project.categoryId ? projectCategoryById.value.get(project.categoryId)?.label : null) ||
      project.data.category ||
      'Product UX',
    actionLabel: project.data.actionLabel,
    pixelWord: project.data.pixelWord,
    title: project.data.title,
    summary: project.data.summary,
    tags: project.data.tags,
    theme: project.data.theme,
    inProgress: project.data.inProgress,
    featured: project.isFeatured,
    caseStudy: project.data.caseStudy,
  });

  const orderedWorkProjects = computed(() =>
    snapshotState.value.projects
      .slice()
      .sort((a, b) => a.sortOrder - b.sortOrder)
      .map(mapSnapshotProject)
  );

  const featuredWorkProject = computed(
    () => (featuredProject.value ? mapSnapshotProject(featuredProject.value) : null)
  );

  const galleryWorkProjects = computed(() =>
    snapshotState.value.projects
      .filter((project) => !project.isFeatured)
      .slice()
      .sort((a, b) => a.sortOrder - b.sortOrder)
      .map(mapSnapshotProject)
  );

  const archiveCategories = computed(() => [
    { id: 'all', categoryId: null as string | null, slug: 'all', label: 'All' },
    ...orderedProjectCategories.value.map((cat) => ({
      id: cat.slug,
      categoryId: cat.id,
      slug: cat.slug,
      label: cat.label,
    })),
  ]);

  const resolvedArchivePins = computed(() => {
    const publishedBySlug = new Map(snapshotState.value.projects.map((p) => [p.slug, p]));
    const publishedIds = new Set(snapshotState.value.projects.map((p) => p.id));

    return snapshotState.value.archivePins
      .slice()
      .sort((a, b) => a.sortOrder - b.sortOrder)
      .map((pin) => {
        const matchedCat = pin.categoryId ? projectCategoryById.value.get(pin.categoryId) ?? null : null;
        const targetSlug = pin.data.slug;
        const matchedProject = targetSlug ? publishedBySlug.get(targetSlug) ?? null : null;
        const projectRefValid = !pin.projectId || publishedIds.has(pin.projectId);
        const canOpenCaseStudy = Boolean(
          pin.data.hasCaseStudy &&
            targetSlug &&
            matchedProject &&
            projectRefValid &&
            (snapshotState.value.caseStudiesBySlug[targetSlug] || matchedProject.data.caseStudy)
        );

        return {
          id: pin.id,
          pinNumber: pin.data.pinNumber,
          projectId: projectRefValid ? pin.projectId : null,
          categoryId: pin.categoryId,
          categorySlug: matchedCat?.slug || pin.data.category,
          slug: canOpenCaseStudy ? targetSlug : undefined,
          hasCaseStudy: canOpenCaseStudy,
          code: pin.data.code,
          title: pin.data.title,
          category: matchedCat?.slug || pin.data.category,
          categoryLabel: pin.data.categoryLabel,
          year: pin.data.year,
          aspectClass: pin.data.aspectClass,
          theme: pin.data.theme,
          gradient: pin.data.gradient,
          pixelWord: pin.data.pixelWord,
          mockupType: pin.data.mockupType,
          statVal: pin.data.statVal,
          statLbl: pin.data.statLbl,
          summary: pin.data.summary,
          tags: pin.data.tags,
        };
      });
  });

  const getCaseStudyBySlug = (slug: string) => snapshotState.value.caseStudiesBySlug[slug] ?? null;
  const getSeoForRoute = (routeKey: string) => snapshotState.value.seoByRoute[routeKey] ?? null;

  const hydratePortfolio = async (options: HydrateOptions = {}): Promise<PortfolioSnapshot> => {
    if (!options.forceRefresh && inFlightPromise) {
      return inFlightPromise;
    }

    const seq = ++latestRequestSeq;
    isHydratingState.value = true;

    const promise = import('@/services/portfolioService')
      .then(({ hydratePortfolioContent }) => hydratePortfolioContent(options))
      .then((nextSnapshot) => {
        // Stale response guard: ignore older in-flight responses if superseded
        if (seq !== latestRequestSeq) {
          return snapshotState.value;
        }

        if (snapshotState.value !== nextSnapshot) {
          snapshotState.value = nextSnapshot;
        }
        hasHydratedState.value = true;
        lastErrorState.value =
          nextSnapshot.source === 'static_fallback'
            ? (nextSnapshot.validationIssues[0] ?? nextSnapshot.fallbackReason ?? 'fallback')
            : null;

        return snapshotState.value;
      })
      .finally(() => {
        if (seq === latestRequestSeq) {
          inFlightPromise = null;
          isHydratingState.value = false;
        }
      });

    inFlightPromise = promise;
    return promise;
  };

  return {
    snapshot,
    source,
    isRemote,
    isHydrating,
    hasHydrated,
    lastError,
    fallbackReason,
    validationIssues,
    siteSettings,
    socialLinks,
    seoByRoute,
    sections,
    impactMetrics,
    experienceItems,
    capabilityGroups,
    toolCategories,
    credentials,
    projectCategories,
    projects,
    featuredProject,
    homeSelectedProjects,
    caseStudiesBySlug,
    archivePins,
    activeResume,
    safeUrl,
    safeResumeUrl,
    headerSocialLinks,
    footerSocialLinks,
    homeShowcaseCards,
    orderedProjectCategories,
    orderedWorkProjects,
    featuredWorkProject,
    galleryWorkProjects,
    archiveCategories,
    resolvedArchivePins,
    getCaseStudyBySlug,
    getSeoForRoute,
    hydratePortfolio,
  };
}

export function resetPortfolioDataState(): void {
  latestRequestSeq += 1;
  inFlightPromise = null;
  isHydratingState.value = false;
  hasHydratedState.value = false;
  lastErrorState.value = null;
  resetPortfolioServiceState();
  snapshotState.value = createStaticPortfolioSnapshot();
}
