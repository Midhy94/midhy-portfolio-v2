# Milestone D — Phase D.0 & Phase D.1 Implementation Record (`PHASE_D0_D1_FOUNDATION.md`)

**Branch:** `feature/admin`  
**Node / Tooling:** `v24.23.0` (`npm run type-check`, `npm run test:security`, `npm run build`, PostgreSQL 16 local negative harness)  
**Scope Completed:** Phase D.0 (Local Proposed SQL Safeguards + Negative Verification) & Phase D.1 (Isolated Admin Authentication, Mandatory AAL2 MFA Gate & Placeholder Dashboard)  
**Interactive Gate Status:** **Phase D.0 Stage 4 hosted execution (`030` -> `007` -> `031` -> `024` -> `023`) and Phase D.1/D.2 live verification completed (`69/69` tests green).**

---

## Part I — Phase D.0: Core Publishing & Content Policy Preparation

### 1. Core Protected Schema Records (`007_d0_core_publishing_safeguards.sql`)
*Status: Executed and verified on hosted Supabase (`midhy-portfolio`, `ap-south-1`): `030` = `READY_FOR_STAGE4_D0_MIGRATION`, `007` committed, `031` = `D0_SAFEGUARDS_VERIFIED_ACTIVE`, `024` = `21/21 PASS`, `023` = `BASELINE_RESTORED`, and `6/6` manual live checks passed.*

- **Schema Audit Basis:** Cross-referenced [`src/schemas/portfolioSchemas.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/schemas/portfolioSchemas.ts) and [`src/services/portfolioService.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/services/portfolioService.ts):
  1. `public.site_settings` singleton (`id = 1`) — required unconditionally for header, footer, availability badge, hero palettes, and 404 copy.
  2. All **11** `public.personal_sections` keys — `hero`, `statement`, `identity`, `philosophy`, `legacy`, `career_bridge`, `about_hero`, `about_story`, `works_hero`, `works_bridge`, `archive_hero` — all 11 are required to produce a non-empty published `personal_sections` snapshot (`hydratePortfolioContent()` degrades gracefully to static fallback on missing required sections).
- **Database Enforcements Implemented in [`007_d0_core_publishing_safeguards.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/007_d0_core_publishing_safeguards.sql):**
  - Helper `public._is_protected_core_section(TEXT)` identifies the 11 protected `section_key` identifiers.
  - Revokes `UPDATE (section_key)` on `public.personal_sections` from `authenticated` so core keys cannot be renamed out of protection.
  - Trigger `guard_core_records_immutable()` (`trg_site_settings_core_guard`, `trg_personal_sections_core_guard`) blocks `DELETE`, `status` demotion (`archived` / `unpublished`), and toggling `is_active = false` on `site_settings` (`id = 1`) or protected `personal_sections`, while preserving full `draft_data` edits and `publish_content()` updates.
  - Hardens `unpublish_content(p_table TEXT, p_id TEXT)` and `delete_content(p_table TEXT, p_id TEXT)` (for `AAL2` admins) with explicit SQLSTATE `42501` guards on singleton `site_settings` and protected `personal_sections`, while leaving `projects`, `case_studies`, `archive_pins`, `seo_metadata`, and non-core items fully publishable/unpublishable/deletable.
  - Hardens `restore_revision(...)` to preserve `004` JSON return shape (`'table'`, `'id'`, `'restored_version'`, `'loaded_into': 'draft'`) while rejecting `admin_users` or malformed `revision_number` targets cleanly.
- **Expected Hosted Impact & Rollback:**
  - Zero downtime or public view (`v_published_*`) changes. Only tightens `DELETE` / `unpublish` / key-rename invariants on `1` `site_settings` row and `11` `personal_sections` rows.
  - Rollback (if ever needed after future remote execution): drop `trg_site_settings_core_guard` and `trg_personal_sections_core_guard`, re-run previous `unpublish_content`/`delete_content`/`restore_revision` definitions from `004`, and re-grant `UPDATE (section_key)` if desired.
- **Local Verification:** Verified against local PG 16 via [`supabase/tests/d0_core_publishing_safeguards.test.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/tests/d0_core_publishing_safeguards.test.sql) (`D0_SAFEGUARDS_PASS`: 11 assertions) and existing `supabase/tests/rls_negative_security_tests.sql` (`Suites 0–4 PASS`).

### 2. Operational Content, Fallback & Security Policies
1. **Static Fallback & Removal Procedure:**
   - Static defaults in `src/data/staticContentCatalog.ts`, `portfolioData.ts`, and `caseStudies.ts` remain compiled inside client JS chunks for Frame-0 paint and DB outage resilience.
   - **Operational rule:** Unpublishing or deleting content in Supabase prevents dynamic hydration from displaying it, but **does NOT purge historical copy embedded in built JS bundles or CDN/browser caches**. If sensitive or legal removal is required, the administrator must remove/edit the entry in `staticContentCatalog.ts`, deploy a fresh production build (`npm run build`), and purge CDN HTML caches.
