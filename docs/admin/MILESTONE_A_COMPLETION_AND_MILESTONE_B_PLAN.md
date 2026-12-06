# Milestone A Completion Report & Milestone B Implementation Plan

**Project:** `midhy-portfolio-v2` (Personal Design Portfolio + Admin CMS)  
**Branch:** `feature/admin`  
**Status:** Milestone A Finalized (2 post-seed deletion-protection checks deferred to Milestone B); Milestone B Ready for Approval  

---

## Part I — Milestone A Completion Report

### 1. Provisioned Backend & Authentication Hardening
- **Supabase Project:** `midhy-portfolio` (`ap-south-1`, Mumbai).
- **Project Endpoint:** `https://qyamdhztbktqdmzxbpfg.supabase.co`
- **Auth Configuration:**
  - Public Signups disabled (**Signups OFF**).
  - TOTP MFA enrolled and verified (`AAL2`) for the allowlisted owner account.
  - Only `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` (`sb_publishable_...`) are configured in `.env.local` (verified excluded from Git tracking via `.gitignore`). No `service_role` keys, secret keys, JWTs, or database passwords are stored in client files or committed to Git.

### 2. Database Schema, RLS, Storage & RPC Migrations (`001`–`005`)
All five SQL migrations are in place and applied:
1. `supabase/migrations/001_initial_schema.sql`: 18 RLS-enabled tables, fail-closed `REVOKE ALL`, `RESTRICT` foreign keys on published references, `content_revisions.metadata_snapshot`, and `audit_content_dml()` trigger coverage.
2. `supabase/migrations/002_rls_policies_and_views.sql`: `is_admin()`, `is_admin_mfa()`, `is_media_asset_protected()`, `is_storage_object_protected()`, column-level grants, and 14 `security_invoker` `v_published_*` views.
3. `supabase/migrations/003_storage_buckets_and_policies.sql`: 4 storage buckets and RLS policies (`portfolio-media-published`, `portfolio-media-drafts`, `portfolio-resumes`, `portfolio-resumes-drafts`), enforcing `5 MiB` image limits, `10 MiB` PDF limits, and no `FOR UPDATE` storage policies.
4. `supabase/migrations/004_cms_workflows_and_audit_rpc.sql`: 11 security-definer workflow RPCs (`publish_content`, `unpublish_content`, `archive_content`, `delete_content`, `discard_draft`, `restore_revision`, `reorder_items`, `delete_media_asset`, `activate_resume`, `retire_resume`, `log_admin_event`).
5. `supabase/migrations/005_security_privilege_fix.sql`: `REVOKE TRUNCATE` across all 14 `v_published_*` views while preserving read-only `SELECT`.

### 3. Live Validation & Security Verification Results
- **Local PostgreSQL 16 Verification:** Executed `rls_negative_security_tests.sql` across Suites `0`–`4` cleanly with local storage compatibility including `storage.protect_delete()` trigger behavior.
- **Hosted Supabase SQL Validation (`011_security_validation_v4`):** Executed `supabase/tests/rls_negative_security_tests.sql` remotely; returned one `set_config` result row with zero SQL errors and exited via `ROLLBACK`.
- **Hosted Authentication, MFA & Storage API Validation (`Run ID: sec_api_test/1796494320014_4a36c3`):**
  - Email / password authentication: **PASSED**
  - `admin_users` allowlist check: **PASSED**
  - Session `AAL1` assurance: **PASSED**
  - TOTP authenticator enrollment: **PASSED**
  - Session `AAL2` elevation: **PASSED**
  - Hosted Storage API integration suite (`storage_api_integration_tests.mjs`): **19 PASSED, 0 FAILED, 2 SKIPPED**

### 4. TOTP QR Compatibility Fixes & Manual Authenticator Fallback
During live hosted MFA validation, GoTrue `/auth/v1/factors` returned a `200` JSON payload (`topLevelKeys: ["id", "type", "friendly_name", "totp"]`, `totpKeys: ["qr_code", "secret", "uri"]`) whose `totp.qr_code` began with an XML declaration (`xml_prolog_svg`, 321,600 bytes).
- **QR Normalization & XSS Hardening (`supabase/tests/local_auth_storage_harness.mjs`):** `normalizeTotpQrCode()` strips optional UTF-8 BOM, `<?xml ...?>` prologs, `<!DOCTYPE ...>` declarations, and leading HTML comments before validating `<svg ...>...</svg>`, while preserving strict `UNSAFE_SVG_PATTERN` sanitization (rejecting scripts, event handlers, foreign objects, external links, and javascript/data/http URLs).
- **Manual Setup Key Fallback & Stale Factor Cleanup:** Added a masked, copy-ready, session-only manual setup key (`totp.secret`) fallback in the enrollment UI and handled stale `unverified` TOTP factors cleanly before re-enrolling.
- **Unit Test Coverage:** Verified via `node --test supabase/tests/local_auth_harness.test.mjs`.

### 5. Explicitly Deferred Checks (Pending Milestone B Content Seeding)
Two checks in `storage_api_integration_tests.mjs` were intentionally skipped (`2 SKIPPED`) because the remote database has not yet been seeded with live portfolio content or an active résumé:
1. `DELETE` denial protection for a **referenced published media object** (`TEST_PROTECTED_MEDIA_PATH`).
2. `DELETE` denial protection for an **active résumé PDF** (`TEST_ACTIVE_RESUME_PATH`).

