-- ============================================================================
-- Migration 011: Comprehensive Atomic Homepage Workflow & Security Tests
-- ============================================================================
\set ON_ERROR_STOP on

BEGIN;

DO $$
DECLARE
  v_admin UUID := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  v_inactive_admin UUID := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  v_non_admin UUID := 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
  v_p1 UUID := '10000000-0000-4000-8000-000000000001';
  v_p2 UUID := '10000000-0000-4000-8000-000000000002';
  v_p3 UUID := '10000000-0000-4000-8000-000000000003';
  v_p4 UUID := '10000000-0000-4000-8000-000000000004';
  v_p5 UUID := '10000000-0000-4000-8000-000000000005';
  v_p6 UUID := '10000000-0000-4000-8000-000000000006';
  v_p7 UUID;
  v_tokens JSONB;
  v_res JSONB;
  v_exp_arr JSONB;
  v_ver_before INTEGER;
  v_ver_after INTEGER;
  v_pub_at_before TIMESTAMPTZ;
  v_pub_at_after TIMESTAMPTZ;
  v_upd_before TIMESTAMPTZ;
  v_upd_after TIMESTAMPTZ;
  v_rev_before INTEGER;
  v_aud_before INTEGER;
  v_fp_before TEXT;
  v_fp_after TEXT;
  v_proj RECORD;
  v_before_rows JSONB;
  v_before_unrelated JSONB;
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    (v_admin, 'admin-m011@example.com'),
    (v_inactive_admin, 'inactive-m011@example.com'),
    (v_non_admin, 'user-m011@example.com')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.admin_users (user_id, email, display_name, role, is_active) VALUES
    (v_admin, 'admin-m011@example.com', 'M011 Admin', 'owner', true),
    (v_inactive_admin, 'inactive-m011@example.com', 'Inactive Admin', 'owner', false)
  ON CONFLICT (user_id) DO UPDATE SET is_active = EXCLUDED.is_active;

  -- Unpublish any seeded portfolio rows under AAL2 admin before isolated M011 fixture setup (rolled back at end)
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  PERFORM public.unpublish_content('archive_pins', id::text) FROM public.archive_pins WHERE status = 'published';
  PERFORM public.unpublish_content('case_studies', id::text) FROM public.case_studies WHERE status = 'published';
  PERFORM public.unpublish_content('projects', id::text) FROM public.projects WHERE status = 'published';
  PERFORM set_config('request.jwt.claims', '', true);
  PERFORM set_config('request.jwt.claim.sub', '', true);

  DELETE FROM public.archive_pins;
  DELETE FROM public.case_studies;
  DELETE FROM public.projects;

  INSERT INTO public.projects (id, slug, published_slug, is_featured, published_is_featured, is_home_selected, published_is_home_selected, home_sort_order, published_home_sort_order, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, version, draft_data, published_data, published_at, updated_at)
  VALUES
    (v_p1, 'p1', 'p1', true, true, true, true, 1, 1, 10, 10, true, true, 'published', false, 1, '{"title":"P1 Live","number":"01","actionLabel":"Go","pixelWord":"P1","summary":"Summary one.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, '{"title":"P1 Live","number":"01","actionLabel":"Go","pixelWord":"P1","summary":"Summary one.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, now(), now() - interval '1 day'),
    (v_p2, 'p2', 'p2', false, false, true, true, 2, 2, 20, 20, true, true, 'published', false, 1, '{"title":"P2 Live","number":"02","actionLabel":"Go","pixelWord":"P2","summary":"Summary two.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, '{"title":"P2 Live","number":"02","actionLabel":"Go","pixelWord":"P2","summary":"Summary two.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, now(), now() - interval '1 day'),
    (v_p3, 'p3', 'p3', false, false, true, true, 3, 3, 30, 30, true, true, 'published', false, 1, '{"title":"P3 Live","number":"03","actionLabel":"Go","pixelWord":"P3","summary":"Summary three.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, '{"title":"P3 Live","number":"03","actionLabel":"Go","pixelWord":"P3","summary":"Summary three.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, now(), now() - interval '1 day'),
    (v_p4, 'p4', 'p4', false, false, true, true, 4, 4, 40, 40, true, true, 'published', false, 1, '{"title":"P4 Live","number":"04","actionLabel":"Go","pixelWord":"P4","summary":"Summary four.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, '{"title":"P4 Live","number":"04","actionLabel":"Go","pixelWord":"P4","summary":"Summary four.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, now(), now() - interval '1 day'),
    (v_p5, 'p5', 'p5', false, false, false, false, 0, 0, 50, 50, true, true, 'published', false, 1, '{"title":"P5 Live","number":"05","actionLabel":"Go","pixelWord":"P5","summary":"Summary five.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, '{"title":"P5 Live","number":"05","actionLabel":"Go","pixelWord":"P5","summary":"Summary five.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, now(), now() - interval '1 day'),
    (v_p6, 'p6', NULL, false, false, false, false, 0, 0, 60, 0, true, false, 'draft', true, 1, '{"title":"P6 Draft","number":"06","actionLabel":"Go","pixelWord":"P6","summary":"Summary six.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, NULL, NULL, now() - interval '1 day');

  v_exp_arr := jsonb_build_array(
    jsonb_build_object('id', v_p1::text, 'home_sort_order', 1),
    jsonb_build_object('id', v_p2::text, 'home_sort_order', 2),
    jsonb_build_object('id', v_p3::text, 'home_sort_order', 3),
    jsonb_build_object('id', v_p4::text, 'home_sort_order', 4)
  );

  -- 1. Auth denials (anon, non-admin, AAL1, inactive admin)
  SET LOCAL ROLE anon;
  BEGIN
    PERFORM public.save_homepage_arrangement_draft_guarded('[]'::jsonb, '[]'::jsonb, '{}'::jsonb);
    RAISE EXCEPTION 'Expected anon denial';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '42501' THEN RAISE; END IF;
  END;

  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_non_admin, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  BEGIN
    PERFORM public.publish_homepage_arrangement_guarded('[]'::jsonb, '[]'::jsonb, v_exp_arr, '{}'::jsonb, '');
    RAISE EXCEPTION 'Expected non-admin denial';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '42501' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  BEGIN
    PERFORM public.publish_homepage_arrangement_guarded('[]'::jsonb, '[]'::jsonb, v_exp_arr, '{}'::jsonb, '');
    RAISE EXCEPTION 'Expected AAL1 denial';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '42501' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_inactive_admin, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  BEGIN
    PERFORM public.save_homepage_arrangement_draft_guarded('[]'::jsonb, '[]'::jsonb, '{}'::jsonb);
    RAISE EXCEPTION 'Expected inactive admin denial';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '42501' THEN RAISE; END IF;
  END;

  -- Switch to valid AAL2 active admin
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);

  SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at))
  INTO v_tokens FROM public.projects;

  -- 2. Strict input validation rejections (22023)
  BEGIN
    PERFORM public.save_homepage_arrangement_draft_guarded('[]'::jsonb, NULL, v_tokens);
    RAISE EXCEPTION 'Expected NULL p_expected_current_draft rejection';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '22023' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.publish_homepage_arrangement_guarded('[]'::jsonb, NULL, v_exp_arr, v_tokens, '');
    RAISE EXCEPTION 'Expected NULL p_expected_saved_draft rejection';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '22023' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.save_homepage_arrangement_draft_guarded(
      jsonb_build_array(jsonb_build_object('id', v_p1::text, 'home_sort_order', 1.5)),
      v_exp_arr,
      v_tokens
    );
    RAISE EXCEPTION 'Expected non-integer order rejection';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '22023' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.save_homepage_arrangement_draft_guarded(
      jsonb_build_array(
        jsonb_build_object('id', v_p1::text, 'home_sort_order', 1),
        jsonb_build_object('id', v_p1::text, 'home_sort_order', 2)
      ),
      v_exp_arr,
      v_tokens
    );
    RAISE EXCEPTION 'Expected duplicate UUID rejection';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '22023' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.save_homepage_arrangement_draft_guarded(
      jsonb_build_array(
        jsonb_build_object('id', v_p1::text, 'home_sort_order', 1),
        jsonb_build_object('id', v_p2::text, 'home_sort_order', 1)
      ),
      v_exp_arr,
      v_tokens
    );
    RAISE EXCEPTION 'Expected duplicate order rejection';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '22023' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.save_homepage_arrangement_draft_guarded(
      v_exp_arr,
      v_exp_arr,
      jsonb_set(v_tokens, ARRAY[v_p1::text, 'extra'], '"bad"'::jsonb)
    );
    RAISE EXCEPTION 'Expected unexpected token property rejection';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '22023' THEN RAISE; END IF;
  END;

  -- 3. Stale concurrency precedence over no-op (40001)
  BEGIN
    PERFORM public.publish_homepage_arrangement_guarded(
      v_exp_arr,
      v_exp_arr,
      v_exp_arr,
      jsonb_set(v_tokens, ARRAY[v_p1::text, 'version'], '999'::jsonb),
      'stale'
    );
    RAISE EXCEPTION 'Expected 40001 precedence';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '40001' THEN RAISE; END IF;
  END;

  -- 4. Published-only no-op detection (zero side effects)
  SELECT count(*) INTO v_rev_before FROM public.content_revisions;
  SELECT count(*) INTO v_aud_before FROM public.admin_audit_logs;
  SELECT version, updated_at, published_at INTO v_ver_before, v_upd_before, v_pub_at_before FROM public.projects WHERE id = v_p1;

  SELECT jsonb_agg(to_jsonb(p) ORDER BY id) INTO v_before_rows FROM public.projects p;

  BEGIN
    PERFORM public.publish_homepage_arrangement_guarded(v_exp_arr, v_exp_arr, v_exp_arr, v_tokens, 'noop');
    RAISE EXCEPTION 'Expected NO_OP_HOMEPAGE_PUBLICATION';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '22023' THEN RAISE; END IF;
  END;

  SELECT version, updated_at, published_at INTO v_ver_after, v_upd_after, v_pub_at_after FROM public.projects WHERE id = v_p1;
  IF v_ver_after <> v_ver_before OR v_upd_after <> v_upd_before OR v_pub_at_after <> v_pub_at_before THEN
    RAISE EXCEPTION 'No-op mutated timestamps or version';
  END IF;
  IF (SELECT count(*) FROM public.content_revisions) <> v_rev_before OR (SELECT count(*) FROM public.admin_audit_logs) <> v_aud_before THEN
    RAISE EXCEPTION 'No-op created revision or audit row';
  END IF;

  IF (SELECT jsonb_agg(to_jsonb(p) ORDER BY id) FROM public.projects p) IS DISTINCT FROM v_before_rows THEN
    RAISE EXCEPTION 'No-op changed project row state';
  END IF;

  -- 5. Draft save preserves publication version, published_at, published_data, creates 0 revisions, 1 audit/changed row
  v_res := public.save_homepage_arrangement_draft_guarded(
    jsonb_build_array(
      jsonb_build_object('id', v_p5::text, 'home_sort_order', 1),
      jsonb_build_object('id', v_p1::text, 'home_sort_order', 2),
      jsonb_build_object('id', v_p2::text, 'home_sort_order', 3),
      jsonb_build_object('id', v_p3::text, 'home_sort_order', 4)
    ),
    v_exp_arr,
    v_tokens
  );
  IF (v_res->>'changed_count')::integer <> 5 THEN
    RAISE EXCEPTION 'Expected 5 changed rows on draft save, got %', v_res->>'changed_count';
  END IF;

  SELECT version, published_at, published_is_home_selected, published_home_sort_order, is_home_selected, home_sort_order, has_unpublished_changes
  INTO v_proj FROM public.projects WHERE id = v_p5;
  IF v_proj.version <> 1 OR v_proj.published_is_home_selected <> false OR v_proj.published_home_sort_order <> 0
     OR v_proj.is_home_selected <> true OR v_proj.home_sort_order <> 1 OR v_proj.has_unpublished_changes <> true THEN
    RAISE EXCEPTION 'Draft save corrupted version or projection columns on p5';
  END IF;
  IF (SELECT count(*) FROM public.content_revisions) <> v_rev_before THEN
    RAISE EXCEPTION 'Draft save created unexpected publication revision';
  END IF;
  IF (SELECT count(*) FROM public.admin_audit_logs) <> v_aud_before + 5 THEN
    RAISE EXCEPTION 'Expected exactly 5 update_draft audit rows (no duplicates)';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.projects p
    JOIN jsonb_array_elements(v_before_rows) AS old_row ON old_row->>'id' = p.id::text
    WHERE to_jsonb(p) - ARRAY['is_home_selected','home_sort_order','has_unpublished_changes','updated_at','updated_by']
      IS DISTINCT FROM old_row - ARRAY['is_home_selected','home_sort_order','has_unpublished_changes','updated_at','updated_by']
      OR (p.id <> v_p6 AND p.updated_at <= (old_row->>'updated_at')::timestamptz)
  ) THEN
    RAISE EXCEPTION 'Draft save changed unrelated state or failed to advance the timestamp';
  END IF;

  -- 6. Rejects stale ordering metadata on identical UUIDs (40001)
  SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at))
  INTO v_tokens FROM public.projects;

  BEGIN
    PERFORM public.save_homepage_arrangement_draft_guarded(
      '[]'::jsonb,
      jsonb_build_array(
        jsonb_build_object('id', v_p1::text, 'home_sort_order', 1),
        jsonb_build_object('id', v_p5::text, 'home_sort_order', 2),
        jsonb_build_object('id', v_p2::text, 'home_sort_order', 3),
        jsonb_build_object('id', v_p3::text, 'home_sort_order', 4)
      ),
      v_tokens
    );
    RAISE EXCEPTION 'Expected 40001 on stale order metadata';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '40001' THEN RAISE; END IF;
  END;

  -- 7. Publish rejects unsaved arrangement (p_items <> saved draft) with 40001
  BEGIN
    PERFORM public.publish_homepage_arrangement_guarded(
      jsonb_build_array(jsonb_build_object('id', v_p5::text, 'home_sort_order', 1)),
      jsonb_build_array(
        jsonb_build_object('id', v_p5::text, 'home_sort_order', 1),
        jsonb_build_object('id', v_p1::text, 'home_sort_order', 2),
        jsonb_build_object('id', v_p2::text, 'home_sort_order', 3),
        jsonb_build_object('id', v_p3::text, 'home_sort_order', 4)
      ),
      v_exp_arr,
      v_tokens,
      'unsaved'
    );
    RAISE EXCEPTION 'Expected 40001 for unsaved requested arrangement';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '40001' THEN RAISE; END IF;
  END;

  -- 8. Generic publish_content blocked when homepage changes pending
  BEGIN
    PERFORM public.publish_content('projects', v_p5::text, 'bypass');
    RAISE EXCEPTION 'Expected generic publish_content bypass block';
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> '22023' THEN RAISE; END IF;
  END;

  -- 9. Valid published project with unrelated draft homeShowcase is allowed, and draft_data is preserved without silent publish
  SELECT * INTO v_proj FROM public.projects WHERE id = v_p5;
  PERFORM public.save_draft_guarded('projects', v_p5::text,
    jsonb_set(v_proj.draft_data, '{homeShowcase}', '{"title":"Draft Showcase Only"}'::jsonb),
    v_proj.version, v_proj.updated_at);

  SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at))
  INTO v_tokens FROM public.projects;

  SELECT jsonb_agg(to_jsonb(p) - ARRAY['published_is_home_selected','published_home_sort_order','version','published_at','updated_at','updated_by','has_unpublished_changes'] ORDER BY id) INTO v_before_unrelated FROM public.projects p;

  v_res := public.publish_homepage_arrangement_guarded(
    jsonb_build_array(
      jsonb_build_object('id', v_p5::text, 'home_sort_order', 1),
      jsonb_build_object('id', v_p1::text, 'home_sort_order', 2),
      jsonb_build_object('id', v_p2::text, 'home_sort_order', 3),
      jsonb_build_object('id', v_p3::text, 'home_sort_order', 4)
    ),
    jsonb_build_array(
      jsonb_build_object('id', v_p5::text, 'home_sort_order', 1),
      jsonb_build_object('id', v_p1::text, 'home_sort_order', 2),
      jsonb_build_object('id', v_p2::text, 'home_sort_order', 3),
      jsonb_build_object('id', v_p3::text, 'home_sort_order', 4)
    ),
    v_exp_arr,
    v_tokens,
    'atomic publish'
  );
  IF (v_res->>'changed_count')::integer <> 5 THEN
    RAISE EXCEPTION 'Expected 5 changed published rows, got %', v_res->>'changed_count';
  END IF;

  SELECT * INTO v_proj FROM public.projects WHERE id = v_p5;
  IF (v_proj.published_data ? 'homeShowcase') OR NOT (v_proj.draft_data ? 'homeShowcase') THEN
    RAISE EXCEPTION 'Publish silently published draft homeShowcase or lost draft_data';
  END IF;
  IF v_proj.has_unpublished_changes <> true OR v_proj.version <> 2 THEN
    RAISE EXCEPTION 'Expected p5 dirty=true (unrelated homeShowcase) and version=2';
  END IF;
  IF (SELECT count(*) FROM public.content_revisions WHERE entity_id = v_p5::text AND version_number = 2 AND NOT (snapshot_json ? 'homeShowcase') AND (metadata_snapshot->>'is_home_selected')::boolean = true AND (metadata_snapshot->>'home_sort_order')::integer = 1) <> 1 THEN
    RAISE EXCEPTION 'Revision snapshot/metadata mismatch on p5';
  END IF;

  IF (SELECT jsonb_agg(to_jsonb(p) - ARRAY['published_is_home_selected','published_home_sort_order','version','published_at','updated_at','updated_by','has_unpublished_changes'] ORDER BY id) FROM public.projects p) IS DISTINCT FROM v_before_unrelated THEN
    RAISE EXCEPTION 'Homepage publication changed unrelated project columns';
  END IF;

  -- 10. Ordinary first-time project creation and first publication remains compatible
  v_res := public.create_content_draft_guarded(
    'projects',
    '{"title":"New Project","number":"07","actionLabel":"View","pixelWord":"NEW","summary":"Brand new project.","tags":["UI"],"theme":"dark","inProgress":false}'::jsonb,
    jsonb_build_object('slug', 'new-project-m011', 'is_visible', true, 'sort_order', 70)
  );
  v_p7 := (v_res->>'id')::uuid;
  SELECT version, updated_at INTO v_ver_before, v_upd_before FROM public.projects WHERE id = v_p7;
  PERFORM public.publish_content_guarded('projects', v_p7::text, v_ver_before, v_upd_before, 'first publish');
  IF (SELECT status FROM public.projects WHERE id = v_p7) <> 'published' THEN
    RAISE EXCEPTION 'First-time project publication failed';
  END IF;

  -- Clear the saved and published arrangement explicitly, then check the empty no-op.
  SELECT jsonb_agg(jsonb_build_object('id', id::text, 'home_sort_order', home_sort_order) ORDER BY home_sort_order)
  INTO v_exp_arr FROM public.projects WHERE status <> 'archived' AND is_home_selected;
  SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at))
  INTO v_tokens FROM public.projects;
  PERFORM public.save_homepage_arrangement_draft_guarded('[]', v_exp_arr, v_tokens);
  SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at))
  INTO v_tokens FROM public.projects;
  PERFORM public.publish_homepage_arrangement_guarded('[]', '[]', v_exp_arr, v_tokens, 'clear arrangement');

  BEGIN
    PERFORM public.publish_homepage_arrangement_guarded('[]', '[]', '[]', '{}', 'empty no-op');
    RAISE EXCEPTION 'Expected empty homepage no-op';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    IF SQLERRM NOT LIKE '%NO_OP_HOMEPAGE_PUBLICATION%' THEN RAISE; END IF;
  END;

  -- Older rows can have tied zero orders. Read them back faithfully and repair them with an explicit draft save.
  RESET ROLE;
  UPDATE public.projects SET is_home_selected = true, home_sort_order = 0 WHERE id IN (v_p1, v_p2);
  SET LOCAL ROLE authenticated;
  v_exp_arr := jsonb_build_array(
    jsonb_build_object('id', v_p1::text, 'home_sort_order', 0),
    jsonb_build_object('id', v_p2::text, 'home_sort_order', 0)
  );
  SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at))
  INTO v_tokens FROM public.projects;
  PERFORM public.save_homepage_arrangement_draft_guarded('[]', v_exp_arr, v_tokens);

  -- Draft-only projects can be saved in the draft arrangement and cannot go live through it.
  v_exp_arr := jsonb_build_array(jsonb_build_object('id', v_p6::text, 'home_sort_order', 1));
  PERFORM public.save_homepage_arrangement_draft_guarded(v_exp_arr, '[]', v_tokens);
  SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at))
  INTO v_tokens FROM public.projects;
  BEGIN
    PERFORM public.publish_homepage_arrangement_guarded(v_exp_arr, v_exp_arr, '[]', v_tokens, 'draft-only');
    RAISE EXCEPTION 'Expected draft-only homepage publication rejection';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    IF SQLERRM NOT LIKE '%must be published in Projects Manager%' THEN RAISE; END IF;
  END;

  PERFORM public.save_homepage_arrangement_draft_guarded('[]', v_exp_arr, v_tokens);
  SELECT * INTO v_proj FROM public.projects WHERE id = v_p6;
  PERFORM public.archive_content_guarded('projects', v_p6::text, v_proj.version, v_proj.updated_at);
  BEGIN
    PERFORM public.save_homepage_arrangement_draft_guarded(v_exp_arr, '[]', v_tokens);
    RAISE EXCEPTION 'Expected archived assignment rejection';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    IF SQLERRM NOT LIKE 'Archived project%' THEN RAISE; END IF;
  END;

  SELECT * INTO v_proj FROM public.projects WHERE id = v_p7;
  PERFORM public.save_draft_guarded('projects', v_p7::text, v_proj.draft_data,
    v_proj.version, v_proj.updated_at, NULL, false);
  SELECT * INTO v_proj FROM public.projects WHERE id = v_p7;
  PERFORM public.publish_content_guarded('projects', v_p7::text, v_proj.version, v_proj.updated_at, 'hide project');
  SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at))
  INTO v_tokens FROM public.projects;
  v_exp_arr := jsonb_build_array(jsonb_build_object('id', v_p7::text, 'home_sort_order', 1));
  PERFORM public.save_homepage_arrangement_draft_guarded(v_exp_arr, '[]', v_tokens);
  SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at))
  INTO v_tokens FROM public.projects;
  BEGIN
    PERFORM public.publish_homepage_arrangement_guarded(v_exp_arr, v_exp_arr, '[]', v_tokens, 'hidden');
    RAISE EXCEPTION 'Expected hidden homepage publication rejection';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    IF SQLERRM NOT LIKE 'Hidden project%' THEN RAISE; END IF;
  END;

  -- 11. Inspect the protected fixture and fingerprint as the local verifier.
  RESET ROLE;
  SELECT encode(digest(convert_to(COALESCE((SELECT string_agg(id::text || ':' || to_jsonb(t)::text, '|' ORDER BY id::text) FROM public.projects t), ''), 'UTF8'), 'sha256'), 'hex')
  INTO v_fp_before;
  PERFORM set_config('app.cms_rpc_action', 'save_draft', true);
  UPDATE public.projects SET updated_by = v_non_admin WHERE id = v_p4;
  PERFORM set_config('app.cms_rpc_action', '', true);
  SELECT encode(digest(convert_to(COALESCE((SELECT string_agg(id::text || ':' || to_jsonb(t)::text, '|' ORDER BY id::text) FROM public.projects t), ''), 'UTF8'), 'sha256'), 'hex')
  INTO v_fp_after;
  IF v_fp_before = v_fp_after THEN
    RAISE EXCEPTION 'Full-row fingerprint failed to detect updated_by change';
  END IF;
END;
$$;

ROLLBACK;

SELECT 'M011_HOMEPAGE_WORKFLOWS_TEST_PASS' AS verdict;
