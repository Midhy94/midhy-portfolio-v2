# Stage 4 / Phase D.0 — Hosted Execution & Rollback Guide

Execute these steps manually in the Supabase Dashboard -> SQL Editor **before** enabling Milestone D.3 CMS publishing operations. **Do not skip preflight, approval stop, or post-migration verification.**

## Target Project Verification (Mandatory Before Any SQL)
Confirm in the Supabase Dashboard header and project settings that you are connected to the exact production target:
- **Project Name:** `midhy-portfolio`
- **Project Reference ID:** `qyamdhztbktqdmzxbpfg` (`https://qyamdhztbktqdmzxbpfg.supabase.co`)
- **Region:** South Asia (Mumbai) / `ap-south-1`

> [!CAUTION]
> **NEVER run `007_d0_core_publishing_safeguards.sql` or `032_d0_rollback.sql` against the wrong Supabase project.** Always verify `qyamdhztbktqdmzxbpfg` before executing any query.

---

## Mandatory 6-Step Execution Order

### Step 1 — Read-Only Hosted Preflight (`030_d0_preflight_verification.sql`)
1. Open the Supabase SQL Editor on project `qyamdhztbktqdmzxbpfg`.
2. Paste and execute [`030_d0_preflight_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/030_d0_preflight_verification.sql) (strictly `SELECT`-only, zero writes).
3. Confirm `preflight_verdict = 'READY_FOR_STAGE4_D0_MIGRATION'` (`site_settings_count = 1`, `site_settings_valid = 1`, `site_settings_status = 'published'`, `site_settings_visible = true`, `core_sections_count = 11`, `core_sections_published_valid = 11`, `core_sections_key_mismatch = 0`, `existing_d0_triggers = 0`, `existing_d0_functions = 0`).

### Step 2 — Mandatory Stop & Approval Gate
1. **STOP** after Step 1. Do **not** proceed to `007` if `preflight_verdict` is anything other than `'READY_FOR_STAGE4_D0_MIGRATION'`.
2. Record/review the Step 1 preflight row output before proceeding.
   - If `preflight_verdict = 'ALREADY_PARTIAL_OR_APPLIED'`, stop and run `031` to inspect existing D.0 state.
   - If `preflight_verdict = 'BLOCKED_INSPECT_CORE_STATE'`, stop and inspect `site_settings` / `personal_sections` live rows.

### Step 3 — Apply Migration 007 (`007_d0_core_publishing_safeguards.sql`)
1. Only after Step 1 returns `'READY_FOR_STAGE4_D0_MIGRATION'`, run [`007_d0_core_publishing_safeguards.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/007_d0_core_publishing_safeguards.sql) **in full** as a single SQL Editor execution (`BEGIN; ... COMMIT;`).
2. Confirm execution finishes cleanly with zero errors. If any error occurs, the `BEGIN; ... COMMIT;` transaction rolls back automatically; stop and inspect the error before retrying.

### Step 4 — Read-Only Post-Migration Verification (`031_d0_post_migration_verification.sql`)
1. Execute [`031_d0_post_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/031_d0_post_migration_verification.sql) (strictly `SELECT`-only).
2. Confirm `verification_verdict = 'D0_SAFEGUARDS_VERIFIED_ACTIVE'` (`site_settings_trigger_ok = true`, `personal_sections_trigger_ok = true`, `section_key_update_revoked = true`, `trigger_fn_security_ok = true`, `private_helpers_locked_ok = true`, `unpublish_grants_ok = true`, `delete_grants_ok = true`, `restore_grants_ok = true`, `pub_site_settings = 1`, `pub_core_sections = 11`).
3. If `verification_verdict <> 'D0_SAFEGUARDS_VERIFIED_ACTIVE'`, **STOP** and run the Emergency Rollback Procedure (`032_d0_rollback.sql`).

### Step 5 — Live Content & Publishing Invariant Audit (`024_live_content_migration_verification.sql`)
1. Execute [`024_live_content_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage3_seed/024_live_content_migration_verification.sql) (strictly `SELECT`-only).
2. Confirm row `00_migration_verdict` returns `observed_a = 21`, `observed_b = 0`, `expected = '21,0 (ALL PASS)'`, `status = 'PASS'`, and all 21 checks `01`–`21` show `status = 'PASS'`.
3. If any check `01`–`21` fails, **STOP**, capture the failing check row, and execute Emergency Rollback (`032_d0_rollback.sql`).

### Step 6 — Final Hosted Baseline & Public Portfolio Parity Confirmation
1. Verify the public website still hydrates cleanly from Supabase published views across `/`, `/about`, `/work`, and `/work/archive` (zero console errors, zero fallback to static snapshot).
2. Record final sign-off before unlocking Milestone D.3 publishing workflows.

---

## Separate Emergency Rollback & Recovery Procedure (`032_d0_rollback.sql`)
Run **only** if Step 4 (`031`), Step 5 (`024`), or Step 6 fails, or if an operational incident requires reverting D.0 safeguards. Zero existing content rows, revisions, or audit logs are deleted or altered.

1. Execute [`032_d0_rollback.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/032_d0_rollback.sql) in full inside a single transaction (`BEGIN; ... COMMIT;`).
2. Re-run [`030_d0_preflight_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/030_d0_preflight_verification.sql) to confirm `existing_d0_triggers = 0`, `existing_d0_functions = 0`, `auth_has_section_key_update = true`, and `preflight_verdict = 'READY_FOR_STAGE4_D0_MIGRATION'`.
3. Re-run [`024_live_content_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage3_seed/024_live_content_migration_verification.sql) to confirm `00_migration_verdict` returns `status = 'PASS'` (`21,0 (ALL PASS)`).
4. Verify the public portfolio continues loading normally.
