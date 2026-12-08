# Phase D.4.4 — Featured & Homepage Manager Implementation Report

**Status:** `D4_4_INTERFACE_AND_READ_ONLY_VERIFICATION_PASS` (Manual Operator Verification `13/13 PASS`; Automated `100/100 PASS`; Pending Atomic Homepage DB Workflow in D.4.4.1)  
**Branch:** `feature/admin`  
**Release Gate:** `VITE_ENABLE_ADMIN_MUTATIONS=false` (Locked in `.env.local`, `.env.example`, and compiled `dist/`)  
**Scope:** Featured & Homepage Manager (`/admin/featured`) + D.4.1 Closure + Phase D.5 Media Upload Requirements

---

## 1. D.4.1 Final Closure
Phase D.4.1 was closed with verdict `D4_1_PROJECTS_MANAGER_COMPLETE` (`14/14` manual functional PASS, `8/8` manual visual PASS, `96/96` automated tests PASS) in [`PHASE_D4_1_PROJECTS_MANAGER_REPORT.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/PHASE_D4_1_PROJECTS_MANAGER_REPORT.md) and [`IMPLEMENTATION_ROADMAP.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/IMPLEMENTATION_ROADMAP.md).

---

## 2. Source Contract Audit Findings

1. **Featured Project Assignment (Migration `010`):**
   - **Draft (`is_featured`):** Updated strictly via `assign_featured_project_draft_guarded` (`assignFeaturedProjectDraft`), which validates dual-record concurrency tokens (`40001`), rejects archived targets (`22023`), rejects duplicate assignment (`NO_OP_FEATURED`), and preserves `draft_data` / `published_data`.
   - **Live (`published_is_featured`):** Promoted strictly via `publish_featured_project_guarded` (`publishFeaturedProject`), which atomically swaps `published_is_featured`, requires `is_featured = true`, `status = 'published'`, and `published_is_visible = true`, validates dual-record concurrency tokens, and leaves unrelated `draft_data` unpublished.
   - **Zero Featured State:** Supported at rest; no standalone "clear featured without assigning another" RPC exists in Migration `010`, so no unsupported clear button was added.
