import type {
  Project,
  CareerMilestone,
  PhilosophyPrinciple,
  CapabilityGroup,
  ToolCategory,
  MetricItem,
  IdentityGalleryFrame,
  IdentityHighlight,
  AchievementItem,
  EducationItem,
  CertificationItem,
  LanguageItem
} from '@/types/portfolio';

export const HERO_STAGE_PALETTES = {
  // Home (Personal Portal): Iconic studio cyan & oceanic blue portrait backlight
  home: ['#000000', '#000b21', '#1a3b5e', '#4c7fae', '#649ccd', '#34618b', '#081d38', '#000000'],

  // About & Career: Deep Midnight Charcoal & Slate Steel Blue (Subtle atmospheric glow, maximum white text contrast)
  about: ['#000000', '#0a0b0e', '#132030', '#273d54', '#304562', '#415a7d', '#627593', '#000000'],

  // Selected Works: Obsidian Carbon Silk & Smoked Velvet (Pure monochrome elegance, 100% text contrast)
  works: ['#000000', '#060607', '#0f0e10', '#1c1a1c', '#2c292b', '#383637', '#1a1819', '#000000'],

  // Work Archive: Midnight Topo Ink & Muted Slate Mist (Deep liquid topography, optimal white text clarity)
  archive: ['#000000', '#050409', '#0a111b', '#101c2a', '#1a2632', '#2a3b4e', '#495466', '#000000'],

  // Case Studies: Deep Obsidian Sapphire Beam & Electric Azure (Precision engineering, analytical depth, high-fidelity case narrative)
  caseStudy: ['#000000', '#01092a', '#001859', '#002f8a', '#005bb5', '#008ae0', '#3fa9d8', '#000000'],

  // 404 / Fallback: Minimalist Obsidian Carbon
  minimal: ['#000000', '#080808', '#121212', '#202020', '#363636', '#4f4f4f', '#181818', '#000000']
} as const;

