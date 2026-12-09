\set ON_ERROR_STOP on

BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'a0000000-0000-4000-8000-000000000001', true);
SELECT set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}', true);

DO $$
DECLARE
  v_id uuid;
  v_project public.projects%ROWTYPE;
  v_before public.projects%ROWTYPE;
  v_draft jsonb;
  v_live jsonb;
  v_tokens jsonb;
  v_result jsonb;
  v_original_revision uuid;
  v_selected public.projects%ROWTYPE;
  v_data jsonb := '{"title":"Unselected project","number":"11","actionLabel":"View","pixelWord":"WORK","summary":"An ordinary published project.","tags":["UX"],"theme":"dark","inProgress":false}';
BEGIN
  v_result := public.create_content_draft_guarded('projects', v_data, '{"slug":"m011-unselected-order-test"}');
  v_id := (v_result->>'id')::uuid;
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  PERFORM public.publish_content_guarded('projects', v_id::text, v_project.version, v_project.updated_at, 'Initial publication');
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  SELECT id INTO STRICT v_original_revision FROM public.content_revisions
    WHERE entity_type = 'projects' AND entity_id = v_id::text AND version_number = v_project.version;

  PERFORM public.save_draft_guarded('projects', v_id::text, jsonb_set(v_data, '{title}', '"Revised unselected project"'),
    v_project.version, v_project.updated_at, NULL, NULL, '{"home_sort_order":12}');
  SELECT * INTO STRICT v_before FROM public.projects WHERE id = v_id;
  IF v_before.is_home_selected OR v_before.published_is_home_selected OR v_before.home_sort_order <> 12
     OR v_before.published_home_sort_order <> 0 OR v_before.draft_data = v_before.published_data THEN
    RAISE EXCEPTION 'Expected unrelated draft content and an unselected order discrepancy';
  END IF;

  SELECT coalesce(jsonb_agg(jsonb_build_object('id', id, 'home_sort_order', home_sort_order)), '[]')
  INTO v_draft FROM public.projects WHERE status <> 'archived' AND is_home_selected;
  SELECT coalesce(jsonb_agg(jsonb_build_object('id', id, 'home_sort_order', published_home_sort_order)), '[]')
  INTO v_live FROM public.projects WHERE status = 'published' AND published_is_home_selected;
  SELECT coalesce(jsonb_object_agg(id, jsonb_build_object('version', version, 'updated_at', updated_at)), '{}')
  INTO v_tokens FROM public.projects WHERE status = 'published' AND (is_home_selected OR published_is_home_selected);

  v_result := public.save_homepage_arrangement_draft_guarded(v_draft, v_draft, v_tokens);
  IF (v_result->>'changed_count')::int <> 0 THEN RAISE EXCEPTION 'Identical homepage draft changed rows'; END IF;
  BEGIN
    PERFORM public.publish_homepage_arrangement_guarded(v_draft, v_draft, v_live, v_tokens, 'No selected changes');
    RAISE EXCEPTION 'Expected homepage publication no-op';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    IF SQLERRM NOT LIKE '%NO_OP_HOMEPAGE_PUBLICATION%' THEN RAISE; END IF;
  END;
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  IF to_jsonb(v_project) IS DISTINCT FROM to_jsonb(v_before) THEN
    RAISE EXCEPTION 'Homepage operations changed the unselected project';
  END IF;

  PERFORM public.publish_content_guarded('projects', v_id::text, v_project.version, v_project.updated_at, 'Publish unrelated content');
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  IF v_project.published_data IS DISTINCT FROM v_before.draft_data OR v_project.published_home_sort_order <> 12
     OR v_project.published_is_home_selected OR v_project.version <> v_before.version + 1
     OR v_project.has_unpublished_changes THEN
    RAISE EXCEPTION 'Ordinary publish failed to snapshot content and stored order';
  END IF;
  IF (SELECT count(*) FROM public.content_revisions WHERE entity_type = 'projects' AND entity_id = v_id::text
        AND version_number = v_project.version AND snapshot_json = v_project.published_data
        AND metadata_snapshot @> '{"is_home_selected":false,"home_sort_order":12}') <> 1
     OR (SELECT count(*) FROM public.admin_audit_logs WHERE entity_type = 'projects' AND entity_id = v_id::text
           AND action = 'publish' AND actor_user_id = auth.uid()) <> 2 THEN
    RAISE EXCEPTION 'Expected one new publication revision and a single audit per publish';
  END IF;

  PERFORM public.restore_revision_guarded(v_original_revision, v_project.version, v_project.updated_at);
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  IF v_project.draft_data IS DISTINCT FROM v_data OR v_project.home_sort_order <> 0 OR v_project.published_home_sort_order <> 12 THEN
    RAISE EXCEPTION 'Revision restore failed to restore draft-only content and order';
  END IF;
  PERFORM public.discard_draft_guarded('projects', v_id::text, v_project.version, v_project.updated_at);
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  IF v_project.draft_data IS DISTINCT FROM v_project.published_data OR v_project.home_sort_order <> 12
     OR v_project.has_unpublished_changes THEN RAISE EXCEPTION 'Discard failed to restore published order'; END IF;

  PERFORM public.restore_revision_guarded(v_original_revision, v_project.version, v_project.updated_at);
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  PERFORM public.unpublish_content_guarded('projects', v_id::text, v_project.version, v_project.updated_at);
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  IF v_project.status <> 'draft' THEN RAISE EXCEPTION 'Expected unpublished draft'; END IF;
  PERFORM public.publish_content_guarded('projects', v_id::text, v_project.version, v_project.updated_at, 'Republish after unpublish');
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  IF v_project.status <> 'published' OR v_project.published_data IS DISTINCT FROM v_data
     OR v_project.published_is_home_selected OR v_project.published_home_sort_order <> 0 THEN
    RAISE EXCEPTION 'Unexpected published state after unpublish';
  END IF;

  PERFORM public.save_draft_guarded('projects', v_id::text, v_project.draft_data,
    v_project.version, v_project.updated_at, NULL, NULL, '{"home_sort_order":21}');
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  PERFORM public.archive_content_guarded('projects', v_id::text, v_project.version, v_project.updated_at);
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  IF v_project.status <> 'archived' THEN RAISE EXCEPTION 'Expected archived project'; END IF;
  PERFORM public.save_draft_guarded('projects', v_id::text, v_project.draft_data,
    v_project.version, v_project.updated_at, NULL, true);
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  PERFORM public.publish_content_guarded('projects', v_id::text, v_project.version, v_project.updated_at, 'Republish after archive');
  SELECT * INTO STRICT v_project FROM public.projects WHERE id = v_id;
  IF v_project.status <> 'published' OR NOT v_project.published_is_visible OR v_project.published_is_home_selected
     OR v_project.published_home_sort_order <> 21 THEN RAISE EXCEPTION 'Unexpected published state after archive'; END IF;

  BEGIN
    PERFORM public.publish_content_guarded('projects', v_id::text, v_project.version, v_project.updated_at, 'Repeat publication');
    RAISE EXCEPTION 'Expected unchanged ordinary publication to be a no-op';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    IF SQLERRM NOT LIKE '%NO_OP_PUBLISH%' THEN RAISE; END IF;
  END;

  SELECT * INTO STRICT v_selected FROM public.projects WHERE slug = 'payment-platform';
  IF NOT v_selected.is_home_selected OR NOT v_selected.published_is_home_selected THEN
    RAISE EXCEPTION 'Expected selected homepage fixture';
  END IF;
  PERFORM public.save_draft_guarded('projects', v_selected.id::text, v_selected.draft_data,
    v_selected.version, v_selected.updated_at, NULL, NULL,
    jsonb_build_object('home_sort_order', v_selected.published_home_sort_order + 100));
  SELECT * INTO STRICT v_selected FROM public.projects WHERE id = v_selected.id;
  BEGIN
    PERFORM public.publish_content_guarded('projects', v_selected.id::text, v_selected.version, v_selected.updated_at, 'Selected reorder bypass');
    RAISE EXCEPTION 'Expected selected order change to require atomic publication';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    IF SQLERRM NOT LIKE '%publish_homepage_arrangement_guarded%' THEN RAISE; END IF;
  END;
END
$$;

ROLLBACK;
SELECT 'M011_UNSELECTED_HOMEPAGE_ORDER_PASS' AS verdict;
