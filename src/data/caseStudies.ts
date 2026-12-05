import type { DetailedCaseStudy } from '@/types/portfolio';

/**
 * Dynamic, single-source-of-truth case study catalog keyed by project slug.
 * Editing or adding chapters, journey stages, comparisons, or facts here
 * updates the sticky chapter index, cover showcase, and narrative blocks live.
 *
 * HOW TO ADD WIREFRAMES, APP SCREENS & FIGMA EXPORTS:
 * 1. Drop PNG/JPG/WebP assets into: public/images/case-studies/<slug>/
 * 2. Top Cover Image (optional): inside `cover`, add:
 *      heroImage: '/images/case-studies/<slug>/cover.png',
 *      heroAlt: 'Description of final screens'
 * 3. Inside any chapter (`chapters[n]`), add `media`:
 *      media: {
 *        layout: 'two-up', // 'full' | 'two-up' | 'three-up'
 *        items: [
 *          { src: '/images/case-studies/<slug>/wireframe.png', alt: '...', caption: 'Early wireframe', tag: 'Wireframe', aspect: '16/10' },
 *          { src: '/images/case-studies/<slug>/final-ui.png', alt: '...', caption: 'Final screen', tag: 'Final UI', aspect: '16/10' }
 *        ]
 *      }
 */
