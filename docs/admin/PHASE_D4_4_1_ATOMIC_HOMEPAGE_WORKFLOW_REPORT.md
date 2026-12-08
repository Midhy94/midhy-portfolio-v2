# Phase D.4.4.1 — Atomic Homepage Publication Workflow & Stage 8 Review Package

**Status:** `D4_4_1_M011_LOCAL_REVIEW_PACKAGE_READY`  
**Branch:** `feature/admin`  
**Release Gate:** `VITE_ENABLE_ADMIN_MUTATIONS=false` (Locked in `.env.local`, `.env.example`, and compiled `dist/`)  
**Scope:** Migration `011` (`save_homepage_arrangement_draft_guarded`, `publish_homepage_arrangement_guarded`, `publish_content` bypass guard), Stage 8 Review SQL (`070`–`072`), PG16 Workflow/Concurrency/Rollback Verification, and Gated Frontend Integration

---

## 1. D.4.4 Approval & Remaining Limitation Addressed
- Recorded `D4_4_INTERFACE_AND_READ_ONLY_VERIFICATION_PASS` (`13/13` manual operator checks PASS, `100/100` automated tests PASS) in [`PHASE_D4_4_FEATURED_HOMEPAGE_MANAGER_REPORT.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/PHASE_D4_4_FEATURED_HOMEPAGE_MANAGER_REPORT.md).
- Addressed the Migration `010` limitation where homepage metadata (`is_home_selected`, `home_sort_order`) could only be published per-project via generic `publish_content`.

---

## 2. Proposed Migration 011 Architecture & Signatures

File: [`supabase/migrations/011_atomic_homepage_workflows.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/011_atomic_homepage_workflows.sql)

1. **`public.save_homepage_arrangement_draft_guarded(p_items JSONB, p_expected_current_draft_ids UUID[] DEFAULT NULL, p_expected_versions JSONB DEFAULT '{}'::jsonb)`**
   - `SECURITY DEFINER`, `SET search_path = public, auth`, `is_admin_mfa()` AAL2 check (`42501`).
   - Validates `p_items` (`[{ id, home_sort_order }]`), rejects duplicate UUIDs/orders, negative/zero orders, unexpected keys, and archived projects (`22023`).
   - Acquires `_lock_cms_mutation_scope('projects', 'homepage_arrangement')` (`cms_work_media_graph_lock`) and locks non-archived `projects` `ORDER BY id ASC FOR UPDATE`.
   - Verifies `p_expected_current_draft_ids` and per-project `(version, updated_at)` tokens across all incoming + removed projects (`40001`).
   - Updates ONLY `is_home_selected`, `home_sort_order`, `has_unpublished_changes`, `version`, `updated_by` and logs `update_draft` in `admin_audit_logs` (`actor_user_id, action, entity_type, entity_id, metadata`). Never modifies `draft_data`, `published_data`, `is_featured`, or `sort_order`.
2. **`public.publish_homepage_arrangement_guarded(p_items JSONB, p_expected_published_ids UUID[], p_expected_versions JSONB, p_note TEXT DEFAULT '')`**
   - Atomic all-or-nothing transaction across all affected projects (additions, removals, reorders).
   - Enforces concurrency validation (`40001` on `p_expected_published_ids` and per-project `(version, updated_at)`) **before** no-op (`NO_OP_HOMEPAGE_PUBLICATION` `22023`) and eligibility checks (`status = 'published'`, `published_is_visible = true`, no unpublished `homeShowcase`).
   - Updates `is_home_selected`, `home_sort_order`, `published_is_home_selected`, `published_home_sort_order`, recalculates `has_unpublished_changes` (preserving `true` when unrelated draft edits exist), increments `version`, inserts `content_revisions` (preserving `published_data` verbatim), and logs `publish` in `admin_audit_logs`. Unchanged projects have zero version/revision/audit side effects.
3. **`public.publish_content(p_table TEXT, p_id TEXT, p_note TEXT DEFAULT '')`**
   - Preserves all Migration `009`/`010` behavior while blocking `projects` with pending `is_home_selected` / `home_sort_order` diffs (`22023`), preventing bypass of `publish_homepage_arrangement_guarded`.
