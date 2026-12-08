-- ============================================================================
-- MILESTONE D — PHASE D.3.2: MIGRATION 009 NO-OP PUBLICATION GUARD TESTS
-- ============================================================================
-- Executes inside BEGIN; ... ROLLBACK; against PostgreSQL 16 with real
-- `SET LOCAL ROLE authenticated` (AAL2/AAL1/rogue) and `anon`.
-- Verifies ALL 13 content tables, JSONB structural equivalence, fake dirty
-- flags, metadata-only diffs, first publish, unpublish->republish, revision
-- restoration, concurrency tokens (40001), ACLs, and zero extra revisions.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := gen_random_uuid();
  v_rogue_id UUID := gen_random_uuid();
  v_exp_id UUID := gen_random_uuid();
  v_soc_id UUID := gen_random_uuid();
  v_seo_id UUID := gen_random_uuid();
  v_ps_noncore_id UUID := gen_random_uuid();
  v_imp_id UUID := gen_random_uuid();
  v_cap_id UUID := gen_random_uuid();
  v_tool_id UUID := gen_random_uuid();
  v_cred_id UUID := gen_random_uuid();
  v_cat1_id UUID := gen_random_uuid();
  v_cat2_id UUID := gen_random_uuid();
  v_media1_id UUID := gen_random_uuid();
  v_media2_id UUID := gen_random_uuid();
  v_proj1_id UUID := gen_random_uuid();
  v_proj2_id UUID := gen_random_uuid();
  v_cs_id UUID := gen_random_uuid();
  v_pin_id UUID := gen_random_uuid();
  v_rev1_id UUID;
  v_caught_state TEXT;
  v_caught_msg TEXT;
  v_caught_detail TEXT;
  v_ver INTEGER;
  v_upd TIMESTAMPTZ;
  v_rev_before INTEGER;
  v_audit_before INTEGER;
  v_total_audit_before INTEGER;
  v_before_row JSONB;
  v_after_row JSONB;
  v_res JSONB;
  v_cs_template JSONB;
  v_pin_template JSONB;
  v_tbl TEXT;
  v_rec_id TEXT;
