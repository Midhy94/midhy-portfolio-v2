-- ============================================================================
-- Migration: 010_d4_portfolio_cms_workflows.sql
-- Project:   midhy-portfolio (South Asia - Mumbai / ap-south-1)
-- Target:    Supabase PostgreSQL 15+
-- Purpose:   Phase D.4 Database & Security Readiness for Portfolio Content
--            Management (`project_categories`, `projects`, `case_studies`,
--            `archive_pins`).
--
--   1. Closes direct table DML (`INSERT`/`UPDATE`) on all 4 D.4 tables for
--      `PUBLIC`, `anon`, and `authenticated` so all writes go exclusively
--      through AAL2 `SECURITY DEFINER` guarded RPCs.
--   2. Adds `create_content_draft_guarded` for AAL2-enforced draft creation.
--   3. Extends `save_draft_guarded` for `projects`, `case_studies`, and
--      `archive_pins` (blocking `is_featured` mutation in `p_extra`).
--   4. Implements unambiguous two-step featured project RPCs:
--        - `assign_featured_project_draft_guarded` (draft-only swap, dual-holder 40001)
--        - `publish_featured_project_guarded` (metadata-only atomic publish,
--          dual-holder 40001, preserves unrelated pending drafts, emits
--          revisions & audits for both affected records)
--   5. Preserves Migration 009 `NO_OP_PUBLISH` inside `publish_content`,
--      blocks generic `publish_content` from bypassing featured workflow,
--      and enforces cross-entity parent/dependent integrity.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Close Direct DML Bypass Paths on D.4 Tables (Table + Column-Level ACLs)
-- ----------------------------------------------------------------------------
-- PostgreSQL table-level REVOKE does not remove independently granted
-- column-level privileges from 002_rls_policies_and_views.sql. Revoke both
-- table-level and every column-level INSERT/UPDATE/DELETE privilege from
-- PUBLIC, anon, and authenticated while preserving SELECT.
REVOKE INSERT, UPDATE, DELETE ON
  public.project_categories,
  public.projects,
  public.case_studies,
  public.archive_pins
FROM PUBLIC, anon, authenticated;

REVOKE INSERT (slug, sort_order, is_visible, draft_data, updated_by),
       UPDATE (slug, sort_order, is_visible, draft_data, updated_by)
  ON public.project_categories FROM PUBLIC, anon, authenticated;

REVOKE INSERT (slug, category_id, is_featured, is_home_selected, home_sort_order, sort_order, is_visible, cover_media_id, draft_data, updated_by),
       UPDATE (slug, category_id, is_featured, is_home_selected, home_sort_order, sort_order, is_visible, cover_media_id, draft_data, updated_by)
  ON public.projects FROM PUBLIC, anon, authenticated;

REVOKE INSERT (project_id, slug, is_visible, draft_data, updated_by),
       UPDATE (project_id, slug, is_visible, draft_data, updated_by)
  ON public.case_studies FROM PUBLIC, anon, authenticated;

REVOKE INSERT (project_id, category_id, media_asset_id, sort_order, is_visible, draft_data, updated_by),
       UPDATE (project_id, category_id, media_asset_id, sort_order, is_visible, draft_data, updated_by)
  ON public.archive_pins FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_rec RECORD;
BEGIN
  FOR v_rec IN
    SELECT c.relname AS tbl, a.attname AS col
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    JOIN pg_attribute a ON a.attrelid = c.oid
    WHERE n.nspname = 'public'
      AND c.relname IN ('project_categories', 'projects', 'case_studies', 'archive_pins')
      AND a.attnum > 0
      AND NOT a.attisdropped
  LOOP
    EXECUTE format(
      'REVOKE INSERT (%I), UPDATE (%I) ON public.%I FROM PUBLIC, anon, authenticated',
      v_rec.col, v_rec.col, v_rec.tbl
    );
  END LOOP;
END $$;

