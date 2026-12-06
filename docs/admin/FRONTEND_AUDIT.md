# Phase 1 — Frontend Repository Audit

**Repository**: `Midhy94/midhy-portfolio-v2`  
**Active Branch**: `feature/admin` (`origin/feature/admin` — synced at `95d18cb`)  
**Production Branches**: `development` / `main` (`95d18cb`)  
**Audit Date**: December 5, 2026  
**Scope**: Complete read-only audit of the existing Vue 3 + TypeScript + Vite public frontend prior to Supabase Backoffice & CMS architecture.

---

## 1. Git & Workspace Verification

| Verification Check | Observed State |
|---|---|
| Local Project Root | `/Volumes/Delta/GIT Files/midhy-portfolio-v2` |
| Current Branch | `feature/admin` (confirmed clean working tree) |
| Remote Origin | `https://github.com/Midhy94/midhy-portfolio-v2.git` |
| Runtime Environment | Node `v18.20.8`, npm `10.8.2` (CI workflow uses Node `20`) |
| Security Gate | `npm run test:security` → Passed (`0 warnings`, `0 high/critical CVEs`) |
| Build Gate | `npm run build` (`vue-tsc --noEmit && vite build`) → Passed cleanly (`1852 modules`) |

---

## 2. Package Dependencies Audit (`package.json`)

| Package | Installed Version | Type | Current Purpose | Backoffice Relevance |
|---|---|---|---|---|
| `vue` | `^3.5.13` | Runtime | Vue 3 Composition API (`<script setup>`) | Core admin framework |
| `vue-router` | `^4.5.0` | Runtime | History mode SPA routing + curtains transitions | Admin nested route layout & auth guards |
| `lucide-vue-next` | `^1.0.0` | Runtime | Tree-shaken monochrome UI icons | Ideal match for Linear/Shadcn admin icons (already installed) |
| `gsap` | `^3.15.1` | Runtime | ScrollTrigger, timelines, cursor pill physics | Public frontend only; keep out of admin bundle |
| `lenis` | `^1.3.27` | Runtime | Smooth scrolling & ScrollTrigger sync | Must be disabled / bypassed on `/admin/*` routes |
| `motion` | `^14.5.0` | Runtime | Motion animations | Public frontend; lightweight reuse optional |
| `vite` | `^6.2.0` | Dev | Bundler, code splitting | Route-level dynamic imports isolate `/admin` chunk |
| `vue-tsc` | `^2.2.8` | Dev | Strict TypeScript type-checking | Enforces schema & DTO parity |
| `typescript` | `~5.7.2` | Dev | TypeScript compiler (`strict: true`, `noUnusedLocals`) | Strong admin/DB types |
| `sass` | `^1.85.0` | Dev | SCSS token & global stylesheet pipeline | Isolate admin CSS cleanly from global public tokens |

**Dependency Observations**:
- **Tailwind CSS is NOT installed** (`package.json` uses pure SCSS + scoped `<style scoped lang="scss">`). Any `shadcn-vue` recommendation must evaluate Tailwind v4 vs custom headless primitives (`reka-ui`) to avoid polluting public styles.
- **No Pinia or TanStack Query** installed yet; single-admin CRUD state can use lean typed composables or Pinia cleanly scoped to admin routes.
- **No `@supabase/supabase-js` or rich text / validation libraries** installed yet (left uninstalled per Phase 1–2 constraints).

---

## 3. Repository Structure & File Inventory