4. **Privileges:** `REVOKE ALL FROM PUBLIC, anon, authenticated; GRANT EXECUTE TO authenticated;` on all 3 functions.

---

## 3. Hosted Review Queries & Rollback
- [`070_pre_m011_homepage_workflow_readiness.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage8_m011_validation/070_pre_m011_homepage_workflow_readiness.sql) (read-only preflight + 7-part & combined SHA-256 fingerprints)
- [`071_post_m011_homepage_workflow_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage8_m011_validation/071_post_m011_homepage_workflow_verification.sql) (read-only post-migration structural, ACL & fingerprint verification)
- [`072_rollback_m011_homepage_workflows.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage8_m011_validation/072_rollback_m011_homepage_workflows.sql) (drops M011 RPCs and restores exact verbatim Migration `010` `publish_content` + ACLs; note: schema rollback does not reverse content published post-M011)

---

## 4. Verification Results

### Disposable PostgreSQL 16 Verification
- Applied Migrations `001`–`011` cleanly on disposable `d4_m011_verify`.
- [`m011_homepage_workflows.test.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/tests/m011_homepage_workflows.test.sql): `M011_HOMEPAGE_WORKFLOWS_TEST_PASS` (Scenarios A–Z: auth denials for anon/non-admin/AAL1/inactive admin, no-op zero side effects, duplicate UUID/order rejection, stale tokens `40001`, rollback on ineligible draft, draft isolation, generic `publish_content` bypass block, atomic publish preserving unrelated `draft_data`/`published_data`/`is_featured`/`sort_order`, and revision/audit integrity).
- [`m011_homepage_concurrency_tests.mjs`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/tests/m011_homepage_concurrency_tests.mjs): `M011_HOMEPAGE_CONCURRENCY_TESTS_PASS (4/4 race suites)` (concurrent homepage publications, homepage publish vs featured handoff, homepage publish vs generic save, homepage publish vs archive — 0 deadlocks, 0 partial states).
- **Rollback & Reapply:** Executed `072_rollback_m011_homepage_workflows.sql` (`ROLLBACK_PARITY_OK=true`), reapplied `011_atomic_homepage_workflows.sql`, re-ran SQL + concurrency tests (all PASS), and dropped `d4_m011_verify`.

### Frontend Integration & Sequential App Gates (Node `v24.23.0`)
- Wired `saveHomepageArrangementDraft` & `publishHomepageArrangement` in [`adminContentService.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/services/adminContentService.ts) and replaced per-project homepage publish controls in [`AdminFeaturedPage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/pages/AdminFeaturedPage.vue) with a single atomic **Publish Homepage Arrangement** action (gated behind `VITE_ENABLE_ADMIN_MUTATIONS=false`).
- `npm run type-check`: `EXIT 0` (`1s`).
- `npm run test:security`: `EXIT 0` (`1s`, `0` warnings).
- `node --test --test-timeout=30000 tests/*.test.mjs supabase/tests/*.test.mjs`: `EXIT 0`, **`101/101` PASS** (`0` fail, `0` skipped, `7s`).
- `npm run build`: `EXIT 0` (`6s`, `vite build` `5.34s`), `VITE_ENABLE_ADMIN_MUTATIONS:"false"` verified in `dist/assets/recordIdentity-*.js`.
- **Hosted Read-Only Parity:** `PUBLIC_API_AND_HYDRATION_ISOLATION_PASS` (`14/14` views, `97` rows, `hydrationSource: "supabase"`, `anonBaseDraftColumnStatus: 401`, `anonViewDraftColumnStatus: 400`).

---

## 5. Remaining Limitations & Future Scope
- Migration `011` is **not** applied to hosted Supabase yet (awaiting operator source review of `stage8-m011-homepage-workflows-review-v1.zip`).
- `VITE_ENABLE_ADMIN_MUTATIONS` remains `false` in `.env.local`, `.env.example`, and `dist/`.
- Archive Pins (`D.4`), Case Studies (`D.4`), **Phase D.5 Media Library & Project/Case-Study Image Uploads**, and **Future Dashboard UI Beautification** remain planned.
