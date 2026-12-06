# Supabase Foundation Execution Guide — Milestone A

**Project Name:** `midhy-portfolio`  
**Region:** South Asia (Mumbai) (`ap-south-1`)  
**Plan:** Free  
**Active Git Branch:** `feature/admin`  
**Production Branch:** `development`  

> [!IMPORTANT]
> Run every SQL step carefully in the exact order documented below inside the **Supabase Dashboard → SQL Editor** for `midhy-portfolio`. Never store the `service_role` secret key or database password in frontend files, `.env.local`, or Git.

---

## 1. Pre-Execution Supabase Dashboard Security Configuration

Configure Auth settings **before** provisioning your admin user or exposing keys locally:

1. Open **Supabase Dashboard** → project **`midhy-portfolio`**.
2. Go to **Authentication → Sign In / Providers → Email**:
   - **Enable Email provider:** ON.
   - **Allow new users to sign up:** **OFF** *(critical: disables public self-registration)*.
   - **Confirm email:** ON.
   - **Minimum password length:** `14`+ recommended.
3. Go to **Authentication → Multi-Factor Authentication**:
   - **App Authenticator (TOTP):** **ON** *(enroll + challenge)*.
4. Go to **Authentication → URL Configuration**:
   - **Site URL:** your production site URL (e.g. `https://your-production-domain.vercel.app`) — or `http://localhost:5173` during initial local admin setup.
   - **Redirect URLs:** add:
     - `http://localhost:5173/admin/**`
     - `https://<your-vercel-preview-or-prod-domain>/admin/**`
5. Go to **Project Settings → API Keys**:
   - Copy **Project URL** (`https://<project-ref>.supabase.co`) -> `VITE_SUPABASE_URL`
   - Copy **Publishable key** (`sb_publishable_...` / public key) -> `VITE_SUPABASE_PUBLISHABLE_KEY`
   - Place them **only** in your git-ignored `.env.local` file (see [`.env.example`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/.env.example)).
   - **NEVER** copy `service_role`, `sb_secret_*`, or database passwords into `.env.local` or any `VITE_*` variable.

---

## 2. Exact SQL Migration Execution Order

Run each SQL file cleanly in **SQL Editor → New Query**, waiting for `Success. No rows returned` (or expected query notices) before moving to the next:

| Order | File | Purpose |
| :--- | :--- | :--- |
| **1** | [`supabase/migrations/001_initial_schema.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/001_initial_schema.sql) | Creates `pgcrypto`, triggers (`handle_updated_at`, `handle_draft_dirty_flag`, `audit_content_dml`), all 18 tables with strict `published_*` projection columns, check constraints, unique partial indexes, and 12 indexes. |
| **2** | [`supabase/migrations/002_rls_policies_and_views.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/002_rls_policies_and_views.sql) | Creates `is_admin()` & `is_admin_mfa()`, enables RLS across all 18 tables, restricts `anon` to published columns only, restricts `authenticated` mutations to draft-only columns (blocking direct publish/audit forgery), and creates all 14 `security_invoker` `v_published_*` views. |
| **3** | [`supabase/migrations/003_storage_buckets_and_policies.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/003_storage_buckets_and_policies.sql) | Provisions `portfolio-media-published` (`public=true`, 5 MiB images), `portfolio-media-drafts` (`public=false`, 5 MiB images), `portfolio-resumes` (`public=true`, 10 MiB active PDF), and `portfolio-resumes-drafts` (`public=false`, 10 MiB draft/archived PDFs), enforcing `is_admin_mfa()`. |
| **4** | [`supabase/migrations/004_cms_workflows_and_audit_rpc.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/004_cms_workflows_and_audit_rpc.sql) | Creates atomic `SECURITY DEFINER` RPCs (`publish_content`, `unpublish_content`, `archive_content`, `delete_content`, `discard_draft`, `restore_revision`, `reorder_items`, `delete_media_asset`, `activate_resume`, `retire_resume`, `log_admin_event`) gated strictly on `is_admin_mfa()` with draft media containment checks. |
| **5** | [`supabase/migrations/005_security_privilege_fix.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/005_security_privilege_fix.sql) | Revokes unnecessary default `TRUNCATE` privileges inherited by all 14 `v_published_*` views from schema defaults while preserving `SELECT`. *(Already manually applied to the remote Supabase project after migrations `001`–`004`.)* |
| **6** | [`supabase/migrations/006_service_role_permission_fix.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/006_service_role_permission_fix.sql) | Stage 1 least-privilege `service_role` grant/revoke fix: revokes leftover `TRUNCATE` & write grants across all 18 tables + 14 views, keeps `public.admin_users` zero-access and `INSERT` revoked until Stage 2 seeding, grants strictly `SELECT` on 17 preflight tables + 14 `v_published_*` views, and asserts effective privileges & column-level boundaries transactionally. *(Applied remotely via `015_service_role_permission_fix` and verified read-only via `016_service_role_permission_verification`: `PASS`.)* |