```text
midhy-portfolio-v2/
├── index.html                           # Meta SEO, Google Fonts preconnect, nosniff/referrer meta
├── package.json                         # Build, type-check & security audit scripts
├── vercel.json                          # Edge CSP, HSTS, X-Frame-Options, SPA rewrite -> /index.html
├── netlify.toml / public/_headers       # Alternate edge header profiles
├── vite.config.ts                       # `@` alias -> ./src
├── tsconfig*.json                       # Strict TS configs
├── .env.example                         # Safe VITE_* env documentation template
├── scripts/security-audit.js            # Automated AST/regex XSS, tabnabbing, secret & CVE scanner
├── .github/workflows/security.yml       # CI type-check + security audit + build gate
├── public/
│   ├── Midhun_M_Resume.pdf              # Current static downloadable résumé
│   ├── images/                          # Studio portraits, hero gradient, case-studies/<slug>/
│   ├── logos/ & favicon*.{svg,png,ico}  # Adaptive favicons & SVG brand marks
├── src/
│   ├── main.ts                          # App mount, Lenis CSS, SCSS entry, adaptive favicon manager
│   ├── App.vue                          # Shell: PageLoader, CurtainsWipe, GlowCursor, SiteHeader, <main>, SiteFooter
│   ├── router/index.ts                  # WebHistory routes + portal-switch curtain guard + document title
│   ├── composables/
│   │   ├── usePortfolioMode.ts          # Derives 'personal' vs 'works' strictly from URL path
│   │   ├── useSmoothScroll.ts           # Singleton Lenis + GSAP ticker integration
│   │   ├── useCurtainsWipe.ts           # Portal transition directional wipe state
│   │   ├── useOneScrollTransition.ts    # Hero -> Statement smooth scroll trigger
│   │   └── useClipboard.ts              # Safe clipboard helper for email box
│   ├── data/
│   │   ├── portfolioData.ts             # Hero, Statement, Philosophy, Career, Capabilities, Credentials, Works, Footer
│   │   └── caseStudies.ts               # Rich 9-project multi-chapter case study catalog
│   ├── types/portfolio.ts               # Domain TypeScript interfaces
│   ├── styles/                          # _reset.scss, _variables.scss, _global.scss, main.scss
│   ├── pages/
│   │   ├── PersonalPage.vue             # `/`
│   │   ├── AboutCareerPage.vue          # `/about`
│   │   ├── WorksPage.vue                # `/work`
│   │   ├── WorkArchivePage.vue          # `/work/archive`
│   │   ├── CaseStudyPage.vue            # `/work/:slug`
│   │   └── NotFoundPage.vue             # `/:pathMatch(.*)*`
│   └── components/
│       ├── common/                      # PageLoader, CurtainsWipe, GlowCursor, Grainient, InnerHeroStage, SiteHeader, MobileMenu, ModeSwitcher, SiteFooter, LiquidCursorPill, CaseStudyDrawer, GlassSurface
│       ├── personal/                    # PersonalHero, ScrollStatementSection, PersonalSelectedWorks, PersonalPhilosophy, PersonalIdentity, PersonalStats, PersonalAbout, PersonalCareer, PersonalCapabilities, PersonalCredentials, PersonalExperienceView
│       └── works/                       # WorksHero, FeaturedProject, ProjectsGallery, ProjectCard, CaseStudyCoverMockup, CaseStudyJourneyMap, CaseStudyMediaGallery, WorksExperienceView
```

---

## 4. Routing & Global Shell Architecture

### 4.1 Current Routes (`src/router/index.ts`)
- `/` → `PersonalPage.vue` (*Midhun M. — Senior UI/UX & Product Designer*)
- `/about` → `AboutCareerPage.vue` (*About & Career — Midhun M.*)
- `/work` → `WorksPage.vue` (*Selected Works — Midhun M.*)
- `/work/archive` → `WorkArchivePage.vue` (*All Projects Archive — Midhun M.*)
- `/work/:slug` → `CaseStudyPage.vue` (*Case Study — Midhun M.*)
- `/:pathMatch(.*)*` → `NotFoundPage.vue` (*Page Not Found — Midhun M.*)