2. **Homepage Selection & Ordering (`is_home_selected`, `home_sort_order`):**
   - **Public Selector (`usePortfolioData.ts`):** Filters `project.isHomeSelected` (no hardcoded cap; currently 4 in hosted baseline) and sorts ascending by `project.homeSortOrder`, rendering `homeShowcase` metadata when present.
   - **Draft Mutation:** `save_draft_guarded` persists `p_extra.is_home_selected` and `p_extra.home_sort_order` while preserving `draft_data` (`homeShowcase`, `caseStudy`) verbatim; `reorder_items_guarded(p_column => 'home_sort_order')` updates draft homepage ordering across affected projects with per-record concurrency tokens.
   - **Homepage Publication Limitation:** Migration `010` does **not** include a dedicated multi-record atomic `publish_homepage_projects_guarded` RPC. Homepage metadata publishes per project through `publish_content_guarded` (`publishCmsRecord`). To prevent accidental publication of unrelated draft edits, [`AdminFeaturedPage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/pages/AdminFeaturedPage.vue) inspects `hasUnrelatedNonHomepageChanges()` and blocks homepage publication whenever unrelated draft changes exist, directing the operator to `/admin/projects?record=<uuid>`. A future reviewed Migration `011` (`publish_homepage_projects_guarded`) is recommended if multi-record atomic homepage publication is desired.

---

## 3. Implementation Summary & Files Created/Modified

| File | Purpose |
|---|---|
| [`src/admin/pages/AdminFeaturedPage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/pages/AdminFeaturedPage.vue) | Featured & Homepage Manager (Sections A–C: Featured handoff, Homepage selection/ordering, Read-only arrangement preview) |
| [`src/admin/services/adminContentService.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/services/adminContentService.ts) | Added `_meta.homeSelected` / `_meta.homeSortOrder` diffing, `hasHomepageMetadataChanges()`, and `hasUnrelatedNonHomepageChanges()` |
| [`src/router/index.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/router/index.ts) | Lazy `/admin/featured` route with `requiresAdminAuth: true` |
| [`src/admin/layouts/AdminLayout.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/layouts/AdminLayout.vue) | Unlocked `Featured & Homepage` (`Star` icon) under `Work`; kept `Archive Pins`, `Case Studies`, `Media Library`, `Résumé PDF` locked |
| [`tests/milestone_d_phase4_4_featured_homepage_manager.test.mjs`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/tests/milestone_d_phase4_4_featured_homepage_manager.test.mjs) | Automated behavioral & wiring tests for Phase D.4.4 |
| [`docs/admin/PHASE_D4_1_PROJECTS_MANAGER_REPORT.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/PHASE_D4_1_PROJECTS_MANAGER_REPORT.md) | Recorded `D4_1_PROJECTS_MANAGER_COMPLETE` |
| [`docs/admin/IMPLEMENTATION_ROADMAP.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/IMPLEMENTATION_ROADMAP.md) | Updated D.4.1 closure, D.4.4 status, and Phase D.5 Media Upload requirements |

---

## 4. Verification Results

### Sequential Commands (Node `v24.23.0`)
- `npm run type-check`: **EXIT 0** (`1s`).
- `npm run test:security`: **EXIT 0** (`2s`, `0` warnings).
- `node --test --test-timeout=30000 tests/*.test.mjs supabase/tests/*.test.mjs`: **EXIT 0**, **`100/100` PASS**, `0` fail, `0` skipped, `0` cancelled (`7s`).
- `npm run build`: **EXIT 0** (`6s`, `vite build` `5.33s`), `AdminFeaturedPage` chunk `28.29 kB` (gzip `7.67 kB`), `VITE_ENABLE_ADMIN_MUTATIONS:"false"` verified in `dist/assets/recordIdentity-*.js`.

### Responsive Visual & Shared Admin Regression (Mocked AAL2 + Locked Gate)
- Unauthenticated `/admin/featured` redirects to `/admin/login`.
- Verified `1920x1080`, `1440x900`, `1280x800`, `1024x768`, `768x1024`, `390x844`, `320x568` in Light & Dark themes: `overflow: 0`, `consoleErrors: []`, `pageErrors: []`, `gateBanner: true`, `previewCards: 8` (`4` live + `4` draft).
- Verified all 10 admin routes (`/admin/dashboard`, `/admin/personal`, `/admin/experience`, `/admin/skills`, `/admin/credentials`, `/admin/seo`, `/admin/settings`, `/admin/categories`, `/admin/projects`, `/admin/featured`): all `overflow: 0`.
- **Screenshots:** `preview/d4_4_featured_1440_light.png`, `preview/d4_4_featured_1440_dark.png`, `preview/d4_4_featured_768_tablet.png`, `preview/d4_4_featured_390_mobile.png`, `preview/d4_4_homepage_arrangement.png`.

### Hosted Read-Only Parity
- `PUBLIC_API_AND_HYDRATION_ISOLATION_PASS`: `14/14` published views, `97` rows, `hydrationSource: "supabase"`, `anonBaseDraftColumnStatus: 401`, `anonViewDraftColumnStatus: 400`.
- `v_published_projects` baseline verified: `9` projects, featured = `payment-platform` (`285d1cf6-101d-5d8a-a1c9-1a3f66d2d5e7`), homepage order = `1: payment-platform`, `2: product-design-system`, `3: hospitality-booking-flow`, `4: this-portfolio`.
- Public routes `/`, `/work`, `/work/payment-platform`, and `/admin/featured` all returned `HTTP 200` on `http://127.0.0.1:4173/`.

---

## 5. Manual Operator Read-Only Verification Instructions
1. Open `http://127.0.0.1:4173/admin/featured` (confirm unauthenticated redirect to `/admin/login`), sign in, and complete TOTP MFA (AAL2).
2. Confirm the **Read-Only Safe Mode** banner is visible and all mutating actions (`Assign Draft Featured`, `Publish Featured Handoff`, `Add to Homepage`, `Remove`, homepage reorder arrows, `Publish Home`) remain disabled.
3. Verify `Payment platform` appears as both Live Featured and Draft Featured (`Live & Draft Aligned`), and the 4 homepage projects appear in order `1..4` in both the Draft Queue and Section C Preview.
4. Test search/category filtering, Diff preview modal, `Open in Projects` navigation (`/admin/projects?record=<uuid>`), Light/Dark themes, and mobile/tablet layouts.
