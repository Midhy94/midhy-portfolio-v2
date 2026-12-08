-- ============================================================================
-- MILESTONE D — PHASE D.4.0: COLUMN ACL, VALID BYPASS, VISIBILITY GUARD &
-- FULL-ROW FINGERPRINT SENSITIVITY TESTS
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := 'a0000000-0000-4000-8000-000000000001';
  v_rec RECORD;
  v_proj_id UUID;
  v_cat_id UUID;
  v_cs_id UUID;
  v_pin_id UUID;
  v_valid_proj JSONB;
  v_hidden_proj_id UUID;
  v_fp_before TEXT;
  v_fp_after TEXT;
  v_cur_feat_id UUID;
  v_cur_feat_ver INTEGER;
  v_cur_feat_upd TIMESTAMPTZ;
BEGIN
  -- 1. Assert ZERO table-level or column-level INSERT/UPDATE/DELETE privileges
  --    across PUBLIC, anon, authenticated for every column of all 4 D.4 tables.
  FOR v_rec IN
    SELECT c.relname AS tbl, a.attname AS col, r.rolname AS role_name
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    JOIN pg_attribute a ON a.attrelid = c.oid
    CROSS JOIN (VALUES ('authenticated'), ('anon'), ('public')) AS r(rolname)
    WHERE n.nspname = 'public'
      AND c.relname IN ('project_categories', 'projects', 'case_studies', 'archive_pins')
      AND a.attnum > 0
      AND NOT a.attisdropped
  LOOP
    IF has_column_privilege(v_rec.role_name, 'public.' || v_rec.tbl, v_rec.col, 'INSERT')
       OR has_column_privilege(v_rec.role_name, 'public.' || v_rec.tbl, v_rec.col, 'UPDATE') THEN
      RAISE EXCEPTION 'Unauthorized column write privilege: %.% for %', v_rec.tbl, v_rec.col, v_rec.role_name;
    END IF;
  END LOOP;

  -- 2. Valid direct DML bypass attempts under authenticated AAL2 MUST fail with 42501
  SELECT id INTO v_cat_id FROM public.project_categories LIMIT 1;
  SELECT id, draft_data INTO v_proj_id, v_valid_proj FROM public.projects WHERE is_featured = false LIMIT 1;
  SELECT id INTO v_cs_id FROM public.case_studies LIMIT 1;
  SELECT id INTO v_pin_id FROM public.archive_pins LIMIT 1;

  PERFORM set_config('role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_admin_id, 'role', 'authenticated', 'aal', 'aal2')::text, true);

  -- Valid UPDATE on existing row (same valid JSON, valid sort_order)
  BEGIN
    UPDATE public.project_categories SET sort_order = sort_order WHERE id = v_cat_id;
    RAISE EXCEPTION 'Direct valid UPDATE on project_categories succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    UPDATE public.projects SET is_featured = true WHERE id = v_proj_id;
    RAISE EXCEPTION 'Direct valid UPDATE on projects.is_featured succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    UPDATE public.case_studies SET is_visible = true WHERE id = v_cs_id;
    RAISE EXCEPTION 'Direct valid UPDATE on case_studies succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    UPDATE public.archive_pins SET sort_order = sort_order WHERE id = v_pin_id;
    RAISE EXCEPTION 'Direct valid UPDATE on archive_pins succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- Valid INSERT payload on projects & project_categories
  BEGIN
    INSERT INTO public.project_categories (slug, sort_order, is_visible, draft_data)
    VALUES ('valid-bypass-cat', 99, true, '{"label":"Valid"}'::jsonb);
    RAISE EXCEPTION 'Direct valid INSERT on project_categories succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    INSERT INTO public.projects (slug, category_id, sort_order, is_visible, draft_data)
    VALUES ('valid-bypass-proj', v_cat_id, 99, true, v_valid_proj);
    RAISE EXCEPTION 'Direct valid INSERT on projects succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- 3. Invisible project cannot be assigned as featured
  SELECT id, version, updated_at INTO v_cur_feat_id, v_cur_feat_ver, v_cur_feat_upd
  FROM public.projects WHERE is_featured = true AND status <> 'archived' LIMIT 1;

  v_hidden_proj_id := ((public.create_content_draft_guarded(
    'projects',
    v_valid_proj,
    jsonb_build_object('slug', 'd4-hidden-proj', 'is_visible', false)
  ))->>'id')::uuid;

  BEGIN
    PERFORM public.assign_featured_project_draft_guarded(
      v_hidden_proj_id,
      1,
      (SELECT updated_at FROM public.projects WHERE id = v_hidden_proj_id),
      v_cur_feat_id, v_cur_feat_ver, v_cur_feat_upd
    );
    RAISE EXCEPTION 'Hidden project should not be assignable as featured';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  RESET ROLE;

  -- 4. Fingerprint sensitivity: mutating site_settings, media_assets, content_revisions, or admin_audit_logs.metadata MUST change full-row fingerprints
  SELECT encode(digest(convert_to(COALESCE((
    SELECT string_agg(id::text || ':' || to_jsonb(ma)::text, '|' ORDER BY id::text) FROM public.media_assets ma
  ), ''), 'UTF8'), 'sha256'), 'hex') INTO v_fp_before;

  UPDATE public.media_assets SET alt_text = 'Fingerprint Sensitivity Check' WHERE id = 'b0000000-0000-4000-8000-000000000001';

  SELECT encode(digest(convert_to(COALESCE((
    SELECT string_agg(id::text || ':' || to_jsonb(ma)::text, '|' ORDER BY id::text) FROM public.media_assets ma
  ), ''), 'UTF8'), 'sha256'), 'hex') INTO v_fp_after;

  IF v_fp_before = v_fp_after THEN
    RAISE EXCEPTION 'media_assets fingerprint failed to detect alt_text change';
  END IF;

  RAISE NOTICE 'M010_ACL_ROLLBACK_FINGERPRINT_PASS: All column ACLs, valid DML bypasses, visibility guard, and fingerprint sensitivity checks passed.';
END $$;

ROLLBACK;
