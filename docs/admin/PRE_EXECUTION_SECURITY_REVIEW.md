# Milestone A — Final Pre-Execution Security Review

**Project:** `midhy-portfolio` (Supabase, South Asia / Mumbai `ap-south-1`, Free Plan)  
**Active Git Branch:** `feature/admin`  
**Security Standard:** [`SECURITY_RULES.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/SECURITY_RULES.md)  
**Verdict:** **READY FOR MANUAL REMOTE EXECUTION (PENDING USER APPROVAL)**  
*(Database execution remains unverified locally because `supabase`, `psql`, `docker`, and `pg_ctl` are not installed in the local workspace.)*

---

## 1. Confirmed Issues Found & Remediated

| ID | Severity | Confirmed Issue | Root-Cause Remediation Applied |
| :--- | :--- | :--- | :--- |
| **SEC-A01** | **High** | **Draft/Published Metadata Leakage on Live Views**: Columns such as `slug`, `sort_order`, `home_sort_order`, `is_featured`, `is_home_selected`, `is_visible`, `category_id`, and `cover_media_id` previously lived only as single mutable columns read directly by `v_published_*` views. Editing a live project's slug, visibility, order, featured flag, or category before publishing would have immediately altered the live website or broken URLs. | Added explicit `published_*` projection columns (`published_slug`, `published_is_visible`, `published_sort_order`, `published_home_sort_order`, `published_is_featured`, `published_is_home_selected`, `published_category_id`, `published_cover_media_id`, `published_media_asset_id`, `published_project_id`, `published_route_key`, `published_section_key`, `published_kind`) in [`001_initial_schema.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/001_initial_schema.sql). Updated [`002_rls_policies_and_views.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/002_rls_policies_and_views.sql) views and `anon` column grants to expose **strictly `published_*` fields** and mask unpublished `category_id` / `project_id` / draft `media_asset_id` links. Updated `handle_draft_dirty_flag()` to detect dirty metadata changes too. |
| **SEC-A02** | **High** | **Direct Table Updates Bypassing Publish/Revision/Audit Workflows**: `GRANT UPDATE ON ... TO authenticated` previously allowed an authenticated `aal2` session to issue direct PostgREST `UPDATE` calls modifying `status`, `published_data`, `version`, or `resume_documents.is_active` without calling `publish_content()` or recording `content_revisions` / `admin_audit_logs`. | Replaced blanket `INSERT`/`UPDATE` grants with **PostgreSQL column-level grants** in [`002_rls_policies_and_views.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/002_rls_policies_and_views.sql) allowing `authenticated` writes strictly on draft input columns. Only `SECURITY DEFINER` RPCs in [`004_cms_workflows_and_audit_rpc.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/004_cms_workflows_and_audit_rpc.sql) can write `status`, `published_data`, `published_*`, `version`, `published_at`, or `is_active`. Added `audit_content_dml()` trigger across all 13 content tables so even direct draft `INSERT`/`UPDATE`/`DELETE` mutations automatically record `admin_audit_logs`. |
| **SEC-A03** | **High** | **Forgeable Revisions & Audit Log Entries via Direct API**: `GRANT INSERT` on `content_revisions` and `admin_audit_logs` `TO authenticated` previously allowed an `aal2` client to spoof arbitrary audit logs or fake revision snapshots directly via REST. Also `log_admin_event()` previously accepted `'publish'` or `'restore_revision'`. | Revoked `INSERT`, `UPDATE`, and `DELETE` on `content_revisions` and `admin_audit_logs` from `PUBLIC`, `anon`, and `authenticated` (`SELECT`-only for AAL2). Scoped `log_admin_event()` strictly to client-originated actions (`'login'`, `'logout'`, `'media_upload'`, `'media_delete'`). Server workflow events can now originate exclusively inside PostgreSQL RPCs and triggers. |
| **SEC-A04** | **High** | **Draft Storage Size / Resume Privacy Conflict**: `portfolio-media-drafts` previously capped uploads at `5 MiB` (`5242880`) while allowing `application/pdf`, conflicting with the `10 MiB` (`10485760`) resume limit and risking orphaned oversized image uploads if raised uniformly. | Separated PDF storage cleanly in [`003_storage_buckets_and_policies.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/003_storage_buckets_and_policies.sql) into **4 buckets**: `portfolio-media-published` (`public=true`, 5 MiB images), `portfolio-media-drafts` (`public=false`, 5 MiB images), `portfolio-resumes` (`public=true`, 10 MiB active PDF), and **`portfolio-resumes-drafts`** (`public=false`, 10 MiB unpublished/archived PDFs). Added strict `chk_media_bucket_scope_mime` table check in `001` and `portfolio-resumes` validation inside `activate_resume()` in `004`. |
| **SEC-A05** | **Medium** | **Draft Media Leaks into Published Records**: Nothing previously stopped `publish_content()` from publishing JSONB or FK links referencing `portfolio-media-drafts` / `portfolio-resumes-drafts`. | Added `publish_content()` validations checking linked `cover_media_id` / `media_asset_id` scope (`'published'`) plus `_assert_no_draft_media_urls(v_draft)` rejecting any payload referencing draft buckets (`SQLSTATE 22023`). |
| **SEC-A06** | **Low** | **Environment Key Naming Standardization & Mutable Trigger `search_path`**: `.env.example` and planning docs used `VITE_SUPABASE_ANON_KEY`, and `001` trigger functions lacked explicit `SET search_path = public`. | Standardized all templates and docs cleanly on **`VITE_SUPABASE_URL`** and **`VITE_SUPABASE_PUBLISHABLE_KEY`** (zero occurrences of `VITE_SUPABASE_ANON_KEY` remain). Added `SET search_path` cleanly across every trigger and helper function. |

