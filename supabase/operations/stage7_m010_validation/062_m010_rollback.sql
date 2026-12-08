-- ============================================================================
-- STAGE 7 — QUERY 062: MIGRATION 010 COMPLETE SELF-CONTAINED ROLLBACK
-- ============================================================================
-- Executes in a single BEGIN/COMMIT transaction:
--   1. Drops all 3 new M010 RPCs.
--   2. Restores exact verbatim pre-010 definitions of save_draft_guarded,
--      unpublish_content, archive_content (from M008) and publish_content (from M009).
--   3. Restores exact pre-010 EXECUTE grants on those 4 functions.
--   4. Restores exact pre-010 column-level INSERT/UPDATE grants on the 4 D.4
--      tables from 002_rls_policies_and_views.sql.
-- ============================================================================

BEGIN;

DROP FUNCTION IF EXISTS public.create_content_draft_guarded(TEXT, JSONB, JSONB);
DROP FUNCTION IF EXISTS public.assign_featured_project_draft_guarded(UUID, INTEGER, TIMESTAMPTZ, UUID, INTEGER, TIMESTAMPTZ);
DROP FUNCTION IF EXISTS public.publish_featured_project_guarded(UUID, INTEGER, TIMESTAMPTZ, UUID, INTEGER, TIMESTAMPTZ, TEXT);

CREATE OR REPLACE FUNCTION public.save_draft_guarded(
  p_table TEXT,
  p_id TEXT,
  p_draft_data JSONB,
  p_expected_version INTEGER,
  p_expected_updated_at TIMESTAMPTZ,
  p_sort_order INTEGER DEFAULT NULL,
  p_is_visible BOOLEAN DEFAULT NULL,
  p_extra JSONB DEFAULT '{}'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_cur_ver INTEGER;
  v_cur_upd TIMESTAMPTZ;
  v_new_upd TIMESTAMPTZ;
  v_dirty BOOLEAN;
  v_route_key TEXT;
  v_kind TEXT;
  v_slug TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);

  IF p_draft_data IS NULL OR jsonb_typeof(p_draft_data) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Draft payload for % must be a JSON object', p_table
      USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope(p_table, p_id);
  v_actor := auth.uid();

  EXECUTE format(
    'SELECT version, updated_at FROM public.%I WHERE id::text = $1 FOR UPDATE',
    p_table
  )
  INTO v_cur_ver, v_cur_upd
  USING p_id;

  IF v_cur_ver IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
  END IF;

  IF v_cur_ver IS DISTINCT FROM p_expected_version OR v_cur_upd IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'Concurrent modification detected on %:% (expected v% @ %, current v% @ %)',
      p_table, p_id, p_expected_version, p_expected_updated_at, v_cur_ver, v_cur_upd
      USING ERRCODE = '40001';
  END IF;

  CASE p_table
    WHEN 'site_settings' THEN
      UPDATE public.site_settings
      SET draft_data = p_draft_data,
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    WHEN 'personal_sections' THEN
      UPDATE public.personal_sections
      SET draft_data = p_draft_data,
          sort_order = COALESCE(p_sort_order, sort_order),
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    WHEN 'seo_metadata' THEN
      v_route_key := NULLIF(COALESCE(p_extra->>'route_key', ''), '');
      UPDATE public.seo_metadata
      SET draft_data = p_draft_data,
          route_key = COALESCE(v_route_key, route_key),
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    WHEN 'credential_items' THEN
      v_kind := NULLIF(COALESCE(p_extra->>'kind', ''), '');
      UPDATE public.credential_items
      SET draft_data = p_draft_data,
          kind = COALESCE(v_kind, kind),
          sort_order = COALESCE(p_sort_order, sort_order),
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    WHEN 'social_links', 'impact_metrics', 'experience_items', 'capability_groups', 'tool_categories' THEN
      EXECUTE format(
        'UPDATE public.%I SET draft_data = $1, sort_order = COALESCE($2, sort_order), is_visible = COALESCE($3, is_visible), updated_by = $4 WHERE id::text = $5 RETURNING updated_at, has_unpublished_changes',
        p_table
      )
      INTO v_new_upd, v_dirty
      USING p_draft_data, p_sort_order, p_is_visible, v_actor, p_id;

    WHEN 'project_categories' THEN
      v_slug := NULLIF(COALESCE(p_extra->>'slug', ''), '');
      UPDATE public.project_categories
      SET draft_data = p_draft_data,
          slug = COALESCE(v_slug, slug),
          sort_order = COALESCE(p_sort_order, sort_order),
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    ELSE
      RAISE EXCEPTION 'Table % must use its dedicated module save flow', p_table
        USING ERRCODE = '22023';
  END CASE;

  RETURN jsonb_build_object(
    'table', p_table,
    'id', p_id,
    'version', v_cur_ver,
    'updated_at', v_new_upd,
    'has_unpublished_changes', v_dirty
  );