export const PERSONAL_CONTENT = {
  hero: {
    greeting: "Hey, I'm a Senior",
    roleLine1: 'Product',
    roleLine2: 'Designer',
    statementTitle: 'Great design should feel invisible.',
    statementDesc:
      '10+ years designing across fintech, SaaS, and hospitality — pairing user-centered strategy with design systems and AI-assisted vibe coding.',
    pillars: [
      { number: '#01', label: 'Product & UX Design' },
      { number: '#02', label: 'AI-Assisted Design & Dev' },
      { number: '#03', label: 'Design Systems & Tokens' },
      { number: '#04', label: 'Web & Vibe Coding' }
    ],
    overline: 'SENIOR UI/UX & PRODUCT DESIGNER / KERALA, INDIA',
    headlineStart: 'Designing digital',
    headlineMiddle: 'experiences with',
    headlineEnd: 'clarity, systems, and',
    headlineAccent: 'AI-assisted craft.',
    bio: "I'm Midhun — Senior UI/UX & Product Designer with 10+ years of experience delivering digital products across fintech, SaaS, and hospitality, pairing UX research with AI-assisted workflows.",
    primaryCta: 'Explore my work →',
    secondaryCta: 'Read my CV',
    resumeUrl: '/Midhun_M_Resume.pdf',
    portrait: '/images/designer-portrait.png',
    portraitTag: 'Senior UI/UX & Product Designer'
  },
  statement: {
    text: 'We believe the strongest digital products are built through *research,* not just aesthetics. Every interface is designed to remove friction, clarify complex flows, and create lasting business *impact.*',
    tagline: 'User-centered UI/UX, scalable design systems, and AI-assisted design-to-code from idea to production.'
  },
  philosophy: {
    sectionTag: '01 / PHILOSOPHY',
    lead: 'Good design starts with people, not pixels. I spend as much time understanding the work as I do shaping the screen.',
    principles: [
      {
        title: 'Listen first',
        description: 'Every problem begins with understanding before drawing a single line.'
      },
      {
        title: 'Stay curious',
        description: "Question assumptions, explore edge cases, and never accept 'that's how it's always been done'."
      },
      {
        title: 'Ship & learn',
        description: 'Real users beat boardroom debates. Get designs in front of people fast, iterate often.'
      },
      {
        title: 'Systemize early',
        description: "A design system isn't red tape — it's the foundation for speed and consistency."
      },
      {
        title: 'Bridge the gap',
        description: 'Designers who code build better products. I design with technical reality in mind.'
      },
      {
        title: 'Keep it simple',
        description: 'Complexity is easy. Simplicity takes ruthless editing and deep empathy.'
      }
    ] as PhilosophyPrinciple[]
  },
  career: {
    sectionTag: '02 / CAREER',
    pixelTitle: 'Ten+ years, Four teams.',
    milestones: [
      {
        id: 'techgentsia',
        company: 'Techgentsia Software Technologies',
        period: '2020 – Present',
        role: 'UI, UX, Product Designer',
        description:
          'Lead end-to-end UI/UX and product design across web and mobile platforms—conducting qualitative user research, interviews, and usability testing, governing scalable design systems that cut frontend dev time by 25%, and integrating AI coding agents and vibe-coding workflows into WCAG-aligned production handoff.',
        highlights: [
          '500K+ European payment platform',
          '25% faster frontend delivery',
          'AI-assisted & vibe-coding workflows'
        ]
      },
      {
        id: 'sasp',
        company: 'SASP',
        period: '2019 – 2020',
        role: 'Web Designer',
        description:
          'Designed and delivered responsive, brand-aligned websites from wireframes, high-fidelity mockups, and interactive prototypes through performance optimization, cross-browser QA, and live CMS administration.',
        highlights: [
          'Responsive websites & prototypes',
          'Page speed & multi-device optimization',
          'CMS administration & client approvals'
        ]
      },
      {
        id: 'opesmount',
        company: 'Opesmount Technologies',
        period: '2016 – 2019',
        role: 'UI / UX Designer',
        description:
          'Managed and executed UI/UX deliverables across concurrent digital projects, developed multi-brand design systems, component libraries, and style guides, and partnered with engineers to balance technical feasibility with business goals.',
        highlights: [
          'Multi-brand design systems & style guides',
          'Component libraries across products',
          'Stakeholder & client UX alignment'
        ]
      },
      {
        id: 'rendeztech',
        company: 'Rendeztech',
        period: '2012 – 2015',
        role: 'Junior Webdesigner',
        description:
          'Designed structured, aesthetic web page layouts aligned with brand guidelines and briefs, optimized interface graphics for Search Engine Optimization (SEO), and ran cross-browser compatibility and responsive viewport validation.',
        highlights: [
          'Structured brand-aligned layouts',
          'SEO-conscious web graphics',
          'Cross-browser & responsive QA'
        ]
      }
    ] as CareerMilestone[]
  },
  capabilities: {
    sectionTag: '03 / CAPABILITIES',
    groups: [
      {
        category: 'AI-Assisted Design & Dev',
        details:
          'AI-assisted UI/UX, website development, vibe coding, AI design-to-code, prompt-based UI generation, rapid prototyping, AI visual/image/video workflows'
      },
      {
        category: 'Product & UX Design',
        details:
          'User research, interviews, usability testing, personas, journey mapping, user flows, wireframing, information architecture, UX strategy, WCAG accessibility'
      },
      {
        category: 'Design Systems & Visual',
        details:
          'Design systems, component libraries, design tokens, style guides, design docs, responsive & mobile-first UI, branding, marketing & presentation design'
      },
      {
        category: 'Web & Digital',
        details:
          'HTML5, CSS3, JavaScript, responsive web design, SEO-aware design, cross-browser compatibility, performance optimization, inspect-ready handoff'
      }
    ] as CapabilityGroup[],
    toolColumns: [
      {
        title: 'DESIGN',
        items: ['Figma', 'Sketch', 'InVision', 'Adobe Photoshop', 'Adobe Illustrator', 'Adobe InDesign']
      },
      {
        title: 'WEB & SYSTEMS',
        items: ['HTML5', 'CSS3', 'JavaScript', 'Design Tokens', 'Component Libraries', 'WCAG Accessibility']
      },
      {
        title: 'PRIMARY AI TOOLS',
        items: ['Antigravity', 'Claude', 'Cursor', 'ChatGPT', 'Google Flow', 'Google Stitch']
      },
      {
        title: 'AI ECOSYSTEM',
        items: ['Figma Make & v0', 'Lovable & Framer', 'Relume & Uizard', 'Adobe Firefly', 'Midjourney & Recraft', 'Anima']
      }
    ] as ToolCategory[]
  },
  metrics: [
    {
      value: '500K+',
      label: 'users across Europe on online payment platform'
    },
    {
      value: '40%',
      label: 'reduction in customer drop-offs on hospitality ordering flow'
    },
    {
      value: '25%',
      label: 'reduction in frontend development time via design systems'
    }
  ] as MetricItem[],
  identity: {
    sectionTag: 'ABOUT ME · ALAPPUZHA, INDIA',
    headlineStart: 'From a blank screen in 2012',
    headlineAccent: 'to AI-assisted product craft.',
    frames: [
      {
        id: 'portrait-front',
        image: '/images/designer-portrait-legacy.png',
        alt: 'Midhun M. portrait in black outerwear with halftone monochrome finish',
        tag: '01 · MIDHUN M.',
        caption: 'Senior UI/UX & Product Designer',
        tint: 'halftone',
        focus: 'center 16%'
      },
      {
        id: 'paper-wireframes',
        image: 'https://images.unsplash.com/photo-1581291518857-4e27b48ff24e?auto=format&fit=crop&w=720&q=82',
        alt: 'Hand-drawn UX flows and wireframes sketched on paper before Figma',
        tag: '02 · USER FLOWS',
        caption: 'Research & wireframes before UI',
        tint: 'warm',
        focus: 'center center'
      },
      {
        id: 'studio-monolith',
        image: '/images/designer-portrait-solid-dark.png',
        alt: 'Midhun M. seated in a studio portrait',
        tag: '03 · PERSPECTIVE',
        caption: '10+ years · 4 product teams',
        tint: 'mono',
        focus: 'center 14%'
      },
      {
        id: 'build-in-code',
        image: 'https://images.unsplash.com/photo-1555066931-4365d14bab8c?auto=format&fit=crop&w=720&q=82',
        alt: 'Frontend codebase and AI vibe-coding workflow on screen',
        tag: '04 · VIBE CODING',
        caption: 'Design-to-code & AI agents',
        tint: 'editorial',
        focus: 'center center'
      }
    ] as IdentityGalleryFrame[],
    leadColumn:
      "I started as a junior web designer at Rendeztech back in 2012. Four teams and over a decade later, my favorite part of the job is still turning complicated journeys into clear, accessible products.",
    detailColumnPrimary:
      "I'm Midhun — based in Alappuzha, Kerala. Across ten-plus years at Rendeztech, Opesmount Technologies, SASP, and Techgentsia Software Technologies, I've designed European payment flows for 500K+ users, cut hospitality ordering drop-offs by 40%, and built design systems that accelerated frontend delivery by 25%.",
    detailColumnSecondary:
      "Today I bridge end-to-end UX research and WCAG-aligned interface systems with AI-assisted workflows and vibe coding — partnering closely with frontend engineers, clients, and executive leadership using Figma, Antigravity, Claude, and Cursor.",
    storyCtaLabel: 'Read full résumé & timeline (2012–Present)',
    highlights: [
      {
        id: 'fintech-commendation',
        icon: 'award',
        title: '500K+ European Users',
        subtitle: 'Formal client commendation'
      },
      {
        id: 'hospitality-ceo',
        icon: 'compass',
        title: '40% Drop-Off Cut',
        subtitle: 'CEO recognition · Hospitality UX'
      },
      {
        id: 'systems-velocity',
        icon: 'layers',
        title: '25% Faster Dev Time',
        subtitle: 'Scalable design systems'
      },
      {
        id: 'ai-prototyping',
        icon: 'terminal',
        title: 'AI & Vibe Coding',
        subtitle: 'Antigravity, Claude & Cursor'
      }
    ] as IdentityHighlight[]
  },
  legacy: {
    sectionTag: '02 — LEGACY',
    headlinePart1: 'We leave more than deliverables —',
    headlinePart2: 'we leave the ability to improve',
    statementLead: "Improvement shouldn't stop the moment an outside partner walks away.",
    statementDetail: 'The decision criteria, components, research findings, AI workflows and validation methods created during the project stay with your organisation in a form it can reuse.',
    marqueeRow1: [
      'How KPIs map to UX',
      'AI Skills, prompts and workflows',
      'Operating guidelines',
      'Production design tokens',
      'System architecture',
      'Rapid full-stack prototypes'
    ],
    marqueeRow2: [
      'Research & validation templates',
      'UI components',
      'Design system',
      'Design principles',
      'A record of problems, hypotheses and decisions',
      'A roadmap for what comes next'
    ]
  },
  about: {
    sectionTag: '04 / ABOUT',
    lead: 'Multidisciplinary Senior UI/UX & Product Designer with 10+ years of experience delivering digital products across fintech, SaaS, and hospitality.',
    paragraph:
      "Across the end-to-end product lifecycle—user research, interviews, usability testing, journey mapping, wireframing, and high-fidelity UI systems—my focus stays grounded in real user behavior and WCAG-aligned accessibility. Today I combine design thinking with hands-on AI-assisted website development, vibe coding, and design-to-code workflows alongside frontend engineers and executive leadership."
  },
  credentials: {
    achievements: [
      {
        id: 'eu-payment',
        metric: '500K+ Users',
        title: 'European Payment Platform',
        detail: 'Designed an online payment platform used across Europe, conceptualizing UI/UX architecture from the initial wireframe stage.'
      },
      {
        id: 'hospitality-ux',
        metric: '40% Drop-off Cut',
        title: 'Hospitality UX Optimization',
        detail: "Reduced customer drop-offs through UX improvements and ordering flow redesign for a hotel's online menu platform."
      },
      {
        id: 'design-system',
        metric: '25% Faster Dev',
        title: 'Design System Development',
        detail: 'Built and scaled a reusable design system and component library, cutting frontend development time by 25%.'
      },
      {
        id: 'eu-commendation',
        metric: 'Client Award',
        title: 'European Client Commendation',
        detail: 'Received formal recognition from a European client for wireframe-to-UI architecture on an online payment application.'
      },
      {
        id: 'ceo-recognition',
        metric: 'CEO Award',
        title: 'CEO Recognition (Hospitality)',
        detail: 'Received special recognition and notable rewards from the hotel CEO for developing an innovative online menu platform.'
      },
      {
        id: 'duolingo-english',
        metric: '110 Score',
        title: 'Duolingo English Proficiency',
        detail: 'Achieved a Duolingo English proficiency test score of 110 (Upper Intermediate B2).'
      }
    ] as AchievementItem[],
    education: [
      {
        id: 'bcom',
        degree: 'Bachelor of Commerce (B.Com)',
        institution: 'M.G University',
        year: '2016'
      },
      {
        id: 'diploma-web',
        degree: 'Diploma in Web Designing',
        institution: 'G-Tech',
        year: '2013'
      },
      {
        id: 'hse',
        degree: 'Higher Secondary Education',
        institution: 'Technical Higher Secondary School, Cherthala',
        year: '2012'
      }
    ] as EducationItem[],
    certifications: [
      {
        id: 'google-ux',
        title: 'Foundations of UX Design by Google',
        issuer: 'Google UX Design Professional Certificate',
        status: 'Completed'
      },
      {
        id: 'meta-uxui',
        title: 'Principles of UX/UI Design',
        issuer: 'Meta',
        status: 'In Progress'
      },
      {
        id: 'product-leaders',
        title: 'Developing Innovative Ideas for Product Leaders',
        issuer: 'Product Leadership',
        status: 'In Progress'
      }
    ] as CertificationItem[],
    languages: [
      { name: 'English', proficiency: 'Upper Intermediate (B2)' },
      { name: 'Hindi', proficiency: 'Intermediate (B1)' },
      { name: 'Tamil', proficiency: 'Beginner (A1)' }
    ] as LanguageItem[]
  }
};

