# Phase 5 — Content Migration Plan (`CONTENT_MIGRATION_PLAN.md`)

**Objective**: Migrate 100% of existing static portfolio content, hardcoded SFC arrays, images, and PDFs into Supabase **idempotently**, with zero broken asset URLs, zero downtime, and clean static TypeScript fallback resilience.

---

## 1. Source-to-Target Migration Inventory

| Source Location | Items Count | Target Supabase Table / Bucket | Notes & Cleanup Required |
|---|---|---|---|
| `portfolioData.ts` (`FOOTER_CONTENT`, `SiteHeader.vue`, `MobileMenu.vue`) | 1 settings row + 3 social links | `site_settings`, `social_links` | Consolidate duplicated location/email/bio across header, drawer & footer (`DEBT-05`). Verify final Behance & Dribbble profile URLs (`https://www.behance.net/...`, `https://dribbble.com/...`). |
| `portfolioData.ts` (`hero`, `statement`, `identity`, `philosophy`, `legacy`, `about`) + `PersonalPhilosophy.vue` (`PRINCIPLE_IMAGES`) + page hero/bridge strings | 11 section records | `personal_sections` (`section_key` unique) | Merge `PRINCIPLE_IMAGES` URLs/alt strings directly into `philosophy.principles[]`; lift hardcoded headings in `PersonalCareer.vue`, `PersonalPage.vue`, `WorksPage.vue`, `WorkArchivePage.vue`, `AboutCareerPage.vue`. |
| `portfolioData.ts` (`metrics`) | 3 items | `impact_metrics` | `500K+`, `40%`, `25%`. |
| `portfolioData.ts` (`career.milestones`) | 4 roles | `experience_items` | Techgentsia (`2020–Present`), SASP (`2019–2020`), Opesmount (`2016–2019`), Rendeztech (`2012–2015`). |
| `portfolioData.ts` (`capabilities.groups`, `toolColumns`) | 4 skill groups + 4 tool columns | `capability_groups`, `tool_categories` | Preserves 6-item column balance. |
| `portfolioData.ts` (`credentials`) | 6 achievements + 3 edu + 3 certs + 3 langs | `credential_items` (`kind`) | Preserves exact `Midhun_M_Resume.pdf` facts & status pills. |
| `portfolioData.ts` (`WORKS_CONTENT`) + `PersonalSelectedWorks.vue` (`featuredProjects`) | 9 projects (`is_featured=1`, `is_home_selected=4`) | `projects`, `project_categories` | Deduplicate `featuredProjects` inline config (`DEBT-01`) into `projects` (`home_sort_order`, `metrics`, `tools`, `surfaceBg`, `accentColor`). |
| `src/data/caseStudies.ts` (`CASE_STUDIES_BY_SLUG`) | 9 detailed multi-chapter case studies | `case_studies` (`project_id` FK) | Each record migrates `facts`, `cover`, `outcomes`, `chapters[]`, and `reflection`. Initial seed populates **both** `draft_data` and `published_data` cleanly (`version = 1`). |
| `WorkArchivePage.vue` (`categories`, `allPins`) | 6 categories + 22 pin records | `project_categories`, `archive_pins` | Migrate all 22 pins (`DEBT-02`). Prompt admin review after migration on legacy healthcare/experiment pin wording (`#4`, `#12`, `#19`). |
| `index.html` + `router/index.ts` | 5 base route SEO records | `seo_metadata` | `/`, `/about`, `/work`, `/work/archive`, `/work/:slug`. |
| `public/images/*.png|jpg` + external Unsplash principle URLs | ~7 local assets + 7 Unsplash images | `portfolio-media` bucket + `media_assets` table | Upload local portraits & studio photos cleanly via one-time migration script; keep legacy `/images/*` static fallback URLs intact until confirmed served from Storage. |
| `public/Midhun_M_Resume.pdf` | 1 active PDF | `portfolio-resumes` bucket + `resume_documents` | Upload `Midhun_M_Resume.pdf` as `v1` (`is_active = true`). Keep static `public/Midhun_M_Resume.pdf` fallback during transition. |

---

## 2. Idempotent Seeding Strategy (One-Time Seed CLI Script)

Run strictly locally by administrator using temporary local `SUPABASE_SERVICE_ROLE_KEY` via **non-committed Node migration script** (`scripts/seed-supabase.mjs` with `NODE_ENV` guard and zero keys committed):

1. **Step 1 — Upload Media & Résumé Assets**:
   - Upload `public/images/*.png`, `hero-gradient-blue.jpg`, and `public/Midhun_M_Resume.pdf` into Supabase Storage buckets (`portfolio-media`, `portfolio-resumes`).
   - Record canonical public CDN URLs & dimensions into `media_assets` & `resume_documents` (`ON CONFLICT (object_path) DO NOTHING`).
2. **Step 2 — Upsert Normalized Content Tables**:
   - Upsert `project_categories`, `projects` (`ON CONFLICT (slug) DO UPDATE`), `case_studies`, `archive_pins`, `personal_sections`, `experience_items`, `capability_groups`, `tool_categories`, `credential_items`, `impact_metrics`, `social_links`, `site_settings`, and `seo_metadata`.
   - Set initial rows to `status = 'published'`, `is_visible = true`, `draft_data = payload`, `published_data = payload`, `has_unpublished_changes = false`.
3. **Step 3 — Snapshot Initial Revisions**:
   - Insert `version_number = 1` entries into `content_revisions` (`change_note = 'Initial migration from static TypeScript data'`) so rollback history starts from day one.
4. **Step 4 — Purge Privileged Key**:
   - Never add `SUPABASE_SERVICE_ROLE_KEY` to `.env` or `VITE_*`; delete temporary terminal export immediately after seed completion.

---

## 3. Zero-Downtime Public Hydration Strategy (Frontend Transition)

To ensure **zero flash of empty content** and **zero broken deploys** while switching the public site from static files to Supabase:

1. **Dual-Source Hydrating Store (`src/services/portfolioService.ts`)**:
   - Synchronous initial state defaults cleanly to current typed constants (`PERSONAL_CONTENT`, `WORKS_CONTENT`, `CASE_STUDIES_BY_SLUG`, `FOOTER_CONTENT`).
   - On app bootstrap (`main.ts` / route setup), fetch published Supabase views (`v_published_*`) asynchronously in parallel using `Promise.allSettled`.
   - Whenever Supabase returns valid published data (validated lightly against shape guards), merge smoothly into reactive state cleanly; if Supabase is unreachable or unconfigured (`VITE_SUPABASE_URL` absent in offline dev), gracefully stay on static fallback!
2. **GSAP / ScrollTrigger Refresh Safety**:
   - Ensure dynamic data updates occurring after mount invoke `nextTick(() => ScrollTrigger.refresh())` inside pinned scroll components (`PersonalSelectedWorks.vue`, `ScrollStatementSection.vue`, `PersonalIdentity.vue`) — OR await initial `portfolioService.hydrate()` inside `PageLoader.vue` window (`min 1.2s` already covers network hydration cleanly before animations initialize!). *Hydrating inside `PageLoader` before initial mount reveals sections cleanly without mid-animation DOM layout shifts!*
