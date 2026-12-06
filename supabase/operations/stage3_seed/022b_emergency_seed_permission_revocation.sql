-- ============================================================================
-- Emergency Operational SQL: 022b_emergency_seed_permission_revocation.sql
-- Stage:           Milestone B — Stage 3 Standalone Emergency Revocation
-- Execution:       Run IMMEDIATELY in Supabase Dashboard -> SQL Editor if seeding
--                  fails, Terminal closes unexpectedly, or Query 022 errors.
-- Security Scope:  Standalone, idempotent revocation scoped STRICTLY to
--                  `service_role` ONLY (never touches PUBLIC, anon, or
--                  authenticated):
--                    1. Explicitly revokes all 191 column-level INSERT grants
--                       introduced by Query 020.
--                    2. Revokes all table-level write/TRUNCATE/DDL privileges
--                       across public schema tables/views from `service_role`.
--                    3. Revokes ALL privileges on `public.admin_users` from
--                       `service_role`.
-- ============================================================================

-- 1. Explicitly revoke all 191 column-level INSERT privileges from service_role
REVOKE INSERT (id, bucket_name, visibility_scope, object_path, public_url, mime_type, byte_size, alt_text, folder)
  ON public.media_assets FROM service_role;

REVOKE INSERT (id, media_asset_id, version_label, public_url, is_active, notes)
  ON public.resume_documents FROM service_role;

REVOKE INSERT (id, status, is_visible, published_is_visible, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.site_settings FROM service_role;

REVOKE INSERT (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.social_links FROM service_role;

REVOKE INSERT (id, route_key, published_route_key, status, is_visible, published_is_visible, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.seo_metadata FROM service_role;

REVOKE INSERT (id, section_key, published_section_key, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.personal_sections FROM service_role;

REVOKE INSERT (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.impact_metrics FROM service_role;

REVOKE INSERT (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.experience_items FROM service_role;

REVOKE INSERT (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.capability_groups FROM service_role;

REVOKE INSERT (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.tool_categories FROM service_role;

REVOKE INSERT (id, kind, published_kind, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.credential_items FROM service_role;

REVOKE INSERT (id, slug, published_slug, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.project_categories FROM service_role;

REVOKE INSERT (id, slug, published_slug, category_id, published_category_id, is_featured, published_is_featured, is_home_selected, published_is_home_selected, home_sort_order, published_home_sort_order, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, cover_media_id, published_cover_media_id, draft_data, published_data, version, published_at)
  ON public.projects FROM service_role;

REVOKE INSERT (id, project_id, slug, published_slug, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.case_studies FROM service_role;

REVOKE INSERT (id, project_id, published_project_id, category_id, published_category_id, media_asset_id, published_media_asset_id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.archive_pins FROM service_role;

REVOKE INSERT (entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note)
  ON public.content_revisions FROM service_role;

REVOKE INSERT (action, entity_type, entity_id, metadata)
  ON public.admin_audit_logs FROM service_role;

-- 2. Revoke all table-level write/truncate/DDL privileges and admin_users access for service_role ONLY
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
  ON ALL TABLES IN SCHEMA public
  FROM service_role;

REVOKE ALL
  ON public.admin_users
  FROM service_role;