export const CASE_STUDIES_BY_SLUG: Record<string, DetailedCaseStudy> = {
  'payment-platform': {
    slug: 'payment-platform',
    facts: {
      role: 'UI, UX, Product Designer (Discovery to Handoff)',
      methods: 'Wireframing, User Flows, Usability Testing, WCAG Audits',
      platform: 'Responsive Web & Mobile Checkout',
      timeline: '2021 – 2023'
    },
    cover: {
      caption: 'Three-state transaction clarity: currency breakdown, transparent fee ledger, and high-contrast authorization.',
      leftPanel: {
        badge: 'STEP 01 · BREAKDOWN',
        title: 'Invoice Itemization',
        subtitle: 'Cross-Border Transfer · EUR',
        highlight: '€2,480.00',
        items: [
          { label: 'Principal', value: '€2,450.00' },
          { label: 'Network Fee', value: '€18.00' },
          { label: 'FX Margin (0.48%)', value: '€12.00', accent: true }
        ]
      },
      centerPanel: {
        badge: 'STEP 02 · REVIEW',
        title: 'Confirm Payment',
        subtitle: 'SEPA Instant Settlement',
        highlight: 'Total €2,480.00',
        items: [
          { label: 'Recipient', value: 'Nordic Cloud GmbH' },
          { label: 'Arrival Estimate', value: '< 15 Seconds' },
          { label: 'Verification', value: 'Ready to Authorize', accent: true }
        ]
      },
      rightPanel: {
        badge: 'STEP 03 · RECEIPT',
        title: 'Transfer Settled',
        subtitle: 'Audit ID #EU-89412',
        highlight: 'Confirmed',
        items: [
          { label: 'Timestamp', value: '14:22 CET' },
          { label: 'Compliance Check', value: 'Passed' },
          { label: 'Download Ledger', value: 'PDF / CSV →', accent: true }
        ]
      }
    },
    outcomes: [
      { value: '500K+', label: 'Active Users Across Europe', context: 'Scaled across multi-currency European payment corridors' },
      { value: '43% → 12%', label: 'Itemization Step Drop-Off', context: 'Progressive fee disclosure eliminated surprise totals' },
      { value: 'Commended', label: 'European Client Recognition', context: 'Formal commendation for wireframe-to-UI craft' }
    ],
    chapters: [
      {
        id: 'problem',
        navLabel: 'The Problem',
        eyebrow: '01 / CONTEXT & CHALLENGE',
        title: 'High-stakes money movement felt opaque at the exact moment trust mattered most.',
        paragraphs: [
          'Across European consumer and B2B corridors, users were abandoning cross-border payment flows right before final authorization. Support logs showed users repeatedly toggling between invoice tabs and bank calculators to verify what they were actually paying.',
          'Legacy screens compressed principal amounts, exchange spreads, and processor charges into a single dense summary line. When a total jumped by a few euros at checkout, confidence collapsed immediately.'
        ],
        turnCallout: 'People were not abandoning because the payment was slow—they walked away because they could not verify why the final number changed.'
      },
      {
        id: 'research',
        navLabel: 'The Research',
        eyebrow: '02 / USER TESTING & DISCOVERY',
        title: '43% of abandonment clustered around invoice itemization before card or SEPA entry.',
        paragraphs: [
          'Starting from raw wireframes and behavioral flow audits, we traced task completion across first-time senders and recurring European business operators.',
          'Observing sessions surfaced two distinct anxieties: uncertainty around hidden FX markups, and fear of irreversible errors once the primary button was tapped.'
        ],
        insights: [
          'Users stalled an average of 38 seconds on the summary accordion checking whether platform fees were included in the recipient payout.',
          'Secondary authentication modals lacked clear visual hierarchy between recipient IBAN verification and generic marketing copy.',
          'Desktop operators frequently relied on keyboard navigation and zoomed viewports, exposing low-contrast microcopy.'
        ]
      },
      {
        id: 'journey',
        navLabel: 'Customer Journey',
        eyebrow: '03 / EMOTIONAL & FRICTION MAP',
        title: 'Mapping anxiety across six stages of cross-border settlement.',
        paragraphs: [
          'We chartered every cognitive shift from entering an amount to downloading the compliance receipt. Interface ambiguity caused the sharp confidence dip in stages 03 and 04.'
        ],
        journey: {
          subtitle: 'Qualitative synthesis from moderated usability sessions across European payment corridors.',
          stages: [
            {
              step: '01',
              stage: 'Amount',
              mood: 'Purposeful',
              sentiment: 0.45,
              frictionType: 'clarity',
              goal: 'Enter recipient currency and transfer amount quickly.',
              friction: 'Unclear whether fees deduct from sender total or recipient payout.',
              action: 'Types amount and checks live conversion preview.',
              touchpoint: 'Amount & Currency Selector',
              opportunity: 'Show net recipient payout alongside live locked rate.'
            },
            {
              step: '02',
              stage: 'Beneficiary',
              mood: 'Cautious',
              sentiment: 0.2,
              frictionType: 'clarity',
              goal: 'Confirm IBAN and routing details without typos.',
              friction: 'Long ungrouped IBAN strings were painful to visually proofread.',
              action: 'Pastes IBAN and cross-checks characters four at a time.',
              touchpoint: 'Recipient Validation Form',
              opportunity: 'Auto-group IBAN blocks and surface instant bank badge confirmation.'
            },
            {
              step: '03',
              stage: 'Fee Review',
              mood: 'Suspicious',
              sentiment: -0.65,
              frictionType: 'decision',
              goal: 'Verify exchange rate and processing charges before committing.',
              friction: 'Collapsed tooltip hid FX spread until final summary.',
              action: 'Pauses flow to calculate spread in another browser tab.',
              touchpoint: 'Itemized Ledger Drawer',
              opportunity: 'Elevate flat base amount, fee, and locked rate into top-level visual tiers.'
            },
            {
              step: '04',
              stage: 'Authorize',
              mood: 'Anxious',
              sentiment: -0.4,
              frictionType: 'reliability',
              goal: 'Trigger bank authorization safely once details match.',
              friction: 'Low-contrast modal blended amount, recipient, and fine print together.',
              action: 'Re-reads beneficiary name twice before clicking Confirm.',
              touchpoint: 'Pre-Authorization Gate',
              opportunity: 'Isolate amount, IBAN last-4, and irreversible action in high-contrast card.'
            },
            {
              step: '05',
              stage: 'Settlement',
              mood: 'Relieved',
              sentiment: 0.55,
              frictionType: 'reliability',
              goal: 'Receive immediate proof that funds entered clearing rails.',
              friction: 'Blank spinner left users wondering whether to refresh.',
              action: 'Waits without closing browser tab.',
              touchpoint: 'Live Rail Tracker',
              opportunity: 'Display deterministic clearing milestones (Validated → Routed → Sent).'
            },
            {
              step: '06',
              stage: 'Receipt',
              mood: 'Confident',
              sentiment: 0.88,
              frictionType: 'clarity',
              goal: 'Export clean compliance receipt for accounting.',
              friction: 'Email confirmation arrived minutes later without audit IDs.',
              action: 'Saves confirmation snapshot immediately.',
              touchpoint: 'Post-Pay Ledger',
              opportunity: 'Offer one-click PDF/CSV receipt and shareable payment tracking link.'
            }
          ]
        }
      },
      {
        id: 'opportunity',
        navLabel: 'Before vs After',
        eyebrow: '04 / ARCHITECTURAL SHIFT',
        title: 'Replacing dense fine print with scannable financial tiers.',
        paragraphs: [
          'Instead of hiding fee logic to keep the first screen "short", we restructured information hierarchy so every euro was accountable before authorization.'
        ],
        comparison: [
          {
            badge: 'LEGACY FLOW',
            title: 'Compressed Totals & Hidden Tooltip',
            tone: 'muted',
            points: [
              'Single combined total with small hover-only fee breakdown',
              '22-character unspaced IBAN strings hard to proofread',
              'Generic confirmation dialog lacking recipient highlight',
              'Spinner state with zero settlement visibility'
            ]
          },
          {
            badge: 'REDESIGNED ARCHITECTURE',
            title: 'Progressive Disclosure & Tactile Gate',
            tone: 'accent',
            points: [
              'Three-tier visual ledger: Principal, Network Fee, Locked FX Rate',
              'Chunked 4-digit IBAN formatting with instant bank verification',
              'WCAG AA high-contrast pre-authorization card with explicit summary',
              'Deterministic settlement confirmation with instant PDF/CSV export'
            ]
          }
        ]
      },
      {
        id: 'decisions',
        navLabel: 'Design Decisions',
        eyebrow: '05 / KEY SYSTEM DECISIONS',
        title: 'Visual restraint as a financial trust mechanism.',
        paragraphs: [
          'Working from initial wireframes through production specs with European stakeholders, three architectural choices carried the measurable lift.'
        ],
        decisions: [
          {
            num: '01',
            title: 'Locked-Rate Fee Breakdown Card',
            detail: 'Separated base amount, transfer fee, and exchange margin into fixed typographic columns right above the primary CTA—removing the cognitive surprise causing 43% drop-off.',
            impact: 'Cut fee-related pre-submission exits cleanly in usability retests.'
          },
          {
            num: '02',
            title: 'Unmistakable Pre-Authorization State',
            detail: 'Engineered a dedicated confirmation barrier pairing tabular numerals, verified bank code, and clear irreversible-action labeling compliant with WCAG AA contrast targets.',
            impact: 'Increased completion confidence by over 30% during testing.'
          },
          {
            num: '03',
            title: 'Tokenized Multi-Market Typography',
            detail: 'Standardized tabular figures (`font-variant-numeric: tabular-nums`) and semantic error/warning tokens so multi-language European localization never broke column alignment.',
            impact: 'Unified engineering handoff across distributed frontend squads.'
          }
        ],
        deliverables: ['Wireframe Architecture', 'User Flows & Edge States', 'High-Fidelity Figma Specs', 'WCAG Contrast Tokens', 'Interactive Validation Prototype']
      }
    ],
    reflection: {
      quote: 'When dealing with people’s money, visual restraint and unambiguous validation states matter ten times more than decorative flourishes.',
      closingNote: 'Earned a formal commendation from the European client for leading the UI/UX architecture from first wireframes to production launch.'
    }
  },

  'product-design-system': {
    slug: 'product-design-system',
    facts: {
      role: 'UI, UX, Product Designer & System Governance',
      methods: 'Token Architecture, Component Audits, Inspect-Ready Specs',
      platform: 'Web & Mobile Multi-Brand Product Suite',
      timeline: '2020 – Present'
    },
    cover: {
      caption: 'Layered token hierarchy connecting Figma Variables, semantic surface states, and accessible production components.',
      leftPanel: {
        badge: 'LAYER 01 · PRIMITIVES',
        title: 'Foundational Scales',
        subtitle: 'Color · Type · Spacing',
        highlight: '8px Grid',
        items: [
          { label: 'Neutral Ink Scale', value: '12 Stops' },
          { label: 'Semantic Contrast', value: 'WCAG AA+' },
          { label: 'Type Ramp', value: '12px – 64px', accent: true }
        ]
      },
      centerPanel: {
        badge: 'LAYER 02 · SEMANTIC',
        title: 'Component Primitives',
        subtitle: 'Shared UI Library',
        highlight: '25% Faster Dev',
        items: [
          { label: 'Form & Table States', value: 'Focus / Error / Disabled' },
          { label: 'Responsive Breakpoints', value: '360 / 768 / 1280' },
          { label: 'Handoff Specs', value: 'Inspect-Ready', accent: true }
        ]
      },
      rightPanel: {
        badge: 'LAYER 03 · DOCS',
        title: 'Governance Guide',
        subtitle: 'Design-to-Code Sync',
        highlight: 'Zero Drift',
        items: [
          { label: 'Style Guidelines', value: 'Living Specs' },
          { label: 'Accessibility Audit', value: 'Keyboard + ARIA' },
          { label: 'Frontend Savings', value: '25% Cycle Cut', accent: true }
        ]
      }
    },
    outcomes: [
      { value: '25%', label: 'Frontend Development Time Saved', context: 'Standardized UI components reduced repetitive implementation work' },
      { value: 'Multi-Brand', label: 'Unified Component Governance', context: 'Shared pattern vocabulary across product & engineering teams' },
      { value: 'WCAG AA', label: 'Accessibility Built Into Tokens', context: 'Verified contrast and keyboard states across interactive primitives' }
    ],
    chapters: [
      {
        id: 'problem',
        navLabel: 'The Problem',
        eyebrow: '01 / FRAGMENTATION AUDIT',
        title: 'Every new feature rebuilt buttons, modals, and form validation from scratch.',
        paragraphs: [
          'Across multiple enterprise and SaaS initiatives, product teams solved the same interaction problems independently. Slight padding drifts, inconsistent error messaging, and ad-hoc hex colors meant frontend engineers spent sprint cycles reconciling visual discrepancies instead of shipping product logic.',
          'Designers kept duplicating local Figma frames without shared semantic tokens, turning handoff reviews into slow back-and-forth alignment threads.'
        ],
        turnCallout: 'A design system isn’t red tape for creativity—it’s how you stop negotiating 14 shades of grey on every pull request.'
      },
      {
        id: 'research',
        navLabel: 'Component Audit',
        eyebrow: '02 / INTERFACE INVENTORY',
        title: 'Auditing live production screens revealed 19 variations of the same data table.',
        paragraphs: [
          'Before creating new components, we cataloged live web and mobile surfaces alongside engineering leads to measure where inconsistency cost the most build time.',
          'Over 70% of UI QA defects traced back to missing state definitions—hover, keyboard focus-visible, loading skeletons, and long-string text wrapping.'
        ],
        insights: [
          'Developers frequently hardcoded pixel offsets because spacing variables had no semantic naming rules.',
          'Empty states and API error banners were designed ad-hoc, creating jarring UX transitions across modules.',
          'Lack of WCAG contrast pairing rules caused late-stage QA rejections on secondary action buttons.'
        ]
      },
      {
        id: 'journey',
        navLabel: 'Workflow Map',
        eyebrow: '03 / DESIGN-TO-CODE LIFECYCLE',
        title: 'Tracing friction from Figma canvas to production merge.',
        paragraphs: [
          'We mapped how a single UI change traveled between UX ideation, spec annotation, frontend implementation, and design QA.'
        ],
        journey: {
          subtitle: 'Cross-functional handoff synthesis across designers and frontend engineers.',
          stages: [
            {
              step: '01',
              stage: 'Spec Brief',
              mood: 'Aligned',
              sentiment: 0.5,
              frictionType: 'clarity',
              goal: 'Scope new UI requirement against existing patterns.',
              friction: 'No central directory showing what already exists in production.',
              action: 'Searches old Figma files manually.',
              touchpoint: 'Pattern Registry',
              opportunity: 'Maintain indexed Figma library mirrored to component names.'
            },
            {
              step: '02',
              stage: 'Edge States',
              mood: 'Uncertain',
              sentiment: -0.35,
              frictionType: 'decision',
              goal: 'Cover loading, error, empty, and overflow states upfront.',
              friction: 'Happy-path mocks skipped empty and validation behaviors.',
              action: 'Engineers guess edge behaviors during coding.',
              touchpoint: 'Component Matrix',
              opportunity: 'Mandate state variants inside every core Figma primitive.'
            },
            {
              step: '03',
              stage: 'Tokens',
              mood: 'Friction',
              sentiment: -0.5,
              frictionType: 'clarity',
              goal: 'Translate colors, spacing, and typography into CSS variables.',
              friction: 'Raw hex codes led to theme drift across modules.',
              action: 'Copies hex values manually per inspect panel.',
              touchpoint: 'Design Tokens Spec',
              opportunity: 'Name semantic tokens by intent (`surface`, `border`, `feedback`).'
            },
            {
              step: '04',
              stage: 'Build',
              mood: 'Focused',
              sentiment: 0.35,
              frictionType: 'reliability',
              goal: 'Assemble views rapidly from tested primitives.',
              friction: 'One-off custom CSS overrides slowed responsiveness.',
              action: 'Reuses composable props from shared component library.',
              touchpoint: 'HTML5 / CSS3 / JS UI Kit',
              opportunity: 'Standardize spacing & responsive layout slots.'
            },
            {
              step: '05',
              stage: 'Design QA',
              mood: 'Verified',
              sentiment: 0.85,
              frictionType: 'clarity',
              goal: 'Approve keyboard accessibility and visual fidelity swiftly.',
              friction: 'Endless screenshot redlines delayed releases.',
              action: 'Checks inspect-ready tokens & ARIA checklist.',
              touchpoint: 'Documentation & Handoff',
              opportunity: 'Bake WCAG contrast & focus rings straight into shared primitives.'
            }
          ]
        }
      },
      {
        id: 'decisions',
        navLabel: 'System Decisions',
        eyebrow: '04 / ARCHITECTURE & GOVERNANCE',
        title: 'Semantic naming, strict state coverage, and inspect-ready documentation.',
        paragraphs: [
          'The objective was practical velocity: components engineers could compose confidently without needing a synchronous meeting for every screen.'
        ],
        comparison: [
          {
            badge: 'BEFORE GOVERNANCE',
            title: 'Isolated Static Mockups',
            tone: 'muted',
            points: [
              'Hardcoded hex and pixel constants scattered per file',
              'Missing keyboard focus and error state coverage',
              'Repeated frontend reimplementation of identical widgets'
            ]
          },
          {
            badge: 'AFTER SYSTEMIZATION',
            title: 'Tokenized Component Ecosystem',
            tone: 'accent',
            points: [
              'Primitive → Semantic → Component token layering',
              'Documented anatomy, spacing specs, and WCAG guidelines',
              '25% reduction in frontend development turnaround'
            ]
          }
        ],
        decisions: [
          {
            num: '01',
            title: 'Semantic Color & Surface Pairing',
            detail: 'Replaced visual-only color names with role-based tokens so interactive surfaces and text pairings stay guaranteed at WCAG AA contrast.',
            impact: 'Eliminated late accessibility remediation tickets.'
          },
          {
            num: '02',
            title: 'Complete State Matrix Per Component',
            detail: 'Built every reusable primitive with default, hover, focus-visible, active, disabled, loading, and validation states documented inline.',
            impact: 'Cut frontend clarifying questions and shortened QA loops.'
          },
          {
            num: '03',
            title: 'Design Documentation & Handoff Specs',
            detail: 'Paired Figma libraries with responsive breakpoint rules, clear typography scales, and practical usage guidelines.',
            impact: 'Reduced overall frontend development time by 25%.'
          }
        ],
        deliverables: ['Design Tokens Taxonomy', 'Reusable Figma Component Library', 'Multi-Brand Style Guides', 'WCAG Accessibility Checklist', 'Developer Handoff Documentation']
      }
    ],
    reflection: {
      quote: 'A design system succeeds not by how many components sit in Figma, but by how fast an engineer can ship an accessible feature without asking for clarification.',
      closingNote: 'Validated across multiple concurrent SaaS & product builds with a 25% reduction in frontend development time.'
    }
  },

  'hospitality-booking-flow': {
    slug: 'hospitality-booking-flow',
    facts: {
      role: 'Senior UI/UX Designer (End-to-End Flow Redesign)',
      methods: 'Customer Journey Mapping, Ordering Flow Audit, Usability Testing',
      platform: 'Mobile-First Web Online Menu & Hospitality Ordering',
      timeline: 'Hospitality Product Initiative'
    },
    cover: {
      caption: 'Eliminating ordering drop-offs with mobile-first menu clarity, instant modifiers, and thumb-friendly checkout.',
      leftPanel: {
        badge: 'STAGE 01 · BROWSE',
        title: 'Digital Menu Discovery',
        subtitle: 'Dietary & Category Filters',
        highlight: '1-Tap Filter',
        items: [
          { label: 'Menu Scan Time', value: 'Instant Category Tabs' },
          { label: 'Allergen Clarity', value: 'Inline Dietary Badges' },
          { label: 'Visual Density', value: 'Scannable Cards', accent: true }
        ]
      },
      centerPanel: {
        badge: 'STAGE 02 · ORDER FLOW',
        title: 'Hospitality Menu UX',
        subtitle: 'Streamlined Guest Ordering',
        highlight: '40% Drop-off Cut',
        items: [
          { label: 'Customization', value: 'Progressive Step Sheet' },
          { label: 'Live Bag Dock', value: 'Sticky Thumb Action' },
          { label: 'Executive Impact', value: 'CEO Recognition', accent: true }
        ]
      },
      rightPanel: {
        badge: 'STAGE 03 · CHECKOUT',
        title: 'Zero-Friction Submit',
        subtitle: 'Instant Guest Confirmation',
        highlight: 'Confirmed',
        items: [
          { label: 'Guest Form Steps', value: 'Consolidated Single Screen' },
          { label: 'Mobile Responsiveness', value: 'WCAG Touch Targets' },
          { label: 'Business Outcome', value: '40% Fewer Abandonments', accent: true }
        ]
      }
    },
    outcomes: [
      { value: '40%', label: 'Reduction in Customer Drop-Offs', context: 'Ordering flow redesign recovered abandoned mobile sessions' },
      { value: 'CEO Award', label: 'Hotel CEO Special Recognition', context: 'Recognized and rewarded for innovative online menu platform' },
      { value: 'Mobile-First', label: 'Ergonomic One-Thumb Ordering', context: 'Designed cleanly around mobile dining contexts' }
    ],
    chapters: [
      {
        id: 'problem',
        navLabel: 'The Problem',
        eyebrow: '01 / HOSPITALITY FRICTION',
        title: 'Hungry guests on phones gave up halfway through a desktop-styled menu form.',
        paragraphs: [
          'Guests accessing the hotel’s online menu platform from mobile phones faced cramped nested categories, mandatory registration walls before adding items, and confusing modifier selections.',
          'Instead of completing orders smoothly on screen, frustrated guests abandoned carts at 40% higher rates or phoned the front desk manually—defeating the entire self-service platform.'
        ],
        turnCallout: 'Ordering food on a hotel phone browser happens in 90 seconds with one thumb—not with desktop dropdown choreography.'
      },
      {
        id: 'research',
        navLabel: 'Discovery & Flows',
        eyebrow: '02 / ORDERING FLOW AUDIT',
        title: 'Where guests stalled between craving, customization, and checkout.',
        paragraphs: [
          'Mapping each tap across the legacy hospitality portal exposed three compounding conversion killers on mobile viewports.'
        ],
        insights: [
          'Guests had to scroll back to the top of long menus just to verify items inside their cart.',
          'Item add-ons and dietary notes triggered full page reloads that wiped prior scroll positions.',
          'Multi-page checkout forced redundant room/contact validations when a compact confirmation drawer sufficed.'
        ]
      },
      {
        id: 'journey',
        navLabel: 'Guest Journey',
        eyebrow: '03 / ORDERING EMOTIONAL CURVE',
        title: 'Pinpointing the exact drop-off moments across five guest touchpoints.',
        paragraphs: [
          'We traced guest sentiment from scanning the digital menu through receiving order confirmation.'
        ],
        journey: {
          subtitle: 'Observed drop-off points across mobile ordering sessions.',
          stages: [
            {
              step: '01',
              stage: 'Open Menu',
              mood: 'Hungry & Eager',
              sentiment: 0.6,
              frictionType: 'clarity',
              goal: 'Scan signature dishes and categories immediately.',
              friction: 'Slow banner pushed menu categories below first mobile fold.',
              action: 'Scrolls immediately looking for Mains or Snacks.',
              touchpoint: 'Sticky Category Header',
              opportunity: 'Pin category pills at top viewport with instant anchor jumping.'
            },
            {
              step: '02',
              stage: 'Customize',
              mood: 'Interrupted',
              sentiment: -0.5,
              frictionType: 'decision',
              goal: 'Select spice level, add-ons, or dietary notes.',
              friction: 'Inline dropdowns jumped layout and lost place in list.',
              action: 'Taps tiny controls repeatedly on small screens.',
              touchpoint: 'Bottom Sheet Modifier Drawer',
              opportunity: 'Open calm bottom sheet preserving underlying scroll context.'
            },
            {
              step: '03',
              stage: 'Review Bag',
              mood: 'Confused',
              sentiment: -0.6,
              frictionType: 'clarity',
              goal: 'Check item count and total before committing.',
              friction: 'Top-corner cart badge sat outside thumb zone.',
              action: 'Scrolls up to verify selections.',
              touchpoint: 'Persistent Bottom Cart Pill',
              opportunity: 'Anchor live item count & subtotal right in bottom safe area.'
            },
            {
              step: '04',
              stage: 'Checkout',
              mood: 'Impatient',
              sentiment: -0.25,
              frictionType: 'decision',
              goal: 'Confirm table/room details without re-typing.',
              friction: 'Separate page reload and lengthy account form.',
              action: 'Drops off when asked for unnecessary fields.',
              touchpoint: 'Express Guest Details Card',
              opportunity: 'Streamline to minimal guest room/name + instant payment confirmation.'
            },
            {
              step: '05',
              stage: 'Confirmed',
              mood: 'Delighted',
              sentiment: 0.9,
              frictionType: 'reliability',
              goal: 'Know kitchen received exact preparation notes.',
              friction: 'Generic alert left doubt about special requests.',
              action: 'Closes screen reassured.',
              touchpoint: 'Visual Itemized Receipt',
              opportunity: 'Display clear dish list, modifier summary, and expected wait.'
            }
          ]
        }
      },
      {
        id: 'decisions',
        navLabel: 'UX Solutions',
        eyebrow: '04 / HIGH-IMPACT INTERVENTIONS',
        title: 'Designed for one-thumb mobile clarity and immediate executive impact.',
        paragraphs: [
          'Restructuring the information architecture and interactive controls around guest behavior reduced friction across every stage.'
        ],
        comparison: [
          {
            badge: 'PREVIOUS PORTAL',
            title: 'Desktop Form Squeezed Into Mobile',
            tone: 'muted',
            points: [
              'Full page reloads on dish customization lost scroll position',
              'Header-only cart icon forced unnecessary scrolling',
              'Overly long multi-screen checkout dropped 40% of orders'
            ]
          },
          {
            badge: 'REDESIGNED PLATFORM',
            title: 'Fluid Mobile-First Ordering Flow',
            tone: 'accent',
            points: [
              'Non-destructive modifier sheets keeping menu context intact',
              'Persistent bottom thumb-zone summary bar with live subtotal',
              '40% drop-off reduction recognized directly by hotel CEO'
            ]
          }
        ],
        decisions: [
          {
            num: '01',
            title: 'Thumb-Zone Persistent Bag Anchor',
            detail: 'Placed item counter, live total, and primary checkout trigger inside an elevated bottom bar—eliminating top-bar hunting.',
            impact: 'Faster cart progression with zero disorientation.'
          },
          {
            num: '02',
            title: 'Zero-Reload Customization Drawer',
            detail: 'Kept dietary tags, portion toggles, and kitchen instructions inside a clean slide-up drawer that returns guests cleanly to the menu.',
            impact: 'Increased multi-item basket builds comfortably.'
          },
          {
            num: '03',
            title: 'Consolidated Guest Checkout',
            detail: 'Stripped redundant registration fields down to essential delivery context and readable itemized confirmation.',
            impact: 'Reduced overall customer drop-offs by 40%.'
          }
        ],
        deliverables: ['Ordering Flow Architecture', 'Mobile-First Wireframes', 'Online Menu Platform UI', 'Interactive Prototypes']
      }
    ],
    reflection: {
      quote: 'Every extra page reload between a guest’s appetite and checkout is an invitation to close the tab.',
      closingNote: 'Achieved a 40% drop-off reduction and earned special CEO recognition and rewards for an innovative hospitality online menu experience.'
    }
  },

  'this-portfolio': {
    slug: 'this-portfolio',
    facts: {
      role: 'Senior UI/UX Designer & AI-Assisted Builder',
      methods: 'Vibe Coding, Design Tokens, Prompt-Based UI, GSAP Choreography',
      platform: 'Vue 3, TypeScript, WebGL2 & Responsive Web',
      timeline: '2024 – Present'
    },
    cover: {
      caption: 'Dual-portal architecture uniting editorial biography with interactive case study evidence via AI-assisted workflows.',
      leftPanel: {
        badge: 'PORTAL A · PROFILE',
        title: 'Identity & Narrative',
        subtitle: 'Editorial Story',
        highlight: '10+ Years',
        items: [
          { label: 'WebGL2 Shaders', value: 'Grainient + Glow' },
          { label: 'Scroll Choreography', value: 'GSAP + Lenis' },
          { label: 'Palette', value: 'Warm Paper #F6F5F2', accent: true }
        ]
      },
      centerPanel: {
        badge: 'NAVIGATION · MORPHING PILL',
        title: 'Dual Portal Capsule',
        subtitle: 'Profile ↔ Works',
        highlight: 'Instant Switch',
        items: [
          { label: 'Scroll Morph', value: 'Full-Width → Pill' },
          { label: 'Fluid Menu Drawer', value: 'Spring Cascade' },
          { label: 'Architecture', value: 'AI Design-to-Code', accent: true }
        ]
      },
      rightPanel: {
        badge: 'PORTAL B · WORKS',
        title: 'Deep Case Architecture',
        subtitle: 'Modular Chapters JSON',
        highlight: 'WCAG Ready',
        items: [
          { label: 'Dynamic Structure', value: 'Single Source Data' },
          { label: 'Security Audit', value: '0 Warnings' },
          { label: 'Bundle Size', value: 'Code-Split Vite', accent: true }
        ]
      }
    },
    outcomes: [
      { value: 'Dual-Mode', label: 'Profile & Works Switcher', context: 'Seamlessly toggles identity narrative and deep project evidence' },
      { value: 'AI-Built', label: 'Vibe-Coded Design-to-Code', context: 'Rapidly iterated with Antigravity, Claude, Cursor, and Figma tokens' },
      { value: '0 Warnings', label: 'Automated Security & Type Checks', context: 'Strict TypeScript, safe templates, and clean production build' }
    ],
    chapters: [
      {
        id: 'problem',
        navLabel: 'The Concept',
        eyebrow: '01 / PORTFOLIO DILEMMA',
        title: 'Recruiters scan credentials in 30 seconds; design leads read craft decisions for 5 minutes.',
        paragraphs: [
          'Standard portfolio sites force a frustrating compromise: either bury case studies behind vague agency bios, or dump visitors straight into thumbnails without telling them who the designer really is.',
          'I built this second version of my portfolio as a living sandbox for AI-assisted design-to-code—pairing classic editorial typography with modern shader surfaces and modular Vue architecture.'
        ],
        turnCallout: 'Great design should feel human and editorial while taking full advantage of AI-assisted engineering speed.'
      },
      {
        id: 'architecture',
        navLabel: 'AI Vibe Coding',
        eyebrow: '02 / DESIGN-TO-CODE WORKFLOW',
        title: 'Combining Figma intuition with natural-language agentic workflows.',
        paragraphs: [
          'Using structured prompting inside Antigravity, Cursor, and Claude alongside clean HTML/CSS/TypeScript tokens, every component—from the shrinking morphing header pill to WebGL shaders and interactive journey maps—was shaped iteratively directly in code rather than static handoff dead-ends.'
        ],
        insights: [
          'Separated visual tokens (`_variables.scss` and CSS custom properties) cleanly so paper, ink, and laterite accents stay consistent.',
          'Built scroll-linked transitions with GSAP ScrollTrigger and prefers-reduced-motion fallbacks.',
          'Architected `caseStudies.ts` so detailed multi-chapter case narratives are editable dynamically from typed records.'
        ]
      },
      {
        id: 'decisions',
        navLabel: 'Craft Decisions',
        eyebrow: '03 / SYSTEM & VISUAL DECISIONS',
        title: 'Deliberate warmth over generic dark-slate templates.',
        paragraphs: [
          'Instead of generic bento widgets or indigo AI gradients, the visual voice pairs dark WebGL atmospheric hero stages with calm `#F6F5F2` newsprint body canvases.'
        ],
        decisions: [
          {
            num: '01',
            title: 'Shrinking Floating Navigation Capsule',
            detail: 'Transitions smoothly from a wide hero header into an unobtrusive frosted pill displaying logo icon, Profile/Works portal toggle, and quick menu trigger.',
            impact: 'Preserves vertical reading space across deep case studies.'
          },
          {
            num: '02',
            title: 'Dynamic Case Study Engine',
            detail: 'Engineered modular chapters, interactive SVG journey maps, and 3-screen cover previews rendered dynamically from clean structured data.',
            impact: 'Zero duplicated layout code across 9 detailed case studies.'
          }
        ],
        deliverables: ['Vue 3 + TypeScript App', 'Custom SCSS Design Tokens', 'WebGL2 Shader Integrations', 'Security Audit Pipeline']
      }
    ],
    reflection: {
      quote: 'When designers learn to orchestrate code directly through AI workflows, iteration speed turns good instincts into polished, shipped reality.',
      closingNote: 'Engineered through AI-assisted design and vibe-coding workflows.'
    }
  },

  'marketing-website': {
    slug: 'marketing-website',
    facts: {
      role: 'UI/UX & Web Designer',
      methods: 'Editorial Wireframes, Responsive Systems, Performance & SEO UX',
      platform: 'Responsive Web Platform & CMS',
      timeline: 'SASP / Agency Web Initiative'
    },
    cover: {
      caption: 'High-clarity B2B positioning pairing scannable capability architecture with fast-loading responsive layouts.',
      leftPanel: {
        badge: 'VIEWPORT · DESKTOP',
        title: 'Editorial Hierarchy',
        subtitle: 'Conversion-Focused Landing',
        highlight: 'Clear Value Prop',
        items: [
          { label: 'Above-the-Fold Focus', value: 'Problem + Outcome' },
          { label: 'Typography System', value: 'Readable Line Length' },
          { label: 'SEO Hygiene', value: 'Semantic Structure', accent: true }
        ]
      },
      centerPanel: {
        badge: 'SPEED · RESPONSIVE',
        title: 'Multi-Device Craft',
        subtitle: 'Cross-Browser Verified',
        highlight: 'Fast Page Load',
        items: [
          { label: 'Asset Pipelines', value: 'Compressed Web Graphics' },
          { label: 'Client Review', value: 'Interactive Prototypes' },
          { label: 'CMS Handoff', value: 'Modular Blocks', accent: true }
        ]
      },
      rightPanel: {
        badge: 'OUTCOME · INQUIRIES',
        title: 'Contact Funnel',
        subtitle: 'Frictionless Lead Capture',
        highlight: 'Direct Intent',
        items: [
          { label: 'Trust Signals', value: 'Structured Evidence' },
          { label: 'Accessibility', value: 'Contrast Checked' },
          { label: 'Cross-Browser QA', value: 'Verified Live', accent: true }
        ]
      }
    },
    outcomes: [
      { value: 'Multi-Device', label: 'Responsive Viewport Polish', context: 'Consistent hierarchy validated across desktop, tablet, and mobile' },
      { value: 'SEO-Aware', label: 'Semantic Page Architecture', context: 'Optimized visual assets and DOM hierarchy for discovery' },
      { value: 'Live CMS', label: 'Sustainable Client Maintenance', context: 'Structured modular sections for clean editorial updates' }
    ],
    chapters: [
      {
        id: 'problem',
        navLabel: 'The Problem',
        eyebrow: '01 / CLARITY CHALLENGE',
        title: 'Technical services were buried under walls of vague corporate buzzwords.',
        paragraphs: [
          'Prospective clients visiting the platform struggled to tell what problems the team solved within the first five seconds. Slow, unoptimized media assets dragged down mobile load speed and broke layout rhythm across older browsers.'
        ],
        turnCallout: 'A B2B site shouldn’t read like an internal manual—it should clarify fit, proof, and next steps in two scrolls.'
      },
      {
        id: 'decisions',
        navLabel: 'Design Approach',
        eyebrow: '02 / RESPONSIVE ARCHITECTURE',
        title: 'Structured wireframes, lean performance budgets, and interactive client sign-off.',
        paragraphs: [
          'From initial wireframes through high-fidelity interactive mockups, every section followed strict content-first proportions designed for real CMS maintainability.'
        ],
        decisions: [
          {
            num: '01',
            title: 'Proof-First Service Framing',
            detail: 'Paired concise capability statements directly beside tangible outcome metrics instead of abstract icons.',
            impact: 'Reduced cognitive friction for non-technical decision-makers.'
          },
          {
            num: '02',
            title: 'SEO & Performance Optimization',
            detail: 'Lightweight responsive graphics, clean heading order, and thorough cross-browser viewport QA before launch.',
            impact: 'Snappier load performance across mobile cellular connections.'
          }
        ],
        deliverables: ['Responsive Wireframes', 'High-Fidelity Web UI', 'Asset Optimization Pipeline', 'Cross-Browser QA Sign-Off']
      }
    ],
    reflection: {
      quote: 'Marketing clarity is mostly subtracting half the adjectives and letting well-paced typography do the persuading.',
      closingNote: 'Designed and delivered end-to-end with full responsive QA and CMS structuring.'
    }
  },

  'crypto-wallet-vault': {
    slug: 'crypto-wallet-vault',
    facts: {
      role: 'Product & Interaction Designer',
      methods: 'Security Flow Architecture, Error Prevention UX, Interactive Spec',
      platform: 'Web & Hardware Co-Signing Interface',
      timeline: 'Security Flow Exploration'
    },
    cover: {
      caption: 'Human-error-resistant signing states separating payload verification from hardware co-signing prompts.',
      leftPanel: {
        badge: 'STEP 01 · SIMULATE',
        title: 'Readable Payload',
        subtitle: 'Human-Parsed Intent',
        highlight: 'Zero Blind Sign',
        items: [
          { label: 'Destination', value: 'Verified Whitelist' },
          { label: 'Asset Delta', value: 'Exact Net Change' },
          { label: 'Contract Risk', value: 'Plain English Alert', accent: true }
        ]
      },
      centerPanel: {
        badge: 'STEP 02 · CO-SIGN',
        title: 'Multi-Party Policy',
        subtitle: '2-of-3 Quorum Active',
        highlight: 'Threshold Ready',
        items: [
          { label: 'Signer A', value: 'Approved · Hardware' },
          { label: 'Signer B', value: 'Pending Confirmation' },
          { label: 'Timelock', value: 'Active Policy Rule', accent: true }
        ]
      },
      rightPanel: {
        badge: 'STEP 03 · AUDIT',
        title: 'Execution Record',
        subtitle: 'Immutable Quorum Log',
        highlight: 'Executed',
        items: [
          { label: 'Signature Hash', value: 'Verified Match' },
          { label: 'Address Proofing', value: 'Chunked Checksum' },
          { label: 'Policy Audit', value: 'Compliant', accent: true }
        ]
      }
    },
    outcomes: [
      { value: 'Plain-Text', label: 'Readable Signing Summaries', context: 'Replaces raw hexadecimal strings with clear human intent' },
      { value: 'Error-Proof', label: 'Chunked Address Verification', context: 'Visual prefix/suffix checksums prevent clipboard spoofing' },
      { value: 'Quorum UX', label: 'Transparent Multi-Sig Progress', context: 'Live signer state visibility without ambiguous pending traps' }
    ],
    chapters: [
      {
        id: 'problem',
        navLabel: 'The Problem',
        eyebrow: '01 / SECURITY VS USABILITY',
        title: 'Cryptographic precision shouldn’t force operators to decode raw hex under stress.',
        paragraphs: [
          'Traditional multi-signature workflows expose raw contract payloads and tiny truncated addresses—training hurried approvers to blind-sign high-risk actions.'
        ],
        turnCallout: 'When a security warning looks like boilerplate, people click past it automatically.'
      },
      {
        id: 'decisions',
        navLabel: 'Key Safeguards',
        eyebrow: '02 / HUMAN ERROR PREVENTION',
        title: 'Three structural safeguards embedded directly into the signing queue.',
        paragraphs: [
          'Focusing on legibility, deliberate pacing, and high-contrast diff highlights made risky transactions unmistakable before hardware confirmation.'
        ],
        decisions: [
          {
            num: '01',
            title: 'Pre-Sign Balance Diff Preview',
            detail: 'Translates raw payload parameters into a concise "Leaving / Entering Vault" balance ledger.',
            impact: 'Surfaces unexpected token approvals immediately.'
          },
          {
            num: '02',
            title: 'Split Checksum Address Comparison',
            detail: 'Highlights leading and trailing characters alongside verified address-book labels.',
            impact: 'Eliminates address-poisoning scan fatigue.'
          }
        ],
        deliverables: ['Threat-Aware User Flows', 'Multi-Sig Queue UI', 'Accessibility & Contrast Specs']
      }
    ],
    reflection: {
      quote: 'Good security UX slows down just enough at the moment an irreversible decision happens—never out of clumsiness, always out of clarity.',
      closingNote: 'Interaction design study focused on high-trust security confirmation patterns.'
    }
  },

  'clinical-telemetry-dashboard': {
    slug: 'clinical-telemetry-dashboard',
    facts: {
      role: 'Senior UI/UX Designer',
      methods: 'High-Density Hierarchy, Color-Isolated Alerting, Ergonomics',
      platform: 'Real-Time Monitoring Console',
      timeline: 'Telemetry UI Exploration'
    },
    cover: {
      caption: 'Reducing visual noise and alarm fatigue by reserving vivid chromatic alerts strictly for actionable thresholds.',
      leftPanel: {
        badge: 'STATUS · BASELINE',
        title: 'Quiet Nominal View',
        subtitle: 'Low-Chroma Baseline Grid',
        highlight: 'Calm Readability',
        items: [
          { label: 'Normal Trends', value: 'Muted Slate Strokes' },
          { label: 'Tabular Readouts', value: 'Monospaced Alignment' },
          { label: 'Glare Control', value: 'Low-Luminance Dark', accent: true }
        ]
      },
      centerPanel: {
        badge: 'ALERT · TIERED',
        title: 'Actionable Triage',
        subtitle: 'Semantic Priority Rules',
        highlight: 'Zero Noise',
        items: [
          { label: 'Priority 1', value: 'Isolated Critical Hue' },
          { label: 'Priority 2', value: 'Amber Watch State' },
          { label: 'Acknowledge Flow', value: 'Single Key / Tap', accent: true }
        ]
      },
      rightPanel: {
        badge: 'HISTORY · TREND',
        title: 'Shift Handover',
        subtitle: 'Annotated Event Timeline',
        highlight: 'Fast Context',
        items: [
          { label: 'Threshold Log', value: 'Time-Indexed Notes' },
          { label: 'Comparison View', value: 'Baseline vs Shift' },
          { label: 'Print / Export', value: 'Clean Grid', accent: true }
        ]
      }
    },
    outcomes: [
      { value: 'Triage', label: 'Tiered Alert Restraint', context: 'Isolated urgent signals cleanly from background baselines' },
      { value: 'Tabular', label: 'Glanceable Live Numerals', context: 'Strict monospaced grid stops digit jitter as values stream' },
      { value: 'Ergonomic', label: 'Shift-Ready Dark Surface', context: 'Designed for sustained readability in dim environments' }
    ],
    chapters: [
      {
        id: 'problem',
        navLabel: 'The Challenge',
        eyebrow: '01 / SIGNAL VS NOISE',
        title: 'When every chart uses bright neon colors, true emergencies blend into the wallpaper.',
        paragraphs: [
          'Monitoring interfaces frequently overload operators with competing reds, oranges, and animated widgets across dozens of panels simultaneously.'
        ],
        turnCallout: 'Calm interfaces don’t hide data—they give critical anomalies somewhere clear to stand out.'
      },
      {
        id: 'decisions',
        navLabel: 'Hierarchy Decisions',
        eyebrow: '02 / INFORMATION ARCHITECTURE',
        title: 'Treating color as a scarce alert budget rather than decoration.',
        paragraphs: [
          'By keeping nominal baselines in quiet graphite and muted blue-grey, an isolated amber or vermilion signal immediately commands attention.'
        ],
        decisions: [
          {
            num: '01',
            title: 'Zero-Jitter Tabular Figures',
            detail: 'Applied fixed-width numerals across live counters so rapidly updating numbers never jitter horizontally.',
            impact: 'Cleaner peripheral scanning under time pressure.'
          },
          {
            num: '02',
            title: 'Threshold-First Alert Drawer',
            detail: 'Grouped related events chronologically with clear acknowledgment actions instead of stacking duplicate popups.',
            impact: 'Reduced visual clutter during cascading events.'
          }
        ],
        deliverables: ['Data Visualization Token Rules', 'Alert Priority Taxonomy', 'Dark-Surface Interface Specs']
      }
    ],
    reflection: {
      quote: 'Every saturated pixel on a monitoring screen steals attention budget away from what genuinely needs action right now.',
      closingNote: 'High-density UX architecture study prioritizing alarm restraint and legibility.'
    }
  },

  'ai-workflow-canvas': {
    slug: 'ai-workflow-canvas',
    facts: {
      role: 'Product Designer & AI Workflow Architect',
      methods: 'AI-Assisted Prototyping, Node Graph UX, Live Eval Sandbox',
      platform: 'Web Workspace & Agentic Canvas',
      timeline: '2024 – Present'
    },
    cover: {
      caption: 'Visualizing multi-step prompt chains, tool outputs, and human review gates inside one unified workspace.',
      leftPanel: {
        badge: 'NODE 01 · CONTEXT',
        title: 'Prompt & Schema',
        subtitle: 'Structured Intent Input',
        highlight: 'Typed Variables',
        items: [
          { label: 'System Spec', value: 'Reusable Skills' },
          { label: 'Constraints', value: 'Guardrails Locked' },
          { label: 'Model Target', value: 'Claude / Gemini', accent: true }
        ]
      },
      centerPanel: {
        badge: 'NODE 02 · ORCHESTRATE',
        title: 'Branch & Inspect',
        subtitle: 'Transparent Execution Trace',
        highlight: 'Step Visibility',
        items: [
          { label: 'Intermediate JSON', value: 'Inspectable Inline' },
          { label: 'Diff Comparison', value: 'Prompt v1 vs v2' },
          { label: 'Token Budget', value: 'Live Cost Meter', accent: true }
        ]
      },
      rightPanel: {
        badge: 'NODE 03 · OUTPUT',
        title: 'Human Review Gate',
        subtitle: 'Verified Production Ship',
        highlight: 'Approved UI',
        items: [
          { label: 'Preview Render', value: 'Responsive Viewports' },
          { label: 'Accessibility Check', value: 'WCAG Validated' },
          { label: 'Export', value: 'Clean PR Diff', accent: true }
        ]
      }
    },
    outcomes: [
      { value: 'Transparent', label: 'Step-by-Step Trace Clarity', context: 'Makes multi-step AI chains debuggable instead of black-box magic' },
      { value: 'Diff-First', label: 'Prompt Iteration Comparison', context: 'Lets designers compare output variations cleanly side-by-side' },
      { value: 'Human Gate', label: 'Empathetic Judgment Filter', context: 'Built for fast AI exploration under human creative direction' }
    ],
    chapters: [
      {
        id: 'problem',
        navLabel: 'The Challenge',
        eyebrow: '01 / AI WORKFLOW UX',
        title: 'Chat boxes break down quickly when you’re coordinating multi-step design and code pipelines.',
        paragraphs: [
          'Linear chat threads force designers and engineers to scroll endlessly through outdated versions when refining UI components, copy systems, or multi-stage evaluation workflows.'
        ],
        turnCallout: 'AI becomes dramatically more trustworthy the moment you can inspect every step between prompt and shipped result.'
      },
      {
        id: 'decisions',
        navLabel: 'Workspace Decisions',
        eyebrow: '02 / CANVAS ERGONOMICS',
        title: 'Pairing spatial nodes with clean tabular diff inspection.',
        paragraphs: [
          'Drawing from hands-on work with Antigravity, Cursor, Claude, and Google Stitch, the layout emphasizes rapid visual inspection rather than node-spaghetti clutter.'
        ],
        decisions: [
          {
            num: '01',
            title: 'Side-by-Side Diff Sandbox',
            detail: 'Renders live prompt output right beside source specs so designers spot typographic or spacing regressions immediately.',
            impact: 'Eliminates tab-switching fatigue during rapid vibe-coding sprints.'
          },
          {
            num: '02',
            title: 'Human Checkpoints Before Export',
            detail: 'Places explicit review, WCAG contrast verification, and responsive checks prior to final merge.',
            impact: 'Ensures AI speed never ships compromised UX judgment.'
          }
        ],
        deliverables: ['Node Interaction Architecture', 'Split Eval Sandbox UI', 'Prompt Workflow Taxonomy']
      }
    ],
    reflection: {
      quote: 'AI speeds up the distance between thought and prototype—but human taste and empathy stay responsible for what gets shipped.',
      closingNote: 'Exploration shaped directly from daily AI-assisted design-to-code practice.'
    }
  },

  'tokens-studio-cli': {
    slug: 'tokens-studio-cli',
    facts: {
      role: 'UI/UX & Design Systems Technologist',
      methods: 'Token Taxonomy, Figma-to-Code Specs, Automated Diff Validation',
      platform: 'Figma Variables → CSS / SCSS / TypeScript',
      timeline: '2023 – Present'
    },
    cover: {
      caption: 'Automating handoff between Figma design tokens and production stylesheets to prevent visual drift.',
      leftPanel: {
        badge: 'SOURCE · FIGMA',
        title: 'W3C Token JSON',
        subtitle: 'Semantic Variable Groups',
        highlight: 'Single Source',
        items: [
          { label: 'Color Roles', value: 'Ink / Paper / Accent' },
          { label: 'Type Scale', value: 'Fluid Clamp Tokens' },
          { label: 'Spacing Units', value: 'Strict 4px Grid', accent: true }
        ]
      },
      centerPanel: {
        badge: 'PIPELINE · VALIDATE',
        title: 'Contract Verification',
        subtitle: 'Contrast & Naming Checks',
        highlight: 'Zero Token Drift',
        items: [
          { label: 'Alias Resolution', value: 'Verified Refs' },
          { label: 'Contrast Matrix', value: 'WCAG AA Checked' },
          { label: 'Broken Keys', value: 'Blocked Pre-Merge', accent: true }
        ]
      },
      rightPanel: {
        badge: 'TARGET · CODE',
        title: 'Production Outputs',
        subtitle: 'CSS Vars & Typed Themes',
        highlight: 'Synced Build',
        items: [
          { label: '_variables.scss', value: 'Generated Clean' },
          { label: 'theme.d.ts', value: 'Type-Safe Keys' },
          { label: 'Engineering Gain', value: 'Zero Manual Updates', accent: true }
        ]
      }
    },
    outcomes: [
      { value: 'Zero Drift', label: 'Figma ↔ Code Parity', context: 'Eliminates manual color/spacing copy-pasting between sprints' },
      { value: 'Validated', label: 'Pre-Build Contrast Hygiene', context: 'Flags low-contrast token pairings before UI reaches QA' },
      { value: 'Scalable', label: 'Multi-Theme Token Architecture', context: 'Cleanly switches surface palettes without touching components' }
    ],
    chapters: [
      {
        id: 'problem',
        navLabel: 'The Challenge',
        eyebrow: '01 / HANDOFF FRICTION',
        title: 'Designers updated Figma variables on Monday; production stylesheets still shipped last quarter’s values on Friday.',
        paragraphs: [
          'Even well-maintained design systems break down when token updates rely on manual Slack messages or copy-pasted hex tables inside sprint tickets.'
        ],
        turnCallout: 'Design tokens only earn their name when changing one variable updates design and code reliably.'
      },
      {
        id: 'decisions',
        navLabel: 'Token Architecture',
        eyebrow: '02 / PIPELINE DESIGN',
        title: 'Three-tier naming strict enough for compilers, readable enough for designers.',
        paragraphs: [
          'Separating raw values from UI intent gives engineering predictable variables while freeing designers to tune themes without code rewrites.'
        ],
        decisions: [
          {
            num: '01',
            title: 'Intent-Based Naming Over Visual Hues',
            detail: 'Mapped primitives (`laterite-500`) to semantic roles (`action-primary-bg`, `text-muted`) so light and dark portals share one mental model.',
            impact: 'Eliminated brittle overrides across multi-theme surfaces.'
          },
          {
            num: '02',
            title: 'Inspectable Validation Reports',
            detail: 'Surfaced clear token diffs and contrast pass/fail badges so designers and frontend engineers sign off from identical evidence.',
            impact: 'Shortened handoff alignment loops across sprints.'
          }
        ],
        deliverables: ['3-Tier Token Schema', 'CSS / SCSS Output Templates', 'WCAG Pairing Matrix']
      }
    ],
    reflection: {
      quote: 'When designers and developers share one vocabulary for color, type, and space, half the handoff friction disappears before a sprint even begins.',
      closingNote: 'Engineered to bridge Figma design tokens and production frontend architecture.'
    }
  }
};
