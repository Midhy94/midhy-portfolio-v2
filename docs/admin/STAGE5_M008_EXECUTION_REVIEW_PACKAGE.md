# Stage 5 / Phase D.3.0 — Migration `008` Execution & Validation Review Package

> [!IMPORTANT]
> **Remote Execution Status:** **EXECUTED & VERIFIED ACTIVE ON HOSTED SUPABASE (`qyamdhztbktqdmzxbpfg`).**
> All hosted SQL checks passed cleanly (`040`: `READY_FOR_STAGE5_M008_MIGRATION`; `008`: committed; `041`: `M008_SCHEMA_INTEGRITY_VERIFIED_ACTIVE`; `031`: `D0_SAFEGUARDS_VERIFIED_ACTIVE`; `024`: `21/21 PASS`; `023`: `BASELINE_RESTORED`), followed by post-migration live public hydration (`14/14` views `200 OK`, `97/97` records, `HYDRATION_SOURCE: supabase`, `6/6` asset SHA-256 matches, `0` leaks) and `13/13` live Chrome route checks. `VITE_ENABLE_ADMIN_MUTATIONS` remains `false` by default until explicit operator sign-off for Step 9 controlled local CMS activation testing.

## 1. Verified Execution Package & SHA-256 Checksums

- **Review Archive:** [`stage5-m008-validation-review.zip`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/stage5-m008-validation-review.zip)

