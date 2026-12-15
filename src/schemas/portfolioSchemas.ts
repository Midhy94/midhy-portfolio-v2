import { safeStudyImage } from './studyImage';
import { z } from 'zod';

// Disable JIT object compilation (new Function / eval) so strict CSP (script-src 'self')
// never logs eval violations during runtime schema validation.
z.config({ jitless: true });

const studyImageSchema = z.string().refine(safeStudyImage, {
  message: 'Choose a public HTTPS image or local asset path.',
});

/**
 * Validates URL strings used inside rendered content:
 * Permits relative paths starting with single `/` or strict `https://` URLs.
 * Rejects `javascript:`, `vbscript:`, `data:`, `file:`, and protocol-relative `//`.
 */
export const safeAssetOrRouteUrlSchema = z
  .string()
  .trim()
  .min(1)
  .max(600)
  .refine(
    (value) => value.startsWith('https://') || (value.startsWith('/') && !value.startsWith('//')),
    { message: 'URL must be an https:// URL or relative / path' }
  );

export const httpsUrlSchema = z
  .string()
  .trim()
  .min(8)
  .max(600)
  .refine((value) => value.startsWith('https://'), {
    message: 'External link URL must start with https://',
  });

export const hexColorSchema = z.string().regex(/^#[0-9A-Fa-f]{6}$/);

export const slugSchema = z
  .string()
  .min(2)
  .max(100)
  .regex(/^[a-z0-9-]+$/);

// ---------------------------------------------------------------------------
// 1. Site Settings, Social Links, Route SEO, Active Resume
// ---------------------------------------------------------------------------
export const siteSettingsDataSchema = z.object({
  brandName: z.string().min(1).max(60),
  availabilityLabel: z.string().min(1).max(60),
  availabilityActive: z.boolean(),
  locationShort: z.string().min(2).max(100),
  locationFull: z.string().min(2).max(120),
  contactEmail: z.string().email().max(120),
  contactPhone: z.string().min(5).max(32),
  shortBio: z.string().min(10).max(320),
  footerOverline: z.string().min(1).max(40),
  footerPersonalHeadline: z.string().min(5).max(160),
  footerPersonalSubtext: z.string().min(5).max(260),
  footerWorksHeadline: z.string().min(5).max(160),
  footerWorksSubtext: z.string().min(5).max(260),
  copyrightText: z.string().min(4).max(80),
  roleLabel: z.string().min(2).max(100),
  heroStagePalettes: z.object({
    home: z.array(hexColorSchema).min(2),
    about: z.array(hexColorSchema).min(2),
    works: z.array(hexColorSchema).min(2),
    archive: z.array(hexColorSchema).min(2),
    caseStudy: z.array(hexColorSchema).min(2),
    minimal: z.array(hexColorSchema).min(2),
  }),
  notFound: z.object({
    badge: z.string().min(1).max(40),
    title: z.string().min(1).max(80),
    description: z.string().min(5).max(300),
    ctaLabel: z.string().min(2).max(80),
  }),
});

export const socialLinkDataSchema = z.object({
  label: z.string().min(1).max(40),
  url: httpsUrlSchema,
  placement: z.enum(['header', 'footer', 'both']).default('both'),
});

export const seoMetadataDataSchema = z.object({
  meta_title: z.string().min(1).max(80),
  meta_description: z.string().max(200),
  noindex: z.boolean().optional(),
});

export const publishedSiteSettingsRowSchema = z.object({
  id: z.number().int().positive(),
  data: siteSettingsDataSchema,
  version: z.number().int().positive().optional(),
  published_at: z.string().nullable().optional(),
});

export const publishedSocialLinkRowSchema = z.object({
  id: z.string().uuid(),
  sort_order: z.number().int(),
  data: socialLinkDataSchema,
});

export const publishedSeoMetadataRowSchema = z.object({
  id: z.string().uuid(),
  route_key: z.string().regex(/^\/[a-z0-9:/_-]*$/),
  data: seoMetadataDataSchema,
});

export const publishedActiveResumeRowSchema = z.object({
  id: z.string().uuid(),
  version_label: z.string().min(1).max(60),
  public_url: httpsUrlSchema,
  created_at: z.string().optional(),
});

// ---------------------------------------------------------------------------
// 2. Personal Sections (All 11 section keys)
// ---------------------------------------------------------------------------
export const PERSONAL_SECTION_KEYS = [
  'hero',
  'statement',
  'identity',
  'philosophy',
  'legacy',
  'career_bridge',
  'about_hero',
  'about_story',
  'works_hero',
  'works_bridge',
  'archive_hero',
] as const;

export type PersonalSectionKey = (typeof PERSONAL_SECTION_KEYS)[number];

export const heroSectionDataSchema = z.object({
  greeting: z.string().min(1).max(80),
  roleLine1: z.string().min(1).max(40),
  roleLine2: z.string().min(1).max(40),
  statementTitle: z.string().min(2).max(120),
  statementDesc: z.string().min(10).max(320),
  pillars: z
    .array(
      z.object({
        number: z.string().min(1).max(12),
        label: z.string().min(2).max(80),
      })
    )
    .min(1)
    .max(6),
  overline: z.string().min(2).max(120),
  headlineStart: z.string().min(1).max(80),
  headlineMiddle: z.string().min(1).max(80),
  headlineEnd: z.string().min(1).max(80),
  headlineAccent: z.string().min(1).max(80),
  bio: z.string().min(10).max(360),
  primaryCta: z.string().min(1).max(60),
  secondaryCta: z.string().min(1).max(60),
  scrollCueLabel: z.string().min(1).max(60).optional(),
  resumeUrl: safeAssetOrRouteUrlSchema,
  portrait: safeAssetOrRouteUrlSchema,
  portraitAlt: z.string().min(2).max(180).optional(),
  portraitTag: z.string().min(2).max(100),
});

export const statementSectionDataSchema = z.object({
  text: z.string().min(10).max(450),
  tagline: z.string().min(10).max(300),
});

export const identitySectionDataSchema = z.object({
  sectionTag: z.string().min(2).max(100),
  metaLabel: z.string().min(2).max(100),
  headlineStart: z.string().min(2).max(120),
  headlineAccent: z.string().min(2).max(120),
  frames: z
    .array(
      z.object({
        id: z.string().min(1).max(60),
        image: safeAssetOrRouteUrlSchema,
        alt: z.string().min(2).max(200),
        tag: z.string().min(1).max(60),
        caption: z.string().min(1).max(120),
        tint: z.enum(['halftone', 'warm', 'mono', 'editorial']),
        focus: z.string().max(40).optional(),
      })
    )
    .min(1)
    .max(6),
  leadColumn: z.string().min(10).max(400),
  detailColumnPrimary: z.string().min(10).max(500),
  detailColumnSecondary: z.string().min(10).max(500),
  storyCtaLabel: z.string().min(2).max(120),
  highlights: z
    .array(
      z.object({
        id: z.string().min(1).max(60),
        icon: z.enum(['award', 'compass', 'layers', 'terminal']),
        title: z.string().min(2).max(80),
        subtitle: z.string().min(2).max(100),
      })
    )
    .min(1)
    .max(6),
});

export const philosophySectionDataSchema = z.object({
  sectionTag: z.string().min(2).max(80),
  sidebarHeadlineTop: z.string().min(1).max(60),
  sidebarHeadlineAccent: z.string().min(1).max(60),
  lead: z.string().min(10).max(320),
  principles: z
    .array(
      z.object({
        title: z.string().min(2).max(80),
        description: z.string().min(5).max(260),
        image: safeAssetOrRouteUrlSchema,
        alt: z.string().min(2).max(220),
      })
    )
    .min(1)
    .max(12),
});

export const legacySectionDataSchema = z.object({
  sectionTag: z.string().min(2).max(80),
  headlinePart1: z.string().min(2).max(120),
  headlinePart2: z.string().min(2).max(120),
  statementLead: z.string().min(5).max(240),
  statementDetail: z.string().min(10).max(400),
  marqueeRow1: z.array(z.string().min(2).max(100)).min(3),
  marqueeRow2: z.array(z.string().min(2).max(120)).min(3),
});

export const bridgeSectionDataSchema = z.object({
  title: z.string().min(4).max(140),
  description: z.string().min(10).max(320),
  ctaLabel: z.string().min(2).max(80),
  ctaRoute: z.string().regex(/^\/[a-z0-9/_-]*$/),
});

export const aboutHeroSectionDataSchema = z.object({
  title: z.string().min(4).max(140),
  subtext: z.string().min(10).max(360),
  resumeCtaLabel: z.string().min(2).max(80),
  worksCtaLabel: z.string().min(2).max(80),
});

export const aboutStorySectionDataSchema = z.object({
  sectionTag: z.string().min(2).max(80),
  sidebarHeadlineTop: z.string().min(2).max(60),
  sidebarHeadlineBottom: z.string().min(2).max(60),
  lead: z.string().min(10).max(320),
  paragraph: z.string().min(20).max(800),
  careerSectionTag: z.string().min(2).max(80),
  careerPixelTitle: z.string().min(2).max(80),
  capabilitiesSectionTag: z.string().min(2).max(80),
  capabilitiesHeadline: z.string().min(2).max(100),
  credentialsSectionTag: z.string().min(2).max(80),
  credentialsHeadline: z.string().min(2).max(100),
});

export const worksHeroSectionDataSchema = z.object({
  overline: z.string().min(2).max(140),
  headlineStart: z.string().min(2).max(80),
  headlineMiddle: z.string().min(2).max(80),
  headlineAccent: z.string().min(2).max(80),
  lead: z.string().min(10).max(320),
  selectedBadge: z.string().min(2).max(60),
  selectedHeadline: z.string().min(2).max(80),
  selectedSubtext: z.string().min(10).max(240),
  selectedCta: z.string().min(2).max(60),
  galleryTitle: z.string().min(2).max(60),
});

export const archiveHeroSectionDataSchema = z.object({
  headline: z.string().min(4).max(140),
  description: z.string().min(10).max(360),
});

export const publishedPersonalSectionRowSchema = z.object({
  id: z.string().uuid(),
  section_key: z.enum(PERSONAL_SECTION_KEYS),
  sort_order: z.number().int(),
  data: z.record(z.string(), z.unknown()),
  version: z.number().int().positive().optional(),
  published_at: z.string().nullable().optional(),
});

// ---------------------------------------------------------------------------
// 3. Metrics, Experience, Capabilities, Tools, Credentials
// ---------------------------------------------------------------------------
export const impactMetricDataSchema = z.object({
  value: z.string().min(1).max(32),
  label: z.string().min(2).max(160),
});

export const experienceItemDataSchema = z.object({
  slugKey: z.string().min(2).max(60),
  company: z.string().min(1).max(120),
  period: z.string().min(1).max(60),
  role: z.string().min(1).max(120),
  description: z.string().min(10).max(600),
  highlights: z.array(z.string().min(2).max(100)).max(6).optional(),
});

export const capabilityGroupDataSchema = z.object({
  category: z.string().min(1).max(80),
  details: z.string().min(5).max(400),
});

export const toolCategoryDataSchema = z.object({
  title: z.string().min(1).max(60),
  items: z.array(z.string().min(1).max(80)).min(1),
});

export const CREDENTIAL_KINDS = ['achievement', 'education', 'certification', 'language'] as const;

export const publishedImpactMetricRowSchema = z.object({
  id: z.string().uuid(),
  sort_order: z.number().int(),
  data: impactMetricDataSchema,
});

export const publishedExperienceItemRowSchema = z.object({
  id: z.string().uuid(),
  sort_order: z.number().int(),
  data: experienceItemDataSchema,
});

export const publishedCapabilityGroupRowSchema = z.object({
  id: z.string().uuid(),
  sort_order: z.number().int(),
  data: capabilityGroupDataSchema,
});

export const publishedToolCategoryRowSchema = z.object({
  id: z.string().uuid(),
  sort_order: z.number().int(),
  data: toolCategoryDataSchema,
});

export const publishedCredentialItemRowSchema = z.object({
  id: z.string().uuid(),
  kind: z.enum(CREDENTIAL_KINDS),
  sort_order: z.number().int(),
  data: z.record(z.string(), z.unknown()),
});

export const achievementCredentialDataSchema = z.object({
  slugKey: z.string().min(1).max(60),
  metric: z.string().min(1).max(40),
  title: z.string().min(2).max(120),
  detail: z.string().min(5).max(320),
});

export const educationCredentialDataSchema = z.object({
  slugKey: z.string().min(1).max(60),
  degree: z.string().min(2).max(140),
  institution: z.string().min(2).max(140),
  year: z.string().min(2).max(20),
});

export const certificationCredentialDataSchema = z.object({
  slugKey: z.string().min(1).max(60),
  title: z.string().min(2).max(140),
  issuer: z.string().min(2).max(120),
  status: z.enum(['Completed', 'In Progress']),
});

export const languageCredentialDataSchema = z.object({
  name: z.string().min(1).max(60),
  proficiency: z.string().min(1).max(80),
});

// ---------------------------------------------------------------------------
// 4. Categories, Projects, Case Studies & Archive Pins
// ---------------------------------------------------------------------------
export const projectCategoryDataSchema = z.object({
  label: z.string().min(1).max(50),
});

export const publishedProjectCategoryRowSchema = z.object({
  id: z.string().uuid(),
  slug: z.string().min(1).max(40).regex(/^[a-z0-9-]+$/),
  sort_order: z.number().int(),
  data: projectCategoryDataSchema,
});

export const homeShowcaseDataSchema = z.object({
  number: z.string().min(1).max(16),
  title: z.string().min(2).max(140),
  summary: z.string().min(10).max(400),
  timeline: z.string().min(2).max(60),
  role: z.string().min(2).max(100),
  accentColor: hexColorSchema,
  surfaceBg: hexColorSchema,
  metrics: z.array(z.object({ value: z.string().min(1).max(40), label: z.string().min(2).max(80) })).min(1),
  tools: z.array(z.string().min(1).max(60)).min(1),
});

export const projectSummaryCaseStudySchema = z.object({
  title: z.string().min(2).max(180),
  subtitle: z.string().min(5).max(320),
  client: z.string().max(120).optional(),
  role: z.string().min(2).max(100),
  timeline: z.string().min(2).max(60),
  overview: z.string().min(10).max(800),
  challenge: z.string().min(10).max(800),
  researchAndInsights: z.array(z.string().min(2).max(400)).optional(),
  keyDecisions: z
    .array(z.object({ title: z.string().min(2).max(140), detail: z.string().min(5).max(500) }))
    .min(1),
  solution: z.string().min(10).max(800),
  metrics: z.array(z.object({ label: z.string().min(1).max(80), value: z.string().min(1).max(60) })).optional(),
  takeaways: z.string().max(600).optional(),
});

export const projectDataSchema = z.object({
  number: z.string().min(2).max(60),
  category: z.string().min(1).max(60).optional(),
  actionLabel: z.string().min(2).max(60),
  pixelWord: z.string().min(1).max(40),
  title: z.string().min(1).max(140),
  summary: z.string().min(5).max(400),
  tags: z.array(z.string().min(1).max(50)).min(1),
  theme: z.enum(['dark', 'terracotta', 'stone']),
  inProgress: z.boolean(),
  caseStudy: projectSummaryCaseStudySchema.optional(),
  homeShowcase: homeShowcaseDataSchema.optional(),
});

export const publishedProjectRowSchema = z.object({
  id: z.string().uuid(),
  slug: slugSchema,
  category_id: z.string().uuid().nullable(),
  is_featured: z.boolean(),
  is_home_selected: z.boolean(),
  home_sort_order: z.number().int(),
  sort_order: z.number().int(),
  cover_media_id: z.string().uuid().nullable(),
  data: projectDataSchema,
  version: z.number().int().positive().optional(),
  published_at: z.string().nullable().optional(),
});

const coverPanelSchema = z.object({
  badge: z.string().min(1).max(80),
  title: z.string().min(1).max(120),
  subtitle: z.string().min(1).max(160),
  highlight: z.string().min(1).max(80),
  items: z.array(
    z.object({
      label: z.string().min(1).max(80),
      value: z.string().min(1).max(80),
      accent: z.boolean().optional(),
    })
  ),
});

const journeyStageSchema = z.object({
  step: z.string().min(1).max(16),
  stage: z.string().min(1).max(80),
  mood: z.string().min(1).max(80),
  sentiment: z.number().min(-1).max(1),
  frictionType: z.enum(['decision', 'reliability', 'clarity']),
  goal: z.string().min(2).max(300),
  friction: z.string().min(2).max(300),
  action: z.string().min(2).max(300),
  touchpoint: z.string().min(2).max(160),
  opportunity: z.string().min(2).max(300),
});

const comparisonColSchema = z.object({
  badge: z.string().min(1).max(60),
  title: z.string().min(1).max(120),
  points: z.array(z.string().min(2).max(260)).min(1),
  tone: z.enum(['muted', 'accent']).optional(),
});

const chapterSchema = z.object({
  id: z.string().min(1).max(80).regex(/^[a-z0-9-]+$/),
  navLabel: z.string().min(1).max(80),
  eyebrow: z.string().min(1).max(80),
  title: z.string().min(1).max(180),
  paragraphs: z.array(z.string().min(2).max(1200)).min(1),
  turnCallout: z.string().max(400).optional(),
  statsHighlight: z
    .array(z.object({ value: z.string().min(1).max(40), label: z.string().min(1).max(120) }))
    .optional(),
  insights: z.array(z.string().min(2).max(400)).optional(),
  comparison: z.tuple([comparisonColSchema, comparisonColSchema]).optional(),
  journey: z
    .object({
      subtitle: z.string().min(2).max(240),
      stages: z.array(journeyStageSchema).min(1),
    })
    .optional(),
  decisions: z
    .array(
      z.object({
        num: z.string().max(16).optional(),
        title: z.string().min(1).max(160),
        detail: z.string().min(2).max(500),
        impact: z.string().max(260).optional(),
      })
    )
    .optional(),
  media: z
    .object({
      layout: z.enum(['full', 'two-up', 'three-up']),
      items: z.array(
        z.object({
          src: studyImageSchema,
          alt: z.string().min(1).max(220),
          caption: z.string().max(220).optional(),
          tag: z
            .enum(['Wireframe', 'App Screen', 'User Flow', 'Final UI', 'Prototype', 'Design System'])
            .optional(),
          aspect: z.enum(['16/10', '4/3', '3/4', '9/16', 'auto']).optional(),
        })
      ),
    })
    .optional(),
  deliverables: z.array(z.string().min(1).max(180)).optional(),
});

export const caseStudyDataSchema = z.object({
  facts: z.object({
    role: z.string().min(2).max(140),
    methods: z.string().min(2).max(220),
    platform: z.string().min(2).max(160),
    timeline: z.string().min(2).max(80),
  }),
  cover: z.object({
    caption: z.string().min(2).max(220),
    heroImage: studyImageSchema.optional(),
    heroAlt: z.string().max(220).optional(),
    leftPanel: coverPanelSchema,
    centerPanel: coverPanelSchema,
    rightPanel: coverPanelSchema,
  }),
  outcomes: z
    .array(
      z.object({
        value: z.string().min(1).max(40),
        label: z.string().min(2).max(120),
        context: z.string().max(240).optional(),
      })
    )
    .min(1),
  chapters: z.array(chapterSchema).min(1),
  reflection: z.object({
    quote: z.string().min(5).max(500),
    closingNote: z.string().min(5).max(500),
  }),
});

export const publishedCaseStudyRowSchema = z.object({
  id: z.string().uuid(),
  project_id: z.string().uuid(),
  slug: slugSchema,
  data: caseStudyDataSchema,
  version: z.number().int().positive().optional(),
  published_at: z.string().nullable().optional(),
});

export const archivePinDataSchema = z.object({
  pinNumber: z.number().int().positive(),
  slug: slugSchema.optional(),
  code: z.string().min(2).max(40),
  title: z.string().min(1).max(140),
  category: z.enum(['fintech', 'systems', 'product', 'ai', 'motion']),
  categoryLabel: z.string().min(1).max(60),
  year: z.string().min(2).max(20),
  aspectClass: z.enum(['aspect-tall', 'aspect-medium', 'aspect-extra-tall', 'aspect-square', 'aspect-wide']),
  theme: z.enum(['dark', 'terracotta', 'paper', 'moss', 'navy']),
  gradient: z.string().min(5).max(200),
  pixelWord: z.string().min(1).max(40),
  mockupType: z.enum(['chart', 'toggle', 'code', 'stats', 'none']),
  statVal: z.string().max(40).optional(),
  statLbl: z.string().max(60).optional(),
  hasCaseStudy: z.boolean(),
  summary: z.string().min(5).max(500),
  tags: z.array(z.string().min(1).max(60)).min(1),
});

export const publishedArchivePinRowSchema = z.object({
  id: z.string().uuid(),
  project_id: z.string().uuid().nullable(),
  category_id: z.string().uuid().nullable(),
  media_asset_id: z.string().uuid().nullable(),
  sort_order: z.number().int(),
  data: archivePinDataSchema,
});

// ---------------------------------------------------------------------------
// 5. Typed Section Payload Parser Map
// ---------------------------------------------------------------------------
export const PERSONAL_SECTION_DATA_SCHEMAS: Record<PersonalSectionKey, z.ZodTypeAny> = {
  hero: heroSectionDataSchema,
  statement: statementSectionDataSchema,
  identity: identitySectionDataSchema,
  philosophy: philosophySectionDataSchema,
  legacy: legacySectionDataSchema,
  career_bridge: bridgeSectionDataSchema,
  about_hero: aboutHeroSectionDataSchema,
  about_story: aboutStorySectionDataSchema,
  works_hero: worksHeroSectionDataSchema,
  works_bridge: bridgeSectionDataSchema,
  archive_hero: archiveHeroSectionDataSchema,
};

export type SiteSettingsData = z.infer<typeof siteSettingsDataSchema>;
export type SocialLinkData = z.infer<typeof socialLinkDataSchema>;
export type SeoMetadataData = z.infer<typeof seoMetadataDataSchema>;
export type HeroSectionData = z.infer<typeof heroSectionDataSchema>;
export type StatementSectionData = z.infer<typeof statementSectionDataSchema>;
export type IdentitySectionData = z.infer<typeof identitySectionDataSchema>;
export type PhilosophySectionData = z.infer<typeof philosophySectionDataSchema>;
export type LegacySectionData = z.infer<typeof legacySectionDataSchema>;
export type BridgeSectionData = z.infer<typeof bridgeSectionDataSchema>;
export type AboutHeroSectionData = z.infer<typeof aboutHeroSectionDataSchema>;
export type AboutStorySectionData = z.infer<typeof aboutStorySectionDataSchema>;
export type WorksHeroSectionData = z.infer<typeof worksHeroSectionDataSchema>;
export type ArchiveHeroSectionData = z.infer<typeof archiveHeroSectionDataSchema>;
export type ProjectData = z.infer<typeof projectDataSchema>;
export type CaseStudyData = z.infer<typeof caseStudyDataSchema>;
export type ArchivePinData = z.infer<typeof archivePinDataSchema>;
