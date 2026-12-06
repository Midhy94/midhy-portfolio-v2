# Stage 5 / Phase D.3.0 — Hosted Migration `008` Execution, Security Gate & Rollback Guide

Execute these steps manually in the Supabase Dashboard -> SQL Editor **before** setting `VITE_ENABLE_ADMIN_MUTATIONS=true` on the admin frontend.

> [!IMPORTANT]
> **Application Release Gate vs. Database Authorization Boundary:**
> - `VITE_ENABLE_ADMIN_MUTATIONS` (default `false` in `.env.example`) is an **application-level release gate** baked into the client bundle at Vite build time (`npm run build`). It disables mutation buttons/services in the D.3 UI until the database hardening migration (`008`) has been verified active in hosted production. It is **not** a database security boundary because client JavaScript can always be inspected or bypassed by an authenticated client.
> - **True Security & Integrity Boundary:** Supabase RLS policies, `public.is_admin_mfa()` (`aal2` MFA enforcement), `SECURITY DEFINER` RPCs with `search_path = public, auth`, triggers in Migrations `007` and `008`, `_lock_cms_mutation_scope` transaction locks, and optimistic `*_guarded` concurrency tokens enforce all security and publication invariants inside PostgreSQL regardless of client state.
> - **Vite Build-Time Semantics:** Because Vite statically replaces `import.meta.env.VITE_ENABLE_ADMIN_MUTATIONS` during bundling, toggling `VITE_ENABLE_ADMIN_MUTATIONS` (`false` <-> `true`) has **no effect** on an already-compiled deployment; a fresh `npm run build` + frontend deploy/reload is required whenever toggling the flag.

## Target Project Verification (Mandatory Before Any SQL)
- **Project Name:** `midhy-portfolio`
- **Project Reference ID:** `qyamdhztbktqdmzxbpfg` (`https://qyamdhztbktqdmzxbpfg.supabase.co`)
- **Region:** South Asia (Mumbai) / `ap-south-1`

> [!CAUTION]
> **NEVER run `008_publication_schema_integrity.sql` or `042_m008_rollback.sql` against the wrong Supabase project.** Always confirm `qyamdhztbktqdmzxbpfg` and `VITE_ENABLE_ADMIN_MUTATIONS=false` before starting.

---

## Mandatory 9-Step Execution Order

### Step 1 — Read-Only Hosted Preflight (`040_m008_preflight_verification.sql`)
1. Paste and execute [`040_m008_preflight_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/040_m008_preflight_verification.sql).
2. Confirm `preflight_verdict = 'READY_FOR_STAGE5_M008_MIGRATION'` (`m007_core_guards_active = true`, `core_settings_live = 1`, `core_sections_live = 11`, all 8 relationship/media/resume integrity anomaly counters = `0`, `existing_m008_triggers = 0`, `existing_m008_functions = 0`).

### Step 2 — Mandatory Stop & Approval Gate (Pre-Migration)
- **STOP** after Step 1. Obtain explicit operator approval before applying `008`, and do not proceed unless `preflight_verdict = 'READY_FOR_STAGE5_M008_MIGRATION'`.

### Step 3 — Apply Migration 008 (`008_publication_schema_integrity.sql`)
1. Execute [`008_publication_schema_integrity.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/008_publication_schema_integrity.sql) in full inside a single transaction (`BEGIN; ... COMMIT;`).
2. Confirm completion with zero SQL errors. Migration `008` performs read-only validation of all existing published records and relationships pre-commit inside its transaction without modifying content rows or generating new revisions.

### Step 4 — Read-Only Post-Migration Verification (`041_m008_post_migration_verification.sql`)
1. Execute [`041_m008_post_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/041_m008_post_migration_verification.sql).
2. Confirm `verification_verdict = 'M008_SCHEMA_INTEGRITY_VERIFIED_ACTIVE'`, verifying:
   - `core_triggers_ok = 2`, `noncore_trigger_count = 11` (`tgtype & 31 = 31`), `media_trigger_ok = true` (`tgtype & 31 = 27`), `resume_trigger_ok = true` (`tgtype & 31 = 23`),
   - `private_helpers_locked_ok = true` (`SECURITY DEFINER`, `search_path=public`, revoked from `PUBLIC`/`anon`/`authenticated`),
   - `guarded_rpcs_ok = true` across all 8 `*_guarded` RPCs, `legacy_rpcs_ok = true` across all 10 legacy CMS RPCs + `log_admin_event`,
   - `pub_site_settings = 1`, `pub_core_sections = 11`, and zero broken cross-record/media/resume links.

### Step 5 — Core D.0 Safeguards Verification (`031_d0_post_migration_verification.sql`)
1. Execute [`031_d0_post_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/031_d0_post_migration_verification.sql).
2. Confirm `verification_verdict = 'D0_SAFEGUARDS_VERIFIED_ACTIVE'`.

### Step 6 — Live Content & Publishing Invariant Audit (`024_live_content_migration_verification.sql`)
1. Execute [`024_live_content_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage3_seed/024_live_content_migration_verification.sql).
2. Confirm `00_migration_verdict` returns `observed_a = 21`, `observed_b = 0`, `expected = '21,0 (ALL PASS)'`, `status = 'PASS'`.

### Step 7 — Database Permission Baseline Verification (`023_post_seed_permission_verification.sql`)
1. Execute [`023_post_seed_permission_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage3_seed/023_post_seed_permission_verification.sql).
2. Confirm `permission_verdict = 'BASELINE_RESTORED'` (RLS `18`, service-role preflight `17`, published views `14`, `admin_users` zero grants, zero unauthorized writes, zero inherited roles, zero anon leaks).