-- ----------------------------------------------------------------------------
-- 2. Guarded Draft Creation RPC (`create_content_draft_guarded`)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_content_draft_guarded(
  p_table TEXT,
  p_draft_data JSONB,
  p_extra JSONB DEFAULT '{}'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_is_visible BOOLEAN;
  v_sort_order INTEGER;
  v_kind TEXT;
  v_slug TEXT;
  v_category_id UUID;
  v_project_id UUID;
  v_cover_media_id UUID;
  v_media_asset_id UUID;
  v_is_home_selected BOOLEAN;
  v_home_sort_order INTEGER;
  v_new_id UUID;
  v_new_ver INTEGER;
  v_new_upd TIMESTAMPTZ;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  IF p_table NOT IN (
    'social_links', 'impact_metrics', 'experience_items', 'capability_groups',
    'tool_categories', 'credential_items', 'project_categories',
    'projects', 'case_studies', 'archive_pins'
  ) THEN
    RAISE EXCEPTION 'Table % does not support draft creation via create_content_draft_guarded', p_table
      USING ERRCODE = '22023';
  END IF;

  IF p_draft_data IS NULL OR jsonb_typeof(p_draft_data) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Draft payload for % must be a JSON object', p_table
      USING ERRCODE = '22023';
  END IF;

  IF p_extra IS NOT NULL AND jsonb_typeof(p_extra) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'p_extra must be a JSON object'
      USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope(p_table, 'create_draft');
  v_actor := auth.uid();
  v_is_visible := COALESCE((p_extra->>'is_visible')::boolean, true);
  v_sort_order := COALESCE((p_extra->>'sort_order')::integer, 0);

  PERFORM set_config('app.cms_rpc_action', 'create_draft', true);

  CASE p_table
    WHEN 'credential_items' THEN
      v_kind := NULLIF(COALESCE(p_extra->>'kind', ''), '');
      IF v_kind IS NULL OR v_kind NOT IN ('achievement', 'education', 'certification', 'language') THEN
        RAISE EXCEPTION 'credential_items requires valid kind' USING ERRCODE = '22023';
      END IF;
      INSERT INTO public.credential_items (kind, sort_order, is_visible, status, has_unpublished_changes, draft_data, published_data, version, updated_by)
      VALUES (v_kind, v_sort_order, v_is_visible, 'draft', true, p_draft_data, NULL, 1, v_actor)
      RETURNING id, version, updated_at INTO v_new_id, v_new_ver, v_new_upd;

    WHEN 'social_links', 'impact_metrics', 'experience_items', 'capability_groups', 'tool_categories' THEN
      EXECUTE format(
        'INSERT INTO public.%I (sort_order, is_visible, status, has_unpublished_changes, draft_data, published_data, version, updated_by)
         VALUES ($1, $2, ''draft'', true, $3, NULL, 1, $4)
         RETURNING id, version, updated_at',
        p_table
      )
      INTO v_new_id, v_new_ver, v_new_upd
      USING v_sort_order, v_is_visible, p_draft_data, v_actor;

    WHEN 'project_categories' THEN
      v_slug := NULLIF(COALESCE(p_extra->>'slug', ''), '');
      IF v_slug IS NULL OR NOT public._jsonb_is_valid_slug(v_slug, 1, 40) THEN
        RAISE EXCEPTION 'project_categories requires valid slug (1..40 lowercase alphanumeric/hyphen)' USING ERRCODE = '22023';
      END IF;
      INSERT INTO public.project_categories (slug, sort_order, is_visible, status, has_unpublished_changes, draft_data, published_data, version, updated_by)
      VALUES (v_slug, v_sort_order, v_is_visible, 'draft', true, p_draft_data, NULL, 1, v_actor)
      RETURNING id, version, updated_at INTO v_new_id, v_new_ver, v_new_upd;

    WHEN 'projects' THEN
      v_slug := NULLIF(COALESCE(p_extra->>'slug', ''), '');
      IF v_slug IS NULL OR NOT public._jsonb_is_valid_slug(v_slug, 2, 100) THEN
        RAISE EXCEPTION 'projects requires valid slug (2..100 lowercase alphanumeric/hyphen)' USING ERRCODE = '22023';
      END IF;
      IF COALESCE((p_extra->>'is_featured')::boolean, false) THEN
        RAISE EXCEPTION 'New project drafts cannot be created with is_featured=true; use assign_featured_project_draft_guarded' USING ERRCODE = '22023';
      END IF;
      v_category_id := NULLIF(COALESCE(p_extra->>'category_id', ''), '')::uuid;
      IF v_category_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.project_categories WHERE id = v_category_id) THEN
        RAISE EXCEPTION 'Referenced category_id (%) does not exist', v_category_id USING ERRCODE = '23503';
      END IF;
      v_cover_media_id := NULLIF(COALESCE(p_extra->>'cover_media_id', ''), '')::uuid;
      IF v_cover_media_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.media_assets WHERE id = v_cover_media_id AND visibility_scope = 'published'
      ) THEN
        RAISE EXCEPTION 'Referenced cover_media_id (%) must be a published media asset', v_cover_media_id USING ERRCODE = '22023';
      END IF;
      v_is_home_selected := COALESCE((p_extra->>'is_home_selected')::boolean, false);
      v_home_sort_order := COALESCE((p_extra->>'home_sort_order')::integer, 0);

      INSERT INTO public.projects (
        slug, category_id, is_featured, is_home_selected, home_sort_order,
        sort_order, is_visible, cover_media_id, status, has_unpublished_changes,
        draft_data, published_data, version, updated_by
      )
      VALUES (
        v_slug, v_category_id, false, v_is_home_selected, v_home_sort_order,
        v_sort_order, v_is_visible, v_cover_media_id, 'draft', true,
        p_draft_data, NULL, 1, v_actor
      )
      RETURNING id, version, updated_at INTO v_new_id, v_new_ver, v_new_upd;

    WHEN 'case_studies' THEN
      v_project_id := NULLIF(COALESCE(p_extra->>'project_id', ''), '')::uuid;
      v_slug := NULLIF(COALESCE(p_extra->>'slug', ''), '');
      IF v_project_id IS NULL THEN
        RAISE EXCEPTION 'case_studies requires project_id' USING ERRCODE = '22023';
      END IF;
      IF NOT EXISTS (SELECT 1 FROM public.projects WHERE id = v_project_id) THEN
        RAISE EXCEPTION 'Referenced project_id (%) does not exist', v_project_id USING ERRCODE = '23503';
      END IF;
      IF v_slug IS NULL OR NOT public._jsonb_is_valid_slug(v_slug, 2, 100) THEN
        RAISE EXCEPTION 'case_studies requires valid slug (2..100 lowercase alphanumeric/hyphen)' USING ERRCODE = '22023';
      END IF;

      INSERT INTO public.case_studies (
        project_id, slug, is_visible, status, has_unpublished_changes,
        draft_data, published_data, version, updated_by
      )
      VALUES (
        v_project_id, v_slug, v_is_visible, 'draft', true,
        p_draft_data, NULL, 1, v_actor
      )
      RETURNING id, version, updated_at INTO v_new_id, v_new_ver, v_new_upd;

    WHEN 'archive_pins' THEN
      v_project_id := NULLIF(COALESCE(p_extra->>'project_id', ''), '')::uuid;
      IF v_project_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.projects WHERE id = v_project_id) THEN
        RAISE EXCEPTION 'Referenced project_id (%) does not exist', v_project_id USING ERRCODE = '23503';
      END IF;
      v_category_id := NULLIF(COALESCE(p_extra->>'category_id', ''), '')::uuid;
      IF v_category_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.project_categories WHERE id = v_category_id) THEN
        RAISE EXCEPTION 'Referenced category_id (%) does not exist', v_category_id USING ERRCODE = '23503';
      END IF;
      v_media_asset_id := NULLIF(COALESCE(p_extra->>'media_asset_id', ''), '')::uuid;
      IF v_media_asset_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.media_assets WHERE id = v_media_asset_id AND visibility_scope = 'published'
      ) THEN
        RAISE EXCEPTION 'Referenced media_asset_id (%) must be a published media asset', v_media_asset_id USING ERRCODE = '22023';
      END IF;

      INSERT INTO public.archive_pins (
        project_id, category_id, media_asset_id, sort_order, is_visible,
        status, has_unpublished_changes, draft_data, published_data, version, updated_by
      )
      VALUES (
        v_project_id, v_category_id, v_media_asset_id, v_sort_order, v_is_visible,
        'draft', true, p_draft_data, NULL, 1, v_actor
      )
      RETURNING id, version, updated_at INTO v_new_id, v_new_ver, v_new_upd;
  END CASE;

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'create', p_table, v_new_id::text, jsonb_build_object('version', v_new_ver, 'operation', 'create_content_draft_guarded'));

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', p_table,
    'id', v_new_id,
    'version', v_new_ver,
    'updated_at', v_new_upd,
    'status', 'draft',
    'has_unpublished_changes', true
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 3. Extend `save_draft_guarded` for `projects`, `case_studies`, `archive_pins`
-- ----------------------------------------------------------------------------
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
  v_category_id UUID;
  v_project_id UUID;
  v_cover_media_id UUID;
  v_media_asset_id UUID;
  v_has_category_id BOOLEAN;
  v_has_project_id BOOLEAN;
  v_has_cover_media_id BOOLEAN;
  v_has_media_asset_id BOOLEAN;
  v_is_home_selected BOOLEAN;
  v_home_sort_order INTEGER;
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

    WHEN 'projects' THEN
      IF p_extra ? 'is_featured' THEN
        RAISE EXCEPTION 'is_featured must be updated atomically via assign_featured_project_draft_guarded'
          USING ERRCODE = '22023';
      END IF;
      v_slug := NULLIF(COALESCE(p_extra->>'slug', ''), '');
      IF v_slug IS NOT NULL AND NOT public._jsonb_is_valid_slug(v_slug, 2, 100) THEN
        RAISE EXCEPTION 'Invalid project slug: %', v_slug USING ERRCODE = '22023';
      END IF;
      v_has_category_id := (p_extra ? 'category_id');
      v_category_id := NULLIF(COALESCE(p_extra->>'category_id', ''), '')::uuid;
      IF v_category_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.project_categories WHERE id = v_category_id) THEN
        RAISE EXCEPTION 'Referenced category_id (%) does not exist', v_category_id USING ERRCODE = '23503';
      END IF;
      v_has_cover_media_id := (p_extra ? 'cover_media_id');
      v_cover_media_id := NULLIF(COALESCE(p_extra->>'cover_media_id', ''), '')::uuid;
      IF v_cover_media_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.media_assets WHERE id = v_cover_media_id AND visibility_scope = 'published'
      ) THEN
        RAISE EXCEPTION 'Referenced cover_media_id (%) must be a published media asset', v_cover_media_id USING ERRCODE = '22023';
      END IF;
      v_is_home_selected := CASE WHEN p_extra ? 'is_home_selected' THEN (p_extra->>'is_home_selected')::boolean ELSE NULL END;
      v_home_sort_order := CASE WHEN p_extra ? 'home_sort_order' THEN (p_extra->>'home_sort_order')::integer ELSE NULL END;

      UPDATE public.projects
      SET draft_data = p_draft_data,
          slug = COALESCE(v_slug, slug),
          category_id = CASE WHEN v_has_category_id THEN v_category_id ELSE category_id END,
          is_home_selected = COALESCE(v_is_home_selected, is_home_selected),
          home_sort_order = COALESCE(v_home_sort_order, home_sort_order),
          sort_order = COALESCE(p_sort_order, sort_order),
          is_visible = COALESCE(p_is_visible, is_visible),
          cover_media_id = CASE WHEN v_has_cover_media_id THEN v_cover_media_id ELSE cover_media_id END,
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    WHEN 'case_studies' THEN
      v_slug := NULLIF(COALESCE(p_extra->>'slug', ''), '');
      IF v_slug IS NOT NULL AND NOT public._jsonb_is_valid_slug(v_slug, 2, 100) THEN
        RAISE EXCEPTION 'Invalid case study slug: %', v_slug USING ERRCODE = '22023';
      END IF;

      UPDATE public.case_studies
      SET draft_data = p_draft_data,
          slug = COALESCE(v_slug, slug),
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    WHEN 'archive_pins' THEN
      v_has_project_id := (p_extra ? 'project_id');
      v_project_id := NULLIF(COALESCE(p_extra->>'project_id', ''), '')::uuid;
      IF v_project_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.projects WHERE id = v_project_id) THEN
        RAISE EXCEPTION 'Referenced project_id (%) does not exist', v_project_id USING ERRCODE = '23503';
      END IF;
      v_has_category_id := (p_extra ? 'category_id');
      v_category_id := NULLIF(COALESCE(p_extra->>'category_id', ''), '')::uuid;
      IF v_category_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.project_categories WHERE id = v_category_id) THEN
        RAISE EXCEPTION 'Referenced category_id (%) does not exist', v_category_id USING ERRCODE = '23503';
      END IF;
      v_has_media_asset_id := (p_extra ? 'media_asset_id');
      v_media_asset_id := NULLIF(COALESCE(p_extra->>'media_asset_id', ''), '')::uuid;
      IF v_media_asset_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.media_assets WHERE id = v_media_asset_id AND visibility_scope = 'published'
      ) THEN
        RAISE EXCEPTION 'Referenced media_asset_id (%) must be a published media asset', v_media_asset_id USING ERRCODE = '22023';
      END IF;

      UPDATE public.archive_pins
      SET draft_data = p_draft_data,
          project_id = CASE WHEN v_has_project_id THEN v_project_id ELSE project_id END,
          category_id = CASE WHEN v_has_category_id THEN v_category_id ELSE category_id END,
          media_asset_id = CASE WHEN v_has_media_asset_id THEN v_media_asset_id ELSE media_asset_id END,
          sort_order = COALESCE(p_sort_order, sort_order),
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;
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