| Role / Artifact | Repository Path | Size (Bytes) | Lines | SHA-256 |
| --- | --- | ---: | ---: | --- |
| Step 1 — Preflight Check | [`supabase/operations/stage5_m008_validation/040_m008_preflight_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/040_m008_preflight_verification.sql) | 7,461 | 130 | `dc4aa27ad3bbb16e5583e18e8e91e7f315d92330313124d95ddd2f88746005e3` |
| Step 3 — Migration `008` | [`supabase/migrations/008_publication_schema_integrity.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/008_publication_schema_integrity.sql) | 146,092 | 3,092 | `b1629c098da7196186f20d04c8eaa9b71c9cba924980b90f0216f07a9b47341d` |
| Step 4 — Post-Migration Check | [`supabase/operations/stage5_m008_validation/041_m008_post_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/041_m008_post_migration_verification.sql) | 11,846 | 216 | `8e2ac8b1604a5043aa97cd97d2acc8c8cdc818b6de9abd97c3d08b12f6ef75bf` |
| Step 5 — D.0 Safeguards Check | [`supabase/operations/stage4_d0_safeguards/031_d0_post_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/031_d0_post_migration_verification.sql) | 7,560 | 125 | `52bf2d7c43d810642d200588b22e16db38f392b6766beaa0b48acb875e0b27bf` |
| Step 6 — 21-Check Content Audit | [`supabase/operations/stage3_seed/024_live_content_migration_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage3_seed/024_live_content_migration_verification.sql) | 36,475 | 284 | `bc2c0119ae234321696de86e192466560933dacd89175c49ca856ba98488d11b` |
| Step 7 — Permission Baseline | [`supabase/operations/stage3_seed/023_post_seed_permission_verification.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage3_seed/023_post_seed_permission_verification.sql) | 8,233 | 124 | `1359b965a7a738bfd6b52e91250264d25d5ebf42263d8151d3bcc1a2c8071ab5` |
| Rollback — Revert to `007` | [`supabase/operations/stage5_m008_validation/042_m008_rollback.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/042_m008_rollback.sql) | 62,320 | 1,791 | `5bd43aaf41f54e191663010f09ec8bbb4e5f388a50853225f748a4a7fdce7f2a` |
| Hosted Execution Runbook | [`supabase/operations/stage5_m008_validation/HOSTED_EXECUTION_GUIDE.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/HOSTED_EXECUTION_GUIDE.md) | 7,326 | 67 | `2d098813b057721224d02bd9d211e99d111e5bf4fb4ced11788a829e37c5e413` |
| SQL Parity & Security Suite | [`supabase/tests/m008_publication_schema_integrity.test.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/tests/m008_publication_schema_integrity.test.sql) | 38,565 | 667 | `3ce9eeec3910f516380e01355b9c1d8602b09c608a3711ffe0080784a6c030ad` |
| Multi-Connection Concurrency Test | [`supabase/tests/m008_concurrency_multi_connection.mjs`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/tests/m008_concurrency_multi_connection.mjs) | 23,647 | 404 | `7495cf0133c241ade96cb34bc4b5a304a4f8d8461611d58f01783f14cbf039b5` |
| Schema Parity & Concurrency Matrix | [`docs/admin/STAGE5_M008_SCHEMA_PARITY_MATRIX.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/STAGE5_M008_SCHEMA_PARITY_MATRIX.md) | 17,569 | 56 | `af1304c5a947c9530cda687349464afdff72542a819270974bbd1526b5fa052e` |
| Client Schema Reference | [`src/schemas/portfolioSchemas.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/schemas/portfolioSchemas.ts) | 21,354 | 624 | `99d117cff35b5dd33c5f956c392cc7e2a4c3b8e27700a9cc019478841433dd4f` |

---

## 2. Hardening Implemented in Updated Migration `008`

1. **Cross-Record Concurrency & Deadlock Elimination (`_lock_cms_mutation_scope` + Bidirectional Row Locks):**
   - Pre-DML transaction-scoped serialization via `public._lock_cms_mutation_scope(p_table, p_id)` acquires global graph locks (`cms_work_media_graph_lock`, `resume_documents_active_lock`, plus per-record lock) in a fixed total order **before** any heap tuple write lock is acquired by any CMS RPC.
   - Replaces unlocked `NOT EXISTS` / `count(*)` queries in `guard_noncore_publication_integrity()` with explicit row locks (`FOR SHARE` / `FOR UPDATE`) across all parent/child dependencies (`project_categories` <-> `projects` / `archive_pins`, `projects` <-> `case_studies` / `archive_pins`, `case_studies` <-> `archive_pins`).
   - Closes the `case_studies` / `projects` slug rename loophole while dependent records are live.
   - Adds `public.guard_media_asset_integrity()` + `trg_m008_media_integrity` (`BEFORE UPDATE OR DELETE ON public.media_assets`) blocking demotion (`visibility_scope <> 'published'`), `bucket_name` changes, cleared `public_url`, or row deletion while any published `projects`, published `archive_pins`, or active `resume_documents` references the asset.
   - Serializes both `activate_resume()` and `retire_resume()` via `_lock_cms_mutation_scope('resume_documents', ...)` and row locks (`FOR UPDATE`).

2. **All 8 Optimistic `*_guarded` RPCs + Graph-Serialized Legacy Pathways + Frontend Wiring:**
   - Added `unpublish_content_guarded`, `archive_content_guarded`, `delete_content_guarded`, `restore_revision_guarded`, and `reorder_items_guarded` alongside `save_draft_guarded`, `publish_content_guarded`, and `discard_draft_guarded` (raising `40001` on stale `(version, updated_at)` tokens and ordering `reorder_items_guarded` locks via `ORDER BY id ASC FOR UPDATE`).
   - Updated [`adminContentService.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/services/adminContentService.ts), [`useCmsRecordController.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/composables/useCmsRecordController.ts), and D.3 list pages (`AdminExperiencePage.vue`, `AdminCredentialsPage.vue`, `AdminSkillsPage.vue`, `AdminSettingsPage.vue`) so every D.3 UI mutation calls `*_guarded` RPCs exclusively.
   - Legacy RPCs (`publish_content`, `unpublish_content`, `archive_content`, `delete_content`, `discard_draft`, `restore_revision`, `reorder_items`, `delete_media_asset`, `activate_resume`, `retire_resume`) retain backward-compatible signatures while acquiring `_lock_cms_mutation_scope` and row locks (`042_m008_rollback.sql` reverts all 10 cleanly back to `004`/`007` baseline).

3. **Full Zod / DB Parity + Pre-Commit Existing Data Validation:**
   - Fixed `archive_pins.pinNumber` integer range validation (`numeric = trunc(numeric)` in `1..2147483647`) and non-null `projects` boolean/sort columns (`published_is_featured`, `published_is_home_selected`, `published_home_sort_order`, `published_sort_order`).
   - Section 8 of `008` validates all existing published payloads, relationships, featured count, and active résumé state inside the migration transaction without altering content rows or inserting spurious revisions.

4. **Remaining Limitations & Operational Notes:**
   - **Legacy RPC Last-Writer-Wins Behavior:** While all 10 legacy RPCs (`publish_content`, `unpublish_content`, `archive_content`, `delete_content`, `discard_draft`, `restore_revision`, `reorder_items`, `delete_media_asset`, `activate_resume`, `retire_resume`) retain backward-compatible signatures and now acquire `_lock_cms_mutation_scope` plus row locks under `008` trigger guards, they **do not accept `(p_expected_version, p_expected_updated_at)` tokens**. Direct callers invoking legacy RPCs instead of the 8 `*_guarded` RPCs therefore execute as **last-writer-wins** once serialized (no `40001` optimistic conflict detection). All D.3 frontend CMS editors exclusively call `*_guarded` RPCs.
   - **Direct Owner SQL DML:** External SQL writes performed directly under table-owner privileges bypassing RPCs are still validated/blocked on invalid published state or active media demotion by triggers (`trg_m008_*`), though opposing raw SQL transactions bypassing `_lock_cms_mutation_scope` could encounter PostgreSQL deadlock detection (`40P01`) rather than corrupting data.
   - **Build-Time Flag:** `VITE_ENABLE_ADMIN_MUTATIONS` is an application release lock evaluated at Vite build time (`npm run build`); toggling it requires rebuilding and serving the updated bundle.
   - **Browser Interactive MFA Verification:** Unauthenticated `/admin/dashboard` and all 6 D.3 editor URLs fail closed to `/admin/login` in headless Chrome; verifying the 6 D.3 editors live inside `/admin/*` with AAL2 authentication requires the administrator's interactive email/password + TOTP session in a local browser.

## 3. Confirmed Hosted & Post-Migration Verification Status (`qyamdhztbktqdmzxbpfg`)

- **Hosted SQL Execution (`qyamdhztbktqdmzxbpfg`):**
  - Query `040`: `READY_FOR_STAGE5_M008_MIGRATION`
  - Migration `008`: Committed with zero errors
  - Query `041`: `M008_SCHEMA_INTEGRITY_VERIFIED_ACTIVE`
  - Query `031`: `D0_SAFEGUARDS_VERIFIED_ACTIVE`
  - Query `024`: `21/21 PASS`, zero failures
  - Query `023`: `BASELINE_RESTORED` (`18/18` RLS tables, `17/17` service-role readable tables, `14/14` published views, zero unexpected write privileges or anonymous leaks)
- **Post-Migration Live Read-Only Hydration & Integrity Audit:**
  - `14/14` `v_published_*` views returned HTTP `200` (`97` total published records: `site_settings: 1`, `social_links: 3`, `seo_metadata: 6`, `personal_sections: 11`, `impact_metrics: 3`, `experience_items: 4`, `capability_groups: 4`, `tool_categories: 4`, `credential_items: 15`, `project_categories: 5`, `projects: 9`, `case_studies: 9`, `archive_pins: 22`, `active_resume: 1`).
  - `hydratePortfolioContent()` returned `source: supabase`, `fallbackReason: null`, `validationIssues: []`.
  - All `6/6` migrated media & résumé Storage assets returned HTTP `200` and matched local source SHA-256 hashes (`brand/v1/designer-portrait.png`, `identity/v1/designer-portrait-legacy.png`, `identity/v1/designer-portrait-solid-dark.png`, `identity/v1/designer-portrait-cube-cutout.png`, `hero/v1/hero-gradient-blue.jpg`, `resumes/v1/Midhun_M_Resume.pdf`).
  - Anonymous checks against `admin_users`, `content_revisions`, `admin_audit_logs`, `projects?select=draft_data` returned `401` (`42501`), and `portfolio-media-drafts` listing returned `[]`.
- **Live Built Preview Headless Chrome Regression:** `13/13` desktop public routes (`/`, `/about`, `/work`, `/work/archive`, and all `9` `/work/:slug` case studies) + `5/5` mobile routes (`390x844`) + `7/7` unauthenticated `/admin` routes passed with `0` broken images, `0` horizontal overflow, `0` console/page errors, `0` failed requests, and `287` HTTP `200` live Supabase responses.

---

## 4. Controlled Draft-Save & Discard Investigation + Phase D.3.1 Local Hardening

- **Historical Queries [`043`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/043_rendeztech_audit_diagnostics.sql) & [`044`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/044_techgentsia_revision_integrity.sql) (Corrected Interpretation):**
  - Query `043` confirmed `Rendeztech` (`3ba07614-ee2d-5681-b803-cdf71662a73d`) remained untouched at `version = 1` (`0` `update_draft`, `0` `discard_draft`, `1` Milestone B `publish`), showing previous anonymous public-isolation checks proved public read stability rather than confirming a hosted `Rendeztech` draft existed.
  - Query `044` confirmed the `2026-12-06 18:05–18:06 UTC` mutations occurred on `Techgentsia Software Technologies` (`04aae8fd-e737-5b4e-b8ff-d84f17ec6c86`: `v2` no-op, `update_draft + publish v3` on `role`, `update_draft + publish v4` restoring `role`), and confirmed current `published_data` and `draft_data` across all `4` `experience_items` match the original Milestone B baseline canonically (`0` hosted restoration required).
- **Phase D.3.1 Local Hardening (`D3_1_LOCAL_MUTATION_SAFETY_PASS`, Release Gate Re-Locked `VITE_ENABLE_ADMIN_MUTATIONS=false`):**
  - Eliminated the reproduced mid-flight async form-overwrite race in [`useCmsRecordController.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/composables/useCmsRecordController.ts) using synchronous `activeOperation` locks, `selectionGeneration` tokens, `onScopeDispose` unmount protection, target UUID verification, and explicit network reconciliation.
  - Added validated `?record=<uuid>` (plus `?tab=...`) URL persistence via [`useAdminRecordSelection.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/composables/useAdminRecordSelection.ts) across all `6` D.3 editors with invalid-UUID error isolation (never silently falling back to another editable record).
  - Enforced strict two-step **Save draft -> Publish changes** (removing automatic save-then-publish), blocked UI no-op publications, enriched confirmation dialogs with record/version/diff details and safe default Cancel focus, and added batched record-name + shortened-UUID attribution in [`AdminDashboardPage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/pages/AdminDashboardPage.vue).
  - Details & proposed future DB no-op guard (`009`): see [`PHASE_D3_1_MUTATION_SAFETY_REPORT.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/PHASE_D3_1_MUTATION_SAFETY_REPORT.md).
- **Remaining Open Gate Before Closing Phase D.3:** Explicit approval to re-enable `VITE_ENABLE_ADMIN_MUTATIONS=true` locally and complete the controlled `Rendeztech` draft-save, public isolation, discard, dashboard audit verification, and reversible publication retest.