Both checks must be executed against seeded live records immediately after the Milestone B seed script completes.

### 6. Local Harness Shutdown & Secret Hygiene
- The temporary loopback harness (`http://127.0.0.1:54399`) has been shut down; in-memory `AAL1`/`AAL2` sessions and credentials were wiped on exit.
- Port `54399` is confirmed closed with zero harness processes running.
- `.env.local` contains only `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` and is git-ignored via `.gitignore`.

---

## Part II — Milestone B Implementation Plan (Awaiting Explicit Approval)

Milestone B connects the public portfolio frontend to the verified Supabase backend in read-only mode, migrates existing portfolio content into Supabase, and executes the two deferred deletion-protection tests against seeded data — **without touching Milestone C/D/E admin auth routes or changing any public visual design, layout, typography, or GSAP animations**.

### Step B.1 — Package Installation (Requires User Approval)
Install client runtime dependencies needed for typed public Supabase hydration and payload validation:
- `@supabase/supabase-js` — Supabase REST/Storage client for public `v_published_*` queries.
- `zod` — Runtime response validation before passing Supabase rows into Vue components or fallback logic.
*(Note: `reka-ui` for accessible admin primitives remains deferred to Milestone D when admin UI components are introduced.)*

### Step B.2 — Production Hosting CSP & Header Updates
Update `Content-Security-Policy` in all three static hosting configurations so browser requests to the hosted Supabase project succeed under `connect-src`:
- `vercel.json`
- `netlify.toml`
- `public/_headers`

Exact `connect-src` update:
```text
connect-src 'self' https://qyamdhztbktqdmzxbpfg.supabase.co wss://qyamdhztbktqdmzxbpfg.supabase.co;
```
All other strict directives (`default-src 'self'`, `script-src 'self'`, `object-src 'none'`, `base-uri 'self'`, `form-action 'self'`, `frame-ancestors 'none'`, `upgrade-insecure-requests`, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, `Permissions-Policy`) remain intact.

### Step B.3 — Dual Supabase Client Architecture (`src/lib/supabaseClient.ts`)
Because base CMS tables require `is_admin_mfa()` (`aal2`) while public views (`v_published_*`) serve anonymous visitors:
- Create an **anonymous non-persisted public client** (`auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false }`) dedicated strictly to reading `v_published_*` views and public storage URLs (`portfolio-media-published`, `portfolio-resumes`).
- Keep the future admin client strictly isolated under a distinct `storageKey: 'midhy-admin-auth'` so an active admin browser session never alters public view queries or leaks draft records into public views.
- Read configuration exclusively from `import.meta.env.VITE_SUPABASE_URL` and `import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY`, failing cleanly into static fallback mode when unconfigured.

### Step B.4 — Zod Schema Validation & Public Portfolio Service (`src/services/portfolioService.ts`)
- Define strict `zod` schemas matching all 14 `v_published_*` views (`v_published_site_settings`, `v_published_social_links`, `v_published_seo_metadata`, `v_published_personal_sections`, `v_published_impact_metrics`, `v_published_experience_items`, `v_published_capability_groups`, `v_published_tool_categories`, `v_published_credential_items`, `v_published_project_categories`, `v_published_projects`, `v_published_case_studies`, `v_published_archive_pins`, `v_published_active_resume`) alongside typed mappers preserving the exact shapes expected by existing components (`src/data/portfolioData.ts`, `src/data/caseStudies.ts`).
- Hydrate published CMS data during `src/components/common/PageLoader.vue` / app startup with a **zero-regression static fallback**: if offline, unconfigured, or invalid per Zod, immediately fall back to bundled static data so `PageLoader.vue` completes cleanly before GSAP `ScrollTrigger` measurements run.
- Keep `{{ }}` Vue template rendering everywhere (never `v-html` or `innerHTML`) and validate external URLs (`http:` / `https:` only) with `rel="noopener noreferrer"`.

### Step B.5 — Idempotent Content Migration & Post-Seed Security Verification
1. Author a one-time idempotent migration script (`scripts/seed-supabase.mjs`) using a **transient** `SUPABASE_SERVICE_ROLE_KEY` passed only via command-line environment variable (never saved to `.env*`, client code, or Git).
2. Upload all public portfolio media assets (`portfolio-media-published`) and `public/Midhun_M_Resume.pdf` (`portfolio-resumes`, `is_active = true`), compute SHA-256 checksums, and upsert published records across portfolio sections, featured/selected projects, all 9 case studies from `src/data/caseStudies.ts`, archive pins from `src/data/portfolioData.ts`, site settings, and SEO metadata with initial `v1` snapshots in `content_revisions` and `audit_logs`.
3. Immediately clear the transient `SUPABASE_SERVICE_ROLE_KEY` from shell environment after seeding.
4. **Execute the 2 deferred `storage_api_integration_tests.mjs` deletion-protection checks** against a real seeded published project cover (`TEST_PROTECTED_MEDIA_PATH`) and the seeded active résumé PDF (`TEST_ACTIVE_RESUME_PATH`).
5. Verify parity between the live hydrated site and static fallback across desktop and mobile (`npm run type-check`, `npm run test:security`, `npm run build`, and visual/console verification).