export const WORKS_CONTENT = {
  hero: {
    overline: 'PRODUCT DESIGN / DIGITAL EXPERIENCES / AI-ASSISTED DEVELOPMENT',
    headlineStart: 'Selected work — from',
    headlineMiddle: 'payment flows to the',
    headlineAccent: 'systems behind them.',
    lead: 'Products with real stakes, complex journeys, and teams who needed design to be dependable. Each piece below starts with a problem worth solving.'
  },
  featuredProject: {
    id: 'payment-platform',
    slug: 'payment-platform',
    number: '01 / SAAS PLATFORM',
    actionLabel: 'FULL CASE STUDY →',
    pixelWord: 'Payment',
    title: 'Payment platform',
    summary: 'Making everyday payments feel calm and legible for a large, varied audience.',
    tags: ['Product UX', 'UI & UX Design', 'Case study in progress'],
    theme: 'dark' as const,
    inProgress: true,
    featured: true,
    caseStudy: {
      title: 'European Online Payment Platform',
      subtitle: 'Designing high-volume transaction interfaces with clarity and trust for 500K+ European users.',
      role: 'Lead UI/UX Designer',
      timeline: '2021 – 2023',
      overview: 'Conceptualized the UI/UX architecture from initial wireframes to high-fidelity production for an online financial platform deployed across multiple European markets.',
      challenge: 'Users faced significant cognitive overload when verifying complex cross-border payment details, leading to abandoned transactions and support escalations.',
      researchAndInsights: [
        'User testing revealed that 43% of drop-offs happened during invoice itemization checks.',
        'Clear confirmation steps increased user completion confidence by over 30%.'
      ],
      keyDecisions: [
        {
          title: 'Progressive Disclosure of Fees',
          detail: 'Separated base amounts, exchange rates, and banking fees into predictable visual tiers.'
        },
        {
          title: 'High-Contrast Verification State',
          detail: 'Introduced an unmistakable pre-authorization modal with explicit tactile confirmation.'
        }
      ],
      solution: 'A calm, legible transaction flow featuring transparent breakdown cards, instant currency conversion feedback, and accessibility-first contrast compliance.',
      metrics: [
        { label: 'Active Users', value: '500K+' },
        { label: 'Client Recognition', value: 'Formal Commendation' }
      ],
      takeaways: 'When dealing with people’s money, visual restraint and unambiguous validation states matter far more than decorative flourishes.'
    }
  } as Project,
  projects: [
    {
      id: 'product-design-system',
      slug: 'product-design-system',
      number: '02 / DESIGN SYSTEMS',
      actionLabel: 'DESIGN SYSTEM →',
      pixelWord: 'Product',
      title: 'Product design system',
      summary: 'A shared component universe built so 10+ teams don’t reinvent the wheel.',
      tags: ['Design systems', 'UI/UX Designer', 'Case study in progress'],
      theme: 'dark' as const,
      inProgress: true,
      caseStudy: {
        title: 'Multi-Brand Enterprise Design System',
        subtitle: 'Scaling reusable UI primitives, tokens, and governance across 10+ engineering teams.',
        role: 'Design System Lead',
        timeline: '2022 – Present',
        overview: 'Engineered a unified design token architecture in Tokens Studio and Figma Variables, mapped directly to Vue and React component implementations.',
        challenge: 'Inconsistent design patterns across distributed teams caused duplicated engineering efforts, broken accessibility standards, and slow product releases.',
        keyDecisions: [
          {
            title: 'Three-Layer Token Hierarchy',
            detail: 'Separated primitive values (palette) from semantic tokens (intent) and component tokens (button-bg).'
          },
          {
            title: 'Automated Token Sync',
            detail: 'Connected Figma variables with GitHub PR pipelines via JSON token exports.'
          }
        ],
        solution: 'Over 80 rigorously documented UI components with WCAG AA compliance, dark/light theme support, and interactive Storybook demos.',
        metrics: [
          { label: 'Frontend Time Saved', value: '25%' },
          { label: 'Teams Supported', value: '10+' }
        ]
      }
    },
    {
      id: 'hospitality-booking-flow',
      slug: 'hospitality-booking-flow',
      number: '03 / PRODUCT UX',
      actionLabel: 'PRODUCT UX / REDESIGN →',
      pixelWord: 'Hospitality',
      title: 'Hospitality booking flow',
      summary: 'Untangling a multi-step booking journey so fewer guests give up halfway.',
      tags: ['Product UX', 'Case study in progress'],
      theme: 'terracotta' as const,
      inProgress: true,
      caseStudy: {
        title: 'Hospitality Booking & Menu Platform UX',
        subtitle: 'Eliminating friction points in hotel ordering and reservation journeys.',
        role: 'Senior UX Designer',
        timeline: '2021',
        overview: 'Redesigned the guest ordering and room-service flow for a premier hotel chain, simplifying item customisation and checkout.',
        challenge: 'Guests found the existing ordering portal confusing on mobile devices, resulting in high abandonment and frustrated front-desk inquiries.',
        keyDecisions: [
          {
            title: 'One-Thumb Mobile Architecture',
            detail: 'Anchored cart progress and payment actions to the bottom safe-area of the screen.'
          },
          {
            title: 'Instant Dietary Filtering',
            detail: 'Introduced tactile, one-tap filters for allergies, vegan, and halal preferences.'
          }
        ],
        solution: 'A frictionless mobile-first ordering experience with visual receipt confirmations and live preparation trackers.',
        metrics: [
          { label: 'Drop-off Reduction', value: '40%' },
          { label: 'Executive Award', value: 'CEO Recognition' }
        ]
      }
    },
    {
      id: 'this-portfolio',
      slug: 'this-portfolio',
      number: '04 / FRONTEND EXPERIMENT',
      actionLabel: 'CASE STUDY →',
      pixelWord: 'This',
      title: 'This portfolio',
      summary: 'Designed in Figma, tokenized in Tokens Studio, built with AI-assisted development.',
      tags: ['Frontend experiment', 'Vue or Next.js'],
      theme: 'stone' as const,
      inProgress: false,
      caseStudy: {
        title: 'Two-Mode Editorial Portfolio',
        subtitle: 'Crafting a dual-experience digital identity connecting Personal narrative and Works evidence.',
        role: 'Design Technologist & Lead Developer',
        timeline: '2024',
        overview: 'Engineered an editorial portfolio combining strict typographic hierarchy, warm paper aesthetics, retro pixel display accents, and instant client-side mode transitions.',
        challenge: 'Most portfolios force a compromise between recruiter-friendly biography and design-driven case study storytelling.',
        keyDecisions: [
          {
            title: 'Floating Segmented Switcher',
            detail: 'A persistent, accessible bottom capsule toggling Personal and Works states with synced URL query params.'
          },
          {
            title: 'Warm Editorial Design Tokens',
            detail: 'Curated paper canvas, ink typography, laterite accents, and retro bitmap headlines.'
          }
        ],
        solution: 'A Vue 3 + TypeScript architecture with zero layout shift, smooth physics, and complete accessibility.',
        metrics: [
          { label: 'Lighthouse Score', value: '100' },
          { label: 'Page Load', value: '<0.5s' }
        ]
      }
    },
    {
      id: 'marketing-website',
      slug: 'marketing-website',
      number: '05 / B2B SAAS',
      actionLabel: 'CASE STUDY →',
      pixelWord: 'Marketing',
      title: 'Marketing website',
      summary: 'Editorial-grade layout and responsive systems for a growing product agency.',
      tags: ['Web design', 'Case study in progress'],
      theme: 'dark' as const,
      inProgress: true,
      caseStudy: {
        title: 'B2B Product Agency Digital Experience',
        subtitle: 'Art-directing an authoritative web presence for an enterprise software studio.',
        role: 'Lead UI/UX Designer',
        timeline: '2022',
        overview: 'Developed the creative direction, typographic guidelines, and responsive layouts for a multi-page agency platform.',
        challenge: 'Communicating complex engineering capabilities without drowning visitors in technical jargon.',
        keyDecisions: [
          {
            title: 'Editorial Case Study Cards',
            detail: 'Used generous white space and bold pull quotes to showcase client outcomes.'
          }
        ],
        solution: 'A high-converting web platform with engaging interactive benchmarks and seamless contact funnels.',
        metrics: [
          { label: 'Inbound Inquiries', value: '+35%' }
        ]
      }
    },
    {
      id: 'crypto-wallet-vault',
      slug: 'crypto-wallet-vault',
      number: '06 / WEB3 & FINTECH',
      actionLabel: 'CASE STUDY →',
      pixelWord: 'Vault',
      title: 'Crypto custody & biometric vault',
      summary: 'Non-custodial digital asset manager with MPC security and calm biometric approval flows.',
      tags: ['Mobile App', 'Fintech', 'Biometrics'],
      theme: 'terracotta' as const,
      inProgress: false,
      caseStudy: {
        title: 'Institutional Crypto Asset Custody Platform',
        subtitle: 'Designing high-security key management workflows with human error prevention.',
        role: 'Senior Product Designer',
        timeline: '2023',
        overview: 'Architected the mobile interface for multi-party computation (MPC) transaction signing and seedless recovery.',
        challenge: 'Bridging the technical complexity of cryptographic key shares with reassuring, intuitive mobile interactions.',
        keyDecisions: [
          {
            title: 'Dual-Factor Hardware Confirmation',
            detail: 'Clear sequential steps verifying transfer addresses against whitelisted registries.'
          },
          {
            title: 'Tactile Biometric Gate',
            detail: 'Haptic feedback loops preventing unintended high-value transfers.'
          }
        ],
        solution: 'A calm, institutional-grade wallet trusted by over 50,000 decentralized finance operators.',
        metrics: [
          { label: 'Assets Secured', value: '$120M+' },
          { label: 'Transfer Error Rate', value: '0%' }
        ]
      }
    },
    {
      id: 'clinical-telemetry-dashboard',
      slug: 'clinical-telemetry-dashboard',
      number: '07 / HEALTHCARE SAAS',
      actionLabel: 'CASE STUDY →',
      pixelWord: 'Health',
      title: 'Clinical telemetry & ICU monitor',
      summary: 'Real-time vital telemetry interface with high-urgency alarm hierarchy for ICU wards.',
      tags: ['Healthcare UX', 'Data visualization', 'SaaS'],
      theme: 'stone' as const,
      inProgress: false,
      caseStudy: {
        title: 'Critical Care ICU Telemetry Monitoring System',
        subtitle: 'Reducing alarm fatigue for hospital nursing teams through clear sensory triage.',
        role: 'Principal UX Consultant',
        timeline: '2022',
        overview: 'Synthesized telemetry feeds from multi-parameter patient bedside monitors into an actionable central dashboard.',
        challenge: 'Alarm fatigue caused clinicians to overlook critical cardiac notifications amidst hundreds of daily false alerts.',
        keyDecisions: [
          {
            title: 'Three-Tier Audio-Visual Escalation',
            detail: 'Categorized telemetry into Informational, Advisory, and Code-Blue warning thresholds.'
          },
          {
            title: 'Glanceable 10-Bed Matrix',
            detail: 'High-contrast typography readable from across a 20-foot nursing station.'
          }
        ],
        solution: 'Deployed across 4 regional medical centers, lowering non-critical alarm noise by 45%.',
        metrics: [
          { label: 'Alarm Noise Reduced', value: '45%' },
          { label: 'Nurse Response Time', value: '3.2s faster' }
        ]
      }
    },
    {
      id: 'ai-workflow-canvas',
      slug: 'ai-workflow-canvas',
      number: '08 / AI PLATFORM',
      actionLabel: 'CASE STUDY →',
      pixelWord: 'Canvas',
      title: 'AI prompt & workflow canvas',
      summary: 'Node-based workspace for engineers to chain LLM models, test evaluations, and deploy prompts.',
      tags: ['AI Tools', 'Node UI', 'Frontend Dev'],
      theme: 'dark' as const,
      inProgress: true,
      caseStudy: {
        title: 'Generative AI Pipeline Studio',
        subtitle: 'Visual node graph orchestration for prompt engineering and synthetic data generation.',
        role: 'Lead Product Designer & Prototyper',
        timeline: '2024',
        overview: 'Conceived the canvas interactions, custom connection nodes, and run-trace debugger for AI engineers.',
        challenge: 'Developers struggled to visualize complex multi-agent execution branches with nested tools.',
        keyDecisions: [
          {
            title: 'Spatial Canvas Navigation',
            detail: 'Infinite minimap zoom with progressive disclosure of token latency and cost metrics.'
          },
          {
            title: 'Live Output Sandbox',
            detail: 'Split-view live execution pane streaming token generations in real time.'
          }
        ],
        solution: 'A fluid, keyboard-driven canvas praised by developer communities for its speed.',
        metrics: [
          { label: 'Daily Active Pipelines', value: '15K+' },
          { label: 'Workflow Build Time', value: '60% faster' }
        ]
      }
    },
    {
      id: 'tokens-studio-cli',
      slug: 'tokens-studio-cli',
      number: '09 / DEVELOPER TOOLS',
      actionLabel: 'CASE STUDY →',
      pixelWord: 'Tokens',
      title: 'Enterprise design tokens engine',
      summary: 'Automating multi-brand token transformation from Figma variables to Vue, React, and SCSS.',
      tags: ['Design Systems', 'CLI', 'Open Source'],
      theme: 'stone' as const,
      inProgress: false,
      caseStudy: {
        title: 'Design Token Build Pipeline & CLI',
        subtitle: 'Zero-maintenance synchronization between Figma design variables and production codebases.',
        role: 'Design Technologist',
        timeline: '2023',
        overview: 'Authored an open-source toolchain that validates W3C token formats and exports them directly into typed stylesheets.',
        challenge: 'Manual developer handoffs led to token drift and outdated color constants across iOS, Android, and Web.',
        keyDecisions: [
          {
            title: 'Automated GitHub Action PRs',
            detail: 'Pushes from Figma Variables trigger automated pull requests with visual diff reports.'
          },
          {
            title: 'Type-Safe Theme Interfaces',
            detail: 'Generates TypeScript declaration files guaranteeing compile-time theme correctness.'
          }
        ],
        solution: 'Adopted across 5 enterprise product suites, eliminating manual theme synchronization entirely.',
        metrics: [
          { label: 'Weekly Token Builds', value: '250+' },
          { label: 'Token Drift Bugs', value: '0' }
        ]
      }
    }
  ] as Project[]
};

export const FOOTER_CONTENT = {
  overline: 'CONTACT',
  personal: {
    headline: "Let's work on something considered.",
    subtext: 'Open to product design roles, collaborations, and freelance projects.'
  },
  works: {
    headline: 'Have a thoughtful problem to solve?',
    subtext: 'Open to product design roles, collaborations, and freelance projects.'
  },
  email: 'mnairmidhun@gmail.com',
  phone: '+91 8921089470',
  location: 'Alappuzha, Kerala, India',
  socials: [
    { label: 'LinkedIn', href: 'https://linkedin.com/in/mnairmidhun' },
    { label: 'Behance', href: 'https://www.behance.net' },
    { label: 'Dribbble', href: 'https://dribbble.com' }
  ],
  copyright: '© 2026 Midhun M.',
  roleLabel: 'Senior UI/UX & Product Designer'
};

