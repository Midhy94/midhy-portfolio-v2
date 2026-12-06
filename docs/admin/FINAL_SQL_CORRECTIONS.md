# Milestone A — Final SQL Corrections Report

**Branch:** `feature/admin`  
**Target Environment:** `midhy-portfolio` (Supabase, South Asia / Mumbai `ap-south-1`)  
**Status:** Updated locally and ready for manual Supabase SQL Editor execution upon user approval.

---

## Summary of Targeted Corrections Applied

### 1. Revision Restoration & Editable Metadata Preservation (`001`, `004`)
- **Problem:** In `004_cms_workflows_and_audit_rpc.sql`, `restore_revision()` executed `EXECUTE format(...)` followed by `IF NOT FOUND`, which is ineffective in PostgreSQL because dynamic `EXECUTE` does **not** populate the `FOUND` variable. Additionally, `content_revisions` previously captured only `draft_data` (`snapshot_json`), omitting editable top-level metadata (`slug`, `sort_order`, `home_sort_order`, `is_visible`, `is_featured`, `is_home_selected`, `category_id`, `cover_media_id`, `project_id`, `media_asset_id`, `route_key`, `section_key`, `kind`).
- **Correction:**
  - Added `metadata_snapshot JSONB NOT NULL DEFAULT '{}'::jsonb` to `public.content_revisions` in [`001_initial_schema.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/001_initial_schema.sql).
  - Updated `publish_content()` and `delete_content()` in [`004_cms_workflows_and_audit_rpc.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/004_cms_workflows_and_audit_rpc.sql) to store full editable metadata snapshots alongside `snapshot_json`.
  - Replaced dynamic `IF NOT FOUND` in `restore_revision()` with static per-table `CASE` updates restoring **both** `draft_data` and editable metadata columns (verifying optional FKs still exist), keeping live `published_data`, `published_*`, `status`, and `version` untouched, setting `has_unpublished_changes = true`, and verifying **`GET DIAGNOSTICS v_row_count = ROW_COUNT; IF v_row_count <> 1 THEN RAISE EXCEPTION ...`**.

### 2. Controlled Content Deletion & Foreign Key Protection (`001`, `002`, `004`)
- **Problem:** Direct `DELETE` table grants to `authenticated` allowed deleting live published records directly, while `case_studies.project_id` (`ON DELETE CASCADE`) and `published_*` FKs (`ON DELETE SET NULL`) could silently delete or alter published content.
- **Correction:**
  - Changed `case_studies.project_id`, `projects.published_category_id`, `projects.published_cover_media_id`, `archive_pins.published_project_id`, `archive_pins.published_category_id`, and `archive_pins.published_media_asset_id` to **`ON DELETE RESTRICT`** in [`001_initial_schema.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/001_initial_schema.sql).
  - Revoked all direct `DELETE` privileges from `authenticated` across content tables in [`002_rls_policies_and_views.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/002_rls_policies_and_views.sql).
  - Added mandatory AAL2 `archive_content()` and `delete_content()` RPCs in [`004_cms_workflows_and_audit_rpc.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/004_cms_workflows_and_audit_rpc.sql): blocks deleting `status = 'published'` rows or `site_settings`, enforces category/project/case-study dependency checks, snapshots pre-delete records in `content_revisions`, and appends audit records in `admin_audit_logs`.

### 3. Published Media Immutability & Separation of DB vs App Protections (`002`, `003`, `004`)
- **Problem:** Direct `UPDATE` / `DELETE` privileges on `media_assets` and `FOR UPDATE` / `FOR DELETE` policies on `portfolio-media-published` allowed overwriting or removing live CDN media.
- **Correction:**
  - **Enforced at DB & Storage Policy Layer:**
    - Revoked direct `DELETE` and immutable column `UPDATE` (`bucket_name`, `visibility_scope`, `object_path`, `public_url`, `mime_type`, `byte_size`) on `media_assets`; restricted metadata edits via `media_admin_update_meta` (`NOT is_media_asset_protected(id)`).
    - Removed `FOR UPDATE` policies on `portfolio-media-published` and `portfolio-resumes` in [`003_storage_buckets_and_policies.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/003_storage_buckets_and_policies.sql) so public objects are write-once per UUID path.
    - Added `is_media_asset_protected()` and `is_storage_object_protected()` checks on `storage.objects` `FOR DELETE` policies and inside `delete_media_asset()` RPC so live referenced media cannot be removed.
  - **Enforced at Application Layer (Documented Limitation):**
    - Because Supabase Storage REST uploads and PostgreSQL transactions are two distinct HTTP calls, creating new immutable UUID copies during promotion and cleaning up unreferenced Storage blobs on mid-flight network drop or after `delete_media_asset()` are orchestrated by the Milestone B/D admin client cleanly with idempotent retry support.