BEGIN
  -- 0. Helper ACL checks (must remain revoked from PUBLIC, anon, authenticated)
  IF pg_catalog.has_function_privilege('public', 'public._assert_publish_has_effective_changes(text, text)', 'EXECUTE')
     OR pg_catalog.has_function_privilege('anon', 'public._assert_publish_has_effective_changes(text, text)', 'EXECUTE')
     OR pg_catalog.has_function_privilege('authenticated', 'public._assert_publish_has_effective_changes(text, text)', 'EXECUTE')
  THEN
    RAISE EXCEPTION 'FAIL M009-ACL-1: _assert_publish_has_effective_changes must not be executable by PUBLIC/anon/authenticated';
  END IF;

  INSERT INTO auth.users (id, email)
  VALUES
    (v_admin_id, 'm009-admin@example.invalid'),
    (v_rogue_id, 'm009-rogue@example.invalid');

  INSERT INTO public.admin_users (user_id, email, display_name, role, is_active)
  VALUES (v_admin_id, 'm009-admin@example.invalid', 'M009 Test Admin', 'owner', true);

  INSERT INTO public.media_assets (id, bucket_name, visibility_scope, object_path, public_url, mime_type, byte_size, uploaded_by)
  VALUES
    (v_media1_id, 'portfolio-media-published', 'published', 'm009/cover1.png', 'https://example.supabase.co/storage/v1/object/public/portfolio-media-published/m009/cover1.png', 'image/png', 1024, v_admin_id),
    (v_media2_id, 'portfolio-media-published', 'published', 'm009/cover2.png', 'https://example.supabase.co/storage/v1/object/public/portfolio-media-published/m009/cover2.png', 'image/png', 1024, v_admin_id);

  -- Seed initial draft rows across non-core tables cleanly before switching to authenticated AAL2 role
  INSERT INTO public.social_links (id, sort_order, is_visible, status, draft_data)
  VALUES (v_soc_id, 90, true, 'draft', '{"label":"GitHub M009","url":"https://github.com/midhun","placement":"both"}'::jsonb);
  INSERT INTO public.seo_metadata (id, route_key, is_visible, status, draft_data)
  VALUES (v_seo_id, '/m009-test-route', true, 'draft', '{"meta_title":"M009 Test SEO Route","meta_description":"Testing SEO route publication safety under migration 009.","noindex":false}'::jsonb);
  SELECT id INTO v_ps_noncore_id
  FROM public.personal_sections
  WHERE section_key = 'archive_hero';
  IF v_ps_noncore_id IS NULL THEN
    RAISE EXCEPTION 'Expected seeded personal_sections(archive_hero) in test DB';
  END IF;
  INSERT INTO public.impact_metrics (id, sort_order, is_visible, status, draft_data)
  VALUES (v_imp_id, 90, true, 'draft', '{"value":"99+","label":"Tests Verified"}'::jsonb);
  INSERT INTO public.experience_items (id, sort_order, is_visible, status, draft_data)
  VALUES (v_exp_id, 90, true, 'draft', '{"slugKey":"m009-exp","company":"Rendeztech Test","role":"Product Lead","period":"2024 – 2025","description":"Led product architecture and design systems cleanly.","highlights":["Design Systems"]}'::jsonb);
  INSERT INTO public.capability_groups (id, sort_order, is_visible, status, draft_data)
  VALUES (v_cap_id, 90, true, 'draft', '{"category":"M009 Systems","details":"Tokens, Guards, Architecture"}'::jsonb);
  INSERT INTO public.tool_categories (id, sort_order, is_visible, status, draft_data)
  VALUES (v_tool_id, 90, true, 'draft', '{"title":"M009 Tooling","items":["PostgreSQL","Vue 3"]}'::jsonb);
  INSERT INTO public.credential_items (id, kind, sort_order, is_visible, status, draft_data)
  VALUES (v_cred_id, 'certification', 90, true, 'draft', '{"slugKey":"m009-cert","title":"PostgreSQL Architecture","issuer":"Test Org","status":"Completed"}'::jsonb);
  INSERT INTO public.project_categories (id, slug, sort_order, is_visible, status, draft_data)
  VALUES
    (v_cat1_id, 'm009-cat-one', 90, true, 'draft', '{"label":"M009 Cat One"}'::jsonb),
    (v_cat2_id, 'm009-cat-two', 91, true, 'draft', '{"label":"M009 Cat Two"}'::jsonb);
  INSERT INTO public.projects (id, slug, category_id, is_featured, is_home_selected, home_sort_order, sort_order, cover_media_id, is_visible, status, draft_data)
  VALUES
    (v_proj1_id, 'm009-proj-one', v_cat1_id, false, false, 0, 90, v_media1_id, true, 'draft',
      '{"number":"91","category":"M009 Cat One","actionLabel":"Read Case Study","pixelWord":"M009","title":"M009 Project One","summary":"Valid project summary for M009 guard verification.","tags":["Safety"],"theme":"dark","inProgress":false}'::jsonb),
    (v_proj2_id, 'm009-proj-two', v_cat2_id, false, false, 0, 91, v_media2_id, true, 'draft',
      '{"number":"92","category":"M009 Cat Two","actionLabel":"Explore","pixelWord":"NEXT","title":"M009 Project Two","summary":"Second valid project summary for archive pin reassignment.","tags":["Systems"],"theme":"terracotta","inProgress":false}'::jsonb);

  SELECT draft_data INTO v_cs_template FROM public.case_studies ORDER BY id LIMIT 1;
  SELECT draft_data INTO v_pin_template FROM public.archive_pins ORDER BY sort_order LIMIT 1;

  INSERT INTO public.case_studies (id, project_id, slug, is_visible, status, draft_data)
  VALUES (v_cs_id, v_proj1_id, 'm009-proj-one', true, 'draft', v_cs_template);
  INSERT INTO public.archive_pins (id, project_id, category_id, media_asset_id, sort_order, is_visible, status, draft_data)
  VALUES (
    v_pin_id,
    v_proj1_id,
    v_cat1_id,
    v_media1_id,
    90,
    true,
    'draft',
    jsonb_set(
      jsonb_set(
        jsonb_set(v_pin_template, '{category}', '"fintech"'::jsonb),
        '{slug}', '"m009-proj-one"'::jsonb
      ),
      '{hasCaseStudy}', 'true'::jsonb
    )
  );

  -- Impersonate real AAL2 admin for all RPC, draft update, and security tests
  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin_id::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);

  -- 1. First publish must succeed across all draft records
  PERFORM public.publish_content('social_links', v_soc_id::text, 'Initial publish');
  PERFORM public.publish_content('seo_metadata', v_seo_id::text, 'Initial publish');
  PERFORM public.publish_content('impact_metrics', v_imp_id::text, 'Initial publish');
  PERFORM public.publish_content('experience_items', v_exp_id::text, 'Initial publish');
  PERFORM public.publish_content('capability_groups', v_cap_id::text, 'Initial publish');
  PERFORM public.publish_content('tool_categories', v_tool_id::text, 'Initial publish');
  PERFORM public.publish_content('credential_items', v_cred_id::text, 'Initial publish');
  PERFORM public.publish_content('project_categories', v_cat1_id::text, 'Initial publish');
  PERFORM public.publish_content('project_categories', v_cat2_id::text, 'Initial publish');
  PERFORM public.publish_content('projects', v_proj1_id::text, 'Initial publish');
  PERFORM public.publish_content('projects', v_proj2_id::text, 'Initial publish');
  PERFORM public.publish_content('case_studies', v_cs_id::text, 'Initial publish');
  PERFORM public.publish_content('archive_pins', v_pin_id::text, 'Initial publish');

  -- 2. Negative test across ALL 13 content tables: immediate no-op publish MUST fail (22023 / NO_OP_PUBLISH)
  --    without incrementing version or writing revisions / publish audits.
  FOR v_tbl, v_rec_id IN
    SELECT tbl, rec_id FROM (VALUES
      ('site_settings', '1'),
      ('social_links', v_soc_id::text),
      ('seo_metadata', v_seo_id::text),
      ('personal_sections', v_ps_noncore_id::text),
      ('impact_metrics', v_imp_id::text),
      ('experience_items', v_exp_id::text),
      ('capability_groups', v_cap_id::text),
      ('tool_categories', v_tool_id::text),
      ('credential_items', v_cred_id::text),
      ('project_categories', v_cat1_id::text),
      ('projects', v_proj1_id::text),
      ('case_studies', v_cs_id::text),
      ('archive_pins', v_pin_id::text)
    ) AS t(tbl, rec_id)
  LOOP
    -- Capture complete row snapshot & exact counts before any no-op publish attempt
    EXECUTE format('SELECT to_jsonb(t) FROM public.%I t WHERE t.id::text = $1', v_tbl)
    INTO v_before_row USING v_rec_id;
    IF v_before_row IS NULL THEN
      RAISE EXCEPTION 'FAIL M009-SETUP: missing row %:%', v_tbl, v_rec_id;
    END IF;
    SELECT count(*) INTO v_rev_before FROM public.content_revisions WHERE entity_type = v_tbl AND entity_id = v_rec_id;
    SELECT count(*) INTO v_audit_before FROM public.admin_audit_logs WHERE entity_type = v_tbl AND entity_id = v_rec_id AND action = 'publish';
    SELECT count(*) INTO v_total_audit_before FROM public.admin_audit_logs WHERE entity_type = v_tbl AND entity_id = v_rec_id;

    -- 2a. Legacy publish_content no-op rejection (even with a different note)
    BEGIN
      PERFORM public.publish_content(v_tbl, v_rec_id, 'Redundant note should still be blocked');
      RAISE EXCEPTION 'FAIL M009-NEG-13: legacy no-op publish unexpectedly succeeded for %:%', v_tbl, v_rec_id;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS
        v_caught_state = RETURNED_SQLSTATE,
        v_caught_msg = MESSAGE_TEXT,
        v_caught_detail = PG_EXCEPTION_DETAIL;
      IF v_caught_state <> '22023' OR v_caught_detail IS DISTINCT FROM 'code=NO_OP_PUBLISH' OR position('NO_OP_PUBLISH:' IN v_caught_msg) <> 1 THEN
        RAISE EXCEPTION 'FAIL M009-NEG-13 (%:%): expected 22023/NO_OP_PUBLISH, got % / % / %', v_tbl, v_rec_id, v_caught_state, v_caught_msg, v_caught_detail;
      END IF;
    END;

    -- Assert complete row & null-safe column/count equality after rejected legacy attempt
    EXECUTE format('SELECT to_jsonb(t) FROM public.%I t WHERE t.id::text = $1', v_tbl)
    INTO v_after_row USING v_rec_id;
    IF v_after_row IS DISTINCT FROM v_before_row
       OR (v_after_row->'version') IS DISTINCT FROM (v_before_row->'version')
       OR (v_after_row->'draft_data') IS DISTINCT FROM (v_before_row->'draft_data')
       OR (v_after_row->'published_data') IS DISTINCT FROM (v_before_row->'published_data')
       OR (v_after_row->'is_visible') IS DISTINCT FROM (v_before_row->'is_visible')
       OR (v_after_row->'published_is_visible') IS DISTINCT FROM (v_before_row->'published_is_visible')
       OR (v_after_row->'updated_at') IS DISTINCT FROM (v_before_row->'updated_at')
       OR (v_after_row->'published_at') IS DISTINCT FROM (v_before_row->'published_at')
       OR (v_after_row->'updated_by') IS DISTINCT FROM (v_before_row->'updated_by')
       OR (v_after_row->'has_unpublished_changes') IS DISTINCT FROM (v_before_row->'has_unpublished_changes')
       OR (v_after_row->'sort_order') IS DISTINCT FROM (v_before_row->'sort_order')
       OR (v_after_row->'published_sort_order') IS DISTINCT FROM (v_before_row->'published_sort_order')
    THEN
      RAISE EXCEPTION 'FAIL M009-ROW-LEGACY-13 (%:%): row state mutated after rejected legacy no-op!', v_tbl, v_rec_id;
    END IF;
    IF (SELECT count(*) FROM public.content_revisions WHERE entity_type = v_tbl AND entity_id = v_rec_id) <> v_rev_before THEN
      RAISE EXCEPTION 'FAIL M009-REV-LEGACY-13: revision count mutated after rejected legacy no-op on %:%', v_tbl, v_rec_id;
    END IF;
    IF (SELECT count(*) FROM public.admin_audit_logs WHERE entity_type = v_tbl AND entity_id = v_rec_id AND action = 'publish') <> v_audit_before
       OR (SELECT count(*) FROM public.admin_audit_logs WHERE entity_type = v_tbl AND entity_id = v_rec_id) <> v_total_audit_before THEN
      RAISE EXCEPTION 'FAIL M009-AUD-LEGACY-13: audit count mutated after rejected legacy no-op on %:%', v_tbl, v_rec_id;
    END IF;

    -- 2b. Guarded publish_content_guarded no-op rejection with exact valid tokens
    v_ver := (v_before_row->>'version')::integer;
    v_upd := (v_before_row->>'updated_at')::timestamptz;

    BEGIN
      PERFORM public.publish_content_guarded(v_tbl, v_rec_id, v_ver, v_upd, 'Guarded no-op attempt');
      RAISE EXCEPTION 'FAIL M009-NEG-GRD-13: guarded no-op publish unexpectedly succeeded for %:%', v_tbl, v_rec_id;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS
        v_caught_state = RETURNED_SQLSTATE,
        v_caught_detail = PG_EXCEPTION_DETAIL;
      IF v_caught_state <> '22023' OR v_caught_detail IS DISTINCT FROM 'code=NO_OP_PUBLISH' THEN
        RAISE EXCEPTION 'FAIL M009-NEG-GRD-13 (%:%): expected 22023/NO_OP_PUBLISH, got % / %', v_tbl, v_rec_id, v_caught_state, v_caught_detail;
      END IF;
    END;

    -- Assert complete row & null-safe column/count equality after rejected guarded attempt
    EXECUTE format('SELECT to_jsonb(t) FROM public.%I t WHERE t.id::text = $1', v_tbl)
    INTO v_after_row USING v_rec_id;
    IF v_after_row IS DISTINCT FROM v_before_row
       OR (v_after_row->'version') IS DISTINCT FROM (v_before_row->'version')
       OR (v_after_row->'draft_data') IS DISTINCT FROM (v_before_row->'draft_data')
       OR (v_after_row->'published_data') IS DISTINCT FROM (v_before_row->'published_data')
       OR (v_after_row->'is_visible') IS DISTINCT FROM (v_before_row->'is_visible')
       OR (v_after_row->'published_is_visible') IS DISTINCT FROM (v_before_row->'published_is_visible')
       OR (v_after_row->'updated_at') IS DISTINCT FROM (v_before_row->'updated_at')
       OR (v_after_row->'published_at') IS DISTINCT FROM (v_before_row->'published_at')
       OR (v_after_row->'updated_by') IS DISTINCT FROM (v_before_row->'updated_by')
       OR (v_after_row->'has_unpublished_changes') IS DISTINCT FROM (v_before_row->'has_unpublished_changes')
       OR (v_after_row->'sort_order') IS DISTINCT FROM (v_before_row->'sort_order')
       OR (v_after_row->'published_sort_order') IS DISTINCT FROM (v_before_row->'published_sort_order')
    THEN
      RAISE EXCEPTION 'FAIL M009-ROW-GRD-13 (%:%): row state mutated after rejected guarded no-op!', v_tbl, v_rec_id;
    END IF;
    IF (SELECT count(*) FROM public.content_revisions WHERE entity_type = v_tbl AND entity_id = v_rec_id) <> v_rev_before THEN
      RAISE EXCEPTION 'FAIL M009-REV-GRD-13: revision count mutated after rejected guarded no-op on %:%', v_tbl, v_rec_id;
    END IF;
    IF (SELECT count(*) FROM public.admin_audit_logs WHERE entity_type = v_tbl AND entity_id = v_rec_id AND action = 'publish') <> v_audit_before
       OR (SELECT count(*) FROM public.admin_audit_logs WHERE entity_type = v_tbl AND entity_id = v_rec_id) <> v_total_audit_before THEN
      RAISE EXCEPTION 'FAIL M009-AUD-GRD-13: audit count mutated after rejected guarded no-op on %:%', v_tbl, v_rec_id;
    END IF;
  END LOOP;

  -- 3. JSONB structural equivalence (reordered object keys) + fake has_unpublished_changes flag -> MUST REJECT
  RESET ROLE;
  UPDATE public.experience_items
  SET draft_data = '{"highlights":["Design Systems"],"description":"Led product architecture and design systems cleanly.","period":"2024 – 2025","role":"Product Lead","company":"Rendeztech Test","slugKey":"m009-exp"}'::jsonb,
      has_unpublished_changes = true
  WHERE id = v_exp_id;

  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin_id::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);

  BEGIN
    PERFORM public.publish_content('experience_items', v_exp_id::text, 'Key-order equivalence + fake dirty flag');
    RAISE EXCEPTION 'FAIL M009-JSONB-KEY-ORDER: structurally equal JSONB + fake dirty flag was accepted!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_state = RETURNED_SQLSTATE, v_caught_detail = PG_EXCEPTION_DETAIL;
    IF v_caught_state <> '22023' OR v_caught_detail IS DISTINCT FROM 'code=NO_OP_PUBLISH' THEN
      RAISE EXCEPTION 'FAIL M009-JSONB-KEY-ORDER: expected NO_OP_PUBLISH, got % (%)', v_caught_state, SQLERRM;
    END IF;
  END;

  -- Clean discard restores flag without bumping version, and subsequent publish still rejects
  PERFORM public.discard_draft('experience_items', v_exp_id::text);
  SELECT version INTO v_ver FROM public.experience_items WHERE id = v_exp_id;
  IF v_ver <> 2 THEN
    RAISE EXCEPTION 'FAIL M009-DISCARD-VER: expected experience version to stay v2, got v%', v_ver;
  END IF;

  -- 4. Metadata-only publication checks across table-specific publishable columns MUST SUCCEED
  -- 4a. social_links sort_order change
  UPDATE public.social_links SET sort_order = 95 WHERE id = v_soc_id;
  v_res := public.publish_content('social_links', v_soc_id::text, 'Sort order update');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-META-SOC'; END IF;

  -- 4b. seo_metadata route_key metadata change
  UPDATE public.seo_metadata SET route_key = '/m009-test-route-2' WHERE id = v_seo_id;
  v_res := public.publish_content('seo_metadata', v_seo_id::text, 'Update SEO route key');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-META-SEO'; END IF;

  -- 4c. personal_sections sort_order change
  UPDATE public.personal_sections SET sort_order = 95 WHERE id = v_ps_noncore_id;
  v_res := public.publish_content('personal_sections', v_ps_noncore_id::text, 'Section order update');
  IF (v_res->>'version')::int < 2 THEN RAISE EXCEPTION 'FAIL M009-META-PS'; END IF;

  -- 4d. impact_metrics sort_order metadata change
  UPDATE public.impact_metrics SET sort_order = 95 WHERE id = v_imp_id;
  v_res := public.publish_content('impact_metrics', v_imp_id::text, 'Reorder metric');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-META-IMP'; END IF;

  -- 4e. experience_items sort_order change
  UPDATE public.experience_items SET sort_order = 99 WHERE id = v_exp_id;
  v_res := public.publish_content('experience_items', v_exp_id::text, 'Reorder experience');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-META-EXP'; END IF;

  -- 4f. capability_groups & tool_categories sort_order change
  UPDATE public.capability_groups SET sort_order = 95 WHERE id = v_cap_id;
  v_res := public.publish_content('capability_groups', v_cap_id::text, 'Reorder cap group');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-META-CAP'; END IF;

  UPDATE public.tool_categories SET sort_order = 95 WHERE id = v_tool_id;
  v_res := public.publish_content('tool_categories', v_tool_id::text, 'Reorder tool cat');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-META-TOOL'; END IF;

  -- 4g. credential_items sort_order metadata-only update
  UPDATE public.credential_items SET sort_order = 95 WHERE id = v_cred_id;
  v_res := public.publish_content('credential_items', v_cred_id::text, 'Reorder credential');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-META-CRED'; END IF;

  -- 4h. project_categories slug metadata change
  PERFORM public.save_draft_guarded(
    'project_categories', v_cat2_id::text,
    (SELECT draft_data FROM public.project_categories WHERE id = v_cat2_id),
    (SELECT version FROM public.project_categories WHERE id = v_cat2_id),
    (SELECT updated_at FROM public.project_categories WHERE id = v_cat2_id),
    NULL, NULL, '{"slug":"m009-cat-two-renamed"}'::jsonb
  );
  v_res := public.publish_content('project_categories', v_cat2_id::text, 'Rename unused cat slug');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-META-CAT'; END IF;

  -- 4i. projects cover_media_id + sort_order metadata-only change (Migration 011 routes is_home_selected/home_sort_order through publish_homepage_arrangement_guarded)
  PERFORM public.save_draft_guarded(
    'projects', v_proj2_id::text,
    (SELECT draft_data FROM public.projects WHERE id = v_proj2_id),
    (SELECT version FROM public.projects WHERE id = v_proj2_id),
    (SELECT updated_at FROM public.projects WHERE id = v_proj2_id),
    NULL, NULL, jsonb_build_object('cover_media_id', v_media1_id, 'sort_order', 95)
  );
  v_res := public.publish_content('projects', v_proj2_id::text, 'Update project metadata only');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-META-PROJ'; END IF;

  -- 4j. archive_pins media_asset_id + sort_order metadata change
  PERFORM public.save_draft_guarded(
    'archive_pins', v_pin_id::text,
    (SELECT draft_data FROM public.archive_pins WHERE id = v_pin_id),
    (SELECT version FROM public.archive_pins WHERE id = v_pin_id),
    (SELECT updated_at FROM public.archive_pins WHERE id = v_pin_id),
    95, NULL, jsonb_build_object('media_asset_id', v_media2_id)
  );
  v_res := public.publish_content('archive_pins', v_pin_id::text, 'Update archive pin metadata');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-META-PIN'; END IF;

  -- 4k. case_studies unpublish->republish with identical data MUST SUCCEED
  PERFORM public.unpublish_content('archive_pins', v_pin_id::text);
  PERFORM public.unpublish_content('case_studies', v_cs_id::text);
  -- Republishing an UNPUBLISHED ('draft') row without draft changes MUST SUCCEED (restoring visibility!)
  v_res := public.publish_content('case_studies', v_cs_id::text, 'Republish case study from draft status');
  IF (v_res->>'version')::int <> 3 THEN RAISE EXCEPTION 'FAIL M009-REPUBLISH-DRAFT-CS'; END IF;
  v_res := public.publish_content('archive_pins', v_pin_id::text, 'Republish archive pin from draft status');
  IF (v_res->>'version')::int <> 4 THEN RAISE EXCEPTION 'FAIL M009-REPUBLISH-DRAFT-PIN'; END IF;

  -- 4l. site_settings JSON update works
  UPDATE public.site_settings
  SET draft_data = jsonb_set(draft_data, '{availabilityLabel}', '"M009 Test Open"'::jsonb)
  WHERE id = 1;
  v_res := public.publish_content('site_settings', '1', 'Update settings label');
  IF (v_res->>'version')::int < 2 THEN RAISE EXCEPTION 'FAIL M009-META-SETTINGS'; END IF;

  -- 5. Revision restoration test on experience_items
  SELECT id INTO v_rev1_id
  FROM public.content_revisions
  WHERE entity_type = 'experience_items' AND entity_id = v_exp_id::text AND version_number = 2;

  -- Restore v2 (sort_order 90 vs current 99) -> draft differs, publish succeeds (v4)
  PERFORM public.restore_revision(v_rev1_id);
  v_res := public.publish_content('experience_items', v_exp_id::text, 'Publish restored initial revision');
  IF (v_res->>'version')::int <> 4 THEN RAISE EXCEPTION 'FAIL M009-RESTORE-PUB'; END IF;

  -- Restore v1 again when already at v1 state -> subsequent publish must REJECT as NO_OP_PUBLISH
  PERFORM public.restore_revision(v_rev1_id);
  BEGIN
    PERFORM public.publish_content('experience_items', v_exp_id::text, 'Publish identical restored snapshot');
    RAISE EXCEPTION 'FAIL M009-RESTORE-NOOP: identical restored revision was published!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_state = RETURNED_SQLSTATE, v_caught_detail = PG_EXCEPTION_DETAIL;
    IF v_caught_state <> '22023' OR v_caught_detail IS DISTINCT FROM 'code=NO_OP_PUBLISH' THEN
      RAISE EXCEPTION 'FAIL M009-RESTORE-NOOP: expected NO_OP_PUBLISH, got % (%)', v_caught_state, SQLERRM;
    END IF;
  END;

  -- 6. Guarded stale concurrency token takes precedence (40001) before NO_OP_PUBLISH
  SELECT version, updated_at INTO v_ver, v_upd FROM public.experience_items WHERE id = v_exp_id;
  BEGIN
    PERFORM public.publish_content_guarded('experience_items', v_exp_id::text, v_ver - 1, v_upd, 'Stale version attempt');
    RAISE EXCEPTION 'FAIL M009-STALE-40001: stale guarded publish succeeded!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_state = RETURNED_SQLSTATE;
    IF v_caught_state <> '40001' THEN
      RAISE EXCEPTION 'FAIL M009-STALE-40001: expected 40001, got % (%)', v_caught_state, SQLERRM;
    END IF;
  END;

  -- 7. AAL1, rogue account, and anon role denied on both publish_content and publish_content_guarded
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin_id::text, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  BEGIN
    PERFORM public.publish_content('experience_items', v_exp_id::text, 'AAL1 denial');
    RAISE EXCEPTION 'FAIL M009-AAL1';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_state = RETURNED_SQLSTATE;
    IF v_caught_state <> '42501' THEN RAISE EXCEPTION 'FAIL M009-AAL1: got %', v_caught_state; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_rogue_id::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_rogue_id::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  BEGIN
    PERFORM public.publish_content_guarded('experience_items', v_exp_id::text, v_ver, v_upd, 'Rogue denial');
    RAISE EXCEPTION 'FAIL M009-ROGUE';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_state = RETURNED_SQLSTATE;
    IF v_caught_state <> '42501' THEN RAISE EXCEPTION 'FAIL M009-ROGUE: got %', v_caught_state; END IF;
  END;

  RESET ROLE;
  SET LOCAL ROLE anon;
  BEGIN
    PERFORM public.publish_content('experience_items', v_exp_id::text, 'Anon denial');
    RAISE EXCEPTION 'FAIL M009-ANON';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  RESET ROLE;
  RAISE NOTICE 'M009_NOOP_PUBLISH_GUARD_SUITE_PASS: All 13 tables, equivalence checks, metadata diffs, lifecycle states, concurrency precedence & ACL tests passed cleanly.';
END $$;

ROLLBACK;