-- ----------------------------------------------------------------------------
-- 4. Step 1: Draft-Only Featured Assignment (`assign_featured_project_draft_guarded`)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.assign_featured_project_draft_guarded(
  p_target_project_id UUID,
  p_target_expected_version INTEGER,
  p_target_expected_updated_at TIMESTAMPTZ,
  p_expected_current_draft_featured_id UUID DEFAULT NULL,
  p_expected_current_draft_featured_version INTEGER DEFAULT NULL,
  p_expected_current_draft_featured_updated_at TIMESTAMPTZ DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_target public.projects%ROWTYPE;
  v_holder public.projects%ROWTYPE;
  v_prev_dirty BOOLEAN;
  v_target_dirty BOOLEAN;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  IF p_target_project_id IS NULL THEN
    RAISE EXCEPTION 'p_target_project_id is required' USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope('projects', 'featured_assignment');
  v_actor := auth.uid();

  -- Deterministic lock order across all non-archived projects
  PERFORM 1 FROM public.projects WHERE status <> 'archived' ORDER BY id ASC FOR UPDATE;

  SELECT * INTO v_target FROM public.projects WHERE id = p_target_project_id FOR UPDATE;
  IF v_target.id IS NULL THEN
    RAISE EXCEPTION 'Project not found: %', p_target_project_id USING ERRCODE = 'P0002';
  END IF;
  IF v_target.status = 'archived' THEN
    RAISE EXCEPTION 'Archived project (%) cannot be marked featured', p_target_project_id USING ERRCODE = '22023';
  END IF;
  IF NOT v_target.is_visible THEN
    RAISE EXCEPTION 'Hidden project (%) cannot be assigned as featured; make it visible first', p_target_project_id USING ERRCODE = '22023';
  END IF;

  IF v_target.version IS DISTINCT FROM p_target_expected_version
     OR v_target.updated_at IS DISTINCT FROM p_target_expected_updated_at THEN
    RAISE EXCEPTION 'Concurrent modification detected on target project projects:% (expected v% @ %, current v% @ %)',
      p_target_project_id, p_target_expected_version, p_target_expected_updated_at, v_target.version, v_target.updated_at
      USING ERRCODE = '40001';
  END IF;

  SELECT * INTO v_holder
  FROM public.projects
  WHERE is_featured = true AND status <> 'archived'
  LIMIT 1;

  IF v_holder.id IS DISTINCT FROM p_expected_current_draft_featured_id THEN
    RAISE EXCEPTION 'Current draft featured holder changed (expected %, actual %)',
      p_expected_current_draft_featured_id, v_holder.id
      USING ERRCODE = '40001';
  END IF;

  IF v_holder.id IS NOT NULL AND (
    v_holder.version IS DISTINCT FROM p_expected_current_draft_featured_version
    OR v_holder.updated_at IS DISTINCT FROM p_expected_current_draft_featured_updated_at
  ) THEN
    RAISE EXCEPTION 'Concurrent modification detected on current draft featured holder projects:% (expected v% @ %, current v% @ %)',
      v_holder.id, p_expected_current_draft_featured_version, p_expected_current_draft_featured_updated_at, v_holder.version, v_holder.updated_at
      USING ERRCODE = '40001';
  END IF;

  IF v_target.is_featured THEN
    RAISE EXCEPTION 'Project (%) is already the draft featured project (code=NO_OP_FEATURED)', p_target_project_id
      USING ERRCODE = '22023', DETAIL = 'code=NO_OP_FEATURED';
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'assign_featured_draft', true);

  IF v_holder.id IS NOT NULL THEN
    v_prev_dirty := (
      v_holder.status <> 'published'
      OR v_holder.published_data IS NULL
      OR v_holder.draft_data IS DISTINCT FROM v_holder.published_data
      OR v_holder.slug IS DISTINCT FROM v_holder.published_slug
      OR v_holder.category_id IS DISTINCT FROM v_holder.published_category_id
      OR false IS DISTINCT FROM v_holder.published_is_featured
      OR v_holder.is_home_selected IS DISTINCT FROM v_holder.published_is_home_selected
      OR v_holder.home_sort_order IS DISTINCT FROM v_holder.published_home_sort_order
      OR v_holder.sort_order IS DISTINCT FROM v_holder.published_sort_order
      OR v_holder.is_visible IS DISTINCT FROM v_holder.published_is_visible
      OR v_holder.cover_media_id IS DISTINCT FROM v_holder.published_cover_media_id
    );

    UPDATE public.projects
    SET is_featured = false,
        has_unpublished_changes = v_prev_dirty,
        updated_by = v_actor
    WHERE id = v_holder.id
    RETURNING * INTO v_holder;

    INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
    VALUES (
      v_actor,
      'update_draft',
      'projects',
      v_holder.id::text,
      jsonb_build_object(
        'operation', 'assign_featured_project_draft_guarded',
        'role', 'previous_holder',
        'is_featured', false,
        'new_featured_id', p_target_project_id
      )
    );
  END IF;

  v_target_dirty := (
    v_target.status <> 'published'
    OR v_target.published_data IS NULL
    OR v_target.draft_data IS DISTINCT FROM v_target.published_data
    OR v_target.slug IS DISTINCT FROM v_target.published_slug
    OR v_target.category_id IS DISTINCT FROM v_target.published_category_id
    OR true IS DISTINCT FROM v_target.published_is_featured
    OR v_target.is_home_selected IS DISTINCT FROM v_target.published_is_home_selected
    OR v_target.home_sort_order IS DISTINCT FROM v_target.published_home_sort_order
    OR v_target.sort_order IS DISTINCT FROM v_target.published_sort_order
    OR v_target.is_visible IS DISTINCT FROM v_target.published_is_visible
    OR v_target.cover_media_id IS DISTINCT FROM v_target.published_cover_media_id
  );

  UPDATE public.projects
  SET is_featured = true,
      has_unpublished_changes = v_target_dirty,
      updated_by = v_actor
  WHERE id = p_target_project_id
  RETURNING * INTO v_target;

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (
    v_actor,
    'update_draft',
    'projects',
    p_target_project_id::text,
    jsonb_build_object(
      'operation', 'assign_featured_project_draft_guarded',
      'role', 'new_holder',
      'is_featured', true,
      'previous_holder_id', v_holder.id
    )
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', 'projects',
    'new_holder', jsonb_build_object(
      'id', v_target.id,
      'version', v_target.version,
      'updated_at', v_target.updated_at,
      'is_featured', v_target.is_featured,
      'has_unpublished_changes', v_target.has_unpublished_changes
    ),
    'previous_holder', CASE
      WHEN v_holder.id IS NOT NULL THEN jsonb_build_object(
        'id', v_holder.id,
        'version', v_holder.version,
        'updated_at', v_holder.updated_at,
        'is_featured', v_holder.is_featured,
        'has_unpublished_changes', v_holder.has_unpublished_changes
      )
      ELSE NULL
    END
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 5. Step 2: Atomic Metadata-Only Featured Publication (`publish_featured_project_guarded`)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.publish_featured_project_guarded(
  p_new_featured_id UUID,
  p_new_expected_version INTEGER,
  p_new_expected_updated_at TIMESTAMPTZ,
  p_expected_published_featured_id UUID DEFAULT NULL,
  p_expected_published_featured_version INTEGER DEFAULT NULL,
  p_expected_published_featured_updated_at TIMESTAMPTZ DEFAULT NULL,
  p_note TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_note TEXT;
  v_new public.projects%ROWTYPE;
  v_pub_holder public.projects%ROWTYPE;
  v_prev_dirty BOOLEAN;
  v_new_dirty BOOLEAN;
  v_prev_new_ver INTEGER;
  v_new_ver INTEGER;
  v_prev_pub_at TIMESTAMPTZ;
  v_new_pub_at TIMESTAMPTZ;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  IF p_new_featured_id IS NULL THEN
    RAISE EXCEPTION 'p_new_featured_id is required' USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope('projects', 'featured_assignment');
  v_actor := auth.uid();
  v_note := left(COALESCE(p_note, ''), 240);

  -- Deterministic lock order across all non-archived projects
  PERFORM 1 FROM public.projects WHERE status <> 'archived' ORDER BY id ASC FOR UPDATE;

  SELECT * INTO v_new FROM public.projects WHERE id = p_new_featured_id FOR UPDATE;
  IF v_new.id IS NULL THEN
    RAISE EXCEPTION 'Project not found: %', p_new_featured_id USING ERRCODE = 'P0002';
  END IF;
  IF v_new.status = 'archived' THEN
    RAISE EXCEPTION 'Archived project (%) cannot be published as featured', p_new_featured_id USING ERRCODE = '22023';
  END IF;
  IF v_new.version IS DISTINCT FROM p_new_expected_version
     OR v_new.updated_at IS DISTINCT FROM p_new_expected_updated_at THEN
    RAISE EXCEPTION 'Concurrent modification detected on new featured project projects:% (expected v% @ %, current v% @ %)',
      p_new_featured_id, p_new_expected_version, p_new_expected_updated_at, v_new.version, v_new.updated_at
      USING ERRCODE = '40001';
  END IF;
  IF NOT v_new.is_featured THEN
    RAISE EXCEPTION 'Project (%) must be assigned as draft featured first via assign_featured_project_draft_guarded', p_new_featured_id
      USING ERRCODE = '22023';
  END IF;
  IF v_new.status <> 'published' OR v_new.published_data IS NULL THEN
    RAISE EXCEPTION 'Project (%) must be published before promoting it as the live featured project', p_new_featured_id
      USING ERRCODE = '22023';
  END IF;
  IF v_new.published_is_visible IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Invisible published project (%) cannot be promoted as live featured; publish visibility first', p_new_featured_id
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_pub_holder
  FROM public.projects
  WHERE published_is_featured = true AND status = 'published'
  LIMIT 1;

  IF v_pub_holder.id IS DISTINCT FROM p_expected_published_featured_id THEN
    RAISE EXCEPTION 'Current published featured holder changed (expected %, actual %)',
      p_expected_published_featured_id, v_pub_holder.id
      USING ERRCODE = '40001';
  END IF;

  IF v_pub_holder.id IS NOT NULL AND (
    v_pub_holder.version IS DISTINCT FROM p_expected_published_featured_version
    OR v_pub_holder.updated_at IS DISTINCT FROM p_expected_published_featured_updated_at
  ) THEN
    RAISE EXCEPTION 'Concurrent modification detected on current published featured holder projects:% (expected v% @ %, current v% @ %)',
      v_pub_holder.id, p_expected_published_featured_version, p_expected_published_featured_updated_at, v_pub_holder.version, v_pub_holder.updated_at
      USING ERRCODE = '40001';
  END IF;

  IF v_new.published_is_featured THEN
    RAISE EXCEPTION 'Project (%) is already the live published featured project (code=NO_OP_FEATURED)', p_new_featured_id
      USING ERRCODE = '22023', DETAIL = 'code=NO_OP_FEATURED';
  END IF;

  -- Use `publish_featured` context so M008 preserves unrelated pending draft_data/slug edits
  PERFORM set_config('app.cms_rpc_action', 'publish_featured', true);

  IF v_pub_holder.id IS NOT NULL AND v_pub_holder.id <> p_new_featured_id THEN
    v_prev_dirty := (
      v_pub_holder.draft_data IS DISTINCT FROM v_pub_holder.published_data
      OR v_pub_holder.slug IS DISTINCT FROM v_pub_holder.published_slug
      OR v_pub_holder.category_id IS DISTINCT FROM v_pub_holder.published_category_id
      OR v_pub_holder.is_featured IS DISTINCT FROM false
      OR v_pub_holder.is_home_selected IS DISTINCT FROM v_pub_holder.published_is_home_selected
      OR v_pub_holder.home_sort_order IS DISTINCT FROM v_pub_holder.published_home_sort_order
      OR v_pub_holder.sort_order IS DISTINCT FROM v_pub_holder.published_sort_order
      OR v_pub_holder.is_visible IS DISTINCT FROM v_pub_holder.published_is_visible
      OR v_pub_holder.cover_media_id IS DISTINCT FROM v_pub_holder.published_cover_media_id
    );

    UPDATE public.projects
    SET published_is_featured = false,
        has_unpublished_changes = v_prev_dirty,
        version = version + 1,
        published_at = now(),
        updated_by = v_actor
    WHERE id = v_pub_holder.id
    RETURNING version, published_at INTO v_prev_new_ver, v_prev_pub_at;

    INSERT INTO public.content_revisions (
      entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note, created_by
    )
    VALUES (
      'projects',
      v_pub_holder.id::text,
      v_prev_new_ver,
      v_pub_holder.published_data,
      jsonb_build_object(
        'slug', v_pub_holder.published_slug,
        'category_id', v_pub_holder.published_category_id,
        'is_featured', false,
        'is_home_selected', v_pub_holder.published_is_home_selected,
        'home_sort_order', v_pub_holder.published_home_sort_order,
        'sort_order', v_pub_holder.published_sort_order,
        'is_visible', v_pub_holder.published_is_visible,
        'cover_media_id', v_pub_holder.published_cover_media_id
      ),
      CASE WHEN v_note <> '' THEN v_note ELSE 'Featured status transferred' END,
      v_actor
    );

    INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
    VALUES (
      v_actor,
      'publish',
      'projects',
      v_pub_holder.id::text,
      jsonb_build_object(
        'operation', 'publish_featured_project_guarded',
        'role', 'previous_holder',
        'version', v_prev_new_ver,
        'published_is_featured', false,
        'note', v_note
      )
    );
  END IF;

  v_new_dirty := (
    v_new.draft_data IS DISTINCT FROM v_new.published_data
    OR v_new.slug IS DISTINCT FROM v_new.published_slug
    OR v_new.category_id IS DISTINCT FROM v_new.published_category_id
    OR v_new.is_featured IS DISTINCT FROM true
    OR v_new.is_home_selected IS DISTINCT FROM v_new.published_is_home_selected
    OR v_new.home_sort_order IS DISTINCT FROM v_new.published_home_sort_order
    OR v_new.sort_order IS DISTINCT FROM v_new.published_sort_order
    OR v_new.is_visible IS DISTINCT FROM v_new.published_is_visible
    OR v_new.cover_media_id IS DISTINCT FROM v_new.published_cover_media_id
  );

  UPDATE public.projects
  SET published_is_featured = true,
      has_unpublished_changes = v_new_dirty,
      version = version + 1,
      published_at = now(),
      updated_by = v_actor
  WHERE id = p_new_featured_id
  RETURNING version, published_at INTO v_new_ver, v_new_pub_at;

  INSERT INTO public.content_revisions (
    entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note, created_by
  )
  VALUES (
    'projects',
    p_new_featured_id::text,
    v_new_ver,
    v_new.published_data,
    jsonb_build_object(
      'slug', v_new.published_slug,
      'category_id', v_new.published_category_id,
      'is_featured', true,
      'is_home_selected', v_new.published_is_home_selected,
      'home_sort_order', v_new.published_home_sort_order,
      'sort_order', v_new.published_sort_order,
      'is_visible', v_new.published_is_visible,
      'cover_media_id', v_new.published_cover_media_id
    ),
    CASE WHEN v_note <> '' THEN v_note ELSE 'Promoted to featured project' END,
    v_actor
  );

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (
    v_actor,
    'publish',
    'projects',
    p_new_featured_id::text,
    jsonb_build_object(
      'operation', 'publish_featured_project_guarded',
      'role', 'new_holder',
      'version', v_new_ver,
      'published_is_featured', true,
      'note', v_note
    )
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', 'projects',
    'new_holder', jsonb_build_object(
      'id', p_new_featured_id,
      'version', v_new_ver,
      'published_at', v_new_pub_at,
      'published_is_featured', true,
      'has_unpublished_changes', v_new_dirty
    ),
    'previous_holder', CASE
      WHEN v_pub_holder.id IS NOT NULL AND v_pub_holder.id <> p_new_featured_id THEN jsonb_build_object(
        'id', v_pub_holder.id,
        'version', v_prev_new_ver,
        'published_at', v_prev_pub_at,
        'published_is_featured', false,
        'has_unpublished_changes', v_prev_dirty
      )
      ELSE NULL
    END
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 6. Update `publish_content` (preserve M009 NO_OP_PUBLISH, block featured
--    bypass, enforce case_studies parent project integrity)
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

-- ----------------------------------------------------------------------------
-- 7. Safe Unpublish / Archive / Discard / Restore Checks for D.4
-- ----------------------------------------------------------------------------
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
  ELSIF p_table = 'projects' THEN
    PERFORM 1 FROM public.case_studies
    WHERE project_id::text = p_id AND status = 'published' AND published_is_visible = true
    FOR SHARE;
    IF FOUND THEN
      RAISE EXCEPTION 'Cannot unpublish project (%): unpublish its linked case study first', p_id USING ERRCODE = '22023';
    END IF;
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'unpublish', true);
  v_actor := auth.uid();

  IF p_table = 'projects' THEN
    UPDATE public.projects
    SET status = 'draft',
        published_is_visible = false,
        is_featured = false,
        published_is_featured = false,
        is_home_selected = false,
        published_is_home_selected = false,
        updated_by = v_actor
    WHERE id::text = p_id
    RETURNING version INTO v_version;
  ELSE
    EXECUTE format(
      'UPDATE public.%I SET status = ''draft'', published_is_visible = false, updated_by = $1 WHERE id::text = $2 RETURNING version',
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

  IF p_table = 'projects' THEN
    PERFORM 1 FROM public.case_studies
    WHERE project_id::text = p_id AND status = 'published' AND published_is_visible = true
    FOR SHARE;
    IF FOUND THEN
      RAISE EXCEPTION 'Cannot archive project (%): unpublish or archive its linked case study first', p_id USING ERRCODE = '22023';
    END IF;
  END IF;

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

-- ----------------------------------------------------------------------------
-- 8. Strict Least-Privilege RPC Grants
-- ----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.create_content_draft_guarded(TEXT, JSONB, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_content_draft_guarded(TEXT, JSONB, JSONB) TO authenticated;

REVOKE ALL ON FUNCTION public.assign_featured_project_draft_guarded(UUID, INTEGER, TIMESTAMPTZ, UUID, INTEGER, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assign_featured_project_draft_guarded(UUID, INTEGER, TIMESTAMPTZ, UUID, INTEGER, TIMESTAMPTZ) TO authenticated;

REVOKE ALL ON FUNCTION public.publish_featured_project_guarded(UUID, INTEGER, TIMESTAMPTZ, UUID, INTEGER, TIMESTAMPTZ, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_featured_project_guarded(UUID, INTEGER, TIMESTAMPTZ, UUID, INTEGER, TIMESTAMPTZ, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.save_draft_guarded(TEXT, TEXT, JSONB, INTEGER, TIMESTAMPTZ, INTEGER, BOOLEAN, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_draft_guarded(TEXT, TEXT, JSONB, INTEGER, TIMESTAMPTZ, INTEGER, BOOLEAN, JSONB) TO authenticated;

REVOKE ALL ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.unpublish_content(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unpublish_content(TEXT, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.archive_content(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.archive_content(TEXT, TEXT, TEXT) TO authenticated;

COMMIT;
