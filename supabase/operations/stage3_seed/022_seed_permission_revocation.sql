-- ============================================================================
-- Operational SQL: 022_seed_permission_revocation.sql
-- Stage:           Milestone B — Stage 3 Post-Seed Privilege Removal
-- Execution:       MANDATORY manual execution in Supabase Dashboard -> SQL Editor
--                  IMMEDIATELY after `seed-supabase.mjs --execute` finishes,
--                  fails, or is interrupted (never rely on process `finally`).
-- Architecture:    Contains ONLY pure idempotent REVOKE statements separated from
--                  verification assertions so a failed check can NEVER roll back
--                  successful privilege removal. Run `023` right after!
-- ============================================================================

BEGIN;

-- 1. Explicitly revoke every column-level INSERT privilege granted by Query 020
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

-- 2. Revoke all table-level write/truncate/DDL privileges and reaffirm zero admin_users access
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER ON
  public.admin_users,
  public.media_assets,
  public.resume_documents,
  public.site_settings,
  public.social_links,
  public.seo_metadata,
  public.personal_sections,
  public.impact_metrics,
  public.experience_items,
  public.capability_groups,
  public.tool_categories,
  public.credential_items,
  public.project_categories,
  public.projects,
  public.case_studies,
  public.archive_pins,
  public.content_revisions,
  public.admin_audit_logs,
  public.v_published_site_settings,
  public.v_published_social_links,
  public.v_published_seo_metadata,
  public.v_published_personal_sections,
  public.v_published_impact_metrics,
  public.v_published_experience_items,
  public.v_published_capability_groups,
  public.v_published_tool_categories,
  public.v_published_credential_items,
  public.v_published_project_categories,
  public.v_published_projects,
  public.v_published_case_studies,
  public.v_published_archive_pins,
  public.v_published_active_resume
FROM PUBLIC, service_role;

REVOKE ALL ON public.admin_users FROM service_role;

COMMIT;
