-- ============================================================================
-- Stage 4 / Phase D.0 — Exact Atomic Rollback Script (032_d0_rollback.sql)
-- Purpose:
--   Reverts 007_d0_core_publishing_safeguards.sql cleanly, restoring exact
--   migration 004 definitions for `unpublish_content`, `delete_content`, and
--   `restore_revision` plus original `authenticated` column update privilege,
--   without touching any existing portfolio content, revisions, or audit logs.
-- ============================================================================

BEGIN;

-- 1. Drop D.0 triggers and trigger/helper functions
DROP TRIGGER IF EXISTS trg_site_settings_core_guard ON public.site_settings;
DROP TRIGGER IF EXISTS trg_personal_sections_core_guard ON public.personal_sections;

DROP FUNCTION IF EXISTS public.guard_core_records_immutable();
DROP FUNCTION IF EXISTS public._assert_core_published_payload_valid(TEXT, TEXT, JSONB);
DROP FUNCTION IF EXISTS public._jsonb_is_safe_url(TEXT);
DROP FUNCTION IF EXISTS public._jsonb_is_nonempty_str(JSONB, TEXT);
DROP FUNCTION IF EXISTS public._is_protected_core_section(TEXT);

-- 2. Restore original column UPDATE privilege from migration 002 baseline
GRANT UPDATE (
  section_key, sort_order, is_visible, draft_data, status, updated_by
) ON public.personal_sections TO authenticated;

