# Stage 6 / Phase D.3.2 — Hosted Migration `009` Execution & Rollback Guide

Execute these steps manually in the Supabase Dashboard -> SQL Editor **only after explicit operator approval**.

> [!IMPORTANT]
> **Client Release Gate vs. Server-Side Maintenance Lock:**
> - `VITE_ENABLE_ADMIN_MUTATIONS` (default `false` in `.env.example`, `.env.local`, and built `dist/`) is strictly a **client-side safety control** statically compiled into the frontend bundle at Vite build time (`npm run build`). It is **not** a server-side maintenance lock or PostgreSQL authorization boundary; PostgreSQL RLS policies, `is_admin_mfa()` (`aal2` MFA), `SECURITY DEFINER` RPCs, and Migration `007`/`008`/`009` triggers/guards remain the authoritative database enforcement boundary.
> - Migration `009_noop_publish_guard.sql` is verified locally (`D3_2_FINAL_REVIEW_PACKAGE_READY`) and has **not** been applied to hosted Supabase yet.

---

## Mandatory 11-Step Hosted Execution Order

### Step 1 — Verify the Target Supabase Project
- Confirm you are operating strictly on:
  - **Project Name:** `midhy-portfolio`
  - **Project Reference ID:** `qyamdhztbktqdmzxbpfg` (`https://qyamdhztbktqdmzxbpfg.supabase.co`)
  - **Region:** South Asia (Mumbai) / `ap-south-1`

> [!CAUTION]
> **NEVER execute `009_noop_publish_guard.sql` or `052_m009_rollback.sql` against any other Supabase project.**

### Step 2 — Confirm CMS Mutation Gate Remains Disabled
- Confirm `VITE_ENABLE_ADMIN_MUTATIONS=false` in `.env.local`, `.env.example`, any deployment environment variables, and compiled `dist/`.

### Step 3 — Execute Read-Only Preflight (`050_m009_preflight_verification.sql`)
- Paste and execute [`050_m009_preflight_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage6_m009_validation/050_m009_preflight_verification.sql) (strictly `SELECT`-only, 0 writes).
- Confirm:
  - `preflight_verdict = 'READY_FOR_STAGE6_M009_MIGRATION'`
  - `exact_14_views_97_ok = true` and `total_published_view_rows = 97`
  - `unexpected_unpublished_drafts = 0`
  - `techgentsia_version = 4`, `sasp_version = 1`, `opesmount_version = 1`, `rendeztech_version = 1`, `experience_draft_published_parity_ok = true`
  - `known_retired_test_fixtures_count = 2` (the two historical Stage 2 inactive test résumés verified by [`053_stage2_retired_fixture_diagnostics.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage6_m009_validation/053_stage2_retired_fixture_diagnostics.sql) under all 9 qualification conditions) and `unexpected_temp_verification_markers_count = 0`
  - `m007_core_guards_active = true`, `m008_guards_active = true`, `publish_rpcs_auth_and_grants_ok = true`, `rls_and_service_role_baseline_ok = true`
  - `existing_m009_helper = false`, `publish_content_already_has_m009_guard = false`

### Step 4 — Save Complete Preflight Output and Fingerprints
- Save the full Query `050` output and confirm the four SHA-256 content-state fingerprints (`fp_content_rows`, `fp_content_revisions`, `fp_non_session_audits`, `fp_combined_state`) match the recorded hosted baseline (`53878997938696547944f5f21b9e9889515494334ac51e6a45add013a92624f4`, `fc82d28173f78fc8fa7852e3f011333d624f212253462f00649ed004e5dd6848`, `37f2914242a53f0a2bbaff1fbe58eb02acb2f612da7511b0eb3205a90399f9d8`, `2a7153f298d048139367f85fc8540db9afd2c9b83f1922d12b95ba022f71dcc3`) prior to approval; investigate any unexpected drift before proceeding.

### Step 5 — Mandatory Stop & Operator Approval Gate
- **STOP** after Step 4. Obtain explicit operator authorization before executing Migration `009`.