### 4. Résumé Activation, Retirement & Privacy (`001`, `003`, `004`)
- **Problem:** Flipping `resume_documents.is_active = false` removes a CV from `v_published_active_resume`, **not** from the public CDN URL if the PDF file remains in `portfolio-resumes`.
- **Correction:**
  - Added `retired_at TIMESTAMPTZ` on `resume_documents`, `retire_resume(p_resume_id)`, and retired-path tracking in `activate_resume(p_resume_id, p_promoted_media_id)` in [`004_cms_workflows_and_audit_rpc.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/004_cms_workflows_and_audit_rpc.sql).
  - Unpublished and superseded résumés belong in private `portfolio-resumes-drafts` (`public = false`). `activate_resume()` verifies the new asset resides in `portfolio-resumes`, deactivates the previous CV, logs `'resume_activate'`, and returns `retired_public_bucket` + `retired_public_object_path` so the client removes the retired file from `portfolio-resumes` immediately (`storage.objects` `FOR DELETE` permits removal only once `is_active = false`).
  - Partial failure recovery: if DB activation commits but Storage cleanup fails, `/admin/resume` detects inactive `resume_documents` still sitting in `portfolio-resumes` and allows safe idempotent retry.

### 5. Draft-Only Validated Reordering (`004`)
- **Problem:** Previously `reorder_items()` offered a `p_publish_live` shortcut bypassing revision snapshots and lacked duplicate/unknown ID guards.
- **Correction:** Removed `p_publish_live` so `reorder_items(p_table, p_ids, p_column)` strictly updates draft ordering (`sort_order` / `home_sort_order`) cleanly, preserving live order until `publish_content()` writes a versioned revision. Validates non-empty array, zero `NULL` elements, zero duplicate UUIDs, and exact `ROW_COUNT = array_length(p_ids, 1)`.

### 6. Admin Provisioning Placeholder Hygiene (`supabase/admin_provisioning.sql`)
- **Correction:** Replaced the personal email literal with `ADMIN_EMAIL`, added validation rejecting execution if untouched, and updated SQL Editor instructions cleanly with zero passwords or keys stored.

### 7. Fail-Closed Migration 001 Baseline & Extended Regression Suite (`001`, `supabase/tests/rls_negative_security_tests.sql`)
- **Fail-closed baseline:** Added `ENABLE ROW LEVEL SECURITY` on all 18 tables + `REVOKE ALL ON ALL TABLES / FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated` directly at the end of [`001_initial_schema.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/001_initial_schema.sql) so zero objects are exposed before `002` applies.
- **Extended test coverage (`Suite 0` – `Suite 4`):** Tests fail-closed privileges, `anon` isolation, unauthorized `authenticated` rejection, `aal1` pre-MFA allowlist check vs AAL2 blocks, revision JSON + metadata restoration (`ROW_COUNT = 1`), direct published deletion/cascade blocks, referenced published media table/storage protection, resume activation/retirement lifecycle, and draft-only validated ordering.

---

## Remaining Limitations & Unverified Items
1. **No Local Database Engine:** `supabase`, `psql`, `docker`, and `pg_ctl` are absent on the local host; SQL execution and test suites remain **unverified at runtime** until executed manually in Supabase Dashboard SQL Editor.
2. **Distributed Storage + DB Transactions:** Storage uploads/removals cannot share an ACID transaction with PostgreSQL RPCs; partial-failure cleanup between `storage-api` and Postgres requires the application-level recovery workflow documented above.
3. **JSONB Reference Matching:** `is_media_asset_protected()` inspects structured media FKs directly plus substring `LIKE '%' || object_path || '%'` across JSONB payloads; orphaned historical `content_revisions` URLs are excluded by design to allow explicit archival pruning unless referenced by active drafts or live rows.
