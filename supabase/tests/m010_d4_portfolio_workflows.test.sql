-- ============================================================================
-- MILESTONE D — PHASE D.4.0: MIGRATION 010 PORTFOLIO WORKFLOW TESTS
-- ============================================================================
-- Executes inside BEGIN; ... ROLLBACK; against PostgreSQL 16 with real
-- `SET LOCAL ROLE authenticated` (AAL2/AAL1/rogue) and `anon`.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := 'a0000000-0000-4000-8000-000000000001';
  v_rogue_id UUID := gen_random_uuid();
  v_pub_media_id UUID := 'b0000000-0000-4000-8000-000000000001';
  v_draft_media_id UUID := gen_random_uuid();

  v_cat_id UUID;
  v_proj_id UUID;
  v_proj2_id UUID;
  v_cs_id UUID;
  v_pin_id UUID;
  v_existing_feat_id UUID;

  v_ver INTEGER;
  v_upd TIMESTAMPTZ;
  v_ver2 INTEGER;
  v_upd2 TIMESTAMPTZ;
  v_res JSONB;
  v_caught_state TEXT;
  v_caught_msg TEXT;
  v_feat_count INTEGER;
  v_pub_feat_count INTEGER;
  v_cs_template JSONB;
  v_proj_template JSONB;
  v_pin_template JSONB;
