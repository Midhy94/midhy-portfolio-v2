-- ============================================================================
-- Migration 011: Atomic Homepage Arrangement Draft & Publication Workflows
-- Phase: D.4.4.1 (Stage 8 — Source Review Corrected)
--
-- Scope:
--   1. Implements `public.save_homepage_arrangement_draft_guarded(JSONB, JSONB, JSONB)`
--      for complete, atomic draft homepage selection & ordering:
--        - Preserves publication `version`, `published_at`, `published_data`,
--          and all `published_*` projection columns on draft-only saves.
--        - Requires explicit complete expected draft arrangement (`[]` for empty)
--          including ordering metadata (`home_sort_order`) and per-project tokens.
--        - Recalculates `has_unpublished_changes` accurately without touching
--          unrelated `draft_data`, `is_featured`, or `sort_order`.
--   2. Implements `public.publish_homepage_arrangement_guarded(JSONB, JSONB, JSONB, JSONB, TEXT)`
--      for complete, atomic homepage metadata publication:
--        - AAL2 admin enforcement (`is_admin_mfa()`)
--        - Compatible graph advisory lock (`_lock_cms_mutation_scope`)
--        - Deterministic row locking (`ORDER BY id ASC FOR UPDATE`)
--        - Complete saved-draft, complete published, exact requested-to-draft,
--          and per-project `(version, updated_at)` concurrency validation (`40001`)
--        - Published-only no-op guard (`NO_OP_HOMEPAGE_PUBLICATION` `22023`)
--        - Public eligibility checks (published, visible; does not reject valid
--          published projects with unrelated draft `homeShowcase` edits)
--        - Accurate `has_unpublished_changes` recalculation, revisions & audit logs
--          only on records whose published homepage state actually changes.
--   3. Narrowly extends Migration 010 `public.publish_content` to prevent generic
--      project publication from bypassing `publish_homepage_arrangement_guarded`,
--      while preserving ordinary first-time project publication.
--   4. Strictly revokes default PUBLIC/anon/authenticated execute grants and
--      grants EXECUTE only to `authenticated`.
-- ============================================================================

BEGIN;

DO $$
BEGIN
  IF to_regprocedure('public.assign_featured_project_draft_guarded(uuid,integer,timestamp with time zone,uuid,integer,timestamp with time zone)') IS NULL
     OR to_regprocedure('public.publish_featured_project_guarded(uuid,integer,timestamp with time zone,uuid,integer,timestamp with time zone,text)') IS NULL
     OR to_regprocedure('public._lock_cms_mutation_scope(text,text)') IS NULL THEN
    RAISE EXCEPTION 'Migration 011 requires Migrations 008-010 to be applied first';
  END IF;
END;
$$;

-- Drop v1 overloads if present on a disposable local DB before creating corrected signatures
DROP FUNCTION IF EXISTS public.save_homepage_arrangement_draft_guarded(JSONB, UUID[], JSONB);
DROP FUNCTION IF EXISTS public.publish_homepage_arrangement_guarded(JSONB, UUID[], JSONB, TEXT);