---

## 3. First Administrator Provisioning Procedure

Complete these steps immediately after Migration 4:

1. In **Supabase Dashboard → Authentication → Users**:
   - Click **Add user → Create new user**.
   - Enter your administrator email (`ADMIN_EMAIL`) and a strong unique password from your password manager.
   - Check **Auto Confirm User** and click **Create user**.
2. Open **SQL Editor → New Query** and paste [`supabase/admin_provisioning.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/admin_provisioning.sql).
   - Manually replace the `'ADMIN_EMAIL'` placeholder inside the SQL Editor tab with your Auth account email, then click **Run** (do **not** commit your email or secrets to Git).
   - Verify the trailing `SELECT` confirms `role = 'owner'`, `is_active = true`, `email_confirmed = true`, and `verified_totp_factors = 0`.
3. **(Completed in Milestone B Admin Login UI)** On your first sign-in to `/admin/login`, you will scan the TOTP QR code with your authenticator app (1Password / Google Authenticator / Authy), elevating your session from `aal1` to `aal2` and bringing `verified_totp_factors` to `1`.

---

## 4. Negative Security Test Verification (Two-Part Procedure)

### Part A — Database SQL & RLS Validation (`SQL Editor`)

Open a **fresh, empty** **SQL Editor → New Query** tab (avoid leaving prior SQL statements or running a partial line selection inside `DO $$ ... $$;` blocks) and run [`supabase/tests/rls_negative_security_tests.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/tests/rls_negative_security_tests.sql).

- **Remote Execution Record (`011_security_validation_v4`):** Executed in the hosted Supabase SQL Editor, returning **one `set_config` result row with zero SQL errors** (`ROLLBACK` completed at script end). *Honest status note:* because the hosted Supabase SQL Editor Result view displays tabular rows rather than PL/pgSQL `RAISE NOTICE` messages (unless checked in Messages/PostgreSQL logs), individual `PASS SUITE 0`–`4` notices remain unverified visually in the remote SQL Editor output; local PostgreSQL 16 verification confirmed all 5 notices pass twice.
- Run **Verification Query F** (Section 5 below) after running `011_security_validation_v4` to independently verify `0` temporary fixtures persist on the remote DB.

### Part B — Hosted Storage API Integration Verification (`local_auth_storage_harness.mjs` & `storage_api_integration_tests.mjs`)