### Step 8 — Read-Only Live Supabase Hydration Verification
1. Verify read-only public hydration against live hosted Supabase (`VITE_SUPABASE_URL` + anon key via `hydratePortfolioContent()` and HTTP GET checks across all 14 `v_published_*` views).
2. Confirm `source === 'supabase'`, zero fallback activation, `validationIssues === []`, active public portfolio views (`/`, `/about`, `/work`, `/work/archive`) render live records cleanly, and zero secrets are exposed in client output or bundle artifacts.

### Step 9 — Controlled Local CMS Activation & Functional Testing Plan (In Progress: Items 1–4 Tested; Audit Confirmation & Items 5–7 Pending)
Keep `VITE_ENABLE_ADMIN_MUTATIONS=false` in `.env.example`, remote hosting configs, and default builds until ready to execute controlled local functional testing on `127.0.0.1`:
1. **✅ Completed — Enable Gate Locally:** Temporarily set `VITE_ENABLE_ADMIN_MUTATIONS=true` in `.env.local` (preserving `.env.example` at `false`).
2. **✅ Completed — Rebuild & Preview Locally:** Built and started preview server at `http://127.0.0.1:4173` on `feature/admin` (`Node v24.23.0`).
3. **✅ Completed — Authenticate with AAL2:** Authenticated via `/admin/login` (owner credentials + TOTP) and confirmed unlocked `/admin/dashboard` + CMS editors (`8/8` readiness checks passed).
4. **✅ Completed (Audit Confirmation Pending) — Safe Draft-Save & Discard Test:** Verified controlled draft-save + public isolation (`PUBLIC_CONTENT_ISOLATION_PASS`) and refresh-persisted discard restoration (`DRAFT_RESTORATION_PASS — AUDIT_VERIFICATION_PENDING`) on `Rendeztech` (`3ba07614-ee2d-5681-b803-cdf71662a73d`). Pending sanitized UI confirmation of `update_draft` and `discard_draft` rows in `/admin/dashboard` activity logs and unchanged published revision version.
5. **⏳ Next Pending — Controlled Reversible Publish Test:** Make a natural-wording edit on `Rendeztech` (`"and ran cross-browser compatibility"` -> `"and led cross-browser compatibility"`), click **Publish** (calls `publish_content_guarded` with `(version, updated_at)`), verify `v_published_experience_items` + public `/about` update, and confirm `content_revisions` + `admin_audit_logs` record the publish entry on `/admin/dashboard`. (Note: publishing from localhost updates hosted Supabase and may temporarily affect any live portfolio reading from `qyamdhztbktqdmzxbpfg`.)
6. **⏳ Pending — Restore Original Content & Re-Lock:** Publish the exact original `Rendeztech` copy back to restore baseline content, confirm public portfolio matches baseline, and only once all tests are complete, revert `VITE_ENABLE_ADMIN_MUTATIONS=false` in `.env.local` and run `npm run build` so local bundles return fail-closed.
7. **Emergency Disable Procedure:** Immediately set `VITE_ENABLE_ADMIN_MUTATIONS=false` in `.env.local` / hosting build settings, run `npm run build` (and redeploy if already deployed), or run [`042_m008_rollback.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/042_m008_rollback.sql) if database schema rollback is required.

> [!NOTE]
> **Steps 1–8 Completed & Step 9 Draft-Save/Discard Verified on `qyamdhztbktqdmzxbpfg`:** Query `040` (`READY_FOR_STAGE5_M008_MIGRATION`), Migration `008` committed, Query `041` (`M008_SCHEMA_INTEGRITY_VERIFIED_ACTIVE`), Query `031` (`D0_SAFEGUARDS_VERIFIED_ACTIVE`), Query `024` (`21/21 PASS`), Query `023` (`BASELINE_RESTORED`), read-only live hydration (`14/14` views `200 OK`, `97/97` rows, `HYDRATION_SOURCE: supabase`, `6/6` asset SHA-256 matches), and `Rendeztech` draft isolation/restoration (`PUBLIC_CONTENT_ISOLATION_PASS`, `DRAFT_RESTORATION_PASS — AUDIT_VERIFICATION_PENDING`) have passed; sanitized dashboard audit confirmation and controlled publication/restoration remain open.

---

## Emergency Atomic Rollback (`042_m008_rollback.sql`)
Run **only** if Step 4, Step 5, Step 6, Step 7, or Step 8 fails:
1. If `VITE_ENABLE_ADMIN_MUTATIONS=true` was previously built/deployed, immediately set `VITE_ENABLE_ADMIN_MUTATIONS=false`, rebuild (`npm run build`), and redeploy first.
2. Execute [`042_m008_rollback.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/042_m008_rollback.sql) in full (`BEGIN; ... COMMIT;`) to drop `008` triggers/helpers/guarded RPCs and restore the exact Stage 4 (`004` + `007`) legacy RPC definitions and ACLs.
3. Re-run `040_m008_preflight_verification.sql` (`READY_FOR_STAGE5_M008_MIGRATION`), `031_d0_post_migration_verification.sql` (`D0_SAFEGUARDS_VERIFIED_ACTIVE`), `024_live_content_migration_verification.sql` (`PASS`), and `023_post_seed_permission_verification.sql` (`BASELINE_RESTORED`).
