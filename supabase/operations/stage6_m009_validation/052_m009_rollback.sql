-- ============================================================================
-- Stage 6 / Phase D.3.2 — Exact Atomic Rollback Script (052_m009_rollback.sql)
-- Purpose:
--   Cleanly reverts `009_noop_publish_guard.sql` back to the exact Stage 5
--   (`008_publication_schema_integrity.sql`) `public.publish_content()`
--   implementation and removes `_assert_publish_has_effective_changes(text, text)`
--   without touching any portfolio content, revisions, audit logs, or triggers.
-- ============================================================================

BEGIN;

-- 1. Drop the M009 publication equivalence helper
DROP FUNCTION IF EXISTS public._assert_publish_has_effective_changes(TEXT, TEXT);

-- 2. Restore the exact Stage 5 (`008_publication_schema_integrity.sql`) `publish_content` implementation
CREATE OR REPLACE FUNCTION public.publish_content(
  p_table TEXT,
  p_id TEXT,
  p_note TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_draft JSONB;
  v_meta JSONB := '{}'::jsonb;
  v_new_version INTEGER;
  v_published_at TIMESTAMPTZ;
  v_note TEXT;
  v_media_scope TEXT;
  v_cover_media_id UUID;
  v_pin_media_id UUID;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM public._lock_cms_mutation_scope(p_table, p_id);
  PERFORM set_config('app.cms_rpc_action', 'publish', true);

  v_actor := auth.uid();
  v_note := left(COALESCE(p_note, ''), 240);

  IF p_table = 'projects' THEN
    SELECT cover_media_id INTO v_cover_media_id
    FROM public.projects WHERE id::text = p_id FOR UPDATE;
    IF v_cover_media_id IS NOT NULL THEN
      SELECT visibility_scope INTO v_media_scope
      FROM public.media_assets WHERE id = v_cover_media_id FOR SHARE;
      IF v_media_scope IS DISTINCT FROM 'published' THEN
        RAISE EXCEPTION 'Cannot publish project: cover_media_id (%) must be promoted to portfolio-media-published first', v_cover_media_id
          USING ERRCODE = '22023';
      END IF;
    END IF;
  ELSIF p_table = 'archive_pins' THEN
    SELECT media_asset_id INTO v_pin_media_id
    FROM public.archive_pins WHERE id::text = p_id FOR UPDATE;
    IF v_pin_media_id IS NOT NULL THEN
      SELECT visibility_scope INTO v_media_scope
      FROM public.media_assets WHERE id = v_pin_media_id FOR SHARE;
      IF v_media_scope IS DISTINCT FROM 'published' THEN
        RAISE EXCEPTION 'Cannot publish archive pin: media_asset_id (%) must be promoted to portfolio-media-published first', v_pin_media_id
          USING ERRCODE = '22023';
      END IF;
    END IF;
  END IF;

  CASE p_table
    WHEN 'site_settings' THEN
      UPDATE public.site_settings
      SET published_data = draft_data, published_is_visible = is_visible, status = 'published',
          has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'social_links' THEN
      UPDATE public.social_links
      SET published_data = draft_data, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'seo_metadata' THEN
      UPDATE public.seo_metadata
      SET published_data = draft_data, published_route_key = route_key, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('route_key', route_key, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'personal_sections' THEN
      UPDATE public.personal_sections
      SET published_data = draft_data, published_section_key = section_key, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('section_key', section_key, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'impact_metrics' THEN
      UPDATE public.impact_metrics
      SET published_data = draft_data, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'experience_items' THEN
      UPDATE public.experience_items
      SET published_data = draft_data, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'capability_groups' THEN
      UPDATE public.capability_groups
      SET published_data = draft_data, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'tool_categories' THEN
      UPDATE public.tool_categories
      SET published_data = draft_data, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'credential_items' THEN
      UPDATE public.credential_items
      SET published_data = draft_data, published_kind = kind, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('kind', kind, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'project_categories' THEN
      UPDATE public.project_categories
      SET published_data = draft_data, published_slug = slug, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('slug', slug, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'projects' THEN
      UPDATE public.projects
      SET published_data = draft_data, published_slug = slug, published_category_id = category_id,
          published_is_featured = is_featured, published_is_home_selected = is_home_selected,
          published_home_sort_order = home_sort_order, published_sort_order = sort_order,
          published_is_visible = is_visible, published_cover_media_id = cover_media_id,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('slug', slug, 'category_id', category_id, 'is_featured', is_featured, 'is_home_selected', is_home_selected, 'home_sort_order', home_sort_order, 'sort_order', sort_order, 'is_visible', is_visible, 'cover_media_id', cover_media_id)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'case_studies' THEN
      UPDATE public.case_studies
      SET published_data = draft_data, published_slug = slug, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('slug', slug, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'archive_pins' THEN
      UPDATE public.archive_pins
      SET published_data = draft_data, published_project_id = project_id, published_category_id = category_id,
          published_media_asset_id = media_asset_id, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('project_id', project_id, 'category_id', category_id, 'media_asset_id', media_asset_id, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
  END CASE;

  IF v_new_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;

  PERFORM public._assert_no_draft_media_urls(v_draft);

  INSERT INTO public.content_revisions (entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note, created_by)
  VALUES (p_table, p_id, v_new_version, v_draft, COALESCE(v_meta, '{}'::jsonb), v_note, v_actor);

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'publish', p_table, p_id, jsonb_build_object('version', v_new_version, 'note', v_note, 'published_at', v_published_at));

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object('table', p_table, 'id', p_id, 'status', 'published', 'version', v_new_version, 'published_at', v_published_at);
END;
$$;

-- 3. Preserve exact least-privilege grants
REVOKE ALL ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.publish_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ, TEXT) TO authenticated;

COMMIT;