---

## 2. Verification Matrix (Requirements #1–#15)

| Check | Status | Verification Summary |
| :--- | :--- | :--- |
| **1. Env Variable Naming** | **Verified Locally** | Updated [`.env.example`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/.env.example) and all `docs/admin/` guides to `VITE_SUPABASE_URL` & `VITE_SUPABASE_PUBLISHABLE_KEY`. Confirmed `grep` finds zero `VITE_SUPABASE_ANON_KEY` references; `.env.local` verified ignored via `git check-ignore -v .env.local`. |
| **2. `SECURITY DEFINER` Functions** | **Code Reviewed** | All 10 functions (`is_admin`, `is_admin_mfa`, `audit_content_dml`, `_assert_valid_content_table`, `_assert_no_draft_media_urls`, `publish_content`, `unpublish_content`, `discard_draft`, `restore_revision`, `reorder_items`, `activate_resume`, `log_admin_event`) enforce explicit `SET search_path`, fully schema-qualify tables/calls, revoke `PUBLIC`/`anon`, use static allowlists/parameter binding (`USING`), and gate mutations on `public.is_admin_mfa()`. |
| **3. `security_invoker` Views** | **Code Reviewed** | All 14 `v_published_*` views set `WITH (security_invoker = true)`, are granted `SELECT TO anon, authenticated`, and read only published columns matching `anon` column grants (`status = 'published' AND published_is_visible = true AND published_data IS NOT NULL`). **Architectural note:** because base `authenticated` reads require AAL2 (`public.is_admin_mfa()`), the public portfolio client in Milestone B/D MUST use an anonymous non-persistent client (`persistSession: false`) so open `/admin` sessions never cause empty reads on public pages. |
| **4. Anonymous Isolation** | **Code Reviewed** | `anon` has zero column grants on `draft_data`, `slug`, `sort_order`, `is_featured`, `has_unpublished_changes`, `admin_users`, `content_revisions`, `admin_audit_logs`, or draft storage buckets; all RPC `EXECUTE` grants revoke `PUBLIC, anon`. |
| **5. Full Field Draft Separation** | **Code Reviewed** | Slugs, ordering, featured flags, home selection, category relationships, visibility, SEO routes, section keys, and media IDs all use `published_*` projection columns synced atomically only by `publish_content()`. |
| **6. Storage Limits & Private Resumes** | **Code Reviewed** | `portfolio-media-drafts` (5 MiB images) & `portfolio-resumes-drafts` (10 MiB PDFs) are private (`public = false`) with AAL2-only RLS; `portfolio-resumes` holds active CV PDFs only (`10 MiB`). |
| **7. Public Bucket Purity & Media Lifecycle** | **Documented + Enforced** | Defined promotion, replacement, orphan cleanup, and failure recovery workflow (Section 3 below); `publish_content()` blocks any payload or FK referencing draft buckets. |
| **8. No Direct Publish/Audit Bypass** | **Code Reviewed** | Column-level `INSERT`/`UPDATE` omits `status`, `published_data`, `published_*`, `version`, `published_at`, `has_unpublished_changes`, and `resume_documents.is_active`; `audit_content_dml()` trigger logs draft mutations automatically. |
| **9. Immutable Revisions & Audits** | **Code Reviewed** | `authenticated` holds `SELECT`-only privilege on `content_revisions` and `admin_audit_logs`; direct `INSERT`/`UPDATE`/`DELETE` yields `42501 permission denied`. |
| **10. First Login & TOTP Enrollment Flow** | **Code Reviewed** | Pre-MFA (`aal1`) admin passes `admin_users_select_self` (`is_admin() = true`) to prompt `/admin/login` TOTP enrollment/challenge, while `is_admin_mfa()` stays `false` blocking all CMS tables, storage writes, and RPCs until `aal2` is achieved. |
| **11. Migration Order & Role/JWT Tests** | **Code Reviewed** | Migrations `001` → `002` → `003` → `004` execute cleanly in `BEGIN; ... COMMIT;` transactions; test harness sets `request.jwt.claim.sub` + `request.jwt.claims` + `SET LOCAL ROLE` inside `BEGIN; ... ROLLBACK;`. |
| **12. Negative Test Assertion Clarity** | **Code Reviewed** | [`rls_negative_security_tests.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/tests/rls_negative_security_tests.sql) explicitly distinguishes `42501 permission denied`, `42501 row-level security` policy failures, `22023` media containment errors, RLS-filtered `0` rows, and expected successes. |
| **13. Transactions, Rollback & Indexes** | **Code Reviewed** | All migrations run inside transactions; unique partial indexes enforce single featured project (both draft & live) and single active résumé; rollback SQL covers all functions, triggers, 4 buckets, policies, 14 views, and 18 tables. |
| **14. Local Database Execution** | **Unverified Locally** | Confirmed `supabase`, `psql`, `docker`, and `pg_ctl` are absent on this machine. No database engine exists locally, so live SQL execution has **not** been run yet (zero infrastructure installed). |
| **15. `SECURITY_RULES.md` Compliance** | **Verified Locally** | `npm run type-check`, `npm run test:security`, and `npm run build` pass cleanly with 0 warnings/errors and 0 public UI changes. |

---

## 3. Media Promotion, Replacement & Failure Recovery Workflow

Public buckets (`portfolio-media-published`, `portfolio-resumes`) must **never** store unapproved or unpublished assets:

1. **Upload (Staging Phase):**
   - Admin uploads images strictly into `portfolio-media-drafts/<entity>/<uuid>.<ext>` (`public = false`, 5 MiB max) and résumé PDFs strictly into `portfolio-resumes-drafts/resumes/<uuid>_<slug>.pdf` (`public = false`, 10 MiB max), creating `media_assets` metadata rows.
   - Previews inside `/admin` render via short-lived AAL2 authenticated signed URLs (`createSignedUrl`).
2. **Promotion (Publish Phase):**
   - Before invoking `publish_content()`, the admin client copies promoted assets to immutable object paths inside `portfolio-media-published/<entity>/<uuid>.<ext>` (never overwriting live keys in place), inserts `media_assets` (`visibility_scope = 'published'`), rewrites JSONB/FK draft links to the promoted `id`/CDN URL, and executes `publish_content()`.
   - For résumés: only the newly activated CV is copied to `portfolio-resumes` (`visibility_scope = 'resume'`) immediately before calling `activate_resume()`. Previously active CV objects are archived in `portfolio-resumes-drafts` (or removed from `portfolio-resumes` after DB switchover succeeds).
3. **Replacement & Orphan Cleanup:**
   - Because previous `content_revisions` snapshots may reference prior published asset URLs for rollback, old published assets are **not** hard-deleted on publish; `/admin/media` will expose an explicit orphan sweep deleting unreferenced objects from Storage + `media_assets` in order (Storage delete -> `media_assets` delete).
4. **Partial Failure Recovery:**
   - If browser/network fails **after** copying a new asset to `portfolio-media-published` but **before** `publish_content()` commits: live `published_data` remains completely intact pointing at previous CDN URLs, while the unlinked public upload is detected as orphaned (no `projects` / `published_data` / `content_revisions` reference) and safely cleaned up on retry or orphan purge.

---

## 4. Remaining Unverified Assumptions (Verify on First Remote Execution)

1. **`storage.objects` Synthetic Insert in `rls_negative_security_tests.sql`:** Supabase's hosted `storage` schema version in Mumbai (`ap-south-1`) runs internal triggers on `storage.objects`; test fixture `INSERT INTO storage.objects (bucket_id, name, owner, owner_id)` assumes current Supabase hosted defaults for `path_tokens` and `version`.
2. **`auth.users` Synthetic Fixture Columns in `rls_negative_security_tests.sql`:** Assumes default GoTrue `auth.users` schema when `admin_users` is empty (note: once `admin_provisioning.sql` creates the real owner account first, Suite 0 reuses the provisioned owner ID automatically, leaving only the temporary rogue user insert).
3. **PostgreSQL SQL Error Wordings (`SQLERRM`):** Tests match `%permission denied%` and `%row-level security%` in PostgreSQL 15+ English locale (Supabase default).
4. **Runtime SQL Compilation:** Exact SQL syntax, trigger firing order, and PostgREST HTTP behavior remain unverified until executed manually in the Supabase Dashboard SQL Editor.

---

## 5. Manual Supabase SQL Editor Execution Instructions

Execute these exact steps inside **Supabase Dashboard → `midhy-portfolio` (Mumbai)** only after granting approval:

1. **Hardening in Dashboard Auth Settings (before running provisioning):**
   - **Authentication → Sign In / Providers → Email:** Enable Email, **Disable `"Allow new users to sign up"`**, keep `"Confirm email"` ON.
   - **Authentication → Multi-Factor Authentication:** Enable **TOTP (App Authenticator)**.
   - **Authentication → URL Configuration:** Configure Site URL and add `/admin/**` Redirect URLs.
2. **Execute Migrations in Exact Order (`SQL Editor → New Query`, one file at a time):**
   1. Run [`supabase/migrations/001_initial_schema.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/001_initial_schema.sql) → expect `Success`.
   2. Run [`supabase/migrations/002_rls_policies_and_views.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/002_rls_policies_and_views.sql) → expect `Success`.
   3. Run [`supabase/migrations/003_storage_buckets_and_policies.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/003_storage_buckets_and_policies.sql) → expect `Success`.
   4. Run [`supabase/migrations/004_cms_workflows_and_audit_rpc.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/004_cms_workflows_and_audit_rpc.sql) → expect `Success`.
3. **Provision Single Administrator Owner:**
   - Create your admin user in **Authentication → Users → Add user** (Auto Confirm checked).
   - Paste and run [`supabase/admin_provisioning.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/admin_provisioning.sql) → verify `role = 'owner'`, `is_active = true`, `email_confirmed = true`, `verified_totp_factors = 0`.
4. **Run Negative Security Test Suite:**
   - Paste and run [`supabase/tests/rls_negative_security_tests.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/tests/rls_negative_security_tests.sql).
   - Confirm all four `PASS SUITE 1` through `PASS SUITE 4` notices appear cleanly (`ROLLBACK` removes all test rows automatically).
5. **Run Post-Migration Audit Queries:**
   - Execute Section 5 Queries `A`–`E` inside [`SUPABASE_EXECUTION_GUIDE.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/SUPABASE_EXECUTION_GUIDE.md#L81-L145) (expect `18` RLS-enabled tables, `14` `security_invoker` views, `0` sensitive `anon` column grants, `4` storage buckets, and `10` security/workflow functions).
6. **Populate Local Environment File (Milestone B prep):**
   - Copy **Project URL** (`VITE_SUPABASE_URL`) and **Publishable Key** (`VITE_SUPABASE_PUBLISHABLE_KEY`) from **Project Settings → API Keys** into git-ignored `.env.local` only. Never store `service_role` or database passwords in `.env.local`.