- **Hosted Execution Record (`Run ID: sec_api_test/1796494320014_4a36c3`):**
  - Email/password authentication: **PASSED**
  - Admin allowlist verification (`admin_users`): **PASSED**
  - AAL1 session verification: **PASSED**
  - TOTP enrollment (`xml_prolog_svg` normalized cleanly, verified TOTP factor saved) & AAL2 verification: **PASSED**
  - Hosted Storage API integration suite: **`19 PASSED`, `0 FAILED`, `2 SKIPPED`**
  - **Milestone B Stage 1 Read-Only Preflight (`node scripts/seed-supabase.mjs --preflight`):**
    - Verdict: **`SAFE_TO_SEED`**, `writesPerformed = 0`
    - Expected inventory mapped cleanly: **`103`** records (`site_settings: 1`, `social_links: 3`, `seo_metadata: 6`, `personal_sections: 11`, `impact_metrics: 3`, `experience_items: 4`, `capability_groups: 4`, `tool_categories: 4`, `credential_items: 15`, `project_categories: 5`, `projects: 9`, `case_studies: 9`, `archive_pins: 22`, `resume_documents: 1`, `media_assets: 6`)
    - Remote baseline: `existingTotalCount = 0` across all 15 inventory tables; `contentRevisionsCount = 0`; `adminAuditLogsCount = 0`; `hiddenDraftsAndArchivedCount = 0`; `adminPreservedRecordsCount = 0`; `naturalKeyIdMismatchesCount = 0`; `recoverableHistoryGapsCount = 0`; `existingFeaturedProjectsCount = 0`; `existingActiveResumesCount = 0`; `storageConflictsCount = 0`; `blockingIssuesCount = 0`
    - All `6` binary assets (`5` images in `portfolio-media-published` + `resumes/v1/Midhun_M_Resume.pdf` in `portfolio-resumes`) verified `READY_TO_UPLOAD`.
  - **Stage 2 Controlled Security Validation (`Query 017` + `Query 018` + `disposable_1796500830184_b86eab` / `disposable_1796500836184_a963df`):**
    1. `DEFERRED-01`: Published media deletion protection (`400` denied, `objectIntact = true`; cleaned `f7e1207e-8ab0-41a8-8243-10e1889e250d` & `c30c9de7-1a08-4b85-928d-8f41562e51cf` + PNG -> `200`).
    2. `DEFERRED-02`: Active résumé PDF deletion protection (`400` denied, `objectIntact = true`; PDF blobs cleaned; retired metadata retained cleanly with `is_active = false`: Run 1 `12914d5a-9518-4d34-b76c-c41b55bb8e5b` / `1bf81f32-e2af-400f-b16c-811d80ca7a98` `disposable-b86eab`; Run 2 `1cfa9ac5-e815-4772-964e-1346c81cefe0` / `d823955b-f7ec-40f4-93d2-b91246d63755` `disposable-a963df`).
    3. `AAL1-RESUME-UPLOAD`: Pre-MFA upload denial to `portfolio-resumes` (`HTTP 400`).
    4. `UNAUTHORIZED-AUTH-STORAGE`: Non-admin user (`175f3dd3-271e-477a-8076-3da3e3feb4f1`, `sec-nonadmin-test@example.com`) denied uploads across all 4 buckets (`400`), denied `GET` on genuinely existing private draft objects in `portfolio-media-drafts`/`portfolio-resumes-drafts` (`400`), and denied `rpc/publish_content` (`403`), with draft blobs cleaned (`200`).
    5. **Query 017 + Query 019 + Read-Only Targeted Verification (Stage 2 CLOSED ✅):**
       - Confirmed `0` Storage test blobs across all 4 buckets (`object/list` & Query `017`), `0` disposable projects (`v_published_projects?select=id,slug` -> `200 []`), `0` active résumés, `0` public active résumés, all `EXTRA-AC-*` restricted column/table checks returning `401`/`42501`, and cache-busted CDN GETs returning `400 NoSuchKey` (`not_found`). *(Note: `Query 016` verified `service_role` least-privilege grants; anonymous mutation denial is verified by `002_rls_policies_and_views.sql` `REVOKE ALL`, PG16 `rls_negative_security_tests.sql` Suite 1, and Stage 1 Storage API `400` denials.)*
       - **Query `019_temporary_user_cleanup_verification`:** `temporary_test_user_remaining = 0` (`175f3dd3-271e-477a-8076-3da3e3feb4f1`), `original_admin_preserved = 1`, `original_admin_allowlisted = 1`, `remaining_test_storage_objects = 0`, `active_resumes = 0`. Both retired disposable test résumés (`disposable-b86eab`, `disposable-a963df`), their media metadata rows, and immutable audit/revision history are preserved intact. Local loopback harness (`127.0.0.1:54399`) stopped with zero persisted tokens or test credentials.
    6. **Stage 3 Live Content Migration & Post-Seed Verification (Stage 3 CLOSED ✅, `Query 020`–`024`):**
       - `020_seed_permission_grant.sql` executed & `021_seed_permission_verification.sql` returned `READY_FOR_STAGE3_SEED` (`191/191` column-level `INSERT`s, `17/17` readable tables, `14/14` views, `18/18` RLS, `0` `admin_users`/forbidden/anon/auth leaks).
       - `node scripts/seed-supabase.mjs --execute` completed with `LIVE_SEED_COMPLETE` (`exit 0`, `97` content & résumé inserts + `6` SHA-256 verified binary uploads into `portfolio-media-published` & `portfolio-resumes`).
       - `022_seed_permission_revocation.sql` executed immediately (standalone emergency `022b` verified locally and retained unused), `023_post_seed_permission_verification.sql` returned `BASELINE_RESTORED`, and `024_live_content_migration_verification.sql` returned `21/21 PASS` (`0` failures: `103` records, `1` active `v1.0.0` résumé, `2` preserved inactive Stage 2 résumés, `96` `v1` revisions, `103` seed audits, `0` projection violations/draft leaks/test fixtures).
       - Post-seed read-only checks (`--dry-run --check-remote`, canonical 14-view/6-CDN verification, and `--preflight`) confirmed `97/97` published JSON/ID parity, `6/6` `EXISTS_SHA256_MATCH`, `100` total revisions (`96` + `4`), `117` total audit logs (`103` + `14`), `0` remote writes, `0` conflicts, and `hero`/`identity` (`adminPreservedRecordsCount = 2`, `updatedByAdmin = false`) differing from static source solely on the 4 intentional CDN Storage URLs rewritten by `resolveMediaUrl()`.