-- ----------------------------------------------------------------------------
-- 1. Atomic Draft Homepage Arrangement RPC
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.save_homepage_arrangement_draft_guarded(
  p_items JSONB,
  p_expected_current_draft JSONB,
  p_expected_versions JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_elem JSONB;
  v_key TEXT;
  v_id UUID;
  v_order INTEGER;
  v_seen_ids UUID[] := ARRAY[]::UUID[];
  v_seen_orders INTEGER[] := ARRAY[]::INTEGER[];
  v_exp_ids UUID[] := ARRAY[]::UUID[];
  v_exp_orders INTEGER[] := ARRAY[]::INTEGER[];
  v_req_norm JSONB;
  v_exp_norm JSONB;
  v_current_draft_norm JSONB;
  v_current_draft_ids UUID[];
  v_affected_ids UUID[];
  v_proj public.projects%ROWTYPE;
  v_tok JSONB;
  v_exp_ver INTEGER;
  v_exp_upd TIMESTAMPTZ;
  v_target_selected BOOLEAN;
  v_target_order INTEGER;
  v_idx INTEGER;
  v_dirty BOOLEAN;
  v_changed_count INTEGER := 0;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'p_items must be a JSON array' USING ERRCODE = '22023';
  END IF;
  IF p_expected_current_draft IS NULL OR jsonb_typeof(p_expected_current_draft) <> 'array' THEN
    RAISE EXCEPTION 'p_expected_current_draft must be a JSON array (pass [] if empty)' USING ERRCODE = '22023';
  END IF;
  IF p_expected_versions IS NULL OR jsonb_typeof(p_expected_versions) <> 'object' THEN
    RAISE EXCEPTION 'p_expected_versions must be a JSON object' USING ERRCODE = '22023';
  END IF;

  -- Validate p_items strictly
  FOR v_elem IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF jsonb_typeof(v_elem) <> 'object' THEN
      RAISE EXCEPTION 'Each arrangement item must be a JSON object' USING ERRCODE = '22023';
    END IF;
    FOR v_key IN SELECT jsonb_object_keys(v_elem) LOOP
      IF v_key NOT IN ('id', 'home_sort_order') THEN
        RAISE EXCEPTION 'Unexpected key "%" in arrangement item', v_key USING ERRCODE = '22023';
      END IF;
    END LOOP;
    IF NOT (v_elem ? 'id') OR NOT (v_elem ? 'home_sort_order') THEN
      RAISE EXCEPTION 'Each arrangement item requires id and home_sort_order' USING ERRCODE = '22023';
    END IF;
    IF jsonb_typeof(v_elem->'id') <> 'string' THEN
      RAISE EXCEPTION 'Project id must be a UUID string' USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_id := (v_elem->>'id')::uuid;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid project UUID in p_items: %', COALESCE(v_elem->>'id', '<null>') USING ERRCODE = '22023';
    END;
    IF jsonb_typeof(v_elem->'home_sort_order') <> 'number' OR (v_elem->>'home_sort_order') !~ '^[0-9]+$' THEN
      RAISE EXCEPTION 'home_sort_order must be a positive integer for project %', v_id USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_order := (v_elem->>'home_sort_order')::integer;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid home_sort_order for project %', v_id USING ERRCODE = '22023';
    END;
    IF v_order IS NULL OR v_order < 1 THEN
      RAISE EXCEPTION 'home_sort_order must be >= 1 for project %', v_id USING ERRCODE = '22023';
    END IF;
    IF v_id = ANY(v_seen_ids) THEN
      RAISE EXCEPTION 'Duplicate project UUID in homepage arrangement: %', v_id USING ERRCODE = '22023';
    END IF;
    IF v_order = ANY(v_seen_orders) THEN
      RAISE EXCEPTION 'Duplicate home_sort_order (%) in homepage arrangement', v_order USING ERRCODE = '22023';
    END IF;

    v_seen_ids := array_append(v_seen_ids, v_id);
    v_seen_orders := array_append(v_seen_orders, v_order);
  END LOOP;

  -- Validate p_expected_current_draft strictly
  FOR v_elem IN SELECT value FROM jsonb_array_elements(p_expected_current_draft) LOOP
    IF jsonb_typeof(v_elem) <> 'object' THEN
      RAISE EXCEPTION 'Each expected draft item must be a JSON object' USING ERRCODE = '22023';
    END IF;
    FOR v_key IN SELECT jsonb_object_keys(v_elem) LOOP
      IF v_key NOT IN ('id', 'home_sort_order') THEN
        RAISE EXCEPTION 'Unexpected key "%" in expected draft item', v_key USING ERRCODE = '22023';
      END IF;
    END LOOP;
    IF NOT (v_elem ? 'id') OR NOT (v_elem ? 'home_sort_order') THEN
      RAISE EXCEPTION 'Each expected draft item requires id and home_sort_order' USING ERRCODE = '22023';
    END IF;
    IF jsonb_typeof(v_elem->'id') <> 'string' THEN
      RAISE EXCEPTION 'Expected draft project id must be a UUID string' USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_id := (v_elem->>'id')::uuid;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid project UUID in p_expected_current_draft: %', COALESCE(v_elem->>'id', '<null>') USING ERRCODE = '22023';
    END;
    IF jsonb_typeof(v_elem->'home_sort_order') <> 'number' OR (v_elem->>'home_sort_order') !~ '^[0-9]+$' THEN
      RAISE EXCEPTION 'Expected home_sort_order must be a positive integer for project %', v_id USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_order := (v_elem->>'home_sort_order')::integer;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid expected home_sort_order for project %', v_id USING ERRCODE = '22023';
    END;
    IF v_order IS NULL OR v_order < 1 THEN
      RAISE EXCEPTION 'Expected home_sort_order must be >= 1 for project %', v_id USING ERRCODE = '22023';
    END IF;
    IF v_id = ANY(v_exp_ids) THEN
      RAISE EXCEPTION 'Duplicate project UUID in p_expected_current_draft: %', v_id USING ERRCODE = '22023';
    END IF;
    IF v_order = ANY(v_exp_orders) THEN
      RAISE EXCEPTION 'Duplicate home_sort_order (%) in p_expected_current_draft', v_order USING ERRCODE = '22023';
    END IF;

    v_exp_ids := array_append(v_exp_ids, v_id);
    v_exp_orders := array_append(v_exp_orders, v_order);
  END LOOP;

  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', t.id::text, 'home_sort_order', t.ord) ORDER BY t.ord ASC, t.id ASC), '[]'::jsonb)
  INTO v_req_norm
  FROM unnest(v_seen_ids, v_seen_orders) AS t(id, ord);

  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', t.id::text, 'home_sort_order', t.ord) ORDER BY t.ord ASC, t.id ASC), '[]'::jsonb)
  INTO v_exp_norm
  FROM unnest(v_exp_ids, v_exp_orders) AS t(id, ord);

  PERFORM public._lock_cms_mutation_scope('projects', 'homepage_arrangement');
  v_actor := auth.uid();

  -- Deterministic lock order across all non-archived projects
  PERFORM 1 FROM public.projects WHERE status <> 'archived' ORDER BY id ASC FOR UPDATE;

  SELECT
    COALESCE(jsonb_agg(jsonb_build_object('id', id::text, 'home_sort_order', home_sort_order) ORDER BY home_sort_order ASC, id ASC), '[]'::jsonb),
    COALESCE(array_agg(id ORDER BY home_sort_order ASC, id ASC), ARRAY[]::UUID[])
  INTO v_current_draft_norm, v_current_draft_ids
  FROM public.projects
  WHERE status <> 'archived' AND is_home_selected = true;

  IF v_current_draft_norm IS DISTINCT FROM v_exp_norm THEN
    RAISE EXCEPTION 'Current draft homepage arrangement changed concurrently (expected %, actual %)',
      v_exp_norm, v_current_draft_norm
      USING ERRCODE = '40001';
  END IF;

  -- Union of incoming IDs and currently draft-selected IDs (deterministic order)
  SELECT COALESCE(array_agg(u.id ORDER BY u.id ASC), ARRAY[]::UUID[])
  INTO v_affected_ids
  FROM (
    SELECT unnest(v_seen_ids) AS id
    UNION
    SELECT unnest(v_current_draft_ids) AS id
  ) AS u;

  -- Validate existence, eligibility, and concurrency tokens for every affected project
  FOREACH v_id IN ARRAY v_affected_ids LOOP
    SELECT * INTO v_proj FROM public.projects WHERE id = v_id;
    IF v_proj.id IS NULL THEN
      RAISE EXCEPTION 'Project not found: %', v_id USING ERRCODE = 'P0002';
    END IF;
    IF v_proj.status = 'archived' THEN
      RAISE EXCEPTION 'Archived project (%) cannot be included in homepage arrangement', v_id USING ERRCODE = '22023';
    END IF;

    v_tok := p_expected_versions->(v_id::text);
    IF v_tok IS NULL THEN
      RAISE EXCEPTION 'Missing concurrency token for project %', v_id USING ERRCODE = '40001';
    END IF;
    IF jsonb_typeof(v_tok) <> 'object' THEN
      RAISE EXCEPTION 'Malformed concurrency token for project %', v_id USING ERRCODE = '22023';
    END IF;
    FOR v_key IN SELECT jsonb_object_keys(v_tok) LOOP
      IF v_key NOT IN ('version', 'updated_at') THEN
        RAISE EXCEPTION 'Unexpected property "%" in concurrency token for project %', v_key, v_id USING ERRCODE = '22023';
      END IF;
    END LOOP;
    IF NOT (v_tok ? 'version') OR NOT (v_tok ? 'updated_at')
       OR jsonb_typeof(v_tok->'version') <> 'number'
       OR (v_tok->>'version') !~ '^-?[0-9]+$'
       OR jsonb_typeof(v_tok->'updated_at') <> 'string'
       OR NULLIF(btrim(v_tok->>'updated_at'), '') IS NULL THEN
      RAISE EXCEPTION 'Malformed concurrency token for project %', v_id USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_exp_ver := (v_tok->>'version')::integer;
      v_exp_upd := (v_tok->>'updated_at')::timestamptz;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Malformed concurrency token values for project %', v_id USING ERRCODE = '22023';
    END;

    IF v_proj.version IS DISTINCT FROM v_exp_ver OR v_proj.updated_at IS DISTINCT FROM v_exp_upd THEN
      RAISE EXCEPTION 'Concurrent modification detected on projects:% (expected v% @ %, current v% @ %)',
        v_id, v_exp_ver, v_exp_upd, v_proj.version, v_proj.updated_at
        USING ERRCODE = '40001';
    END IF;
  END LOOP;

  PERFORM set_config('app.cms_rpc_action', 'save_homepage_draft', true);

  -- Apply draft-only changes without incrementing publication version
  FOREACH v_id IN ARRAY v_affected_ids LOOP
    SELECT * INTO v_proj FROM public.projects WHERE id = v_id;
    v_idx := array_position(v_seen_ids, v_id);
    IF v_idx IS NOT NULL THEN
      v_target_selected := true;
      v_target_order := v_seen_orders[v_idx];
    ELSE
      v_target_selected := false;
      v_target_order := 0;
    END IF;

    IF v_proj.is_home_selected IS DISTINCT FROM v_target_selected
       OR v_proj.home_sort_order IS DISTINCT FROM v_target_order THEN
      v_dirty := (
        v_proj.status <> 'published'
        OR v_proj.published_data IS NULL
        OR v_proj.draft_data IS DISTINCT FROM v_proj.published_data
        OR v_proj.slug IS DISTINCT FROM v_proj.published_slug
        OR v_proj.category_id IS DISTINCT FROM v_proj.published_category_id
        OR v_proj.is_featured IS DISTINCT FROM v_proj.published_is_featured
        OR v_target_selected IS DISTINCT FROM v_proj.published_is_home_selected
        OR v_target_order IS DISTINCT FROM v_proj.published_home_sort_order
        OR v_proj.sort_order IS DISTINCT FROM v_proj.published_sort_order
        OR v_proj.is_visible IS DISTINCT FROM v_proj.published_is_visible
        OR v_proj.cover_media_id IS DISTINCT FROM v_proj.published_cover_media_id
      );

      UPDATE public.projects
      SET is_home_selected = v_target_selected,
          home_sort_order = v_target_order,
          has_unpublished_changes = v_dirty,
          updated_by = v_actor
      WHERE id = v_id;

      INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
      VALUES (
        v_actor,
        'update_draft',
        'projects',
        v_id::text,
        jsonb_build_object(
          'workflow', 'save_homepage_arrangement_draft_guarded',
          'is_home_selected', v_target_selected,
          'home_sort_order', v_target_order,
          'version', v_proj.version
        )
      );

      v_changed_count := v_changed_count + 1;
    END IF;
  END LOOP;

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'changed_count', v_changed_count,
    'draft_arrangement', v_req_norm
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 2. Atomic Homepage Arrangement Publication RPC
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.publish_homepage_arrangement_guarded(
  p_items JSONB,
  p_expected_saved_draft JSONB,
  p_expected_published JSONB,
  p_expected_versions JSONB,
  p_note TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_elem JSONB;
  v_key TEXT;
  v_id UUID;
  v_order INTEGER;
  v_seen_ids UUID[] := ARRAY[]::UUID[];
  v_seen_orders INTEGER[] := ARRAY[]::INTEGER[];
  v_exp_draft_ids UUID[] := ARRAY[]::UUID[];
  v_exp_draft_orders INTEGER[] := ARRAY[]::INTEGER[];
  v_exp_pub_ids UUID[] := ARRAY[]::UUID[];
  v_exp_pub_orders INTEGER[] := ARRAY[]::INTEGER[];
  v_req_norm JSONB;
  v_exp_draft_norm JSONB;
  v_exp_pub_norm JSONB;
  v_current_draft_norm JSONB;
  v_current_pub_norm JSONB;
  v_current_draft_ids UUID[];
  v_current_pub_ids UUID[];
  v_affected_ids UUID[];
  v_proj public.projects%ROWTYPE;
  v_tok JSONB;
  v_exp_ver INTEGER;
  v_exp_upd TIMESTAMPTZ;
  v_target_selected BOOLEAN;
  v_target_order INTEGER;
  v_idx INTEGER;
  v_dirty BOOLEAN;
  v_new_ver INTEGER;
  v_changed_count INTEGER := 0;
  v_has_effective_change BOOLEAN := false;
  v_note TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'p_items must be a JSON array' USING ERRCODE = '22023';
  END IF;
  IF p_expected_saved_draft IS NULL OR jsonb_typeof(p_expected_saved_draft) <> 'array' THEN
    RAISE EXCEPTION 'p_expected_saved_draft must be a JSON array (pass [] if empty)' USING ERRCODE = '22023';
  END IF;
  IF p_expected_published IS NULL OR jsonb_typeof(p_expected_published) <> 'array' THEN
    RAISE EXCEPTION 'p_expected_published must be a JSON array (pass [] if empty)' USING ERRCODE = '22023';
  END IF;
  IF p_expected_versions IS NULL OR jsonb_typeof(p_expected_versions) <> 'object' THEN
    RAISE EXCEPTION 'p_expected_versions must be a JSON object' USING ERRCODE = '22023';
  END IF;

  -- Validate p_items
  FOR v_elem IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF jsonb_typeof(v_elem) <> 'object' THEN
      RAISE EXCEPTION 'Each arrangement item must be a JSON object' USING ERRCODE = '22023';
    END IF;
    FOR v_key IN SELECT jsonb_object_keys(v_elem) LOOP
      IF v_key NOT IN ('id', 'home_sort_order') THEN
        RAISE EXCEPTION 'Unexpected key "%" in arrangement item', v_key USING ERRCODE = '22023';
      END IF;
    END LOOP;
    IF NOT (v_elem ? 'id') OR NOT (v_elem ? 'home_sort_order') THEN
      RAISE EXCEPTION 'Each arrangement item requires id and home_sort_order' USING ERRCODE = '22023';
    END IF;
    IF jsonb_typeof(v_elem->'id') <> 'string' THEN
      RAISE EXCEPTION 'Project id must be a UUID string' USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_id := (v_elem->>'id')::uuid;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid project UUID in p_items: %', COALESCE(v_elem->>'id', '<null>') USING ERRCODE = '22023';
    END;
    IF jsonb_typeof(v_elem->'home_sort_order') <> 'number' OR (v_elem->>'home_sort_order') !~ '^[0-9]+$' THEN
      RAISE EXCEPTION 'home_sort_order must be a positive integer for project %', v_id USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_order := (v_elem->>'home_sort_order')::integer;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid home_sort_order for project %', v_id USING ERRCODE = '22023';
    END;
    IF v_order IS NULL OR v_order < 1 THEN
      RAISE EXCEPTION 'home_sort_order must be >= 1 for project %', v_id USING ERRCODE = '22023';
    END IF;
    IF v_id = ANY(v_seen_ids) THEN
      RAISE EXCEPTION 'Duplicate project UUID in homepage arrangement: %', v_id USING ERRCODE = '22023';
    END IF;
    IF v_order = ANY(v_seen_orders) THEN
      RAISE EXCEPTION 'Duplicate home_sort_order (%) in homepage arrangement', v_order USING ERRCODE = '22023';
    END IF;

    v_seen_ids := array_append(v_seen_ids, v_id);
    v_seen_orders := array_append(v_seen_orders, v_order);
  END LOOP;

  -- Validate p_expected_saved_draft
  FOR v_elem IN SELECT value FROM jsonb_array_elements(p_expected_saved_draft) LOOP
    IF jsonb_typeof(v_elem) <> 'object' THEN
      RAISE EXCEPTION 'Each expected saved draft item must be a JSON object' USING ERRCODE = '22023';
    END IF;
    FOR v_key IN SELECT jsonb_object_keys(v_elem) LOOP
      IF v_key NOT IN ('id', 'home_sort_order') THEN
        RAISE EXCEPTION 'Unexpected key "%" in expected saved draft item', v_key USING ERRCODE = '22023';
      END IF;
    END LOOP;
    IF NOT (v_elem ? 'id') OR NOT (v_elem ? 'home_sort_order') THEN
      RAISE EXCEPTION 'Each expected saved draft item requires id and home_sort_order' USING ERRCODE = '22023';
    END IF;
    IF jsonb_typeof(v_elem->'id') <> 'string' THEN
      RAISE EXCEPTION 'Expected saved draft project id must be a UUID string' USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_id := (v_elem->>'id')::uuid;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid project UUID in p_expected_saved_draft: %', COALESCE(v_elem->>'id', '<null>') USING ERRCODE = '22023';
    END;
    IF jsonb_typeof(v_elem->'home_sort_order') <> 'number' OR (v_elem->>'home_sort_order') !~ '^[0-9]+$' THEN
      RAISE EXCEPTION 'Expected saved draft home_sort_order must be a positive integer for project %', v_id USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_order := (v_elem->>'home_sort_order')::integer;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid expected saved draft home_sort_order for project %', v_id USING ERRCODE = '22023';
    END;
    IF v_order IS NULL OR v_order < 1 THEN
      RAISE EXCEPTION 'Expected saved draft home_sort_order must be >= 1 for project %', v_id USING ERRCODE = '22023';
    END IF;
    IF v_id = ANY(v_exp_draft_ids) THEN
      RAISE EXCEPTION 'Duplicate project UUID in p_expected_saved_draft: %', v_id USING ERRCODE = '22023';
    END IF;
    IF v_order = ANY(v_exp_draft_orders) THEN
      RAISE EXCEPTION 'Duplicate home_sort_order (%) in p_expected_saved_draft', v_order USING ERRCODE = '22023';
    END IF;

    v_exp_draft_ids := array_append(v_exp_draft_ids, v_id);
    v_exp_draft_orders := array_append(v_exp_draft_orders, v_order);
  END LOOP;

  -- Validate p_expected_published
  FOR v_elem IN SELECT value FROM jsonb_array_elements(p_expected_published) LOOP
    IF jsonb_typeof(v_elem) <> 'object' THEN
      RAISE EXCEPTION 'Each expected published item must be a JSON object' USING ERRCODE = '22023';
    END IF;
    FOR v_key IN SELECT jsonb_object_keys(v_elem) LOOP
      IF v_key NOT IN ('id', 'home_sort_order') THEN
        RAISE EXCEPTION 'Unexpected key "%" in expected published item', v_key USING ERRCODE = '22023';
      END IF;
    END LOOP;
    IF NOT (v_elem ? 'id') OR NOT (v_elem ? 'home_sort_order') THEN
      RAISE EXCEPTION 'Each expected published item requires id and home_sort_order' USING ERRCODE = '22023';
    END IF;
    IF jsonb_typeof(v_elem->'id') <> 'string' THEN
      RAISE EXCEPTION 'Expected published project id must be a UUID string' USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_id := (v_elem->>'id')::uuid;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid project UUID in p_expected_published: %', COALESCE(v_elem->>'id', '<null>') USING ERRCODE = '22023';
    END;
    IF jsonb_typeof(v_elem->'home_sort_order') <> 'number' OR (v_elem->>'home_sort_order') !~ '^[0-9]+$' THEN
      RAISE EXCEPTION 'Expected published home_sort_order must be a positive integer for project %', v_id USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_order := (v_elem->>'home_sort_order')::integer;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid expected published home_sort_order for project %', v_id USING ERRCODE = '22023';
    END;
    IF v_order IS NULL OR v_order < 1 THEN
      RAISE EXCEPTION 'Expected published home_sort_order must be >= 1 for project %', v_id USING ERRCODE = '22023';
    END IF;
    IF v_id = ANY(v_exp_pub_ids) THEN
      RAISE EXCEPTION 'Duplicate project UUID in p_expected_published: %', v_id USING ERRCODE = '22023';
    END IF;
    IF v_order = ANY(v_exp_pub_orders) THEN
      RAISE EXCEPTION 'Duplicate home_sort_order (%) in p_expected_published', v_order USING ERRCODE = '22023';
    END IF;

    v_exp_pub_ids := array_append(v_exp_pub_ids, v_id);
    v_exp_pub_orders := array_append(v_exp_pub_orders, v_order);
  END LOOP;

  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', t.id::text, 'home_sort_order', t.ord) ORDER BY t.ord ASC, t.id ASC), '[]'::jsonb)
  INTO v_req_norm
  FROM unnest(v_seen_ids, v_seen_orders) AS t(id, ord);

  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', t.id::text, 'home_sort_order', t.ord) ORDER BY t.ord ASC, t.id ASC), '[]'::jsonb)
  INTO v_exp_draft_norm
  FROM unnest(v_exp_draft_ids, v_exp_draft_orders) AS t(id, ord);

  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', t.id::text, 'home_sort_order', t.ord) ORDER BY t.ord ASC, t.id ASC), '[]'::jsonb)
  INTO v_exp_pub_norm
  FROM unnest(v_exp_pub_ids, v_exp_pub_orders) AS t(id, ord);

  PERFORM public._lock_cms_mutation_scope('projects', 'homepage_arrangement');
  v_actor := auth.uid();
  v_note := left(COALESCE(NULLIF(btrim(p_note), ''), 'Published homepage arrangement update'), 240);

  -- Deterministic lock order across all non-archived projects
  PERFORM 1 FROM public.projects WHERE status <> 'archived' ORDER BY id ASC FOR UPDATE;

  SELECT
    COALESCE(jsonb_agg(jsonb_build_object('id', id::text, 'home_sort_order', home_sort_order) ORDER BY home_sort_order ASC, id ASC), '[]'::jsonb),
    COALESCE(array_agg(id ORDER BY home_sort_order ASC, id ASC), ARRAY[]::UUID[])
  INTO v_current_draft_norm, v_current_draft_ids
  FROM public.projects
  WHERE status <> 'archived' AND is_home_selected = true;

  SELECT
    COALESCE(jsonb_agg(jsonb_build_object('id', id::text, 'home_sort_order', published_home_sort_order) ORDER BY published_home_sort_order ASC, id ASC), '[]'::jsonb),
    COALESCE(array_agg(id ORDER BY published_home_sort_order ASC, id ASC), ARRAY[]::UUID[])
  INTO v_current_pub_norm, v_current_pub_ids
  FROM public.projects
  WHERE status = 'published' AND published_is_home_selected = true;

  -- 1. Complete saved-draft, published, exact-request-to-draft, and per-record token concurrency checks
  IF v_current_draft_norm IS DISTINCT FROM v_exp_draft_norm THEN
    RAISE EXCEPTION 'Saved draft homepage arrangement changed concurrently (expected %, actual %)',
      v_exp_draft_norm, v_current_draft_norm
      USING ERRCODE = '40001';
  END IF;

  IF v_current_pub_norm IS DISTINCT FROM v_exp_pub_norm THEN
    RAISE EXCEPTION 'Current published homepage arrangement changed concurrently (expected %, actual %)',
      v_exp_pub_norm, v_current_pub_norm
      USING ERRCODE = '40001';
  END IF;

  IF v_req_norm IS DISTINCT FROM v_current_draft_norm THEN
    RAISE EXCEPTION 'Requested homepage arrangement must match saved draft arrangement; save draft first (requested %, saved draft %)',
      v_req_norm, v_current_draft_norm
      USING ERRCODE = '40001';
  END IF;

  SELECT COALESCE(array_agg(u.id ORDER BY u.id ASC), ARRAY[]::UUID[])
  INTO v_affected_ids
  FROM (
    SELECT unnest(v_seen_ids) AS id
    UNION
    SELECT unnest(v_current_draft_ids) AS id
    UNION
    SELECT unnest(v_current_pub_ids) AS id
  ) AS u;

  FOREACH v_id IN ARRAY v_affected_ids LOOP
    SELECT * INTO v_proj FROM public.projects WHERE id = v_id;
    IF v_proj.id IS NULL THEN
      RAISE EXCEPTION 'Project not found: %', v_id USING ERRCODE = 'P0002';
    END IF;

    v_tok := p_expected_versions->(v_id::text);
    IF v_tok IS NULL THEN
      RAISE EXCEPTION 'Missing concurrency token for project %', v_id USING ERRCODE = '40001';
    END IF;
    IF jsonb_typeof(v_tok) <> 'object' THEN
      RAISE EXCEPTION 'Malformed concurrency token for project %', v_id USING ERRCODE = '22023';
    END IF;
    FOR v_key IN SELECT jsonb_object_keys(v_tok) LOOP
      IF v_key NOT IN ('version', 'updated_at') THEN
        RAISE EXCEPTION 'Unexpected property "%" in concurrency token for project %', v_key, v_id USING ERRCODE = '22023';
      END IF;
    END LOOP;
    IF NOT (v_tok ? 'version') OR NOT (v_tok ? 'updated_at')
       OR jsonb_typeof(v_tok->'version') <> 'number'
       OR (v_tok->>'version') !~ '^-?[0-9]+$'
       OR jsonb_typeof(v_tok->'updated_at') <> 'string'
       OR NULLIF(btrim(v_tok->>'updated_at'), '') IS NULL THEN
      RAISE EXCEPTION 'Malformed concurrency token for project %', v_id USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_exp_ver := (v_tok->>'version')::integer;
      v_exp_upd := (v_tok->>'updated_at')::timestamptz;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Malformed concurrency token values for project %', v_id USING ERRCODE = '22023';
    END;

    IF v_proj.version IS DISTINCT FROM v_exp_ver OR v_proj.updated_at IS DISTINCT FROM v_exp_upd THEN
      RAISE EXCEPTION 'Concurrent modification detected on projects:% (expected v% @ %, current v% @ %)',
        v_id, v_exp_ver, v_exp_upd, v_proj.version, v_proj.updated_at
        USING ERRCODE = '40001';
    END IF;
  END LOOP;

  -- 2. Published-only No-op Guard (preceded by concurrency checks)
  FOREACH v_id IN ARRAY v_affected_ids LOOP
    SELECT * INTO v_proj FROM public.projects WHERE id = v_id;
    v_idx := array_position(v_seen_ids, v_id);
    IF v_idx IS NOT NULL THEN
      v_target_selected := true;
      v_target_order := v_seen_orders[v_idx];
    ELSE
      v_target_selected := false;
      v_target_order := 0;
    END IF;

    IF v_proj.published_is_home_selected IS DISTINCT FROM v_target_selected
       OR v_proj.published_home_sort_order IS DISTINCT FROM v_target_order THEN
      v_has_effective_change := true;
    END IF;
  END LOOP;

  IF NOT v_has_effective_change THEN
    RAISE EXCEPTION 'Homepage arrangement is already identical to the live published arrangement (code=NO_OP_HOMEPAGE_PUBLICATION)'
      USING ERRCODE = '22023', DETAIL = 'code=NO_OP_HOMEPAGE_PUBLICATION';
  END IF;

  -- 3. Eligibility validation for all projects in target arrangement
  FOREACH v_id IN ARRAY v_seen_ids LOOP
    SELECT * INTO v_proj FROM public.projects WHERE id = v_id;
    IF v_proj.status <> 'published' OR v_proj.published_data IS NULL THEN
      RAISE EXCEPTION 'Project (%) must be published in Projects Manager before adding to live homepage', v_id
        USING ERRCODE = '22023';
    END IF;
    IF v_proj.published_is_visible IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'Hidden project (%) cannot be published to live homepage; publish visibility = Visible in Projects Manager first', v_id
        USING ERRCODE = '22023';
    END IF;
  END LOOP;

  PERFORM set_config('app.cms_rpc_action', 'publish_homepage_arrangement', true);

  -- 4. Apply atomic metadata-only publication updates ONLY to records whose published homepage state changes
  FOREACH v_id IN ARRAY v_affected_ids LOOP
    SELECT * INTO v_proj FROM public.projects WHERE id = v_id;
    v_idx := array_position(v_seen_ids, v_id);
    IF v_idx IS NOT NULL THEN
      v_target_selected := true;
      v_target_order := v_seen_orders[v_idx];
    ELSE
      v_target_selected := false;
      v_target_order := 0;
    END IF;

    IF v_proj.published_is_home_selected IS DISTINCT FROM v_target_selected
       OR v_proj.published_home_sort_order IS DISTINCT FROM v_target_order THEN
      v_dirty := (
        v_proj.draft_data IS DISTINCT FROM v_proj.published_data
        OR v_proj.slug IS DISTINCT FROM v_proj.published_slug
        OR v_proj.category_id IS DISTINCT FROM v_proj.published_category_id
        OR v_proj.is_featured IS DISTINCT FROM v_proj.published_is_featured
        OR v_proj.sort_order IS DISTINCT FROM v_proj.published_sort_order
        OR v_proj.is_visible IS DISTINCT FROM v_proj.published_is_visible
        OR v_proj.cover_media_id IS DISTINCT FROM v_proj.published_cover_media_id
      );

      UPDATE public.projects
      SET is_home_selected = v_target_selected,
          home_sort_order = v_target_order,
          published_is_home_selected = v_target_selected,
          published_home_sort_order = v_target_order,
          has_unpublished_changes = v_dirty,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id = v_id
      RETURNING version INTO v_new_ver;

      INSERT INTO public.content_revisions (
        entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note, created_by
      )
      VALUES (
        'projects',
        v_id::text,
        v_new_ver,
        v_proj.published_data,
        jsonb_build_object(
          'slug', v_proj.published_slug,
          'category_id', v_proj.published_category_id,
          'is_featured', v_proj.published_is_featured,
          'is_home_selected', v_target_selected,
          'home_sort_order', v_target_order,
          'sort_order', v_proj.published_sort_order,
          'is_visible', v_proj.published_is_visible,
          'cover_media_id', v_proj.published_cover_media_id
        ),
        v_note,
        v_actor
      );

      INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
      VALUES (
        v_actor,
        'publish',
        'projects',
        v_id::text,
        jsonb_build_object(
          'workflow', 'publish_homepage_arrangement_guarded',
          'published_is_home_selected', v_target_selected,
          'published_home_sort_order', v_target_order,
          'version', v_new_ver
        )
      );

      v_changed_count := v_changed_count + 1;
    END IF;
  END LOOP;

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'changed_count', v_changed_count,
    'published_arrangement', v_req_norm
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 3. Narrow Bypass Protection in publish_content (verbatim Migration 010 +
--    homepage arrangement bypass guard that preserves first-time publication)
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

  -- Migration 010 + 011: Block generic publish_content from bypassing dedicated workflows
  IF p_table = 'projects' THEN
    SELECT * INTO v_proj FROM public.projects WHERE id::text = p_id FOR UPDATE;
    IF v_proj.id IS NOT NULL AND v_proj.is_featured IS DISTINCT FROM v_proj.published_is_featured THEN
      RAISE EXCEPTION 'Featured project changes on projects:% must be published via publish_featured_project_guarded', p_id
        USING ERRCODE = '22023';
    END IF;
    IF v_proj.id IS NOT NULL AND (
      (v_proj.status = 'published' AND v_proj.published_data IS NOT NULL AND (
        v_proj.is_home_selected IS DISTINCT FROM v_proj.published_is_home_selected
        OR v_proj.home_sort_order IS DISTINCT FROM v_proj.published_home_sort_order
      ))
      OR ((v_proj.status <> 'published' OR v_proj.published_data IS NULL) AND v_proj.is_home_selected IS TRUE)
    ) THEN
      RAISE EXCEPTION 'Homepage arrangement changes on projects:% must be published via publish_homepage_arrangement_guarded', p_id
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
-- 4. Strict Privilege Management
-- ----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.save_homepage_arrangement_draft_guarded(JSONB, JSONB, JSONB) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.save_homepage_arrangement_draft_guarded(JSONB, JSONB, JSONB) TO authenticated;

REVOKE ALL ON FUNCTION public.publish_homepage_arrangement_guarded(JSONB, JSONB, JSONB, JSONB, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.publish_homepage_arrangement_guarded(JSONB, JSONB, JSONB, JSONB, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) TO authenticated;

COMMIT;