### Step 6 — Execute Migration `009` (`009_noop_publish_guard.sql`)
- Only after explicit approval, paste and execute [`009_noop_publish_guard.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/009_noop_publish_guard.sql) in full inside a single transaction (`BEGIN; ... COMMIT;`).
- Confirm completion with zero SQL errors. Migration `009` does not modify tables, columns, existing rows, revisions, or audit logs.

### Step 7 — Execute Read-Only Post-Migration Verification (`051_m009_post_migration_verification.sql`)
- Execute [`051_m009_post_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage6_m009_validation/051_m009_post_migration_verification.sql).
- Confirm `verification_verdict = 'M009_NOOP_PUBLICATION_GUARD_VERIFIED_ACTIVE'`, `noop_helper_locked_ok = true`, `publish_content_guarded_by_m009_ok = true`, `publish_content_guarded_delegation_ok = true`, `existing_triggers_intact = true`, `rls_and_service_role_baseline_ok = true`, `exact_14_views_97_ok = true`, `c_projects = 9`, `c_case_studies = 9`, `unexpected_unpublished_drafts = 0`, `known_retired_test_fixtures_count = 2`, `unexpected_temp_verification_markers_count = 0`, `broken_case_studies = 0`, and `broken_archive_links = 0`.

### Step 8 — Compare Before-and-After Fingerprints (`050` vs `051`)
- Explicitly compare `fp_content_rows`, `fp_content_revisions`, `fp_non_session_audits`, and `fp_combined_state` returned by Query `051` against the saved Query `050` values.
- **Note:** Only claim exact before-and-after content/history parity once every fingerprint hash matches identically. (Volatile session-only events are excluded from `fp_non_session_audits`.)

### Step 9 — Execute Downstream Verification Queries (`041`, `031`, `024`, `023`)
1. [`041_m008_post_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/041_m008_post_migration_verification.sql) -> `M008_SCHEMA_INTEGRITY_VERIFIED_ACTIVE`.
2. [`031_d0_post_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/031_d0_post_migration_verification.sql) -> `D0_SAFEGUARDS_VERIFIED_ACTIVE`.
3. [`024_live_content_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage3_seed/024_live_content_migration_verification.sql) *(Note: on hosted Supabase, check `17` counts `Techgentsia` `v4 <> 1` as expected from D.3 history, while all inventory, projection, bucket, and parity checks remain clean)*.
4. [`023_post_seed_permission_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage3_seed/023_post_seed_permission_verification.sql) -> `BASELINE_RESTORED`.

### Step 10 — Verify Actual Anonymous Public Hydration
- Verify live anonymous public hydration against hosted `v_published_*` views (`14/14` HTTP `200`, `97/97` rows, `hydratePortfolioContent()` returns `source === 'supabase'`, `validationIssues === []`, `4/4` `experience_items` match canonical catalog, zero test markers).

### Step 11 — Mandatory Stop for Explicit CMS Reactivation Approval
- **STOP** here. Keep `VITE_ENABLE_ADMIN_MUTATIONS=false` until explicit operator approval is granted to re-enable local mutations (`VITE_ENABLE_ADMIN_MUTATIONS=true` in `.env.local` only) and run the controlled `Rendeztech` (`3ba07614-ee2d-5681-b803-cdf71662a73d`) Draft -> Isolation -> Discard -> Clean No-Op Guard -> Reversible Publish verification.

---

## Failure & Rollback Protocol (No Automatic Rollback)

If **any** step or diagnostic fails during Stage 6 execution:
1. **Keep the CMS mutation gate disabled** (`VITE_ENABLE_ADMIN_MUTATIONS=false`).
2. **Stop further execution** immediately.
3. **Preserve all evidence** (complete outputs of Queries `050`, `051`, `041`, `031`, `024`, `023`, fingerprints, and exact PostgreSQL error messages).
4. **Investigate the failure** to determine root cause.
5. **Do NOT execute automatic rollback** merely because an unrelated diagnostic fails.
6. **Obtain explicit operator approval before executing [`052_m009_rollback.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage6_m009_validation/052_m009_rollback.sql)** (`BEGIN; ... COMMIT;`), which drops `_assert_publish_has_effective_changes(TEXT, TEXT)` and restores the exact Stage 5 (`008`) `public.publish_content(TEXT, TEXT, TEXT)` implementation and grants without altering content or history.