2. **Summary-Only Project Pages (`CaseStudyPage.vue` without published `case_studies`):**
   - [`CaseStudyPage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/pages/CaseStudyPage.vue) renders project summary data when a `projects` row is published without a matching `case_studies` row (exposing zero chapters). Milestone D editors will surface a clear warning banner when publishing a project without an active case study, and allow explicit SEO `noindex` toggling in D.3/D.4.
3. **Browser Session Storage & XSS Tradeoff:**
   - Public visitor client (`getPublicSupabaseClient()`) continues using `persistSession: false` and `autoRefreshToken: false` with zero stored credentials.
   - Admin client (`getAdminSupabaseClient()`) isolates authenticated sessions under `storageKey: 'midhy-admin-auth'`. Because browser `localStorage` is readable by same-origin scripts, CSP (`script-src 'self'`, `object-src 'none'`, Zod `jitless: true`, zero `v-html`/`innerHTML` across `src/` and `src/admin/`) is enforced as a mandatory defense-in-depth invariant verified on every build via `npm run test:security`.
4. **Audit Logging Scope (Supabase Free Plan & Security Boundaries):**
   - Client UI records explicit AAL2 `login` and `logout` events via the AAL2-gated `log_admin_event` RPC only (best-effort, non-blocking). Failed anonymous logins or unverified `admin_users` rejections do **not** bypass RLS to write into `admin_audit_logs`; server-side Supabase Auth logs capture rejected credentials without expanding attack surface.

---

## Part II — Phase D.1: Isolated Admin Authentication & Route Foundation

### 1. Bundle, Route, Style & Runtime Isolation
- **Routes Added ([`src/router/index.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/router/index.ts)):**
  - `/admin` (redirects to `/admin/dashboard`)
  - `/admin/login` ([`AdminLoginPage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/pages/AdminLoginPage.vue))
  - `/admin/mfa` ([`AdminMfaPage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/pages/AdminMfaPage.vue))
  - `/admin/dashboard` ([`AdminDashboardPage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/pages/AdminDashboardPage.vue))
- **Zero Public Impact:**
  - Route components and [`createAdminRouteGuard`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/router/adminRoutes.ts) are imported dynamically inside `router.beforeEach` **only** when `isAdminLocation(to)` matches (`/admin` or `/admin/*`).
  - [`vite.config.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/vite.config.ts) splits `reka-ui` into `vendor-admin-ui` (`5.23 kB` lazy chunk), and Sass `--adm-*` tokens ([`_admin-tokens.scss`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/styles/_admin-tokens.scss)) are imported solely inside `.admin-shell` admin SFCs. Public `/` loads **0 bytes** of admin code or styles.
  - [`src/App.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/App.vue) gates `PageLoader`, `CurtainsWipe`, `GlowCursor`, `SiteHeader`, `SiteFooter`, `Lenis`, and public `hydratePortfolio()` behind `!isAdminRoute`. Entering `/admin*` immediately disposes Lenis (`destroySmoothScroll()`), clears stray `body` overflow, and skips public `CurtainsWipe` animations.
- **SEO Isolation ([`src/utils/seoManager.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/utils/seoManager.ts)):** All `/admin` and `/admin/*` paths automatically emit `<meta name="robots" content="noindex, nofollow">` with `canonicalUrl: null` and zero public case-study OG/Twitter tags.

### 2. Authentication, Allowlist & Mandatory AAL2 MFA Architecture
- [`src/admin/composables/useAdminAuth.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/composables/useAdminAuth.ts):
  - Singleton reactive state (`readonly` refs, `ensureInitialized()` promise lock preventing duplicate boot races, `latestEvalPromise` supersession coalescing so async `INITIAL_SESSION` / `TOKEN_REFRESHED` events never resolve an earlier evaluation to stale `'anonymous'`, expiry re-validation on route re-entry, and `disposeAdminAuthListeners()`).
  - Evaluates expired sessions -> `'anonymous'`.
  - Enforces `admin_users` allowlist check (`user_id`, `role === 'owner'`, `is_active === true` protected by `admin_users_select_self` RLS). Unauthorized or inactive logins are immediately signed out and shown the generic message `'Invalid credentials or unauthorized account.'`.
  - Checks `mfa.listFactors()` (`verified` TOTP metadata only; zero `qr_code`/TOTP secrets accessed or stored) and `mfa.getAuthenticatorAssuranceLevel()`:
    - No verified TOTP factor -> `'mfa_missing_factor'` (fails closed with clear guidance; **never** resets, overwrites, or replaces existing live MFA factors).
    - Verified factor + `aal1` -> `'mfa_required'`, holding protected routes closed until 6-digit `mfa.challenge()` + `mfa.verify()` + `refreshSession()` confirm `aal2` (`'authenticated_aal2'`).
- [`src/admin/components/AdminBrandLogo.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/components/AdminBrandLogo.vue):
  - Reuses the exact vector wordmark (`Logo.svg`, `viewBox="0 0 1915 317"`) and monogram (`icon.svg`, `viewBox="0 0 754 277"`) from [`SiteHeader.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/components/common/SiteHeader.vue) across [`AdminAuthShell.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/components/AdminAuthShell.vue) (Login & MFA), [`AdminDashboardPage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/pages/AdminDashboardPage.vue), and the D.2 sidebar branding foundation (`wordmark` / `icon` / `responsive`), preserving exact proportions, light/dark `currentColor` adaptability, and terracotta `#B84A27` dot.
- [`src/admin/router/adminRoutes.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/router/adminRoutes.ts):
  - `sanitizeAdminRedirect()` prevents open redirects (`https://`, `//`, `/admin\`, auth loop targets `/admin`, `/admin/login`, `/admin/mfa`, CRLF injection).
  - Unauthenticated or `AAL1`-only access to `/admin` or `/admin/dashboard` fails closed before mounting protected dashboard components.