- **TOTP QR Compatibility & Manual Authenticator Fallback ([`local_auth_storage_harness.mjs`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/tests/local_auth_storage_harness.mjs)):**
  - Hosted Supabase GoTrue `/auth/v1/factors` returns raw SVG with an XML prolog (`xml_prolog_svg`, ~321 KB) and may include `<!DOCTYPE>` or XML comments. `normalizeTotpQrCode()` strips wrapper prologs/comments while preserving strict anti-XSS validation (`<script>`, `<foreignObject>`, inline `on*=`, `javascript:` rejected) and encodes safely into `data:image/svg+xml;utf8,...` for `<img src>`.
  - A session-only **Manual Authenticator Setup Key** (`totp.secret`, masked by default with Reveal/Copy buttons, cleared automatically on verify/logout/exit) acts as a fallback for Google Authenticator when QR scanning is skipped, paired with stale `unverified` factor cleanup (`verified` factors strictly preserved).

Actual HTTP file uploads, private bucket read denial, in-place upsert/PUT overwrite blocks, Storage API `.remove()` enforcement, and orphan cleanup must be verified through the supported **Supabase Storage API**:

#### Recommended Method (Zero Manual Token Copy-Paste): Temporary Local Auth Harness
1. Create git-ignored `.env.local` in project root using [`.env.example`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/.env.example) containing ONLY `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` (never `service_role`).
2. Start the temporary localhost harness (tokens stay strictly in Node RAM via `HttpOnly` cookie):
   ```bash
   node supabase/tests/local_auth_storage_harness.mjs
   ```
3. Open `http://127.0.0.1:54399` in your browser:
   - **Step 1:** Sign in with your admin email & password (captures genuine `aal1` JWT in Node RAM).
   - **Step 2:** Enroll TOTP (if `verified TOTP factors: 0`) via the rendered QR code and verify a 6-digit Authenticator code (captures genuine `aal2` JWT in Node RAM).
   - **Step 3:** Click **Run Storage API Tests (anon + AAL1 + AAL2)** (uploads tiny 1x1 PNG / minimal PDF blobs solely under unique `sec_api_test/<timestamp>_<rand>/...` prefixes and deletes every test blob via Storage API `DELETE` before displaying results).
   - **Step 4:** Click **Sign Out & Clear RAM**, then press `Ctrl+C` in terminal to shut down the harness.

#### Alternative CLI Method (Anonymous Baseline or External Token Env)
```bash
# Anonymous baseline checks (safe with publishable key only from .env.local)
node supabase/tests/storage_api_integration_tests.mjs
```

- All test uploads use isolated `sec_api_test/...` keys and automatically clean up via `DELETE /storage/v1/object/...` inside a `finally` block. Never pass `service_role` keys.

---

## 5. Post-Migration Schema & Security Verification Queries

Run this read-only audit block in **SQL Editor** after running Migrations 1–5 and Admin Provisioning:

```sql
-- A. Confirm all 18 public tables have Row Level Security ENABLED
SELECT
  tablename,
  rowsecurity AS rls_enabled
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY tablename;
-- Expected: 18 rows, ALL rowsecurity = true

-- B. Confirm all 14 masked published views exist with security_invoker = true
SELECT
  c.relname AS view_name,
  c.reloptions
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind = 'v'
ORDER BY c.relname;
-- Expected: 14 views (v_published_*), reloptions containing {security_invoker=true}

-- C. Confirm `anon` does NOT hold SELECT privilege on `draft_data`
SELECT
  table_name,
  column_name,
  privilege_type
FROM information_schema.column_privileges
WHERE grantee = 'anon'
  AND table_schema = 'public'
  AND column_name IN ('draft_data', 'has_unpublished_changes', 'updated_by');
-- Expected: 0 rows

-- D. Confirm all 4 storage buckets exist with expected public/private flags & size caps
SELECT id, public, file_size_limit, allowed_mime_types
FROM storage.buckets
WHERE id IN (
  'portfolio-media-published',
  'portfolio-media-drafts',
  'portfolio-resumes',
  'portfolio-resumes-drafts'
)
ORDER BY id;
-- Expected:
--   portfolio-media-drafts     | public = false | 5242880
--   portfolio-media-published  | public = true  | 5242880
--   portfolio-resumes          | public = true  | 10485760
--   portfolio-resumes-drafts   | public = false | 10485760

-- E. Confirm all security predicates, trigger functions & workflow RPCs exist
SELECT proname, prosecdef AS security_definer
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND proname IN (
    'is_admin', 'is_admin_mfa', 'is_media_asset_protected',
    'is_storage_object_protected', 'audit_content_dml',
    'publish_content', 'unpublish_content', 'archive_content',
    'delete_content', 'discard_draft', 'restore_revision',
    'reorder_items', 'delete_media_asset', 'activate_resume',
    'retire_resume', 'log_admin_event'
  )
ORDER BY proname;
-- Expected: 16 functions, ALL security_definer = true

-- F. Confirm ZERO temporary security-test fixtures remain after running `011_security_validation_v4`
SELECT 'auth.users_test' AS check_name, count(*) AS remaining_count FROM auth.users WHERE email LIKE '\_\_sec\_test\_%' ESCAPE '\'
UNION ALL
SELECT 'admin_users_test', count(*) FROM public.admin_users WHERE email LIKE '\_\_sec\_test\_%' ESCAPE '\'
UNION ALL
SELECT 'project_categories_test', count(*) FROM public.project_categories WHERE slug LIKE 'sec-%'
UNION ALL
SELECT 'projects_test', count(*) FROM public.projects WHERE slug LIKE 'sec-%' OR slug LIKE 'rev-%'
UNION ALL
SELECT 'case_studies_test', count(*) FROM public.case_studies WHERE slug LIKE 'sec-%'
UNION ALL
SELECT 'media_assets_test', count(*) FROM public.media_assets WHERE object_path LIKE 'sec\_test/%' ESCAPE '\'
UNION ALL
SELECT 'resume_documents_test', count(*) FROM public.resume_documents WHERE version_label LIKE 'SecTest%'
UNION ALL
SELECT 'content_revisions_test', count(*) FROM public.content_revisions WHERE change_note IN ('Publish V1', 'Publish V2', 'sec-test')
UNION ALL
SELECT 'admin_audit_logs_test', count(*) FROM public.admin_audit_logs WHERE metadata::text LIKE '%sec\_test%' ESCAPE '\' OR metadata::text LIKE '%Retired from grid%'
UNION ALL
SELECT 'storage.objects_test', count(*) FROM storage.objects WHERE name LIKE 'sec\_test/%' ESCAPE '\' OR name LIKE 'sec\_api\_test/%' ESCAPE '\';
-- Expected: 10 rows, ALL remaining_count = 0

-- G. Read-only verification after Part B (`Run ID: sec_api_test/1796494320014_4a36c3`) confirming 0 test blobs/records remain
SELECT 'storage_objects_specific_run' AS check_name, count(*) AS remaining_count
FROM storage.objects
WHERE name LIKE 'sec\_api\_test/1796494320014\_4a36c3/%' ESCAPE '\'
UNION ALL
SELECT 'storage_objects_all_api_tests', count(*)
FROM storage.objects
WHERE name LIKE 'sec\_api\_test/%' ESCAPE '\'
UNION ALL
SELECT 'media_assets_api_tests', count(*)
FROM public.media_assets
WHERE object_path LIKE 'sec\_api\_test/%' ESCAPE '\';
-- Expected: 3 rows, ALL remaining_count = 0
```

---

## 6. Ordered Rollback Procedures

