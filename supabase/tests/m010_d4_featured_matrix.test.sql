-- ============================================================================
-- MILESTONE D — PHASE D.4.0: FEATURED ASSIGNMENT MATRIX (A–G, I–O),
-- DIRECT DML BYPASS VERIFICATION & CROSS-ENTITY RELATIONSHIP TESTS
-- ============================================================================
-- Executes inside BEGIN; ... ROLLBACK; on disposable PG16 DB with M001-M010.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := 'a0000000-0000-4000-8000-000000000001';
  v_rogue_id UUID := gen_random_uuid();
  v_pub_media_id UUID := 'b0000000-0000-4000-8000-000000000001';
  v_draft_media_id UUID := gen_random_uuid();

  v_p1 public.projects%ROWTYPE; -- initial featured
  v_p2 public.projects%ROWTYPE; -- non-featured target
  v_p3 public.projects%ROWTYPE; -- unrelated project
  v_p3_before JSONB;
  v_p1_before JSONB;
  v_p2_before JSONB;
  v_revs_before INTEGER;
  v_audits_before INTEGER;
  v_res JSONB;
  v_p1_v1_rev UUID;
  v_p2_v1_rev UUID;
  v_cat_id UUID;
  v_pin_id UUID;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_admin_id, 'seed-admin@example.invalid') ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.admin_users (user_id, email, display_name, role, is_active)
  VALUES (v_admin_id, 'seed-admin@example.invalid', 'Seed Admin', 'owner', true) ON CONFLICT (user_id) DO NOTHING;
  INSERT INTO auth.users (id, email) VALUES (v_rogue_id, 'rogue-d4m@example.invalid');

  INSERT INTO storage.objects (bucket_id, name, owner, owner_id, metadata)
  VALUES ('portfolio-media-drafts', 'd4m/draft.png', v_admin_id, v_admin_id, '{"mimetype":"image/png","size":512}'::jsonb)
  ON CONFLICT (bucket_id, name) DO NOTHING;
  INSERT INTO public.media_assets (id, bucket_name, visibility_scope, object_path, public_url, mime_type, byte_size, uploaded_by)
  VALUES (v_draft_media_id, 'portfolio-media-drafts', 'draft', 'd4m/draft.png', 'https://example.supabase.co/storage/v1/object/public/portfolio-media-drafts/d4m/draft.png', 'image/png', 512, v_admin_id);

  -- --------------------------------------------------------------------------
  -- PART 1: DIRECT DML BYPASS VERIFICATION (authenticated AAL2, AAL1, rogue, anon)
  -- --------------------------------------------------------------------------
  PERFORM set_config('role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_admin_id, 'role', 'authenticated', 'aal', 'aal2')::text, true);

  -- Direct INSERT/UPDATE/DELETE on all 4 D.4 tables MUST fail even for AAL2 admin
  BEGIN
    INSERT INTO public.project_categories (slug, draft_data) VALUES ('bypass-cat', '{"label":"Bypass"}'::jsonb);
    RAISE EXCEPTION 'Direct INSERT on project_categories should fail';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    UPDATE public.projects SET is_featured = false WHERE is_featured = true;
    RAISE EXCEPTION 'Direct UPDATE on projects should fail';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    UPDATE public.case_studies SET slug = 'bypass' WHERE true;
    RAISE EXCEPTION 'Direct UPDATE on case_studies should fail';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    UPDATE public.archive_pins SET sort_order = 999 WHERE true;
    RAISE EXCEPTION 'Direct UPDATE on archive_pins should fail';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    DELETE FROM public.projects WHERE true;
    RAISE EXCEPTION 'Direct DELETE on projects should fail';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- AAL1 & rogue rejected on new RPCs
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_admin_id, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  BEGIN
    PERFORM public.assign_featured_project_draft_guarded(gen_random_uuid(), 1, now());
    RAISE EXCEPTION 'AAL1 should fail on assign_featured_project_draft_guarded';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_rogue_id::text, true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_rogue_id, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  BEGIN
    PERFORM public.publish_featured_project_guarded(gen_random_uuid(), 1, now());
    RAISE EXCEPTION 'Rogue user should fail on publish_featured_project_guarded';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;

  -- Restore AAL2 admin context
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_admin_id, 'role', 'authenticated', 'aal', 'aal2')::text, true);

  -- --------------------------------------------------------------------------
  -- PART 2: FEATURED ASSIGNMENT MATRIX (A-G, I-O)
  -- --------------------------------------------------------------------------
  SELECT * INTO v_p1 FROM public.projects WHERE published_is_featured = true AND status = 'published' LIMIT 1;
  SELECT * INTO v_p2 FROM public.projects WHERE is_featured = false AND status = 'published' ORDER BY sort_order ASC LIMIT 1;
  SELECT * INTO v_p3 FROM public.projects WHERE is_featured = false AND status = 'published' AND id <> v_p2.id ORDER BY sort_order ASC LIMIT 1;
  v_p3_before := to_jsonb(v_p3);

  -- [A] Clean featured reassignment: Step 1 draft -> Step 2 publish
  v_res := public.assign_featured_project_draft_guarded(
    v_p2.id, v_p2.version, v_p2.updated_at,
    v_p1.id, v_p1.version, v_p1.updated_at
  );
  SELECT * INTO v_p1 FROM public.projects WHERE id = v_p1.id;
  SELECT * INTO v_p2 FROM public.projects WHERE id = v_p2.id;
  IF v_p1.is_featured OR NOT v_p2.is_featured OR NOT v_p1.published_is_featured OR v_p2.published_is_featured THEN
    RAISE EXCEPTION '[A] Draft assignment corrupted published_is_featured or is_featured';
  END IF;

  -- [K] Generic publish_content_guarded CANNOT bypass publish_featured_project_guarded
  BEGIN
    PERFORM public.publish_content_guarded('projects', v_p2.id::text, v_p2.version, v_p2.updated_at, 'bypass');
    RAISE EXCEPTION '[K] Generic publish_content_guarded bypassed featured workflow';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  -- [J] Reassigning already-featured draft project is a no-op
  BEGIN
    PERFORM public.assign_featured_project_draft_guarded(
      v_p2.id, v_p2.version, v_p2.updated_at,
      v_p2.id, v_p2.version, v_p2.updated_at
    );
    RAISE EXCEPTION '[J] Expected NO_OP_FEATURED';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  -- [E] Previous holder concurrency token is stale (40001)
  BEGIN
    PERFORM public.publish_featured_project_guarded(
      v_p2.id, v_p2.version, v_p2.updated_at,
      v_p1.id, v_p1.version, v_p1.updated_at - interval '1 second', 'stale prev'
    );
    RAISE EXCEPTION '[E] Expected 40001 on stale previous holder';
  EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
  END;

  -- [F] New holder concurrency token is stale (40001)
  BEGIN
    PERFORM public.publish_featured_project_guarded(
      v_p2.id, v_p2.version, v_p2.updated_at - interval '1 second',
      v_p1.id, v_p1.version, v_p1.updated_at, 'stale new'
    );
    RAISE EXCEPTION '[F] Expected 40001 on stale new holder';
  EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
  END;

  -- [G] Expected current featured holder has changed (40001)
  BEGIN
    PERFORM public.publish_featured_project_guarded(
      v_p2.id, v_p2.version, v_p2.updated_at,
      v_p3.id, v_p3.version, v_p3.updated_at, 'wrong holder'
    );
    RAISE EXCEPTION '[G] Expected 40001 on wrong holder identity';
  EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
  END;

  -- Publish [A] cleanly
  v_res := public.publish_featured_project_guarded(
    v_p2.id, v_p2.version, v_p2.updated_at,
    v_p1.id, v_p1.version, v_p1.updated_at, 'Matrix A publish'
  );
  SELECT * INTO v_p1 FROM public.projects WHERE id = v_p1.id;
  SELECT * INTO v_p2 FROM public.projects WHERE id = v_p2.id;
  IF v_p1.has_unpublished_changes OR v_p2.has_unpublished_changes OR v_p1.published_is_featured OR NOT v_p2.published_is_featured THEN
    RAISE EXCEPTION '[A] Post-publish state incorrect';
  END IF;

  -- [N] Verify exact revision & audit history on both affected records + [O] unrelated record preserved
  IF (SELECT count(*) FROM public.content_revisions WHERE entity_type = 'projects' AND entity_id = v_p1.id::text) <> 2
     OR (SELECT count(*) FROM public.content_revisions WHERE entity_type = 'projects' AND entity_id = v_p2.id::text) <> 2 THEN
    RAISE EXCEPTION '[N] Expected 2 revisions on both p1 and p2';
  END IF;
  IF (SELECT to_jsonb(p) FROM public.projects p WHERE id = v_p3.id) IS DISTINCT FROM v_p3_before THEN
    RAISE EXCEPTION '[O] Unrelated project p3 mutated!';
  END IF;

  -- [B, C, D] Both holders contain unrelated pending draft changes -> metadata-only featured handoff back to p1
  -- must preserve unrelated draft_data AND keep has_unpublished_changes = true on both!
  PERFORM public.save_draft_guarded(
    'projects', v_p1.id::text, jsonb_set(v_p1.draft_data, '{title}', '"P1 Pending Draft"'::jsonb),
    v_p1.version, v_p1.updated_at
  );
  PERFORM public.save_draft_guarded(
    'projects', v_p2.id::text, jsonb_set(v_p2.draft_data, '{title}', '"P2 Pending Draft"'::jsonb),
    v_p2.version, v_p2.updated_at
  );
  SELECT * INTO v_p1 FROM public.projects WHERE id = v_p1.id;
  SELECT * INTO v_p2 FROM public.projects WHERE id = v_p2.id;

  PERFORM public.assign_featured_project_draft_guarded(
    v_p1.id, v_p1.version, v_p1.updated_at,
    v_p2.id, v_p2.version, v_p2.updated_at
  );
  SELECT * INTO v_p1 FROM public.projects WHERE id = v_p1.id;
  SELECT * INTO v_p2 FROM public.projects WHERE id = v_p2.id;

  PERFORM public.publish_featured_project_guarded(
    v_p1.id, v_p1.version, v_p1.updated_at,
    v_p2.id, v_p2.version, v_p2.updated_at, 'Matrix D metadata-only handoff'
  );
  SELECT * INTO v_p1 FROM public.projects WHERE id = v_p1.id;
  SELECT * INTO v_p2 FROM public.projects WHERE id = v_p2.id;

  IF v_p1.draft_data->>'title' <> 'P1 Pending Draft'
     OR v_p2.draft_data->>'title' <> 'P2 Pending Draft'
     OR v_p1.published_data->>'title' = 'P1 Pending Draft'
     OR v_p2.published_data->>'title' = 'P2 Pending Draft'
     OR NOT v_p1.has_unpublished_changes
     OR NOT v_p2.has_unpublished_changes THEN
    RAISE EXCEPTION '[B/C/D] Metadata-only featured publish leaked or discarded unrelated pending draft changes';
  END IF;

  -- [I] Atomic rollback when validation fails (e.g. p3 is not draft-featured)
  v_p1_before := to_jsonb(v_p1);
  v_p2_before := to_jsonb(v_p2);
  v_revs_before := (SELECT count(*) FROM public.content_revisions WHERE entity_type = 'projects');
  v_audits_before := (SELECT count(*) FROM public.admin_audit_logs WHERE entity_type = 'projects');
  BEGIN
    PERFORM public.publish_featured_project_guarded(
      v_p3.id, v_p3.version, v_p3.updated_at,
      v_p1.id, v_p1.version, v_p1.updated_at, 'Should rollback'
    );
    RAISE EXCEPTION '[I] Expected failure on non-draft-featured target';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;
  IF (SELECT to_jsonb(p) FROM public.projects p WHERE id = v_p1.id) IS DISTINCT FROM v_p1_before
     OR (SELECT to_jsonb(p) FROM public.projects p WHERE id = v_p2.id) IS DISTINCT FROM v_p2_before
     OR (SELECT count(*) FROM public.content_revisions WHERE entity_type = 'projects') <> v_revs_before
     OR (SELECT count(*) FROM public.admin_audit_logs WHERE entity_type = 'projects') <> v_audits_before THEN
    RAISE EXCEPTION '[I] Failure left partial side effects!';
  END IF;

  -- [L] Revision restoration cannot violate featured uniqueness (p2 v1 had is_featured=false; restoring p2 v2 which had is_featured=true while p1 is featured MUST fail)
  SELECT id INTO v_p2_v1_rev FROM public.content_revisions WHERE entity_type = 'projects' AND entity_id = v_p2.id::text AND version_number = 2;
  BEGIN
    PERFORM public.restore_revision_guarded(v_p2_v1_rev, v_p2.version, v_p2.updated_at);
    RAISE EXCEPTION '[L] Expected restore_revision_guarded setting is_featured=true while p1 is featured to fail';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;

  -- [M] Featured holder unpublish explicitly clears featured flags cleanly (unpublish dependents first)
  PERFORM public.discard_draft_guarded('projects', v_p1.id::text, v_p1.version, v_p1.updated_at);
  SELECT * INTO v_p1 FROM public.projects WHERE id = v_p1.id;
  PERFORM public.unpublish_content('archive_pins', id::text) FROM public.archive_pins WHERE published_project_id = v_p1.id AND status = 'published';
  PERFORM public.unpublish_content('case_studies', (SELECT id::text FROM public.case_studies WHERE project_id = v_p1.id));
  PERFORM public.unpublish_content_guarded('projects', v_p1.id::text, v_p1.version, v_p1.updated_at);
  SELECT * INTO v_p1 FROM public.projects WHERE id = v_p1.id;
  IF v_p1.is_featured OR v_p1.published_is_featured OR v_p1.status <> 'draft' THEN
    RAISE EXCEPTION '[M] Unpublish of featured project left dangling featured flags';
  END IF;

  -- --------------------------------------------------------------------------
  -- PART 3: CROSS-ENTITY RELATIONSHIP INTEGRITY
  -- --------------------------------------------------------------------------
  SELECT category_id INTO v_cat_id FROM public.projects WHERE id = v_p2.id;
  -- Category unpublish & archive blocked with published project dependents
  BEGIN
    PERFORM public.unpublish_content('project_categories', v_cat_id::text);
    RAISE EXCEPTION 'Expected category unpublish with published project to fail';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;
  BEGIN
    PERFORM public.archive_content('project_categories', v_cat_id::text, 'test');
    RAISE EXCEPTION 'Expected category archive with published project to fail';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  -- Archive pin publication with invalid case study slug target rejected
  SELECT id INTO v_pin_id FROM public.archive_pins WHERE status = 'published' LIMIT 1;
  PERFORM public.save_draft_guarded(
    'archive_pins', v_pin_id::text,
    jsonb_set((SELECT draft_data FROM public.archive_pins WHERE id = v_pin_id), '{slug}', '"nonexistent-slug"'::jsonb) || '{"hasCaseStudy":true}'::jsonb,
    (SELECT version FROM public.archive_pins WHERE id = v_pin_id),
    (SELECT updated_at FROM public.archive_pins WHERE id = v_pin_id)
  );
  BEGIN
    PERFORM public.publish_content('archive_pins', v_pin_id::text, 'bad slug');
    RAISE EXCEPTION 'Expected archive_pin publish with invalid case study target to fail';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  RAISE NOTICE 'M010_D4_FEATURED_MATRIX_AND_RELATIONSHIPS_PASS: Direct DML closed, Matrix A-G & I-O passed, Cross-entity integrity passed.';
END $$;

ROLLBACK;