-- 3. Restore exact migration 004 definitions for unpublish_content, delete_content, restore_revision
CREATE OR REPLACE FUNCTION public.unpublish_content(
  p_table TEXT,
  p_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_version INTEGER;
  v_row_count INTEGER := 0;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM set_config('app.cms_rpc_action', 'unpublish', true);
  v_actor := auth.uid();

  EXECUTE format(
    'UPDATE public.%I
     SET status = ''draft'',
         published_is_visible = false,
         updated_by = $1
     WHERE id::text = $2
     RETURNING version',
    p_table
  )
  INTO v_version
  USING v_actor, p_id;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 OR v_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (
    actor_user_id,
    action,
    entity_type,
    entity_id,
    metadata
  )
  VALUES (
    v_actor,
    'unpublish',
    p_table,
    p_id,
    jsonb_build_object('version', v_version)
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', p_table,
    'id', p_id,
    'status', 'draft',
    'version', v_version
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_content(
  p_table TEXT,
  p_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_status TEXT;
  v_version INTEGER;
  v_draft JSONB;
  v_row_count INTEGER := 0;
  v_dep_count INTEGER := 0;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);

  IF p_table = 'site_settings' THEN
    RAISE EXCEPTION 'site_settings singleton cannot be deleted'
      USING ERRCODE = '22023';
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'delete', true);
  v_actor := auth.uid();

  EXECUTE format(
    'SELECT status, version, draft_data FROM public.%I WHERE id::text = $1',
    p_table
  )
  INTO v_status, v_version, v_draft
  USING p_id;

  IF v_status IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
  END IF;

  IF v_status = 'published' THEN
    RAISE EXCEPTION 'Cannot delete published content (%:%); unpublish or archive it first', p_table, p_id
      USING ERRCODE = '22023';
  END IF;

  IF p_table = 'project_categories' THEN
    SELECT
      (SELECT count(*) FROM public.projects WHERE category_id::text = p_id OR published_category_id::text = p_id)
      + (SELECT count(*) FROM public.archive_pins WHERE category_id::text = p_id OR published_category_id::text = p_id)
    INTO v_dep_count;

    IF v_dep_count > 0 THEN
      RAISE EXCEPTION 'Cannot delete category %: referenced by % project/pin record(s)', p_id, v_dep_count
        USING ERRCODE = '23503';
    END IF;
  ELSIF p_table = 'projects' THEN
    SELECT
      (SELECT count(*) FROM public.case_studies WHERE project_id::text = p_id)
      + (SELECT count(*) FROM public.archive_pins WHERE project_id::text = p_id OR published_project_id::text = p_id)
    INTO v_dep_count;

    IF v_dep_count > 0 THEN
      RAISE EXCEPTION 'Cannot delete project %: referenced by % case study or archive pin record(s)', p_id, v_dep_count
        USING ERRCODE = '23503';
    END IF;
  END IF;

  INSERT INTO public.content_revisions (
    entity_type,
    entity_id,
    version_number,
    snapshot_json,
    metadata_snapshot,
    change_note,
    created_by
  )
  VALUES (
    p_table,
    p_id,
    GREATEST(v_version, 1),
    v_draft,
    jsonb_build_object('pre_delete_status', v_status),
    'Pre-delete snapshot',
    v_actor
  );

  EXECUTE format('DELETE FROM public.%I WHERE id::text = $1', p_table)
  USING p_id;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 THEN
    RAISE EXCEPTION 'Expected 1 deleted row in % for id %, got %', p_table, p_id, v_row_count
      USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (
    actor_user_id,
    action,
    entity_type,
    entity_id,
    metadata
  )
  VALUES (
    v_actor,
    'delete',
    p_table,
    p_id,
    jsonb_build_object('previous_status', v_status, 'version', v_version)
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', p_table,
    'id', p_id,
    'deleted', true
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.restore_revision(
  p_revision_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_rev public.content_revisions%ROWTYPE;
  v_meta JSONB;
  v_row_count INTEGER := 0;
  v_cat_id UUID;
  v_cover_id UUID;
  v_proj_id UUID;
  v_pin_media_id UUID;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  v_actor := auth.uid();

  SELECT * INTO v_rev
  FROM public.content_revisions
  WHERE id = p_revision_id;

  IF v_rev.id IS NULL THEN
    RAISE EXCEPTION 'Revision not found: %', p_revision_id
      USING ERRCODE = 'P0002';
  END IF;

  PERFORM public._assert_valid_content_table(v_rev.entity_type);
  PERFORM set_config('app.cms_rpc_action', 'restore_revision', true);
  v_meta := COALESCE(v_rev.metadata_snapshot, '{}'::jsonb);

  CASE v_rev.entity_type
    WHEN 'site_settings' THEN
      UPDATE public.site_settings
      SET draft_data = v_rev.snapshot_json,
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'social_links' THEN
      UPDATE public.social_links
      SET draft_data = v_rev.snapshot_json,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'seo_metadata' THEN
      UPDATE public.seo_metadata
      SET draft_data = v_rev.snapshot_json,
          route_key = COALESCE(NULLIF(v_meta->>'route_key', ''), route_key),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'personal_sections' THEN
      UPDATE public.personal_sections
      SET draft_data = v_rev.snapshot_json,
          section_key = COALESCE(NULLIF(v_meta->>'section_key', ''), section_key),
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'impact_metrics' THEN
      UPDATE public.impact_metrics
      SET draft_data = v_rev.snapshot_json,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'experience_items' THEN
      UPDATE public.experience_items
      SET draft_data = v_rev.snapshot_json,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'capability_groups' THEN
      UPDATE public.capability_groups
      SET draft_data = v_rev.snapshot_json,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'tool_categories' THEN
      UPDATE public.tool_categories
      SET draft_data = v_rev.snapshot_json,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'credential_items' THEN
      UPDATE public.credential_items
      SET draft_data = v_rev.snapshot_json,
          kind = COALESCE(NULLIF(v_meta->>'kind', ''), kind),
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'project_categories' THEN
      UPDATE public.project_categories
      SET draft_data = v_rev.snapshot_json,
          slug = COALESCE(NULLIF(v_meta->>'slug', ''), slug),
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'projects' THEN
      v_cat_id := NULLIF(v_meta->>'category_id', '')::uuid;
      IF v_cat_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.project_categories WHERE id = v_cat_id) THEN
        v_cat_id := NULL;
      END IF;

      v_cover_id := NULLIF(v_meta->>'cover_media_id', '')::uuid;
      IF v_cover_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.media_assets WHERE id = v_cover_id) THEN
        v_cover_id := NULL;
      END IF;

      UPDATE public.projects
      SET draft_data = v_rev.snapshot_json,
          slug = COALESCE(NULLIF(v_meta->>'slug', ''), slug),
          category_id = CASE WHEN v_meta ? 'category_id' THEN v_cat_id ELSE category_id END,
          is_featured = COALESCE((v_meta->>'is_featured')::boolean, is_featured),
          is_home_selected = COALESCE((v_meta->>'is_home_selected')::boolean, is_home_selected),
          home_sort_order = COALESCE((v_meta->>'home_sort_order')::integer, home_sort_order),
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          cover_media_id = CASE WHEN v_meta ? 'cover_media_id' THEN v_cover_id ELSE cover_media_id END,
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'case_studies' THEN
      UPDATE public.case_studies
      SET draft_data = v_rev.snapshot_json,
          slug = COALESCE(NULLIF(v_meta->>'slug', ''), slug),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'archive_pins' THEN
      v_proj_id := NULLIF(v_meta->>'project_id', '')::uuid;
      IF v_proj_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.projects WHERE id = v_proj_id) THEN
        v_proj_id := NULL;
      END IF;

      v_cat_id := NULLIF(v_meta->>'category_id', '')::uuid;
      IF v_cat_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.project_categories WHERE id = v_cat_id) THEN
        v_cat_id := NULL;
      END IF;

      v_pin_media_id := NULLIF(v_meta->>'media_asset_id', '')::uuid;
      IF v_pin_media_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.media_assets WHERE id = v_pin_media_id) THEN
        v_pin_media_id := NULL;
      END IF;

      UPDATE public.archive_pins
      SET draft_data = v_rev.snapshot_json,
          project_id = CASE WHEN v_meta ? 'project_id' THEN v_proj_id ELSE project_id END,
          category_id = CASE WHEN v_meta ? 'category_id' THEN v_cat_id ELSE category_id END,
          media_asset_id = CASE WHEN v_meta ? 'media_asset_id' THEN v_pin_media_id ELSE media_asset_id END,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;
  END CASE;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 THEN
    RAISE EXCEPTION 'Target record %:% not uniquely matched during restore (updated rows=%)',
      v_rev.entity_type, v_rev.entity_id, v_row_count
      USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (
    actor_user_id,
    action,
    entity_type,
    entity_id,
    metadata
  )
  VALUES (
    v_actor,
    'restore_revision',
    v_rev.entity_type,
    v_rev.entity_id,
    jsonb_build_object(
      'revision_id', p_revision_id,
      'restored_version', v_rev.version_number,
      'restored_metadata', (v_meta <> '{}'::jsonb)
    )
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', v_rev.entity_type,
    'id', v_rev.entity_id,
    'restored_version', v_rev.version_number,
    'loaded_into', 'draft'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.unpublish_content(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_content(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.restore_revision(UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.unpublish_content(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_content(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.restore_revision(UUID) TO authenticated;

COMMIT;