END;
$$;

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

  -- Locks target row FOR UPDATE and rejects no-op publications BEFORE setting
  -- RPC session state or writing revisions/audits/timestamps.
  PERFORM public._assert_publish_has_effective_changes(p_table, p_id);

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
  v_section_key TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);

  IF p_table = 'site_settings' THEN
    RAISE EXCEPTION 'Core site_settings singleton cannot be unpublished' USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope(p_table, p_id);

  IF p_table = 'personal_sections' THEN
    SELECT section_key INTO v_section_key FROM public.personal_sections WHERE id::text = p_id FOR UPDATE;
    IF v_section_key IS NOT NULL AND public._is_protected_core_section(v_section_key) THEN
      RAISE EXCEPTION 'Core personal_section (%) cannot be unpublished', v_section_key USING ERRCODE = '22023';
    END IF;
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'unpublish', true);
  v_actor := auth.uid();

  EXECUTE format(
    'UPDATE public.%I SET status = ''draft'', published_is_visible = false, updated_by = $1 WHERE id::text = $2 RETURNING version',
    p_table
  )
  INTO v_version
  USING v_actor, p_id;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 OR v_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'unpublish', p_table, p_id, jsonb_build_object('version', v_version));

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object('table', p_table, 'id', p_id, 'status', 'draft', 'version', v_version);
END;
$$;

CREATE OR REPLACE FUNCTION public.archive_content(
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
  v_version INTEGER;
  v_row_count INTEGER := 0;
  v_note TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  IF p_table NOT IN (
    'social_links', 'impact_metrics', 'experience_items', 'capability_groups',
    'tool_categories', 'credential_items', 'project_categories', 'projects',
    'case_studies', 'archive_pins'
  ) THEN
    RAISE EXCEPTION 'Table % does not support archival', p_table USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope(p_table, p_id);
  PERFORM set_config('app.cms_rpc_action', 'archive', true);
  v_actor := auth.uid();
  v_note := left(COALESCE(p_note, ''), 240);

  IF p_table = 'projects' THEN
    UPDATE public.projects
    SET status = 'archived', is_visible = false, published_is_visible = false,
        is_featured = false, published_is_featured = false, is_home_selected = false,
        published_is_home_selected = false, updated_by = v_actor
    WHERE id::text = p_id
    RETURNING version INTO v_version;
  ELSE
    EXECUTE format(
      'UPDATE public.%I SET status = ''archived'', is_visible = false, published_is_visible = false, updated_by = $1 WHERE id::text = $2 RETURNING version',
      p_table
    )
    INTO v_version
    USING v_actor, p_id;
  END IF;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 OR v_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'archive', p_table, p_id, jsonb_build_object('version', v_version, 'note', v_note));

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object('table', p_table, 'id', p_id, 'status', 'archived', 'version', v_version);
END;
$$;


REVOKE ALL ON FUNCTION public.save_draft_guarded(TEXT, TEXT, JSONB, INTEGER, TIMESTAMPTZ, INTEGER, BOOLEAN, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_draft_guarded(TEXT, TEXT, JSONB, INTEGER, TIMESTAMPTZ, INTEGER, BOOLEAN, JSONB) TO authenticated;

REVOKE ALL ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.unpublish_content(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unpublish_content(TEXT, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.archive_content(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.archive_content(TEXT, TEXT, TEXT) TO authenticated;

GRANT INSERT (slug, sort_order, is_visible, draft_data, updated_by) ON public.project_categories TO authenticated;
GRANT UPDATE (slug, sort_order, is_visible, draft_data, updated_by) ON public.project_categories TO authenticated;

GRANT INSERT (slug, category_id, is_featured, is_home_selected, home_sort_order, sort_order, is_visible, cover_media_id, draft_data, updated_by) ON public.projects TO authenticated;
GRANT UPDATE (slug, category_id, is_featured, is_home_selected, home_sort_order, sort_order, is_visible, cover_media_id, draft_data, updated_by) ON public.projects TO authenticated;

GRANT INSERT (project_id, slug, is_visible, draft_data, updated_by) ON public.case_studies TO authenticated;
GRANT UPDATE (slug, is_visible, draft_data, updated_by) ON public.case_studies TO authenticated;

GRANT INSERT (project_id, category_id, media_asset_id, sort_order, is_visible, draft_data, updated_by) ON public.archive_pins TO authenticated;
GRANT UPDATE (project_id, category_id, media_asset_id, sort_order, is_visible, draft_data, updated_by) ON public.archive_pins TO authenticated;

COMMIT;