Use only if you need to tear down the Milestone A schema and reset cleanly (`auth.users` accounts are preserved unless manually deleted in Dashboard):

### Full Milestone A Schema Teardown (Reverse Order: 004 → 003 → 002 → 001)

```sql
BEGIN;

-- Step R1: Drop 004 workflow RPCs
DROP FUNCTION IF EXISTS public.log_admin_event(TEXT, TEXT, TEXT, JSONB);
DROP FUNCTION IF EXISTS public.retire_resume(UUID);
DROP FUNCTION IF EXISTS public.activate_resume(UUID, UUID);
DROP FUNCTION IF EXISTS public.delete_media_asset(UUID);
DROP FUNCTION IF EXISTS public.reorder_items(TEXT, UUID[], TEXT);
DROP FUNCTION IF EXISTS public.restore_revision(UUID);
DROP FUNCTION IF EXISTS public.discard_draft(TEXT, TEXT);
DROP FUNCTION IF EXISTS public.delete_content(TEXT, TEXT);
DROP FUNCTION IF EXISTS public.archive_content(TEXT, TEXT, TEXT);
DROP FUNCTION IF EXISTS public.unpublish_content(TEXT, TEXT);
DROP FUNCTION IF EXISTS public.publish_content(TEXT, TEXT, TEXT);
DROP FUNCTION IF EXISTS public._assert_no_draft_media_urls(JSONB);
DROP FUNCTION IF EXISTS public._assert_valid_content_table(TEXT);

-- Step R2: Drop 003 storage policies & buckets (buckets must be empty first!)
DROP POLICY IF EXISTS "Published portfolio media public read" ON storage.objects;
DROP POLICY IF EXISTS "Published portfolio media mfa insert" ON storage.objects;
DROP POLICY IF EXISTS "Published portfolio media mfa delete" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio media mfa select" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio media mfa insert" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio media mfa update" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio media mfa delete" ON storage.objects;
DROP POLICY IF EXISTS "Portfolio resumes public read" ON storage.objects;
DROP POLICY IF EXISTS "Portfolio resumes mfa insert" ON storage.objects;
DROP POLICY IF EXISTS "Portfolio resumes mfa delete" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio resumes mfa select" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio resumes mfa insert" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio resumes mfa update" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio resumes mfa delete" ON storage.objects;
DELETE FROM storage.buckets
WHERE id IN (
  'portfolio-media-published',
  'portfolio-media-drafts',
  'portfolio-resumes',
  'portfolio-resumes-drafts'
);

-- Step R3: Drop 002 views & security helper functions
DROP VIEW IF EXISTS
  public.v_published_active_resume,
  public.v_published_archive_pins,
  public.v_published_case_studies,
  public.v_published_projects,
  public.v_published_project_categories,
  public.v_published_credential_items,
  public.v_published_tool_categories,
  public.v_published_capability_groups,
  public.v_published_experience_items,
  public.v_published_impact_metrics,
  public.v_published_personal_sections,
  public.v_published_seo_metadata,
  public.v_published_social_links,
  public.v_published_site_settings;

DROP FUNCTION IF EXISTS public.is_storage_object_protected(TEXT, TEXT);
DROP FUNCTION IF EXISTS public.is_media_asset_protected(UUID);
DROP FUNCTION IF EXISTS public.is_admin_mfa();
DROP FUNCTION IF EXISTS public.is_admin();

-- Step R4: Drop 001 tables & trigger helpers cleanly
DROP TABLE IF EXISTS
  public.admin_audit_logs,
  public.content_revisions,
  public.archive_pins,
  public.case_studies,
  public.projects,
  public.project_categories,
  public.credential_items,
  public.tool_categories,
  public.capability_groups,
  public.experience_items,
  public.impact_metrics,
  public.personal_sections,
  public.seo_metadata,
  public.social_links,
  public.site_settings,
  public.resume_documents,
  public.media_assets,
  public.admin_users CASCADE;

DROP FUNCTION IF EXISTS public.audit_content_dml();
DROP FUNCTION IF EXISTS public.handle_draft_dirty_flag();
DROP FUNCTION IF EXISTS public.handle_updated_at();

COMMIT;
```

> [!NOTE]
> If storage buckets already contain uploaded files during a later rollback, empty them first via **Supabase Dashboard → Storage → Empty bucket** before executing `DELETE FROM storage.buckets`.
