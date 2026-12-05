export type PortfolioMode = 'personal' | 'works';

export interface Project {
  id: string;
  slug: string;
  number: string;
  category: string;
  actionLabel: string;
  pixelWord: string;
  title: string;
  summary: string;
  tags: string[];
  theme: 'dark' | 'terracotta' | 'stone';
  inProgress: boolean;
  featured?: boolean;
  caseStudy?: CaseStudy;
}

export interface CaseStudy {
  title: string;
  subtitle: string;
  client?: string;
  role: string;
  timeline: string;
  overview: string;
  challenge: string;
  researchAndInsights?: string[];
  keyDecisions: { title: string; detail: string }[];
  solution: string;
  metrics?: { label: string; value: string }[];
  takeaways?: string;
}

export interface CareerMilestone {
  id: string;
  company: string;
  period: string;
  role: string;
  description: string;
  highlights?: string[];
}

export interface PhilosophyPrinciple {
  title: string;
  description: string;
}

export interface CapabilityGroup {
  category: string;
  details: string;
}

export interface ToolCategory {
  title: string;
  items: string[];
}

export interface MetricItem {
  value: string;
  label: string;
}

export interface StatementContent {
  text: string;
  tagline: string;
}

export interface IdentityGalleryFrame {
  id: string;
  image: string;
  alt: string;
  tag: string;
  caption: string;
  tint: 'halftone' | 'warm' | 'mono' | 'editorial';
  focus?: string;
}

export interface IdentityHighlight {
  id: string;
  icon: 'award' | 'compass' | 'layers' | 'terminal';
  title: string;
  subtitle: string;
}

export interface AchievementItem {
  id: string;
  title: string;
  detail: string;
  metric: string;
}

export interface EducationItem {
  id: string;
  degree: string;
  institution: string;
  year: string;
}

export interface CertificationItem {
  id: string;
  title: string;
  issuer: string;
  status: 'Completed' | 'In Progress';
}

export interface LanguageItem {
  name: string;
  proficiency: string;
}

export interface CaseStudyFacts {
  role: string;
  methods: string;
  platform: string;
  timeline: string;
}

export interface CaseStudyCoverScreen {
  badge: string;
  title: string;
  subtitle: string;
  highlight: string;
  items: { label: string; value: string; accent?: boolean }[];
}

export interface CaseStudyCover {
  caption: string;
  heroImage?: string;
  heroAlt?: string;
  leftPanel: CaseStudyCoverScreen;
  centerPanel: CaseStudyCoverScreen;
  rightPanel: CaseStudyCoverScreen;
}

export interface CaseStudyMediaItem {
  src: string;
  alt: string;
  caption?: string;
  tag?: 'Wireframe' | 'App Screen' | 'User Flow' | 'Final UI' | 'Prototype' | 'Design System';
  aspect?: '16/10' | '4/3' | '3/4' | '9/16' | 'auto';
}

export interface CaseStudyMediaBlock {
  layout: 'full' | 'two-up' | 'three-up';
  items: CaseStudyMediaItem[];
}

export interface CaseStudyJourneyStage {
  step: string;
  stage: string;
  mood: string;
  sentiment: number; // -1 (high friction) to +1 (high confidence)
  frictionType: 'decision' | 'reliability' | 'clarity';
  goal: string;
  friction: string;
  action: string;
  touchpoint: string;
  opportunity: string;
}

export interface CaseStudyComparisonCol {
  badge: string;
  title: string;
  points: string[];
  tone?: 'muted' | 'accent';
}

export interface CaseStudyDecisionBlock {
  num?: string;
  title: string;
  detail: string;
  impact?: string;
}

export interface CaseStudyChapter {
  id: string;
  navLabel: string;
  eyebrow: string;
  title: string;
  paragraphs: string[];
  turnCallout?: string;
  statsHighlight?: { value: string; label: string }[];
  insights?: string[];
  comparison?: [CaseStudyComparisonCol, CaseStudyComparisonCol];
  journey?: {
    subtitle: string;
    stages: CaseStudyJourneyStage[];
  };
  decisions?: CaseStudyDecisionBlock[];
  media?: CaseStudyMediaBlock;
  deliverables?: string[];
}

export interface DetailedCaseStudy {
  slug: string;
  facts: CaseStudyFacts;
  cover: CaseStudyCover;
  outcomes: { value: string; label: string; context?: string }[];
  chapters: CaseStudyChapter[];
  reflection: {
    quote: string;
    closingNote: string;
  };
}