### 4.2 Critical Layout & Router Findings Affecting `/admin`
1. **Hardcoded Global Shell in `App.vue`**: `App.vue` unconditionally mounts `<PageLoader>`, `<CurtainsWipe>`, `<GlowCursor>`, `<SiteHeader>`, `<RouterView>`, and `<SiteFooter>`. Admin routes **must** opt out of all six (via route `meta.layout === 'admin'`) so the backoffice has zero preloader delay, zero WebGL cursor canvas, zero public navbar/footer, and zero Lenis scroll hijacking.
2. **Lenis Singleton (`useSmoothScroll.ts`)**: `App.vue` initializes `lenis` globally on mount. When navigating to `/admin/*`, Lenis interferes with native admin table scrolling, overflow containers, modals, and text selection inside rich-text editors—it must be conditionally enabled only on public routes.
3. **Portal Switcher Curtain Guard (`router/index.ts`)**: `beforeEach` treats any path not starting with `/work` as `personal` (`usePortfolioMode.ts`) and runs `cover('left' | 'right')` when toggling between `fromIsWork` and `toIsWork`. Navigation into/within `/admin/*` must explicitly short-circuit this guard.

---

## 5. Design System, Typography & Animation Inventory

- **Palette (`src/styles/_variables.scss`)**: Warm oyster linen `#F6F5F2` (`$color-paper`), `#FCFBF9` card (`$color-card`), obsidian espresso `#141210` (`$color-ink`), laterite vermilion `#E14B27` (`$color-laterite`), border hairline `#DCDAD4` (`$color-border`), moss `#344636` (`$color-moss`).
- **Typography**: `Newsreader` (editorial serif display), `Merriweather Sans` (`.font-pixel` display labels), `Plus Jakarta Sans` (geometric body UI), system monospace stack. Loaded via Google Fonts in `index.html`.
- **Visual Animations**:
  - `Grainient.vue`: WebGL2 animated shader hero canvas.
  - `GlowCursor.vue`: WebGL2 Navier-Stokes fluid trail overlay (`fullscreen`, mouse-only).
  - `ScrollStatementSection.vue`: Word-by-word scroll illumination synced with Lenis/scroll.
  - `PersonalSelectedWorks.vue`: Pinned horizontal GSAP scroll track + velocity jelly skew (`skewX`) + `LiquidCursorPill`.
  - `SiteHeader.vue`: Scroll-morphing full-width bar to frosted floating centered capsule (`ScrollTrigger`).

---

## 6. Hardcoded Content & Architectural Debt Identified

Several content sources sit **outside** `portfolioData.ts` directly inside `.vue` templates, HTML, or duplicate arrays. Converting the site cleanly to Supabase CMS requires consolidating all of these:

