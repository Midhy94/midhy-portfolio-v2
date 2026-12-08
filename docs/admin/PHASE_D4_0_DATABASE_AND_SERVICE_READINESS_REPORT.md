# Phase D.4.0 — Source Review Corrections & Hosted Review Package V2

**Date:** December 7, 2026
**Branch:** `feature/admin`
**Target Migration:** [`supabase/migrations/010_d4_portfolio_cms_workflows.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/010_d4_portfolio_cms_workflows.sql)
**Verdict:** `D4_0_HOSTED_DATABASE_AND_SERVICE_READINESS_PASS` *(Migration `010` committed & structurally verified on hosted Supabase `qyamdhztbktqdmzxbpfg`; functional mutation workflows verified locally on disposable PG16 + unit/integration suites)*

---

## 0. Hosted Stage 7 Execution Record (`D4_0_HOSTED_DATABASE_AND_SERVICE_READINESS_PASS`)

- **Migration `010` SHA-256:** `aef9f3cd38ee8572699e6394d360dd853ed47a0f509c271cc07a34f448c97842`
- **Hosted SQL Verification (`qyamdhztbktqdmzxbpfg`):**
  - Query `060`: `READY_FOR_STAGE7_M010_MIGRATION`
  - Migration `010`: Committed cleanly
  - Query `061`: `M010_STRUCTURAL_AND_SECURITY_VERIFIED_COMPARE_FINGERPRINTS` — all **8** hosted SHA-256 fingerprints matched bit-for-bit before and after Migration `010` (`fp_combined_state = efc546f898e053b0598baabbc97309ebe2115d707f0d68d294512657658385db`).
  - Query `023`: `BASELINE_RESTORED` (18 RLS tables, 14 published views, 97 published records, 5 categories, 9 projects, 9 case studies, 22 archive pins, 1 featured project, 4 homepage-selected projects, 6 real media assets, 1 active résumé, service-role read-only baseline intact).
  - Query `055`: `21/21 PASS`, zero projection or visibility violations.
- **Scope Distinction:** Hosted checks verified schema structure, ACL revocation, RPC definitions, RLS, and zero content mutation; functional D.4 mutation workflows (`create_content_draft_guarded`, `save_draft_guarded`, two-step featured assignment, cross-entity blocks) were verified locally on disposable PostgreSQL 16 and mocked service suites.

---

## 1. Column-Level Privilege Revocation & Visibility Guard (`010_d4_portfolio_cms_workflows.sql`)

- **Column-Level ACL Closure:** Explicitly revokes both table-level `INSERT, UPDATE, DELETE` **and** every column-level `INSERT (col)` / `UPDATE (col)` grant from `PUBLIC`, `anon`, and `authenticated` across `project_categories`, `projects`, `case_studies`, and `archive_pins` (both explicit column lists from Migration `002` and a `pg_attribute` loop over all non-dropped user columns), while preserving `SELECT`.
- **Featured Visibility Contract:** `v_published_projects` filters `published_is_visible = true`. Accordingly, `assign_featured_project_draft_guarded` requires `v_target.is_visible = true`, and `publish_featured_project_guarded` requires `v_new.published_is_visible = true`.
- **Zero Featured Projects Policy:** `idx_projects_single_draft_featured` and `idx_projects_single_published_featured` permit `0` or `1` featured project (never `2+`). Unpublishing or archiving a featured project explicitly clears `is_featured` and `published_is_featured`, leaving `0` featured projects until an admin assigns a new one (`FeaturedProject.vue` handles `v-if="project"` gracefully).

## 2. Complete Self-Contained Rollback (`062_m010_rollback.sql`)

- Single `BEGIN; ... COMMIT;` transaction that drops the 3 new M010 RPCs, restores the **exact verbatim pre-010 definitions** and `EXECUTE` grants of `save_draft_guarded`, `unpublish_content`, `archive_content` (from Migration `008`) and `publish_content` (from Migration `009`), and restores the exact pre-010 column-level `INSERT`/`UPDATE` grants on all 4 D.4 tables (from Migration `002`) without re-executing `008` or `009`.
- Normalized function + ACL SHA-256 (`pg_get_functiondef` + `proacl` + `relacl` + `attacl`) matched bit-for-bit before `010` and after standalone `062` rollback (`5509b6353b3fc1393a139f909753592fca4d99b604e0351afd7abfb76923886e`).

## 3. Full-Row Deterministic Fingerprints & Qualified Preflight/Post-Migration (`060` & `061`)

- **Full-Row Fingerprints (`060` & `061` identical CTEs):** Covers all **13 CMS content tables** (`to_jsonb(t)`), `media_assets`, `resume_documents`, `content_revisions` (including `snapshot_json` & `metadata_snapshot`), non-session `admin_audit_logs` (including `metadata`; volatile `login`/`logout`/`mfa_verify` excluded), `storage.objects` across the 4 portfolio buckets, and `featured_and_home_state`.
- **Qualified Retired Fixtures:** Reuses exact `050` qualification logic (`1bf81f32-e2af-400f-b16c-811d80ca7a98` & `d823955b-f7ec-40f4-93d2-b91246d63755`), reproduced in the local hosted-equivalent seed.
- **Local Verification Results (`d4_m010_v2_final`, dropped cleanly):**
  - `060` Preflight: `READY_FOR_STAGE7_M010_MIGRATION` (negative dirty-row check flipped to `BLOCKED_INSPECT_STATE`).
  - `061` Post-Migration: `M010_STRUCTURAL_AND_SECURITY_VERIFIED_COMPARE_FINGERPRINTS` (`d4_table_and_column_dml_revoked = t`, `d4_select_preserved = t`; negative re-grant check flipped to `M010_VERIFICATION_FAILED`).
  - All 8 fingerprints matched bit-for-bit across `060` -> `010`/`061` -> standalone `062`/`060` -> reapply `010`/`061` (`fp_combined_state = 355ae90e1d0db00786b93c37691d3c9d11a7a1d2fc88b196ba604bb6a2e82647`).

## 4. Regression & Build Gate

- **PG16 Suites:** `M010_ACL_ROLLBACK_FINGERPRINT_PASS`, `M010_D4_PORTFOLIO_WORKFLOWS_PASS`, `M010_D4_FEATURED_MATRIX_AND_RELATIONSHIPS_PASS`, `M010_D4_CONCURRENCY_PASS` (`4/4`), `M009_NOOP_PUBLISH_GUARD_SUITE_PASS`, `M009_MULTI_CONNECTION_CONCURRENCY_PASS` (`6/6`), `rls_negative_security_tests.sql` (`Suites 0–4`), `D0_SAFEGUARDS_PASS`, `M008_SCHEMA_INTEGRITY_PASS`, `M008_TRIGGER_DEFENSE_IN_DEPTH_PASS`, `MULTI_CONNECTION_CONCURRENCY_PASS` (`8/8`).
- **Application Gate:** `npm run type-check`, `npm run test:security` (`0` warnings), `node --test tests/*.test.mjs supabase/tests/*.test.mjs` (`81/81` PASS), `npm run build` (`VITE_ENABLE_ADMIN_MUTATIONS:"false"`).