BEGIN
  -- Ensure seed admin exists
  INSERT INTO auth.users (id, email) VALUES (v_admin_id, 'seed-admin@example.invalid') ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.admin_users (user_id, email, display_name, role, is_active)
  VALUES (v_admin_id, 'seed-admin@example.invalid', 'Seed Admin', 'owner', true)
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES (v_rogue_id, 'rogue-d4@example.invalid');

  -- Draft-scoped media asset (must be rejected for published content references)
  INSERT INTO storage.objects (bucket_id, name, owner, owner_id, metadata)
  VALUES ('portfolio-media-drafts', 'd4_test/draft-only.png', v_admin_id, v_admin_id, '{"mimetype":"image/png","size":1024}'::jsonb)
  ON CONFLICT (bucket_id, name) DO NOTHING;
  INSERT INTO public.media_assets (id, bucket_name, visibility_scope, object_path, public_url, mime_type, byte_size, uploaded_by)
  VALUES (v_draft_media_id, 'portfolio-media-drafts', 'draft', 'd4_test/draft-only.png', 'https://example.supabase.co/storage/v1/object/public/portfolio-media-drafts/d4_test/draft-only.png', 'image/png', 1024, v_admin_id);

  -- Grab valid JSON templates from seeded data
  SELECT draft_data INTO v_proj_template FROM public.projects LIMIT 1;
  SELECT draft_data INTO v_cs_template FROM public.case_studies LIMIT 1;
  SELECT draft_data INTO v_pin_template FROM public.archive_pins LIMIT 1;
  SELECT id INTO v_existing_feat_id FROM public.projects WHERE published_is_featured = true AND status = 'published' LIMIT 1;

  IF v_proj_template IS NULL OR v_cs_template IS NULL OR v_pin_template IS NULL OR v_existing_feat_id IS NULL THEN
    RAISE EXCEPTION 'Expected seeded Milestone B D.4 records in test DB';
  END IF;

  -- Switch to AAL2 admin context
  PERFORM set_config('role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_admin_id, 'role', 'authenticated', 'aal', 'aal2')::text, true);

  -- 1. Create Category Draft -> Save -> Publish
  v_res := public.create_content_draft_guarded(
    'project_categories',
    '{"label":"D4 Test Category"}'::jsonb,
    '{"slug":"d4-test-cat","sort_order":99,"is_visible":true}'::jsonb
  );
  v_cat_id := (v_res->>'id')::uuid;
  SELECT version, updated_at INTO v_ver, v_upd FROM public.project_categories WHERE id = v_cat_id;
  v_res := public.publish_content_guarded('project_categories', v_cat_id::text, v_ver, v_upd, 'Publish D4 cat');

  -- 2. Create Project Draft (rejects is_featured=true and draft media_asset)
  BEGIN
    PERFORM public.create_content_draft_guarded(
      'projects',
      v_proj_template,
      jsonb_build_object('slug', 'd4-bad-feat', 'is_featured', true)
    );
    RAISE EXCEPTION 'Expected is_featured=true on create_content_draft_guarded to fail';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  BEGIN
    PERFORM public.create_content_draft_guarded(
      'projects',
      v_proj_template,
      jsonb_build_object('slug', 'd4-bad-media', 'cover_media_id', v_draft_media_id)
    );
    RAISE EXCEPTION 'Expected draft cover_media_id on create_content_draft_guarded to fail';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  -- Migration 011 routes homepage selection/ordering through publish_homepage_arrangement_guarded;
  -- ordinary project creation uses is_home_selected=false, home_sort_order=0.
  v_res := public.create_content_draft_guarded(
    'projects',
    jsonb_set(v_proj_template, '{title}', '"D4 Test Project"'::jsonb),
    jsonb_build_object(
      'slug', 'd4-test-project',
      'category_id', v_cat_id,
      'cover_media_id', v_pub_media_id,
      'is_home_selected', false,
      'home_sort_order', 0,
      'sort_order', 99
    )
  );
  v_proj_id := (v_res->>'id')::uuid;
  SELECT version, updated_at INTO v_ver, v_upd FROM public.projects WHERE id = v_proj_id;

  -- save_draft_guarded rejects is_featured in p_extra
  BEGIN
    PERFORM public.save_draft_guarded(
      'projects', v_proj_id::text, v_proj_template, v_ver, v_upd, NULL, NULL, '{"is_featured":true}'::jsonb
    );
    RAISE EXCEPTION 'Expected save_draft_guarded to reject is_featured';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  -- save_draft_guarded works on projects
  v_res := public.save_draft_guarded(
    'projects',
    v_proj_id::text,
    jsonb_set(v_proj_template, '{title}', '"D4 Test Project Updated"'::jsonb),
    v_ver,
    v_upd,
    100,
    true,
    -- Migration 011 routes homepage selection/ordering through publish_homepage_arrangement_guarded
    jsonb_build_object('slug', 'd4-test-project', 'category_id', v_cat_id, 'is_home_selected', false, 'home_sort_order', 0)
  );
  v_upd := (v_res->>'updated_at')::timestamptz;

  -- Stale token rejected with 40001
  BEGIN
    PERFORM public.save_draft_guarded(
      'projects', v_proj_id::text, v_proj_template, v_ver, v_upd - interval '1 second'
    );
    RAISE EXCEPTION 'Expected 40001 on stale project save';
  EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
  END;

  -- 3. Case Study linked to draft project: create + save + verify cannot publish before parent project
  v_res := public.create_content_draft_guarded(
    'case_studies',
    v_cs_template,
    jsonb_build_object('project_id', v_proj_id, 'slug', 'd4-test-project')
  );
  v_cs_id := (v_res->>'id')::uuid;
  SELECT version, updated_at INTO v_ver2, v_upd2 FROM public.case_studies WHERE id = v_cs_id;

  v_res := public.save_draft_guarded(
    'case_studies',
    v_cs_id::text,
    jsonb_set(v_cs_template, '{facts,role}', '"Lead Product Designer (D4 Test)"'::jsonb),
    v_ver2,
    v_upd2,
    NULL,
    true,
    '{"slug":"d4-test-project"}'::jsonb
  );
  v_upd2 := (v_res->>'updated_at')::timestamptz;

  BEGIN
    PERFORM public.publish_content_guarded('case_studies', v_cs_id::text, v_ver2, v_upd2, 'Should fail');
    RAISE EXCEPTION 'Expected publishing case_study before parent project to fail';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  -- Publish parent project, then publish case study
  v_res := public.publish_content_guarded('projects', v_proj_id::text, v_ver, v_upd, 'Publish D4 project');
  v_ver := (v_res->>'version')::integer;
  SELECT updated_at INTO v_upd FROM public.projects WHERE id = v_proj_id;

  v_res := public.publish_content_guarded('case_studies', v_cs_id::text, v_ver2, v_upd2, 'Publish D4 case study');
  v_ver2 := (v_res->>'version')::integer;
  SELECT updated_at INTO v_upd2 FROM public.case_studies WHERE id = v_cs_id;

  -- Cannot unpublish or archive parent project while case study is published
  BEGIN
    PERFORM public.unpublish_content_guarded('projects', v_proj_id::text, v_ver, v_upd);
    RAISE EXCEPTION 'Expected unpublishing project with published case study to fail';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  -- NO_OP_PUBLISH check on published project & case study
  BEGIN
    PERFORM public.publish_content_guarded('projects', v_proj_id::text, v_ver, v_upd, 'noop');
    RAISE EXCEPTION 'Expected NO_OP_PUBLISH on clean project';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    GET STACKED DIAGNOSTICS v_caught_msg = MESSAGE_TEXT;
    IF v_caught_msg NOT LIKE '%NO_OP_PUBLISH%' THEN
      RAISE EXCEPTION 'Expected NO_OP_PUBLISH, got %', v_caught_msg;
    END IF;
  END;

  -- 4. Two-Step Featured Project Reassignment (draft -> publish)
  SELECT version, updated_at INTO v_ver2, v_upd2 FROM public.projects WHERE id = v_existing_feat_id;
  v_res := public.assign_featured_project_draft_guarded(v_proj_id, v_ver, v_upd, v_existing_feat_id, v_ver2, v_upd2);
  SELECT version, updated_at INTO v_ver, v_upd FROM public.projects WHERE id = v_proj_id;
  SELECT version, updated_at INTO v_ver2, v_upd2 FROM public.projects WHERE id = v_existing_feat_id;
  v_res := public.publish_featured_project_guarded(v_proj_id, v_ver, v_upd, v_existing_feat_id, v_ver2, v_upd2, 'M010 test');
  SELECT count(*)::integer INTO v_feat_count FROM public.projects WHERE is_featured = true AND status <> 'archived';
  SELECT count(*)::integer INTO v_pub_feat_count FROM public.projects WHERE published_is_featured = true AND status = 'published';
  IF v_feat_count <> 1 OR v_pub_feat_count <> 1 THEN
    RAISE EXCEPTION 'Expected exactly 1 draft & 1 published featured project, got draft=% pub=%', v_feat_count, v_pub_feat_count;
  END IF;

  -- Re-assigning already-featured project fails cleanly with NO_OP_FEATURED
  SELECT version, updated_at INTO v_ver, v_upd FROM public.projects WHERE id = v_proj_id;
  BEGIN
    PERFORM public.assign_featured_project_draft_guarded(v_proj_id, v_ver, v_upd, v_proj_id, v_ver, v_upd);
    RAISE EXCEPTION 'Expected NO_OP_FEATURED';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  -- Restore original featured project atomically
  SELECT version, updated_at INTO v_ver2, v_upd2 FROM public.projects WHERE id = v_existing_feat_id;
  PERFORM public.assign_featured_project_draft_guarded(v_existing_feat_id, v_ver2, v_upd2, v_proj_id, v_ver, v_upd);
  SELECT version, updated_at INTO v_ver, v_upd FROM public.projects WHERE id = v_proj_id;
  SELECT version, updated_at INTO v_ver2, v_upd2 FROM public.projects WHERE id = v_existing_feat_id;
  PERFORM public.publish_featured_project_guarded(v_existing_feat_id, v_ver2, v_upd2, v_proj_id, v_ver, v_upd, 'Restore');

  -- 5. Archive Pin create -> save -> publish -> NO_OP_PUBLISH
  v_pin_template := jsonb_set(v_pin_template, '{slug}', '"d4-test-project"'::jsonb);
  v_res := public.create_content_draft_guarded(
    'archive_pins',
    jsonb_set(v_pin_template, '{title}', '"D4 Test Archive Pin"'::jsonb),
    jsonb_build_object('project_id', v_proj_id, 'category_id', v_cat_id, 'media_asset_id', v_pub_media_id, 'sort_order', 99)
  );
  v_pin_id := (v_res->>'id')::uuid;
  SELECT version, updated_at INTO v_ver, v_upd FROM public.archive_pins WHERE id = v_pin_id;

  v_res := public.save_draft_guarded(
    'archive_pins',
    v_pin_id::text,
    jsonb_set(v_pin_template, '{title}', '"D4 Test Archive Pin Edited"'::jsonb),
    v_ver,
    v_upd,
    100,
    true,
    jsonb_build_object('project_id', v_proj_id, 'category_id', v_cat_id, 'media_asset_id', v_pub_media_id)
  );
  v_upd := (v_res->>'updated_at')::timestamptz;
  v_res := public.publish_content_guarded('archive_pins', v_pin_id::text, v_ver, v_upd, 'Publish D4 pin');

  -- 6. Category unpublish & delete blocked while referenced by published project/archive pin
  SELECT version, updated_at INTO v_ver, v_upd FROM public.project_categories WHERE id = v_cat_id;
  BEGIN
    PERFORM public.unpublish_content_guarded('project_categories', v_cat_id::text, v_ver, v_upd);
    RAISE EXCEPTION 'Expected category unpublish with linked published project to fail';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;
  BEGIN
    PERFORM public.delete_content_guarded('project_categories', v_cat_id::text, v_ver, v_upd);
    RAISE EXCEPTION 'Expected category delete with linked project to fail';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  -- 7. home_sort_order reorder_items_guarded on projects
  SELECT id INTO v_proj2_id FROM public.projects WHERE id <> v_proj_id LIMIT 1;
  v_res := public.reorder_items_guarded(
    'projects',
    ARRAY[v_proj_id, v_proj2_id],
    jsonb_build_object(
      v_proj_id::text, (SELECT jsonb_build_object('version', version, 'updated_at', updated_at) FROM public.projects WHERE id = v_proj_id),
      v_proj2_id::text, (SELECT jsonb_build_object('version', version, 'updated_at', updated_at) FROM public.projects WHERE id = v_proj2_id)
    ),
    'home_sort_order'
  );

  -- 8. Security ACLs: AAL1 and rogue non-admin rejected with 42501
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_admin_id, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  BEGIN
    PERFORM public.create_content_draft_guarded('project_categories', '{"label":"AAL1"}'::jsonb, '{"slug":"aal1"}'::jsonb);
    RAISE EXCEPTION 'Expected AAL1 to be rejected';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_rogue_id::text, true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_rogue_id, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  BEGIN
    PERFORM public.assign_featured_project_draft_guarded(v_proj_id, 1, now());
    RAISE EXCEPTION 'Expected rogue user to be rejected';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;

  RAISE NOTICE 'M010_D4_PORTFOLIO_WORKFLOWS_PASS: create/save/publish/featured-swap/cross-entity/reorder/ACL checks passed.';
END $$;

ROLLBACK;
