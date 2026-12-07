-- ============================================================================
-- MIDHY PORTFOLIO V2 — PHASE D.3.2: DATABASE-LEVEL NO-OP PUBLICATION GUARD
-- ============================================================================
-- Migration: 009_noop_publish_guard.sql
-- Depends on: 001_initial_schema.sql .. 008_publication_schema_integrity.sql
-- Security model:
--   - Prevents redundant no-op publications on already-published records whose
--     effective public content (draft_data JSONB) and ALL table-specific
--     publishable projection columns are identical to live published state.
--   - Enforced authoritatively inside public.publish_content(), protecting
--     BOTH legacy publish_content() and optimistic publish_content_guarded()
--     through a single locked transaction path (advisory graph/entity lock
--     plus FOR UPDATE row lock held prior to comparison).
--   - Preserves all existing RPC signatures, return types, SECURITY DEFINER,
--     search_path, RLS policies, grants, schema/cross-record triggers, first
--     publications, unpublish->republish transitions, and metadata-only updates.
--   - Rejects no-op calls atomically with:
--       SQLSTATE = '22023'
--       MESSAGE  = 'NO_OP_PUBLISH: No unpublished content or metadata changes to publish for <table>:<id> (version v<n>)'
--       DETAIL   = 'code=NO_OP_PUBLISH'
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Authoritative Publication Equivalence Helper (Private / Revoked ACLs)
--    Acquires FOR UPDATE row lock on the exact target record, verifies existence
--    (P0002), and rejects no-op republishing when already published with
--    identical canonical JSONB payload and publishable projections.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._assert_publish_has_effective_changes(
  p_table TEXT,
  p_id TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_found BOOLEAN := false;
  v_status TEXT;
  v_version INTEGER;
  v_has_published_data BOOLEAN := false;
  v_is_equivalent BOOLEAN := false;
BEGIN
  PERFORM public._assert_valid_content_table(p_table);

  CASE p_table
    WHEN 'site_settings' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.site_settings
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'social_links' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND sort_order IS NOT DISTINCT FROM published_sort_order
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.social_links
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'impact_metrics' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND sort_order IS NOT DISTINCT FROM published_sort_order
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.impact_metrics
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'experience_items' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND sort_order IS NOT DISTINCT FROM published_sort_order
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.experience_items
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'capability_groups' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND sort_order IS NOT DISTINCT FROM published_sort_order
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.capability_groups
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'tool_categories' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND sort_order IS NOT DISTINCT FROM published_sort_order
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.tool_categories
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'seo_metadata' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND route_key IS NOT DISTINCT FROM published_route_key
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.seo_metadata
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'personal_sections' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND section_key IS NOT DISTINCT FROM published_section_key
          AND sort_order IS NOT DISTINCT FROM published_sort_order
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.personal_sections
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'credential_items' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND kind IS NOT DISTINCT FROM published_kind
          AND sort_order IS NOT DISTINCT FROM published_sort_order
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.credential_items
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'project_categories' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND slug IS NOT DISTINCT FROM published_slug
          AND sort_order IS NOT DISTINCT FROM published_sort_order
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.project_categories
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'projects' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND slug IS NOT DISTINCT FROM published_slug
          AND category_id IS NOT DISTINCT FROM published_category_id
          AND is_featured IS NOT DISTINCT FROM published_is_featured
          AND is_home_selected IS NOT DISTINCT FROM published_is_home_selected
          AND home_sort_order IS NOT DISTINCT FROM published_home_sort_order
          AND sort_order IS NOT DISTINCT FROM published_sort_order
          AND is_visible IS NOT DISTINCT FROM published_is_visible
          AND cover_media_id IS NOT DISTINCT FROM published_cover_media_id
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.projects
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'case_studies' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND slug IS NOT DISTINCT FROM published_slug
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.case_studies
      WHERE id::text = p_id
      FOR UPDATE;

    WHEN 'archive_pins' THEN
      SELECT
        true,
        status,
        version,
        (published_data IS NOT NULL),
        (
          draft_data IS NOT DISTINCT FROM published_data
          AND project_id IS NOT DISTINCT FROM published_project_id
          AND category_id IS NOT DISTINCT FROM published_category_id
          AND media_asset_id IS NOT DISTINCT FROM published_media_asset_id
          AND sort_order IS NOT DISTINCT FROM published_sort_order
          AND is_visible IS NOT DISTINCT FROM published_is_visible
        )
      INTO v_found, v_status, v_version, v_has_published_data, v_is_equivalent
      FROM public.archive_pins
      WHERE id::text = p_id
      FOR UPDATE;
  END CASE;

  IF NOT COALESCE(v_found, false) THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
  END IF;

  -- Block identical republishing ONLY when already published with non-null
  -- published_data and every publishable payload/projection matches live state.
  -- Ignores operational metadata (updated_at, published_at, updated_by,
  -- has_unpublished_changes dirty flag, and change note).
  IF v_status = 'published'
     AND COALESCE(v_has_published_data, false)
     AND COALESCE(v_is_equivalent, false) THEN
    RAISE EXCEPTION 'NO_OP_PUBLISH: No unpublished content or metadata changes to publish for %:% (version v%)',
      p_table, p_id, v_version
      USING ERRCODE = '22023',
            DETAIL = 'code=NO_OP_PUBLISH',
            HINT = 'Modify draft content or publishable metadata before publishing.';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public._assert_publish_has_effective_changes(TEXT, TEXT) FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. Authoritative publish_content() Entry Point (Used by both Legacy &
--    publish_content_guarded()) with Transactional No-Op Guard
-- ----------------------------------------------------------------------------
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

-- Preserve minimal least-privilege RPC grants
REVOKE ALL ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.publish_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ, TEXT) TO authenticated;

COMMIT;
