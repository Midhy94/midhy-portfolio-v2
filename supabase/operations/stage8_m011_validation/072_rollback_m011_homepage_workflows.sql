-- ============================================================================
-- STAGE 8 — QUERY 072: ROLLBACK MIGRATION 011 (ATOMIC HOMEPAGE WORKFLOWS)
-- ============================================================================
-- Drops Migration 011 RPCs and restores `public.publish_content(TEXT, TEXT, TEXT)`
-- to its exact verbatim Migration 010 definition and ACLs.
-- Note: Schema rollback does not reverse content published post-M011.
-- ============================================================================

BEGIN;

DROP FUNCTION IF EXISTS public.save_homepage_arrangement_draft_guarded(JSONB, JSONB, JSONB);
DROP FUNCTION IF EXISTS public.publish_homepage_arrangement_guarded(JSONB, JSONB, JSONB, JSONB, TEXT);
DROP FUNCTION IF EXISTS public.save_homepage_arrangement_draft_guarded(JSONB, UUID[], JSONB);
DROP FUNCTION IF EXISTS public.publish_homepage_arrangement_guarded(JSONB, UUID[], JSONB, TEXT);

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
  v_new_version INTEGER;
  v_published_at TIMESTAMPTZ;
  v_note TEXT;
  v_meta JSONB := '{}'::jsonb;
  v_proj public.projects%ROWTYPE;
  v_cs_proj_id UUID;
  v_cs_slug TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM public._lock_cms_mutation_scope(p_table, p_id);

  -- Migration 009 authoritative no-op guard (raises SQLSTATE 22023 / NO_OP_PUBLISH)
  PERFORM public._assert_publish_has_effective_changes(p_table, p_id);

  -- Migration 010: Block generic publish_content from bypassing publish_featured_project_guarded
  IF p_table = 'projects' THEN
    SELECT * INTO v_proj FROM public.projects WHERE id::text = p_id FOR UPDATE;
    IF v_proj.id IS NOT NULL AND v_proj.is_featured IS DISTINCT FROM v_proj.published_is_featured THEN
      RAISE EXCEPTION 'Featured project changes on projects:% must be published via publish_featured_project_guarded', p_id
        USING ERRCODE = '22023';
    END IF;
  END IF;

  -- Migration 010 cross-entity integrity: case_studies requires a published parent project
  IF p_table = 'case_studies' THEN
    SELECT project_id, slug INTO v_cs_proj_id, v_cs_slug
    FROM public.case_studies
    WHERE id::text = p_id
    FOR UPDATE;

    SELECT * INTO v_proj
    FROM public.projects
    WHERE id = v_cs_proj_id
    FOR SHARE;

    IF v_proj.id IS NULL OR v_proj.status <> 'published' OR v_proj.published_is_visible IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'Cannot publish case study (%): parent project (%) must be published and visible first',
        p_id, v_cs_proj_id
        USING ERRCODE = '22023';
    END IF;
    IF v_proj.published_slug IS DISTINCT FROM v_cs_slug THEN
      RAISE EXCEPTION 'Cannot publish case study (%): slug (%) must match parent project published_slug (%)',
        p_id, v_cs_slug, v_proj.published_slug
        USING ERRCODE = '22023';
    END IF;
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'publish', true);
  v_actor := auth.uid();
  v_note := left(COALESCE(p_note, ''), 240);

  CASE p_table
    WHEN 'site_settings' THEN
      UPDATE public.site_settings
      SET published_data = draft_data, published_is_visible = true,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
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

  INSERT INTO public.content_revisions (entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note, created_by)
  VALUES (p_table, p_id, v_new_version, v_draft, v_meta, v_note, v_actor);

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'publish', p_table, p_id, jsonb_build_object('version', v_new_version, 'note', v_note));

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', p_table,
    'id', p_id,
    'version', v_new_version,
    'published_at', v_published_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) TO authenticated;

COMMIT;
