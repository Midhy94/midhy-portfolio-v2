import { PERSONAL_CONTENT, WORKS_CONTENT, FOOTER_CONTENT, HERO_STAGE_PALETTES } from './portfolioData';
import { CASE_STUDIES_BY_SLUG } from './caseStudies';
import { deterministicUuid } from '@/utils/deterministicUuid';
import type {
  SiteSettingsData,
  SocialLinkData,
  SeoMetadataData,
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

/**
 * Principle hover images lifted from src/components/personal/PersonalPhilosophy.vue
 * so database content carries complete 1:1 visual parity with current SFC state.
 */
export const PRINCIPLE_MEDIA_ENTRIES = [
  {
    image: 'https://images.unsplash.com/photo-1581291518857-4e27b48ff24e?auto=format&fit=crop&w=480&h=600&q=80',
    alt: 'UX designer sketching wireframes and user goals in research notebook',
  },
  {
    image: 'https://images.unsplash.com/photo-1507668077129-56e32842fceb?auto=format&fit=crop&w=480&h=600&q=80',
    alt: 'Glowing light bulb held in hand representing deep curiosity and questioning assumptions',
  },
  {
    image: 'https://images.unsplash.com/photo-1541185933-ef5d8ed016c2?auto=format&fit=crop&w=480&h=600&q=80',
    alt: 'Spacecraft rocket launch symbolizing speed, momentum, and shipping to real users',
  },
  {
    image: 'https://images.unsplash.com/photo-1558655146-d09347e92766?auto=format&fit=crop&w=480&h=600&q=80',
    alt: 'Modular design system layout with UI component library and color tokens',
  },
  {
    image: 'https://images.unsplash.com/photo-1555066931-4365d14bab8c?auto=format&fit=crop&w=480&h=600&q=80',
    alt: 'Clean syntax-highlighted frontend code in editor representing design and engineering convergence',
  },
  {
    image: 'https://images.unsplash.com/photo-1449247709967-d4461a6a6103?auto=format&fit=crop&w=480&h=600&q=80',
    alt: 'Minimalist clean white studio workspace with serene negative space',
  },
] as const;

/**
 * Home Selected Works showcase metadata lifted from src/components/personal/PersonalSelectedWorks.vue.
 * Merged onto `projects` rows (is_home_selected = true) to eliminate array duplication cleanly.
 */
export const HOME_SELECTED_SHOWCASE_BY_SLUG: Record<
  string,
  {
    homeSortOrder: number;
    homeShowcase: NonNullable<ProjectData['homeShowcase']>;
  }
> = {
  'payment-platform': {
    homeSortOrder: 1,
    homeShowcase: {
      number: '01',
      title: 'European Online Payment Platform',
      summary:
        'Conceptualized end-to-end UI/UX architecture from initial wireframes to high-fidelity production for 500K+ European users.',
      timeline: '2021 – 2023',
      role: 'UI, UX, Product Designer',
      accentColor: '#1A3326',
      surfaceBg: '#0E1C15',
      metrics: [
        { value: '500K+', label: 'Active Users in Europe' },
        { value: 'Awarded', label: 'European Client Commendation' },
      ],
      tools: ['Figma', 'User Research', 'Design Tokens', 'WCAG AA'],
    },
  },
  'product-design-system': {
    homeSortOrder: 2,
    homeShowcase: {
      number: '02',
      title: 'Scalable Design System & Library',
      summary:
        'Built, governed, and scaled a reusable component library and token architecture standardized across engineering teams.',
      timeline: '2020 – Present',
      role: 'UI, UX, Product Designer',
      accentColor: '#B84A27',
      surfaceBg: '#181614',
      metrics: [
        { value: '25%', label: 'Frontend Dev Time Saved' },
        { value: 'Multi', label: 'Brand Component Governance' },
      ],
      tools: ['Figma', 'Design Tokens', 'Style Guides', 'HTML5 / CSS3'],
    },
  },
  'hospitality-booking-flow': {
    homeSortOrder: 3,
    homeShowcase: {
      number: '03',
      title: 'Hospitality Online Menu & Ordering UX',
      summary:
        'Redesigned ordering flows and usability friction points for a hotel online menu platform with intuitive mobile ergonomics.',
      timeline: '2021',
      role: 'Senior UI/UX Designer',
      accentColor: '#1E3A5F',
      surfaceBg: '#0E1724',
      metrics: [
        { value: '40%', label: 'Customer Drop-Off Reduction' },
        { value: 'Honored', label: 'Hotel CEO Recognition' },
      ],
      tools: ['Figma', 'Wireframes', 'User Testing', 'Mobile-First UI'],
    },
  },
  'this-portfolio': {
    homeSortOrder: 4,
    homeShowcase: {
      number: '04',
      title: 'AI-Assisted Design & Vibe Coding',
      summary:
        'Rapidly translating design concepts into functional responsive web experiences with natural-language prompts and AI coding agents.',
      timeline: '2024 – Present',
      role: 'AI-Assisted Product Designer',
      accentColor: '#3B234A',
      surfaceBg: '#180E21',
      metrics: [
        { value: '10+', label: 'Years Crafting Interfaces' },
        { value: 'End-to-End', label: 'Idea to Functional Code' },
      ],
      tools: ['Antigravity', 'Claude', 'Cursor', 'Google Stitch'],
    },
  },
};

export interface LocalMediaInventoryItem {
  id: string;
  sourceRelativePath: string;
  bucketName: 'portfolio-media-published' | 'portfolio-resumes';
  visibilityScope: 'published' | 'resume';
  objectPath: string;
  mimeType: 'image/png' | 'image/jpeg' | 'image/webp' | 'image/avif' | 'application/pdf';
  folder: string;
  altText: string;
  referencedBy: string;
}

/**
 * Complete inventory of local binary media & PDF files in public/ mapped to
 * immutable versioned Storage object paths.
 */
export const LOCAL_MEDIA_INVENTORY: LocalMediaInventoryItem[] = [
  {
    id: deterministicUuid('media', 'brand/v1/designer-portrait.png'),
    sourceRelativePath: 'public/images/designer-portrait.png',
    bucketName: 'portfolio-media-published',
    visibilityScope: 'published',
    objectPath: 'brand/v1/designer-portrait.png',
    mimeType: 'image/png',
    folder: 'brand',
    altText: 'Midhun M. — Senior UI/UX & Product Designer',
    referencedBy: 'personal_sections:hero',
  },
  {
    id: deterministicUuid('media', 'identity/v1/designer-portrait-legacy.png'),
    sourceRelativePath: 'public/images/designer-portrait-legacy.png',
    bucketName: 'portfolio-media-published',
    visibilityScope: 'published',
    objectPath: 'identity/v1/designer-portrait-legacy.png',
    mimeType: 'image/png',
    folder: 'identity',
    altText: 'Midhun M. portrait in black outerwear with halftone monochrome finish',
    referencedBy: 'personal_sections:identity.frames[0]',
  },
  {
    id: deterministicUuid('media', 'identity/v1/designer-portrait-solid-dark.png'),
    sourceRelativePath: 'public/images/designer-portrait-solid-dark.png',
    bucketName: 'portfolio-media-published',
    visibilityScope: 'published',
    objectPath: 'identity/v1/designer-portrait-solid-dark.png',
    mimeType: 'image/png',
    folder: 'identity',
    altText: 'Midhun M. seated in a studio portrait',
    referencedBy: 'personal_sections:identity.frames[2]',
  },
  {
    id: deterministicUuid('media', 'identity/v1/designer-portrait-cube-cutout.png'),
    sourceRelativePath: 'public/images/designer-portrait-cube-cutout.png',
    bucketName: 'portfolio-media-published',
    visibilityScope: 'published',
    objectPath: 'identity/v1/designer-portrait-cube-cutout.png',
    mimeType: 'image/png',
    folder: 'identity',
    altText: 'Midhun M. alternate studio portrait cutout',
    referencedBy: 'media_library:standby',
  },
  {
    id: deterministicUuid('media', 'hero/v1/hero-gradient-blue.jpg'),
    sourceRelativePath: 'public/images/hero-gradient-blue.jpg',
    bucketName: 'portfolio-media-published',
    visibilityScope: 'published',
    objectPath: 'hero/v1/hero-gradient-blue.jpg',
    mimeType: 'image/jpeg',
    folder: 'hero',
    altText: 'Blue editorial ambient backdrop gradient',
    referencedBy: 'media_library:standby',
  },
  {
    id: deterministicUuid('media', 'resumes/v1/Midhun_M_Resume.pdf'),
    sourceRelativePath: 'public/Midhun_M_Resume.pdf',
    bucketName: 'portfolio-resumes',
    visibilityScope: 'resume',
    objectPath: 'resumes/v1/Midhun_M_Resume.pdf',
    mimeType: 'application/pdf',
    folder: 'resumes',
    altText: 'Midhun M. Curriculum Vitae (PDF)',
    referencedBy: 'resume_documents:v1.0.0',
  },
];

export const STATIC_PROJECT_CATEGORIES: Array<{
  id: string;
  slug: string;
  sortOrder: number;
  label: string;
}> = [
  { id: deterministicUuid('project_category', 'fintech'), slug: 'fintech', sortOrder: 1, label: 'Fintech & Web3' },
  { id: deterministicUuid('project_category', 'systems'), slug: 'systems', sortOrder: 2, label: 'Design Systems' },
  { id: deterministicUuid('project_category', 'product'), slug: 'product', sortOrder: 3, label: 'Product UX' },
  { id: deterministicUuid('project_category', 'ai'), slug: 'ai', sortOrder: 4, label: 'AI & Experiments' },
  { id: deterministicUuid('project_category', 'motion'), slug: 'motion', sortOrder: 5, label: 'Micro UI & Motion' },
];

const PROJECT_CATEGORY_BY_SLUG: Record<string, string> = {
  'payment-platform': 'fintech',
  'product-design-system': 'systems',
  'hospitality-booking-flow': 'product',
  'this-portfolio': 'ai',
  'marketing-website': 'fintech',
  'crypto-wallet-vault': 'fintech',
  'clinical-telemetry-dashboard': 'product',
  'ai-workflow-canvas': 'ai',
  'tokens-studio-cli': 'systems',
};

const categoryIdBySlug = new Map(STATIC_PROJECT_CATEGORIES.map((c) => [c.slug, c.id]));

export const STATIC_SITE_SETTINGS: SiteSettingsData = {
  brandName: 'Midhun M.',
  availabilityLabel: 'Open to opportunities',
  availabilityActive: true,
  locationShort: 'Alappuzha, Kerala, IN',
  locationFull: FOOTER_CONTENT.location,
  contactEmail: FOOTER_CONTENT.email,
  contactPhone: FOOTER_CONTENT.phone,
  shortBio:
    'Midhun M. — Senior UI/UX & Product Designer based in Alappuzha, Kerala, India. Specializing in fintech, SaaS, hospitality, design systems, and AI-assisted workflows.',
  footerOverline: FOOTER_CONTENT.overline,
  footerPersonalHeadline: FOOTER_CONTENT.personal.headline,
  footerPersonalSubtext: FOOTER_CONTENT.personal.subtext,
  footerWorksHeadline: FOOTER_CONTENT.works.headline,
  footerWorksSubtext: FOOTER_CONTENT.works.subtext,
  copyrightText: FOOTER_CONTENT.copyright,
  roleLabel: FOOTER_CONTENT.roleLabel,
  heroStagePalettes: {
    home: [...HERO_STAGE_PALETTES.home],
    about: [...HERO_STAGE_PALETTES.about],
    works: [...HERO_STAGE_PALETTES.works],
    archive: [...HERO_STAGE_PALETTES.archive],
    caseStudy: [...HERO_STAGE_PALETTES.caseStudy],
    minimal: [...HERO_STAGE_PALETTES.minimal],
  },
  notFound: {
    badge: '404 / ERROR',
    title: 'Page Not Found',
    description:
      'The requested URL was not found on this server. This route confirms that router fallback handling is configured properly.',
    ctaLabel: '← Return to Foundation Home',
  },
};

export const STATIC_SOCIAL_LINKS: Array<{
  id: string;
  sortOrder: number;
  data: SocialLinkData;
}> = FOOTER_CONTENT.socials.map((item, idx) => ({
  id: deterministicUuid('social_link', item.label.toLowerCase()),
  sortOrder: idx + 1,
  data: {
    label: item.label,
    url: item.href,
    placement: 'both',
  },
}));

export const STATIC_SEO_METADATA: Array<{
  id: string;
  routeKey: string;
  data: SeoMetadataData;
}> = [
  {
    id: deterministicUuid('seo_metadata', '/'),
    routeKey: '/',
    data: {
      meta_title: 'Midhun M. — Senior UI/UX & Product Designer',
      meta_description:
        'Senior UI/UX & Product Designer with 10+ years of experience spanning fintech, SaaS, and hospitality. Specializing in AI-assisted workflows, design systems, and digital experiences.',
      noindex: false,
    },
  },
  {
    id: deterministicUuid('seo_metadata', '/about'),
    routeKey: '/about',
    data: {
      meta_title: 'About & Career — Midhun M.',
      meta_description:
        '10+ year design career timeline, capabilities, verified credentials, and AI-assisted product craft across fintech, SaaS, and hospitality.',
      noindex: false,
    },
  },
  {
    id: deterministicUuid('seo_metadata', '/work'),
    routeKey: '/work',
    data: {
      meta_title: 'Selected Works — Midhun M.',
      meta_description:
        'Selected product design, design systems, fintech platforms, hospitality UX, and AI workflow case studies by Midhun M.',
      noindex: false,
    },
  },
  {
    id: deterministicUuid('seo_metadata', '/work/archive'),
    routeKey: '/work/archive',
    data: {
      meta_title: 'All Projects Archive — Midhun M.',
      meta_description:
        'Visual catalog of production interfaces, design system architectures, and interaction experiments spanning 2012–Present.',
      noindex: false,
    },
  },
  {
    id: deterministicUuid('seo_metadata', '/work/:slug'),
    routeKey: '/work/:slug',
    data: {
      meta_title: 'Case Study — Midhun M.',
      meta_description:
        'In-depth product design case study covering UX research, journey mapping, architectural decisions, and measurable outcomes.',
      noindex: false,
    },
  },
  {
    id: deterministicUuid('seo_metadata', '/404'),
    routeKey: '/404',
    data: {
      meta_title: 'Page Not Found — Midhun M.',
      meta_description: 'The requested portfolio route could not be found.',
      noindex: true,
    },
  },
];

export interface StaticPersonalSectionEntry {
  id: string;
  sectionKey:
    | 'hero'
    | 'statement'
    | 'identity'
    | 'philosophy'
    | 'legacy'
    | 'career_bridge'
    | 'about_hero'
    | 'about_story'
    | 'works_hero'
    | 'works_bridge'
    | 'archive_hero';
  sortOrder: number;
  data:
    | HeroSectionData
    | StatementSectionData
    | IdentitySectionData
    | PhilosophySectionData
    | LegacySectionData
    | BridgeSectionData
    | AboutHeroSectionData
    | AboutStorySectionData
    | WorksHeroSectionData
    | ArchiveHeroSectionData;
}

export const STATIC_PERSONAL_SECTIONS: StaticPersonalSectionEntry[] = [
  {
    id: deterministicUuid('personal_section', 'hero'),
    sectionKey: 'hero',
    sortOrder: 1,
    data: {
      ...PERSONAL_CONTENT.hero,
      scrollCueLabel: 'Scroll to explore',
      portraitAlt: 'Midhun M. — Senior UI/UX & Product Designer',
    },
  },
  {
    id: deterministicUuid('personal_section', 'statement'),
    sectionKey: 'statement',
    sortOrder: 2,
    data: {
      text: PERSONAL_CONTENT.statement.text,
      tagline: PERSONAL_CONTENT.statement.tagline,
    },
  },
  {
    id: deterministicUuid('personal_section', 'identity'),
    sectionKey: 'identity',
    sortOrder: 3,
    data: {
      ...PERSONAL_CONTENT.identity,
      metaLabel: '10+ YRS · 4 TEAMS · KERALA, INDIA',
    },
  },
  {
    id: deterministicUuid('personal_section', 'philosophy'),
    sectionKey: 'philosophy',
    sortOrder: 4,
    data: {
      sectionTag: PERSONAL_CONTENT.philosophy.sectionTag,
      sidebarHeadlineTop: 'How I think',
      sidebarHeadlineAccent: '& build.',
      lead: PERSONAL_CONTENT.philosophy.lead,
      principles: PERSONAL_CONTENT.philosophy.principles.map((p, idx) => ({
        title: p.title,
        description: p.description,
        image: PRINCIPLE_MEDIA_ENTRIES[idx % PRINCIPLE_MEDIA_ENTRIES.length].image,
        alt: PRINCIPLE_MEDIA_ENTRIES[idx % PRINCIPLE_MEDIA_ENTRIES.length].alt,
      })),
    },
  },
  {
    id: deterministicUuid('personal_section', 'legacy'),
    sectionKey: 'legacy',
    sortOrder: 5,
    data: {
      ...PERSONAL_CONTENT.legacy,
    },
  },
  {
    id: deterministicUuid('personal_section', 'career_bridge'),
    sectionKey: 'career_bridge',
    sortOrder: 6,
    data: {
      title: '10+ years across fintech, SaaS & hospitality.',
      description:
        "Explore Midhun's complete career timeline since 2012, verified achievements, certifications, and AI-assisted design-to-code toolkit.",
      ctaLabel: 'Read full career story →',
      ctaRoute: '/about',
    },
  },
  {
    id: deterministicUuid('personal_section', 'about_hero'),
    sectionKey: 'about_hero',
    sortOrder: 7,
    data: {
      title: 'Designing for screens since 2012.',
      subtext:
        'A decade-long chronicle of designing platforms for 500K+ users, establishing multi-brand design systems, and pioneering AI-assisted product development.',
      resumeCtaLabel: 'Download Verified Résumé (PDF) ↗',
      worksCtaLabel: 'Explore Selected Work →',
    },
  },
  {
    id: deterministicUuid('personal_section', 'about_story'),
    sectionKey: 'about_story',
    sortOrder: 8,
    data: {
      sectionTag: PERSONAL_CONTENT.about.sectionTag,
      sidebarHeadlineTop: 'The story',
      sidebarHeadlineBottom: 'behind the screens.',
      lead: PERSONAL_CONTENT.about.lead,
      paragraph: PERSONAL_CONTENT.about.paragraph,
      careerSectionTag: PERSONAL_CONTENT.career.sectionTag,
      careerPixelTitle: PERSONAL_CONTENT.career.pixelTitle,
      capabilitiesSectionTag: PERSONAL_CONTENT.capabilities.sectionTag,
      capabilitiesHeadline: 'Skills & creative toolkit.',
      credentialsSectionTag: '04 / CREDENTIALS',
      credentialsHeadline: 'Recognitions, education & certs.',
    },
  },
  {
    id: deterministicUuid('personal_section', 'works_hero'),
    sectionKey: 'works_hero',
    sortOrder: 9,
    data: {
      overline: WORKS_CONTENT.hero.overline,
      headlineStart: WORKS_CONTENT.hero.headlineStart,
      headlineMiddle: WORKS_CONTENT.hero.headlineMiddle,
      headlineAccent: WORKS_CONTENT.hero.headlineAccent,
      lead: WORKS_CONTENT.hero.lead,
      selectedBadge: '02 / SELECTED WORK',
      selectedHeadline: 'Selected Works',
      selectedSubtext:
        'A curated selection of design systems, digital products, and platforms shaped from strategy to delivery.',
      selectedCta: 'Explore all works',
      galleryTitle: 'More projects',
    },
  },
  {
    id: deterministicUuid('personal_section', 'works_bridge'),
    sectionKey: 'works_bridge',
    sortOrder: 10,
    data: {
      title: 'Looking for a full archive?',
      description:
        'Browse the complete index of commercial products, design systems, and interactive workflows spanning 2012–Present.',
      ctaLabel: 'View Complete Archive (5+)',
      ctaRoute: '/work/archive',
    },
  },
  {
    id: deterministicUuid('personal_section', 'archive_hero'),
    sectionKey: 'archive_hero',
    sortOrder: 11,
    data: {
      headline: 'All projects, systems & experiments.',
      description:
        'A visual catalog of production interfaces, design system architectures, and interaction experiments crafted across fintech, SaaS, hospitality, and AI-assisted workflows.',
    },
  },
];

export const STATIC_IMPACT_METRICS = PERSONAL_CONTENT.metrics.map((m, idx) => ({
  id: deterministicUuid('impact_metric', `metric-${idx + 1}`),
  sortOrder: idx + 1,
  data: {
    value: m.value,
    label: m.label,
  },
}));

export const STATIC_EXPERIENCE_ITEMS = PERSONAL_CONTENT.career.milestones.map((m, idx) => ({
  id: deterministicUuid('experience_item', m.id),
  sortOrder: idx + 1,
  data: {
    slugKey: m.id,
    company: m.company,
    period: m.period,
    role: m.role,
    description: m.description,
    highlights: m.highlights ?? [],
  },
}));

export const STATIC_CAPABILITY_GROUPS = PERSONAL_CONTENT.capabilities.groups.map((g, idx) => ({
  id: deterministicUuid('capability_group', g.category.toLowerCase()),
  sortOrder: idx + 1,
  data: {
    category: g.category,
    details: g.details,
  },
}));

export const STATIC_TOOL_CATEGORIES = PERSONAL_CONTENT.capabilities.toolColumns.map((col, idx) => ({
  id: deterministicUuid('tool_category', col.title.toLowerCase()),
  sortOrder: idx + 1,
  data: {
    title: col.title,
    items: [...col.items],
  },
}));

export const STATIC_CREDENTIAL_ITEMS: Array<{
  id: string;
  kind: 'achievement' | 'education' | 'certification' | 'language';
  sortOrder: number;
  data: Record<string, unknown>;
}> = [
  ...PERSONAL_CONTENT.credentials.achievements.map((a, idx) => ({
    id: deterministicUuid('credential', `achievement:${a.id}`),
    kind: 'achievement' as const,
    sortOrder: idx + 1,
    data: { slugKey: a.id, metric: a.metric, title: a.title, detail: a.detail },
  })),
  ...PERSONAL_CONTENT.credentials.education.map((e, idx) => ({
    id: deterministicUuid('credential', `education:${e.id}`),
    kind: 'education' as const,
    sortOrder: idx + 1,
    data: { slugKey: e.id, degree: e.degree, institution: e.institution, year: e.year },
  })),
  ...PERSONAL_CONTENT.credentials.certifications.map((c, idx) => ({
    id: deterministicUuid('credential', `certification:${c.id}`),
    kind: 'certification' as const,
    sortOrder: idx + 1,
    data: { slugKey: c.id, title: c.title, issuer: c.issuer, status: c.status },
  })),
  ...PERSONAL_CONTENT.credentials.languages.map((l, idx) => ({
    id: deterministicUuid('credential', `language:${l.name.toLowerCase()}`),
    kind: 'language' as const,
    sortOrder: idx + 1,
    data: { name: l.name, proficiency: l.proficiency },
  })),
];

const allRawProjects = [WORKS_CONTENT.featuredProject, ...WORKS_CONTENT.projects];
const categoryLabelBySlug = new Map(STATIC_PROJECT_CATEGORIES.map((c) => [c.slug, c.label]));

export const STATIC_PROJECTS: Array<{
  id: string;
  slug: string;
  categoryId: string | null;
  isFeatured: boolean;
  isHomeSelected: boolean;
  homeSortOrder: number;
  sortOrder: number;
  coverMediaId: string | null;
  data: ProjectData;
}> = allRawProjects.map((project, idx) => {
  const catSlug = PROJECT_CATEGORY_BY_SLUG[project.slug] ?? 'product';
  const catLabel = categoryLabelBySlug.get(catSlug) ?? 'Product UX';
  const homeEntry = HOME_SELECTED_SHOWCASE_BY_SLUG[project.slug];

  return {
    id: deterministicUuid('project', project.slug),
    slug: project.slug,
    categoryId: categoryIdBySlug.get(catSlug) ?? null,
    isFeatured: Boolean(project.featured),
    isHomeSelected: Boolean(homeEntry),
    homeSortOrder: homeEntry ? homeEntry.homeSortOrder : 0,
    sortOrder: idx + 1,
    coverMediaId: null,
    data: {
      number: project.number,
      category: project.category || catLabel,
      actionLabel: project.actionLabel,
      pixelWord: project.pixelWord,
      title: project.title,
      summary: project.summary,
      tags: [...project.tags],
      theme: project.theme,
      inProgress: project.inProgress,
      ...(project.caseStudy ? { caseStudy: project.caseStudy } : {}),
      ...(homeEntry ? { homeShowcase: homeEntry.homeShowcase } : {}),
    },
  };
});

const projectIdBySlug = new Map(STATIC_PROJECTS.map((p) => [p.slug, p.id]));

export const STATIC_CASE_STUDIES: Array<{
  id: string;
  projectId: string;
  slug: string;
  data: CaseStudyData;
}> = Object.values(CASE_STUDIES_BY_SLUG).map((cs) => {
  const projectId = projectIdBySlug.get(cs.slug);
  if (!projectId) {
    throw new Error(`Missing matching project for case study slug "${cs.slug}"`);
  }
  return {
    id: deterministicUuid('case_study', cs.slug),
    projectId,
    slug: cs.slug,
    data: {
      facts: cs.facts,
      cover: cs.cover,
      outcomes: cs.outcomes,
      chapters: cs.chapters,
      reflection: cs.reflection,
    },
  };
});

/**
 * Complete 22-pin visual archive catalog extracted verbatim from src/pages/WorkArchivePage.vue.
 */
export const STATIC_ARCHIVE_PIN_RAW_LIST: ArchivePinData[] = [
  {
    pinNumber: 1,
    slug: 'payment-platform',
    code: '01 / SAAS',
    title: 'European Online Payment Platform',
    category: 'fintech',
    categoryLabel: 'Fintech',
    year: '2023',
    aspectClass: 'aspect-tall',
    theme: 'dark',
    gradient: 'linear-gradient(145deg, #181614 0%, #25221F 100%)',
    pixelWord: 'PAYMENT',
    mockupType: 'stats',
    statVal: '500K+',
    statLbl: 'ACTIVE USERS',
    hasCaseStudy: true,
    summary:
      'Architecting high-volume cross-border checkout flows with progressive disclosure of fees and tactile validation states across European markets.',
    tags: ['Product UX', 'Fintech', 'Design Tokens', 'Checkout Flow'],
  },
  {
    pinNumber: 2,
    slug: 'product-design-system',
    code: '02 / SYSTEM',
    title: 'Enterprise Multi-Tier Token Hierarchy',
    category: 'systems',
    categoryLabel: 'Design Systems',
    year: '2024',
    aspectClass: 'aspect-medium',
    theme: 'navy',
    gradient: 'linear-gradient(145deg, #111827 0%, #1F2937 100%)',
    pixelWord: 'TOKENS',
    mockupType: 'code',
    hasCaseStudy: true,
    summary:
      'A unified three-layer token hierarchy (Primitive → Semantic → Component) governing 80+ accessible components across 10+ distributed teams.',
    tags: ['Tokens Studio', 'Figma Variables', 'WCAG AA', 'Design Tokens'],
  },
  {
    pinNumber: 3,
    slug: 'crypto-wallet-vault',
    code: '03 / WEB3',
    title: 'Multi-Sig Cold Storage Vault Signing',
    category: 'fintech',
    categoryLabel: 'Web3 & Security',
    year: '2024',
    aspectClass: 'aspect-extra-tall',
    theme: 'dark',
    gradient: 'linear-gradient(160deg, #131211 0%, #221E1B 60%, #301F18 100%)',
    pixelWord: 'VAULT',
    mockupType: 'stats',
    statVal: '100%',
    statLbl: 'SIGNING SECURITY',
    hasCaseStudy: true,
    summary:
      'Multi-signature air-gapped signing journey with transaction state simulation to prevent blind signing and phishing attacks.',
    tags: ['Multi-Sig', 'Cryptographic UX', 'Web3', 'Security'],
  },
  {
    pinNumber: 4,
    slug: 'clinical-telemetry-dashboard',
    code: '04 / ICU',
    title: 'Clinical Telemetry Monitor & Vitals',
    category: 'product',
    categoryLabel: 'Clinical UX',
    year: '2024',
    aspectClass: 'aspect-square',
    theme: 'moss',
    gradient: 'linear-gradient(145deg, #152217 0%, #223525 100%)',
    pixelWord: 'VITALS',
    mockupType: 'chart',
    hasCaseStudy: true,
    summary:
      'High-density ICU real-time patient monitor engineered with color-isolated alert tiers to prevent clinical alarm fatigue.',
    tags: ['Healthcare', 'Real-Time', 'High Density UI', 'Ergonomics'],
  },
  {
    pinNumber: 5,
    slug: 'ai-workflow-canvas',
    code: '05 / AI CANVAS',
    title: 'Generative AI Node Workflow Canvas',
    category: 'ai',
    categoryLabel: 'Generative AI',
    year: '2024',
    aspectClass: 'aspect-wide',
    theme: 'dark',
    gradient: 'linear-gradient(145deg, #1F1410 0%, #3D1F16 100%)',
    pixelWord: 'WORKFLOW',
    mockupType: 'stats',
    statVal: '3x',
    statLbl: 'ITERATION LIFT',
    hasCaseStudy: true,
    summary:
      'Node-based visual orchestration canvas allowing designers and engineers to chain LLMs, vector memory, and image generation tools seamlessly.',
    tags: ['Generative AI', 'Infinite Canvas', 'Node Graph', 'LLM UI'],
  },
  {
    pinNumber: 6,
    slug: 'tokens-studio-cli',
    code: '06 / DEVTOOLS',
    title: 'Bidirectional Tokens Studio CLI Pipeline',
    category: 'systems',
    categoryLabel: 'Developer Tools',
    year: '2024',
    aspectClass: 'aspect-medium',
    theme: 'dark',
    gradient: 'linear-gradient(145deg, #18191E 0%, #2A2D35 100%)',
    pixelWord: 'PIPELINE',
    mockupType: 'code',
    hasCaseStudy: true,
    summary:
      'Automated GitHub PR pipeline exporting Figma design tokens directly into SCSS and Tailwind variables with zero manual code changes.',
    tags: ['Automation', 'CLI', 'GitHub Actions', 'SCSS'],
  },
  {
    pinNumber: 7,
    slug: 'hospitality-booking-flow',
    code: '07 / LUXURY',
    title: 'Hospitality Luxury Room Booking Flow',
    category: 'product',
    categoryLabel: 'Product UX',
    year: '2023',
    aspectClass: 'aspect-tall',
    theme: 'terracotta',
    gradient: 'linear-gradient(155deg, #7A2E19 0%, #A84325 100%)',
    pixelWord: 'BOOKING',
    mockupType: 'stats',
    statVal: '+18%',
    statLbl: 'CHECKOUT RATE',
    hasCaseStudy: true,
    summary:
      'Eliminating friction in boutique luxury reservations with an ergonomic date picker, instant currency conversion, and visual suite comparison.',
    tags: ['Hospitality', 'Booking UX', 'Mobile First', 'Conversion'],
  },
  {
    pinNumber: 8,
    slug: 'marketing-website',
    code: '08 / BRAND',
    title: 'Fintech Narrative Marketing Experience',
    category: 'fintech',
    categoryLabel: 'Brand & Web',
    year: '2022',
    aspectClass: 'aspect-extra-tall',
    theme: 'dark',
    gradient: 'linear-gradient(150deg, #101010 0%, #262422 100%)',
    pixelWord: 'EDITORIAL',
    mockupType: 'chart',
    hasCaseStudy: true,
    summary:
      'Award-winning narrative marketing website with smooth GSAP animations, tactile micro-interactions, and 100% Lighthouse performance.',
    tags: ['Brand Identity', 'Editorial', 'Creative Dev', 'Motion'],
  },
  {
    pinNumber: 9,
    slug: 'this-portfolio',
    code: '09 / PORTFOLIO',
    title: 'Dual-Mode Portfolio & Creative Dev',
    category: 'ai',
    categoryLabel: 'AI & Engineering',
    year: '2024',
    aspectClass: 'aspect-square',
    theme: 'dark',
    gradient: 'linear-gradient(145deg, #161514 0%, #282522 100%)',
    pixelWord: 'PORTAL',
    mockupType: 'toggle',
    hasCaseStudy: true,
    summary:
      'An editorial design system with dual modes (Profile / Projects), frosted glass navigation capsules, and high-performance Vue 3 architecture.',
    tags: ['Vue 3', 'TypeScript', 'SCSS', 'Creative Development'],
  },
  {
    pinNumber: 10,
    code: '10 / MOTION',
    title: 'Tactile Button Press States & Haptics',
    category: 'motion',
    categoryLabel: 'Motion Design',
    year: '2024',
    aspectClass: 'aspect-medium',
    theme: 'dark',
    gradient: 'linear-gradient(145deg, #1E1B18 0%, #352F2A 100%)',
    pixelWord: 'TACTILE',
    mockupType: 'toggle',
    hasCaseStudy: false,
    summary:
      'Micro-interaction physics study modeling spring-damped button press depressions and surface resistance curves for mobile touch screens.',
    tags: ['Micro-Interactions', 'Spring Physics', 'Tactile UI'],
  },
  {
    pinNumber: 11,
    code: '11 / GLASS',
    title: 'Liquid Glass Floating Navigation Pill',
    category: 'motion',
    categoryLabel: 'Micro UI',
    year: '2024',
    aspectClass: 'aspect-wide',
    theme: 'dark',
    gradient: 'linear-gradient(145deg, #1B1E22 0%, #2F3740 100%)',
    pixelWord: 'CAPSULE',
    mockupType: 'toggle',
    hasCaseStudy: false,
    summary:
      'Refined neutral frosted glass capsule with bottom specular highlights and seamless sliding segmented thumb physics.',
    tags: ['Glassmorphism', 'CSS Shaders', 'iOS Physics'],
  },
  {
    pinNumber: 12,
    slug: 'clinical-telemetry-dashboard',
    code: '12 / ALERTS',
    title: 'ICU Alarm Fatigue Suppression Matrix',
    category: 'product',
    categoryLabel: 'Healthcare UX',
    year: '2024',
    aspectClass: 'aspect-tall',
    theme: 'moss',
    gradient: 'linear-gradient(155deg, #172419 0%, #283F2B 100%)',
    pixelWord: 'MONITOR',
    mockupType: 'chart',
    hasCaseStudy: true,
    summary:
      'Adaptive noise suppression algorithms mapped to patient condition stability tiers, reducing unnecessary nurse disruptions by 40%.',
    tags: ['Clinical Ergonomics', 'Medical Design', 'Alarm Fatigue'],
  },
  {
    pinNumber: 13,
    slug: 'payment-platform',
    code: '13 / FX',
    title: 'Cross-Border FX Fee Transparency Modal',
    category: 'fintech',
    categoryLabel: 'Fintech',
    year: '2023',
    aspectClass: 'aspect-medium',
    theme: 'dark',
    gradient: 'linear-gradient(145deg, #1A1715 0%, #302A26 100%)',
    pixelWord: 'EXCHANGE',
    mockupType: 'stats',
    statVal: '0%',
    statLbl: 'HIDDEN FEES',
    hasCaseStudy: true,
    summary:
      'Clear fee breakdown module displaying interbank exchange spreads, processing fees, and delivery timestamps in real time.',
    tags: ['Transparency', 'Fintech', 'Modal UX'],
  },
  {
    pinNumber: 14,
    slug: 'ai-workflow-canvas',
    code: '14 / PROMPT',
    title: 'Multi-Agent LLM Prompt Playground',
    category: 'ai',
    categoryLabel: 'AI Tooling',
    year: '2024',
    aspectClass: 'aspect-extra-tall',
    theme: 'navy',
    gradient: 'linear-gradient(160deg, #111422 0%, #202742 100%)',
    pixelWord: 'AGENT',
    mockupType: 'code',
    hasCaseStudy: true,
    summary:
      'Side-by-side prompt experimentation environment with token usage cost meters, latency gauges, and semantic similarity scoring.',
    tags: ['Prompt Engineering', 'AI Workspace', 'Evaluation'],
  },
  {
    pinNumber: 15,
    slug: 'product-design-system',
    code: '15 / PALETTE',
    title: 'Dark Mode Contrast & Semantic Scales',
    category: 'systems',
    categoryLabel: 'Design Tokens',
    year: '2024',
    aspectClass: 'aspect-square',
    theme: 'dark',
    gradient: 'linear-gradient(145deg, #141414 0%, #2C2C2C 100%)',
    pixelWord: 'CONTRAST',
    mockupType: 'chart',
    hasCaseStudy: true,
    summary:
      'Strict APCA and WCAG contrast ratio calculations ensuring accessible readability across both OLED dark backgrounds and oyster paper surfaces.',
    tags: ['Accessibility', 'APCA', 'Color Systems'],
  },
  {
    pinNumber: 16,
    slug: 'crypto-wallet-vault',
    code: '16 / SHARD',
    title: 'Shamir Secret Sharing Key Recovery',
    category: 'fintech',
    categoryLabel: 'Web3 & Cryptography',
    year: '2024',
    aspectClass: 'aspect-tall',
    theme: 'dark',
    gradient: 'linear-gradient(155deg, #181413 0%, #332420 100%)',
    pixelWord: 'RECOVERY',
    mockupType: 'stats',
    statVal: '3 of 5',
    statLbl: 'SHARDS THRESHOLD',
    hasCaseStudy: true,
    summary:
      'Social key reconstruction interface enabling non-technical users to securely recover cryptographic seeds without centralized custody.',
    tags: ['Cryptography', 'Key Management', 'Social Recovery'],
  },
  {
    pinNumber: 17,
    slug: 'hospitality-booking-flow',
    code: '17 / SUITE',
    title: 'Room Tier Comparison & Amenities Grid',
    category: 'product',
    categoryLabel: 'Product UX',
    year: '2023',
    aspectClass: 'aspect-medium',
    theme: 'terracotta',
    gradient: 'linear-gradient(150deg, #87341D 0%, #B84B2B 100%)',
    pixelWord: 'PENTHOUSE',
    mockupType: 'stats',
    statVal: '4.9 ★',
    statLbl: 'GUEST RATING',
    hasCaseStudy: true,
    summary:
      'Side-by-side suite comparison cards showcasing square footage, private terraces, and dining inclusions with instant date re-calculation.',
    tags: ['UI Design', 'Hospitality', 'Comparison Matrix'],
  },
  {
    pinNumber: 18,
    code: '18 / TYPO',
    title: 'Editorial Typography & Scale System',
    category: 'systems',
    categoryLabel: 'Design Engineering',
    year: '2024',
    aspectClass: 'aspect-extra-tall',
    theme: 'paper',
    gradient: 'linear-gradient(160deg, #EBE8E1 0%, #D8D4CA 100%)',
    pixelWord: 'SERIF',
    mockupType: 'stats',
    statVal: '1.25',
    statLbl: 'MODULAR RATIO',
    hasCaseStudy: false,
    summary:
      'Modular type scale pairing the literary dignity of Newsreader serif with Plus Jakarta Sans and Merriweather Sans display accents.',
    tags: ['Typography', 'Editorial', 'Design Engineering'],
  },
  {
    pinNumber: 19,
    slug: 'clinical-telemetry-dashboard',
    code: '19 / ECG',
    title: 'Continuous ECG Rhythm Waveform Widget',
    category: 'product',
    categoryLabel: 'Healthcare UI',
    year: '2024',
    aspectClass: 'aspect-square',
    theme: 'moss',
    gradient: 'linear-gradient(145deg, #121F14 0%, #1F3323 100%)',
    pixelWord: 'RHYTHM',
    mockupType: 'chart',
    hasCaseStudy: true,
    summary:
      'Hardware-accelerated SVG ECG canvas rendering multi-lead waveforms at 60 FPS with arrhythmia alert markers.',
    tags: ['ECG', 'Data Viz', 'Healthcare Technology'],
  },
  {
    pinNumber: 20,
    slug: 'tokens-studio-cli',
    code: '20 / SYNC',
    title: 'GitHub PR Automated Token Sync Hook',
    category: 'systems',
    categoryLabel: 'Developer Tools',
    year: '2024',
    aspectClass: 'aspect-medium',
    theme: 'dark',
    gradient: 'linear-gradient(145deg, #15161A 0%, #23252E 100%)',
    pixelWord: 'ACTIONS',
    mockupType: 'code',
    hasCaseStudy: true,
    summary:
      'Webhook integrating Figma plugin token diffs into automated pull request summaries with visual contrast delta checks.',
    tags: ['CI/CD', 'GitHub Actions', 'Design Tokens'],
  },
  {
    pinNumber: 21,
    code: '21 / SPRING',
    title: 'Spring Physics Segmented Thumb Capsule',
    category: 'motion',
    categoryLabel: 'Micro Interaction',
    year: '2024',
    aspectClass: 'aspect-wide',
    theme: 'dark',
    gradient: 'linear-gradient(145deg, #1C1917 0%, #322B27 100%)',
    pixelWord: 'PHYSICS',
    mockupType: 'toggle',
    hasCaseStudy: false,
    summary:
      'Damped spring equation `f = -k*x - c*v` providing tactile momentum when toggling between portfolio experiences.',
    tags: ['Physics', 'Animation', 'Mathematics'],
  },
  {
    pinNumber: 22,
    slug: 'payment-platform',
    code: '22 / BILLING',
    title: 'Subscription Breakdown & Invoice Ledger',
    category: 'fintech',
    categoryLabel: 'Fintech',
    year: '2023',
    aspectClass: 'aspect-tall',
    theme: 'dark',
    gradient: 'linear-gradient(155deg, #151312 0%, #2A2420 100%)',
    pixelWord: 'LEDGER',
    mockupType: 'stats',
    statVal: '100%',
    statLbl: 'AUDIT COMPLIANT',
    hasCaseStudy: true,
    summary:
      'Consolidated billing timeline with automated tax invoice PDF downloads and VAT exemption status flags.',
    tags: ['Billing', 'SaaS Accounting', 'Enterprise UX'],
  },
];

export const STATIC_ARCHIVE_PINS = STATIC_ARCHIVE_PIN_RAW_LIST.map((pin) => ({
  id: deterministicUuid('archive_pin', `pin-${String(pin.pinNumber).padStart(2, '0')}`),
  projectId: pin.slug ? projectIdBySlug.get(pin.slug) ?? null : null,
  categoryId: categoryIdBySlug.get(pin.category) ?? null,
  mediaAssetId: null,
  sortOrder: pin.pinNumber,
  data: pin,
}));

export const STATIC_RESUME_DOCUMENT = {
  id: deterministicUuid('resume_document', 'v1.0.0'),
  mediaAssetId: deterministicUuid('media', 'resumes/v1/Midhun_M_Resume.pdf'),
  versionLabel: 'v1.0.0',
  publicUrl: '/Midhun_M_Resume.pdf',
  notes: 'Initial published portfolio CV migrated from public/Midhun_M_Resume.pdf',
};