| Debt ID | Severity | Location | Observed Issue |
|---|---|---|---|
| **DEBT-01** | High | `PersonalSelectedWorks.vue` (`featuredProjects`) vs `portfolioData.ts` (`WORKS_CONTENT`) | The homepage horizontal showcase defines its own inline 4-project array (`featuredProjects` with custom surfaceBg, accentColor, metrics, and tools) partially duplicating `WORKS_CONTENT`. |
| **DEBT-02** | High | `WorkArchivePage.vue` (`allPins`, 22 items) | Archive pins (22 items + 6 category filters) are hardcoded locally inside the page SFC rather than `portfolioData.ts` or shared data store. Note also stale copy remains on pins #4 (`Healthcare`), #7 (`+18%`), #12 (`Healthcare`), #19 (`Healthcare`). |
| **DEBT-03** | Medium | `PersonalPhilosophy.vue` (`PRINCIPLE_IMAGES`) | Six Unsplash image URLs & alt strings for hovered principle cards are hardcoded inside the component script while titles/descriptions live in `portfolioData.ts`. |
| **DEBT-04** | Medium | `PersonalCareer.vue` (`10+ / years, Four / teams.`), `PersonalIdentity.vue` (`10+ YRS · 4 TEAMS`), `PersonalPage.vue`, `WorksPage.vue`, `WorkArchivePage.vue`, `AboutCareerPage.vue`, `CaseStudyPage.vue` | Page hero headlines, bridge section copy, career headings, and SEO descriptions are hardcoded in templates/HTML instead of centralized config. |
| **DEBT-05** | Medium | `SiteHeader.vue` (`CONNECT` links, `AVAILABILITY` badge/location/email), `MobileMenu.vue` (`bio`, `email`, `phone`), `portfolioData.ts` (`FOOTER_CONTENT`) | Contact/social metadata is duplicated across 3 files with minor inconsistencies (`SiteHeader` includes `Dribbble` & `"Open to opportunities"`/`Alappuzha, Kerala, IN`; `SiteFooter` pulls `FOOTER_CONTENT.socials` including placeholder URLs `https://www.behance.net` and `https://dribbble.com`). |
| **DEBT-06** | Medium | `_global.scss` global resets (`button { border-radius: 9999px; background: none; }`) | Global unlayered `button`, `a`, and `body` rules apply across all mounted components. Admin inputs, square buttons, and shadcn-like tables require explicit CSS scoping/reset protection. |
| **DEBT-07** | Low | Unused / Legacy Files | `PersonalExperienceView.vue`, `WorksExperienceView.vue`, `GlassSurface.vue`, `CaseStudyDrawer.vue`, root-level `Midhun_M_Resume.pdf`, `designer-portrait.png`, `favicon.ico`, and `.html` / `src/` duplicate assets (`src/assets/images/designer-portrait.png`) exist alongside `public/`. |
| **DEBT-08** | High | `vercel.json` CSP (`connect-src 'self'`) & `scripts/security-audit.js` | Current `connect-src 'self'` blocks outbound browser requests to `https://<project>.supabase.co` and `wss://<project>.supabase.co`. `SECURITY_RULES.md` mandates keeping `v-html` disabled unless paired with strict sanitization, which impacts how admin rich text renders on public views. |

---

## 7. Installed Skills Evaluation (Phase 7 Audit)

Verified installed directories under `~/.gemini/config/skills`, `~/.agents/skills`, and `~/.gemini/antigravity/builtin/skills`:

| Domain Requested | Available Installed Skill(s) | Status & Suitability |
|---|---|---|
| **UI/UX Pro Max** | `ui-ux-pro-max`, `visual-design-critic`, `anti-ai-interface` | Installed; ideal for Linear/Notion/Shadcn restraint & hierarchy reviews. |
| **Frontend Architecture** | `ui-styling`, `design-system`, `pixel-perfect-layout`, `humanized-code` | Installed; aligns SCSS/Tailwind tokenization and clean composable structure. |
| **Vue Development** | No standalone `vue` skill installed (`framer-motion` covers Vue `motion`, `gsap-frameworks` covers Vue GSAP lifecycle) | Partially covered; follow native Vue 3.5 `<script setup lang="ts">` patterns in repo. |
| **Supabase & PostgreSQL** | **Not installed** (no `supabase` or `postgres` skill present locally) | Not available locally; architecture derived directly from first-principles PostgreSQL, Supabase RLS, and `SECURITY_RULES.md`. |
| **Application Security** | Built-in repo docs (`SECURITY_RULES.md`, `SECURITY_THREAT_MODEL.md`, `scripts/security-audit.js`) | Directly governs XSS, RLS, secret hygiene, and CSP checks. |
| **Accessibility** | `web-design-guidelines`, `production-quality-gate` | Installed; provides WCAG 2.1 AA contrast, focus trap, and form labeling gates. |
| **Bug Fixing & Code Quality** | `deep-debugger`, `humanized-code`, `unslop` | Installed; enforces shallow nesting, zero overengineering, and deterministic debugging. |
| **Deployment & Observability** | `vercel-deployment`, `deployment-procedures`, `deployment-pipeline-design`, `observability-engineer` | Installed; supports staging/rollout gates, CI checks, and audit telemetry. |
