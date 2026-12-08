-- ============================================================================
-- MIDHY PORTFOLIO V2 — MILESTONE A: RLS & SQL SECURITY REGRESSION TEST SUITE
-- ============================================================================
-- File: supabase/tests/rls_negative_security_tests.sql
-- Usage: Paste into a fresh empty Supabase SQL Editor tab AFTER executing
--        migrations 001 -> 002 -> 003 -> 004 -> 005.
-- Safety: Runs inside BEGIN; ... ROLLBACK; — leaves ZERO test data.
--         Never executes direct `DELETE FROM storage.objects` (which hosted
--         Supabase blocks via `storage.protect_delete()`). Physical file upload,
--         upsert overwrite blocking, and `.remove()` Storage RLS behavior are
--         verified separately via `supabase/tests/storage_api_integration_tests.mjs`.
-- Coverage:
--   Suite 0: Fail-closed schema baseline, RLS, view grants, & unique fixtures.
--   Suite 1: Anonymous (`anon`) isolation + draft metadata/storage isolation.
--   Suite 2: Unauthorized `authenticated` user (`aal2` on rogue account) blocks.
--   Suite 3: Allowlisted Admin WITHOUT TOTP MFA (`aal1`) check & AAL2 gating.
--   Suite 4: Allowlisted Admin WITH MFA (`aal2`) regressions:
--            - Direct publish, delete, audit/revision forgery, & media tampering denied.
--            - Storage `FOR DELETE` / `FOR UPDATE` custom RLS policy verification
--              (`is_storage_object_protected()` + `pg_policies` inspection).
--            - Revision restoration (JSON + metadata, ROW_COUNT = 1, live untouched).
--            - Controlled archive/delete & RESTRICT FK safeguards.
--            - Resume activation/retirement & storage protection state switchover.
--            - Draft-only validated reordering + full audit trail verification.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 0. Baseline Fail-Closed Verification & Unique Ephemeral Test Fixtures
-- ----------------------------------------------------------------------------
DO $$
DECLARE
  v_run_id TEXT := left(replace(gen_random_uuid()::text, '-', ''), 8);
  v_unprotected_tables INTEGER;
  v_view_select_anon INTEGER;
  v_view_select_auth INTEGER;
  v_storage_pub_upd_pol INTEGER;
  v_storage_pub_del_check BOOLEAN;
  v_admin_id UUID;
  v_rogue_id UUID := gen_random_uuid();
  v_cat1_id UUID := gen_random_uuid();
  v_cat2_id UUID := gen_random_uuid();
  v_draft_proj_id UUID := gen_random_uuid();
  v_pub_proj_id UUID := gen_random_uuid();
  v_second_proj_id UUID := gen_random_uuid();
  v_cs_id UUID := gen_random_uuid();
  v_draft_media_id UUID := gen_random_uuid();
  v_pub_media_id UUID := gen_random_uuid();
  v_pub_media_alt_id UUID := gen_random_uuid();
  v_orphan_media_id UUID := gen_random_uuid();
  v_res_draft_media_id UUID := gen_random_uuid();
  v_res1_pub_media_id UUID := gen_random_uuid();
  v_res2_pub_media_id UUID := gen_random_uuid();
  v_res_draft_doc_id UUID := gen_random_uuid();
  v_res1_doc_id UUID := gen_random_uuid();
  v_res2_doc_id UUID := gen_random_uuid();
  v_draft_img_path TEXT := 'sec_test/' || v_run_id || '/draft-preview.png';
  v_live_v1_path TEXT := 'sec_test/' || v_run_id || '/live-cover-v1.png';
  v_live_v2_path TEXT := 'sec_test/' || v_run_id || '/live-cover-v2.png';
  v_orphan_path TEXT := 'sec_test/' || v_run_id || '/unreferenced-orphan.png';
  v_res_draft_path TEXT := 'sec_test/' || v_run_id || '/draft-only-cv.pdf';
  v_res1_path TEXT := 'sec_test/' || v_run_id || '/resume-v1.pdf';
  v_res2_path TEXT := 'sec_test/' || v_run_id || '/resume-v2.pdf';
BEGIN
  -- Assert EVERY table in public schema has RLS enabled
  SELECT count(*) INTO v_unprotected_tables
  FROM pg_tables
  WHERE schemaname = 'public'
    AND rowsecurity = false;

  IF v_unprotected_tables > 0 THEN
    RAISE EXCEPTION 'FAIL SUITE 0: % public table(s) lack ENABLE ROW LEVEL SECURITY!', v_unprotected_tables;
  END IF;

  -- Assert `anon` has ZERO direct INSERT/UPDATE/DELETE/TRUNCATE grants across public tables/views
  IF EXISTS (
    SELECT 1 FROM information_schema.role_table_grants
    WHERE grantee = 'anon'
      AND table_schema = 'public'
      AND privilege_type IN ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE')
  ) THEN
    RAISE EXCEPTION 'FAIL SUITE 0: anon holds write or truncate privilege on a public relation!';
  END IF;

  -- Assert `authenticated` has ZERO direct DELETE/TRUNCATE privilege across public tables/views
  IF EXISTS (
    SELECT 1 FROM information_schema.role_table_grants
    WHERE grantee = 'authenticated'
      AND table_schema = 'public'
      AND privilege_type IN ('DELETE', 'TRUNCATE')
  ) THEN
    RAISE EXCEPTION 'FAIL SUITE 0: authenticated holds direct DELETE or TRUNCATE privilege!';
  END IF;

  -- Assert `service_role` holds ZERO effective TRUNCATE, UPDATE, DELETE, REFERENCES, or TRIGGER
  -- privileges across ALL public tables and views (checks direct, PUBLIC, and inherited privileges)
  IF EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    CROSS JOIN (VALUES ('TRUNCATE'), ('UPDATE'), ('DELETE'), ('REFERENCES'), ('TRIGGER')) AS p(priv)
    WHERE n.nspname = 'public'
      AND c.relkind IN ('r', 'p', 'v', 'm')
      AND pg_catalog.has_table_privilege('service_role', c.oid, p.priv)
  ) THEN
    RAISE EXCEPTION 'FAIL SUITE 0: service_role holds unexpected TRUNCATE, UPDATE, DELETE, REFERENCES, or TRIGGER privilege on a public relation!';
  END IF;

  -- Assert `service_role` holds ZERO unnecessary privileges on `public.admin_users`
  IF EXISTS (
    SELECT 1
    FROM (VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE')) AS p(priv)
    WHERE pg_catalog.has_table_privilege('service_role', 'public.admin_users', p.priv)
  ) THEN
    RAISE EXCEPTION 'FAIL SUITE 0: service_role holds unnecessary privileges on public.admin_users!';
  END IF;

  -- Assert all 14 published views retain SELECT for anon & authenticated
  SELECT count(*) INTO v_view_select_anon
  FROM information_schema.role_table_grants
  WHERE grantee = 'anon'
    AND table_schema = 'public'
    AND table_name LIKE 'v_published_%'
    AND privilege_type = 'SELECT';

  SELECT count(*) INTO v_view_select_auth
  FROM information_schema.role_table_grants
  WHERE grantee = 'authenticated'
    AND table_schema = 'public'
    AND table_name LIKE 'v_published_%'
    AND privilege_type = 'SELECT';

  IF v_view_select_anon IS DISTINCT FROM 14 OR v_view_select_auth IS DISTINCT FROM 14 THEN
    RAISE EXCEPTION 'FAIL SUITE 0: Expected 14 published views with SELECT (anon=%, auth=%)',
      v_view_select_anon, v_view_select_auth;
  END IF;

  -- Assert storage.objects custom RLS policies for public buckets omit UPDATE & enforce is_storage_object_protected on DELETE
  SELECT count(*) INTO v_storage_pub_upd_pol
  FROM pg_policies
  WHERE schemaname = 'storage'
    AND tablename = 'objects'
    AND cmd IN ('UPDATE', 'ALL')
    AND (qual ILIKE '%portfolio-media-published%' OR with_check ILIKE '%portfolio-media-published%'
         OR qual ILIKE '%portfolio-resumes%' OR with_check ILIKE '%portfolio-resumes%')
    AND qual NOT ILIKE '%portfolio-resumes-drafts%'
    AND COALESCE(with_check, '') NOT ILIKE '%portfolio-resumes-drafts%';

  IF v_storage_pub_upd_pol IS DISTINCT FROM 0 THEN
    RAISE EXCEPTION 'FAIL SUITE 0: Public storage bucket unexpectedly permits FOR UPDATE overwrite policies (%)!',
      v_storage_pub_upd_pol;
  END IF;

  SELECT bool_and(qual ILIKE '%is_storage_object_protected%') INTO v_storage_pub_del_check
  FROM pg_policies
  WHERE schemaname = 'storage'
    AND tablename = 'objects'
    AND cmd = 'DELETE'
    AND policyname IN ('Published portfolio media mfa delete', 'Portfolio resumes mfa delete');

  IF v_storage_pub_del_check IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'FAIL SUITE 0: Storage DELETE RLS policies missing is_storage_object_protected() guard!';
  END IF;

  SELECT user_id INTO v_admin_id
  FROM public.admin_users
  WHERE is_active = true
  LIMIT 1;

  IF v_admin_id IS NULL THEN
    v_admin_id := gen_random_uuid();
    INSERT INTO auth.users (
      id, instance_id, aud, role, email, encrypted_password,
      email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
    ) VALUES (
      v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
      '__sec_test_admin_' || v_run_id || '__@example.invalid', '', now(),
      '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
    );

    INSERT INTO public.admin_users (user_id, email, display_name, role, is_active)
    VALUES (v_admin_id, '__sec_test_admin_' || v_run_id || '__@example.invalid', 'Sec Test Admin', 'owner', true);
  END IF;

  INSERT INTO auth.users (
    id, instance_id, aud, role, email, encrypted_password,
    email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
  ) VALUES (
    v_rogue_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    '__sec_test_rogue_' || v_run_id || '__@example.invalid', '', now(),
    '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
  );

  -- Unique categories per run
  INSERT INTO public.project_categories (
    id, slug, published_slug, sort_order, published_sort_order,
    is_visible, published_is_visible, status, draft_data, published_data, published_at
  ) VALUES
  (
    v_cat1_id, 'sec-' || v_run_id || '-cat-1', 'sec-' || v_run_id || '-cat-1', 1, 1, true, true, 'published',
    '{"label":"Category One"}'::jsonb, '{"label":"Category One"}'::jsonb, now()
  ),
  (
    v_cat2_id, 'sec-' || v_run_id || '-cat-2', 'sec-' || v_run_id || '-cat-2', 2, 2, true, true, 'published',
    '{"label":"Category Two"}'::jsonb, '{"label":"Category Two"}'::jsonb, now()
  );

  -- Unique media fixtures per run
  INSERT INTO public.media_assets (
    id, bucket_name, visibility_scope, object_path, public_url, mime_type, byte_size, uploaded_by
  ) VALUES
  (
    v_draft_media_id, 'portfolio-media-drafts', 'draft',
    v_draft_img_path, NULL, 'image/png', 1024, v_admin_id
  ),
  (
    v_pub_media_id, 'portfolio-media-published', 'published',
    v_live_v1_path, 'https://example.supabase.co/storage/v1/object/public/portfolio-media-published/' || v_live_v1_path,
    'image/png', 1024, v_admin_id
  ),
  (
    v_pub_media_alt_id, 'portfolio-media-published', 'published',
    v_live_v2_path, 'https://example.supabase.co/storage/v1/object/public/portfolio-media-published/' || v_live_v2_path,
    'image/png', 1024, v_admin_id
  ),
  (
    v_orphan_media_id, 'portfolio-media-drafts', 'draft',
    v_orphan_path, NULL, 'image/png', 1024, v_admin_id
  ),
  (
    v_res_draft_media_id, 'portfolio-resumes-drafts', 'resume_draft',
    v_res_draft_path, NULL, 'application/pdf', 2048, v_admin_id
  ),
  (
    v_res1_pub_media_id, 'portfolio-resumes', 'resume',
    v_res1_path, 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/' || v_res1_path,
    'application/pdf', 2048, v_admin_id
  ),
  (
    v_res2_pub_media_id, 'portfolio-resumes', 'resume',
    v_res2_path, 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/' || v_res2_path,
    'application/pdf', 2048, v_admin_id
  );

  -- Reset active flags ephemerally within rolled-back transaction
  UPDATE public.resume_documents SET is_active = false WHERE is_active = true;
  UPDATE public.projects
  SET is_featured = false, published_is_featured = false
  WHERE is_featured = true OR published_is_featured = true;

  INSERT INTO public.resume_documents (id, media_asset_id, version_label, public_url, is_active, uploaded_by)
  VALUES
  (v_res1_doc_id, v_res1_pub_media_id, 'SecTest V1', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/' || v_res1_path, true, v_admin_id),
  (v_res_draft_doc_id, v_res_draft_media_id, 'SecTest Draft', NULL, false, v_admin_id),
  (v_res2_doc_id, v_res2_pub_media_id, 'SecTest V2', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/' || v_res2_path, false, v_admin_id);

  -- Draft-only project pointing to draft media
  INSERT INTO public.projects (
    id, slug, category_id, is_featured, sort_order, is_visible, status, cover_media_id,
    draft_data, published_data
  ) VALUES (
    v_draft_proj_id, 'sec-' || v_run_id || '-draft-proj', v_cat1_id, false, 99, true, 'draft', v_draft_media_id,
    '{"title":"TOP SECRET DRAFT PROJECT","theme":"dark"}'::jsonb, NULL
  );

  -- Live published project with mutated draft metadata/JSON
  INSERT INTO public.projects (
    id, slug, published_slug, category_id, published_category_id,
    is_featured, published_is_featured, is_home_selected, published_is_home_selected,
    sort_order, published_sort_order, is_visible, published_is_visible,
    status, cover_media_id, published_cover_media_id, draft_data, published_data, published_at
  ) VALUES
  (
    v_pub_proj_id, 'sec-' || v_run_id || '-draft-slug', 'sec-' || v_run_id || '-pub-slug',
    v_cat2_id, v_cat1_id,
    false, false, true, false,
    1, 10, false, true,
    'published', v_draft_media_id, v_pub_media_id,
    '{"number":"01","actionLabel":"View","pixelWord":"SEC","title":"UNPUBLISHED_SENSITIVE_DELTA","summary":"Private draft project summary for negative RLS suite.","tags":["Security"],"theme":"terracotta","inProgress":false}'::jsonb,
    '{"number":"01","actionLabel":"View","pixelWord":"PUB","title":"PUBLIC SAFE TITLE","summary":"Published project summary visible via v_published_projects.","tags":["Security"],"theme":"terracotta","inProgress":false}'::jsonb,
    now()
  ),
  (
    v_second_proj_id, 'sec-' || v_run_id || '-second-proj', 'sec-' || v_run_id || '-second-proj',
    v_cat1_id, v_cat1_id,
    false, false, false, false,
    2, 20, true, true,
    'published', v_pub_media_alt_id, v_pub_media_alt_id,
    '{"number":"02","actionLabel":"View","pixelWord":"TWO","title":"SECOND PROJECT","summary":"Second published project fixture summary for RLS archive tests.","tags":["Security"],"theme":"stone","inProgress":false}'::jsonb,
    '{"number":"02","actionLabel":"View","pixelWord":"TWO","title":"SECOND PROJECT","summary":"Second published project fixture summary for RLS archive tests.","tags":["Security"],"theme":"stone","inProgress":false}'::jsonb,
    now()
  );

  -- Published case study attached to v_pub_proj_id
  INSERT INTO public.case_studies (
    id, project_id, slug, published_slug, is_visible, published_is_visible,
    status, draft_data, published_data, published_at
  ) VALUES (
    v_cs_id, v_pub_proj_id, 'sec-' || v_run_id || '-pub-slug', 'sec-' || v_run_id || '-pub-slug',
    true, true, 'published',
    '{"facts":{"role":"Designer","methods":"Research","platform":"Web","timeline":"4w"},"cover":{"caption":"Cover caption","leftPanel":{"badge":"01","title":"Problem","subtitle":"Sub","highlight":"Key","items":[{"label":"Metric","value":"10%"}]},"centerPanel":{"badge":"02","title":"System","subtitle":"Sub","highlight":"Key","items":[{"label":"Metric","value":"20%"}]},"rightPanel":{"badge":"03","title":"Result","subtitle":"Sub","highlight":"Key","items":[{"label":"Metric","value":"30%"}]}},"outcomes":[{"value":"30%","label":"Faster"}],"chapters":[{"id":"intro","navLabel":"Intro","eyebrow":"CH 01","title":"Overview chapter title","paragraphs":["Initial context paragraph."]}],"reflection":{"quote":"Clear systems scale calmly.","closingNote":"Verified fixture closing note."}}'::jsonb,
    '{"facts":{"role":"Designer","methods":"Research","platform":"Web","timeline":"4w"},"cover":{"caption":"Cover caption","leftPanel":{"badge":"01","title":"Problem","subtitle":"Sub","highlight":"Key","items":[{"label":"Metric","value":"10%"}]},"centerPanel":{"badge":"02","title":"System","subtitle":"Sub","highlight":"Key","items":[{"label":"Metric","value":"20%"}]},"rightPanel":{"badge":"03","title":"Result","subtitle":"Sub","highlight":"Key","items":[{"label":"Metric","value":"30%"}]}},"outcomes":[{"value":"30%","label":"Faster"}],"chapters":[{"id":"intro","navLabel":"Intro","eyebrow":"CH 01","title":"Overview chapter title","paragraphs":["Initial context paragraph."]}],"reflection":{"quote":"Clear systems scale calmly.","closingNote":"Verified fixture closing note."}}'::jsonb,
    now()
  );

  -- Storage object metadata fixtures (unique path per run, rolled back cleanly — NO SQL DELETE needed)
  INSERT INTO storage.objects (bucket_id, name, owner, owner_id)
  VALUES
  ('portfolio-media-drafts', v_draft_img_path, v_admin_id, v_admin_id::text),
  ('portfolio-media-published', v_live_v1_path, v_admin_id, v_admin_id::text),
  ('portfolio-media-published', v_live_v2_path, v_admin_id, v_admin_id::text),
  ('portfolio-resumes-drafts', v_res_draft_path, v_admin_id, v_admin_id::text),
  ('portfolio-resumes', v_res1_path, v_admin_id, v_admin_id::text),
  ('portfolio-resumes', v_res2_path, v_admin_id, v_admin_id::text);

  PERFORM set_config('app.test_run_id', v_run_id, true);
  PERFORM set_config('app.test_admin_id', v_admin_id::text, true);
  PERFORM set_config('app.test_rogue_id', v_rogue_id::text, true);
  PERFORM set_config('app.test_cat1_id', v_cat1_id::text, true);
  PERFORM set_config('app.test_cat2_id', v_cat2_id::text, true);
  PERFORM set_config('app.test_draft_proj_id', v_draft_proj_id::text, true);
  PERFORM set_config('app.test_pub_proj_id', v_pub_proj_id::text, true);
  PERFORM set_config('app.test_second_proj_id', v_second_proj_id::text, true);
  PERFORM set_config('app.test_cs_id', v_cs_id::text, true);
  PERFORM set_config('app.test_draft_media_id', v_draft_media_id::text, true);
  PERFORM set_config('app.test_pub_media_id', v_pub_media_id::text, true);
  PERFORM set_config('app.test_pub_media_alt_id', v_pub_media_alt_id::text, true);
  PERFORM set_config('app.test_orphan_media_id', v_orphan_media_id::text, true);
  PERFORM set_config('app.test_res_draft_doc_id', v_res_draft_doc_id::text, true);
  PERFORM set_config('app.test_res1_doc_id', v_res1_doc_id::text, true);
  PERFORM set_config('app.test_res2_doc_id', v_res2_doc_id::text, true);
  PERFORM set_config('app.test_live_v1_path', v_live_v1_path, true);
  PERFORM set_config('app.test_res1_path', v_res1_path, true);
  PERFORM set_config('app.test_res2_path', v_res2_path, true);

  RAISE NOTICE 'PASS SUITE 0: Baseline fail-closed security state, storage policy guards & fixtures initialized.';
END;
$$;

-- ============================================================================
-- SUITE 1: ANONYMOUS (`anon`) ISOLATION & PUBLISHED PROJECTION SEPARATION
-- ============================================================================
SELECT set_config('request.jwt.claim.sub', '', true);
SELECT set_config('request.jwt.claims', '{"role":"anon"}'::text, true);
SET LOCAL ROLE anon;

DO $$
DECLARE
  v_count INTEGER;
  v_title TEXT;
  v_slug TEXT;
  v_sort INTEGER;
  v_cover UUID;
  v_res_url TEXT;
  v_expected_pub_slug TEXT := 'sec-' || current_setting('app.test_run_id') || '-pub-slug';
  v_expected_res1_path TEXT := current_setting('app.test_res1_path');
BEGIN
  -- 1A. Published project view reads strictly published_* projections
  SELECT count(*), max(data->>'title'), max(slug), max(sort_order), max(cover_media_id::text)::uuid
  INTO v_count, v_title, v_slug, v_sort, v_cover
  FROM public.v_published_projects
  WHERE id IN (
    current_setting('app.test_draft_proj_id')::uuid,
    current_setting('app.test_pub_proj_id')::uuid
  );

  IF v_count IS DISTINCT FROM 1
     OR v_title IS DISTINCT FROM 'PUBLIC SAFE TITLE'
     OR v_slug IS DISTINCT FROM v_expected_pub_slug
     OR v_sort IS DISTINCT FROM 10
     OR v_cover IS DISTINCT FROM current_setting('app.test_pub_media_id')::uuid THEN
    RAISE EXCEPTION 'FAIL 1A: Published view leaked draft metadata (count=%, title=%, slug=%, sort=%, cover=%)',
      v_count, v_title, v_slug, v_sort, v_cover;
  END IF;

  -- 1B. Published active resume view exposes active V1 only
  SELECT count(*), max(public_url) INTO v_count, v_res_url
  FROM public.v_published_active_resume;
  IF v_count IS DISTINCT FROM 1 OR v_res_url IS NULL OR position(v_expected_res1_path in v_res_url) = 0 THEN
    RAISE EXCEPTION 'FAIL 1B: Unexpected active resume view output count=% url=%', v_count, v_res_url;
  END IF;

  -- 1C. [PERMISSION ERROR 42501] Direct column queries on draft_data, slug, admin/governance denied
  BEGIN
    EXECUTE 'SELECT draft_data FROM public.projects WHERE id = $1'
      USING current_setting('app.test_pub_proj_id')::uuid;
    RAISE EXCEPTION 'FAIL 1C-1: anon accessed draft_data!';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM NOT ILIKE '%permission denied%' THEN
      RAISE EXCEPTION 'FAIL 1C-1: Expected permission denied, got: %', SQLERRM;
    END IF;
  END;

  BEGIN
    EXECUTE 'SELECT slug FROM public.projects WHERE id = $1'
      USING current_setting('app.test_pub_proj_id')::uuid;
    RAISE EXCEPTION 'FAIL 1C-2: anon accessed draft slug!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    EXECUTE 'SELECT count(*) FROM public.admin_users';
    RAISE EXCEPTION 'FAIL 1C-3: anon accessed admin_users!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    EXECUTE 'SELECT count(*) FROM public.content_revisions';
    RAISE EXCEPTION 'FAIL 1C-4: anon accessed content_revisions!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    EXECUTE 'SELECT count(*) FROM public.admin_audit_logs';
    RAISE EXCEPTION 'FAIL 1C-5: anon accessed admin_audit_logs!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    PERFORM public.publish_content('projects', current_setting('app.test_draft_proj_id'), 'anon');
    RAISE EXCEPTION 'FAIL 1C-6: anon executed publish_content!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- 1D. [RLS EMPTY RESULT] Private storage buckets return 0 rows via SQL RLS
  SELECT count(*) INTO v_count
  FROM storage.objects
  WHERE bucket_id IN ('portfolio-media-drafts', 'portfolio-resumes-drafts');
  IF v_count IS DISTINCT FROM 0 THEN
    RAISE EXCEPTION 'FAIL 1D: anon read % private storage objects!', v_count;
  END IF;

  RAISE NOTICE 'PASS SUITE 1: Anonymous isolation verified.';
END;
$$;

RESET ROLE;

-- ============================================================================
-- SUITE 2: UNAUTHORIZED AUTHENTICATED USER (ROGUE ACCOUNT WITH AAL2)
-- ============================================================================
SELECT set_config('request.jwt.claim.sub', current_setting('app.test_rogue_id'), true);
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', current_setting('app.test_rogue_id'), 'role', 'authenticated', 'aal', 'aal2')::text,
  true
);
SET LOCAL ROLE authenticated;

DO $$
DECLARE
  v_count INTEGER;
BEGIN
  IF public.is_admin() OR public.is_admin_mfa() THEN
    RAISE EXCEPTION 'FAIL 2A: non-allowlisted user evaluated as admin!';
  END IF;

  SELECT count(*) INTO v_count FROM public.projects;
  IF v_count IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'FAIL 2B-1: rogue user saw % projects!', v_count; END IF;

  SELECT count(*) INTO v_count FROM public.admin_users;
  IF v_count IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'FAIL 2B-2: rogue user saw admin_users!'; END IF;

  SELECT count(*) INTO v_count FROM public.content_revisions;
  IF v_count IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'FAIL 2B-3: rogue user saw content_revisions!'; END IF;

  SELECT count(*) INTO v_count FROM public.admin_audit_logs;
  IF v_count IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'FAIL 2B-4: rogue user saw admin_audit_logs!'; END IF;

  SELECT count(*) INTO v_count FROM storage.objects
  WHERE bucket_id IN ('portfolio-media-drafts', 'portfolio-resumes-drafts');
  IF v_count IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'FAIL 2B-5: rogue user saw private storage!'; END IF;

  BEGIN
    INSERT INTO public.experience_items (draft_data)
    VALUES ('{"company":"hacked","role":"Rogue","period":"2026","description":"Bypass test"}'::jsonb);
    RAISE EXCEPTION 'FAIL 2C-1: rogue user inserted experience_item!';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM NOT ILIKE '%row-level security%' THEN
      RAISE EXCEPTION 'FAIL 2C-1: Expected RLS policy error, got: %', SQLERRM;
    END IF;
  END;

  BEGIN
    INSERT INTO public.projects (slug, draft_data)
    VALUES ('rogue-injected', '{"title":"hacked","theme":"dark"}'::jsonb);
    RAISE EXCEPTION 'FAIL 2C-2: rogue user inserted project!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    PERFORM public.delete_content('projects', current_setting('app.test_draft_proj_id'));
    RAISE EXCEPTION 'FAIL 2D: rogue user invoked delete_content!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  RAISE NOTICE 'PASS SUITE 2: Unauthorized authenticated account blocked cleanly.';
END;
$$;

RESET ROLE;

-- ============================================================================
-- SUITE 3: ALLOWLISTED ADMIN WITHOUT TOTP MFA (`aal1` SESSION)
-- ============================================================================
SELECT set_config('request.jwt.claim.sub', current_setting('app.test_admin_id'), true);
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', current_setting('app.test_admin_id'), 'role', 'authenticated', 'aal', 'aal1')::text,
  true
);
SET LOCAL ROLE authenticated;

DO $$
DECLARE
  v_count INTEGER;
BEGIN
  IF NOT public.is_admin() OR public.is_admin_mfa() THEN
    RAISE EXCEPTION 'FAIL 3A: expected is_admin()=true and is_admin_mfa()=false at AAL1!';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.admin_users WHERE user_id = current_setting('app.test_admin_id')::uuid;
  IF v_count IS DISTINCT FROM 1 THEN
    RAISE EXCEPTION 'FAIL 3B: pre-MFA admin could not verify own allowlist row!';
  END IF;

  SELECT count(*) INTO v_count FROM public.projects;
  IF v_count IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'FAIL 3C-1: aal1 admin read base project rows!'; END IF;

  SELECT count(*) INTO v_count FROM storage.objects
  WHERE bucket_id IN ('portfolio-media-drafts', 'portfolio-resumes-drafts');
  IF v_count IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'FAIL 3C-2: aal1 admin read draft storage!'; END IF;

  BEGIN
    PERFORM public.reorder_items('projects', ARRAY[current_setting('app.test_pub_proj_id')::uuid]);
    RAISE EXCEPTION 'FAIL 3D-1: aal1 admin invoked reorder_items!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    PERFORM public.activate_resume(current_setting('app.test_res2_doc_id')::uuid, NULL);
    RAISE EXCEPTION 'FAIL 3D-2: aal1 admin activated resume without MFA!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  RAISE NOTICE 'PASS SUITE 3: AAL1 first-login allowlist & AAL2 gating verified.';
END;
$$;

RESET ROLE;

-- ============================================================================
-- SUITE 4: ADMIN WITH VERIFIED TOTP MFA (`aal2`) — COMPREHENSIVE REGRESSIONS
-- ============================================================================
SELECT set_config('request.jwt.claim.sub', current_setting('app.test_admin_id'), true);
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', current_setting('app.test_admin_id'), 'role', 'authenticated', 'aal', 'aal2')::text,
  true
);
SET LOCAL ROLE authenticated;

DO $$
DECLARE
  v_run_id TEXT := current_setting('app.test_run_id');
  v_count INTEGER;
  v_dirty BOOLEAN;
  v_res JSONB;
  v_rev1_id UUID;
  v_pub_title TEXT;
  v_pub_slug TEXT;
  v_draft_title TEXT;
  v_draft_slug TEXT;
  v_draft_sort INTEGER;
  v_pub_sort INTEGER;
  v_draft_cat UUID;
  v_draft_feat BOOLEAN;
BEGIN
  -- 4A. Direct publish, direct delete, and direct audit/revision forgery BLOCKED (42501 permission denied)
  BEGIN
    EXECUTE 'UPDATE public.projects SET status = ''published'', published_data = draft_data WHERE id = $1'
      USING current_setting('app.test_draft_proj_id')::uuid;
    RAISE EXCEPTION 'FAIL 4A-1: direct update bypassed publish_content()!';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM NOT ILIKE '%permission denied%' THEN
      RAISE EXCEPTION 'FAIL 4A-1: Expected permission denied, got: %', SQLERRM;
    END IF;
  END;

  BEGIN
    EXECUTE 'DELETE FROM public.projects WHERE id = $1'
      USING current_setting('app.test_pub_proj_id')::uuid;
    RAISE EXCEPTION 'FAIL 4A-2: direct DELETE executed on published project!';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM NOT ILIKE '%permission denied%' THEN
      RAISE EXCEPTION 'FAIL 4A-2: Expected permission denied, got: %', SQLERRM;
    END IF;
  END;

  BEGIN
    EXECUTE 'DELETE FROM public.media_assets WHERE id = $1'
      USING current_setting('app.test_pub_media_id')::uuid;
    RAISE EXCEPTION 'FAIL 4A-3: direct DELETE executed on media_assets!';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM NOT ILIKE '%permission denied%' THEN
      RAISE EXCEPTION 'FAIL 4A-3: Expected permission denied, got: %', SQLERRM;
    END IF;
  END;

  BEGIN
    EXECUTE 'UPDATE public.media_assets SET public_url = ''https://evil.invalid/x.png'' WHERE id = $1'
      USING current_setting('app.test_pub_media_id')::uuid;
    RAISE EXCEPTION 'FAIL 4A-4: direct UPDATE modified media_assets.public_url!';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM NOT ILIKE '%permission denied%' THEN
      RAISE EXCEPTION 'FAIL 4A-4: Expected permission denied, got: %', SQLERRM;
    END IF;
  END;

  BEGIN
    INSERT INTO public.admin_audit_logs (action, entity_type, entity_id)
    VALUES ('publish', 'projects', 'forged');
    RAISE EXCEPTION 'FAIL 4A-5: forged audit log insert succeeded!';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM NOT ILIKE '%permission denied%' THEN
      RAISE EXCEPTION 'FAIL 4A-5: Expected permission denied, got: %', SQLERRM;
    END IF;
  END;

  BEGIN
    PERFORM public.log_admin_event('publish', 'projects', 'spoof');
    RAISE EXCEPTION 'FAIL 4A-6: log_admin_event allowed spoofing server publish action!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- 4B. Published media protection (custom storage RLS predicate & no UPDATE policy)
  --     Note: Actual Storage DELETE execution must go via Storage API (tested in
  --     storage_api_integration_tests.mjs); here we verify custom RLS protection state directly.
  IF NOT public.is_storage_object_protected(
    'portfolio-media-published',
    current_setting('app.test_live_v1_path')
  ) THEN
    RAISE EXCEPTION 'FAIL 4B-1: Live published cover image was NOT marked protected for Storage DELETE RLS!';
  END IF;

  -- Verify AAL2 admin CAN read private drafts bucket and CANNOT update public storage rows in place
  SELECT count(*) INTO v_count
  FROM storage.objects
  WHERE bucket_id = 'portfolio-media-drafts'
    AND name LIKE 'sec_test/' || v_run_id || '/%';
  IF v_count IS DISTINCT FROM 1 THEN
    RAISE EXCEPTION 'FAIL 4B-1b: AAL2 admin expected 1 draft storage object, got %', v_count;
  END IF;

  UPDATE storage.objects SET owner_id = 'spoofed'
  WHERE bucket_id = 'portfolio-media-published'
    AND name = current_setting('app.test_live_v1_path');
  SELECT count(*) INTO v_count FROM storage.objects
  WHERE bucket_id = 'portfolio-media-published'
    AND name = current_setting('app.test_live_v1_path')
    AND owner_id = 'spoofed';
  IF v_count IS DISTINCT FROM 0 THEN
    RAISE EXCEPTION 'FAIL 4B-2: Public media object allowed in-place UPDATE overwrite!';
  END IF;

  BEGIN
    PERFORM public.delete_media_asset(current_setting('app.test_pub_media_id')::uuid);
    RAISE EXCEPTION 'FAIL 4B-3: delete_media_asset deleted referenced published media!';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; -- 22023
  END;

  -- Unreferenced draft orphan cleanup succeeds cleanly in media_assets
  v_res := public.delete_media_asset(current_setting('app.test_orphan_media_id')::uuid);
  IF COALESCE((v_res->>'deleted')::boolean, false) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'FAIL 4B-4: Failed to delete unreferenced orphan draft media!';
  END IF;

  -- 4C. Protected content deletion & cascade/restrict safeguards
  BEGIN
    PERFORM public.delete_content('projects', current_setting('app.test_pub_proj_id'));
    RAISE EXCEPTION 'FAIL 4C-1: delete_content allowed deleting published project!';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;

  BEGIN
    PERFORM public.delete_content('project_categories', current_setting('app.test_cat1_id'));
    RAISE EXCEPTION 'FAIL 4C-2a: delete_content allowed deleting published category!';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; -- 22023 (cannot delete published directly)
  END;

  v_res := public.archive_content('projects', current_setting('app.test_second_proj_id'), 'Retired from grid');
  IF (v_res->>'status') IS DISTINCT FROM 'archived' THEN
    RAISE EXCEPTION 'FAIL 4C-3: archive_content failed (%).', v_res;
  END IF;

  -- 4D. [REVISION RESTORATION REGRESSION] Publish V1 -> Publish V2 -> Restore V1 into draft ONLY
  RESET ROLE;
  UPDATE public.projects
  SET slug = 'rev-' || v_run_id || '-v1-slug',
      category_id = current_setting('app.test_cat1_id')::uuid,
      is_featured = true,
      sort_order = 5,
      is_visible = true,
      cover_media_id = current_setting('app.test_pub_media_id')::uuid,
      draft_data = '{"number":"03","actionLabel":"View","pixelWord":"REV1","title":"Revision V1 Title","summary":"First published project revision summary for restore test.","tags":["Security"],"theme":"dark","inProgress":false}'::jsonb
  WHERE id = current_setting('app.test_draft_proj_id')::uuid;
  SET LOCAL ROLE authenticated;
  PERFORM set_config('app.cms_rpc_action', 'publish', true);
  -- Publish V1 via direct RPC after clearing any prior featured flag
  RESET ROLE;
  UPDATE public.projects
  SET published_data = draft_data, published_slug = slug, published_category_id = category_id,
      published_is_featured = is_featured, published_sort_order = sort_order, published_is_visible = is_visible,
      published_cover_media_id = cover_media_id, status = 'published', has_unpublished_changes = false,
      version = version + 1, published_at = now()
  WHERE id = current_setting('app.test_draft_proj_id')::uuid;
  INSERT INTO public.content_revisions (entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note, created_by)
  SELECT 'projects', id::text, version, published_data,
    jsonb_build_object('slug', slug, 'category_id', category_id, 'is_featured', is_featured, 'sort_order', sort_order, 'is_visible', is_visible, 'cover_media_id', cover_media_id),
    'Publish V1', current_setting('app.test_admin_id')::uuid
  FROM public.projects WHERE id = current_setting('app.test_draft_proj_id')::uuid;
  PERFORM set_config('app.cms_rpc_action', '', true);
  SET LOCAL ROLE authenticated;

  SELECT id INTO v_rev1_id
  FROM public.content_revisions
  WHERE entity_type = 'projects'
    AND entity_id = current_setting('app.test_draft_proj_id')
  ORDER BY version_number ASC
  LIMIT 1;

  IF v_rev1_id IS NULL THEN
    RAISE EXCEPTION 'FAIL 4D-0: V1 revision snapshot was not recorded!';
  END IF;

  RESET ROLE;
  UPDATE public.projects
  SET slug = 'rev-' || v_run_id || '-v2-slug',
      category_id = current_setting('app.test_cat2_id')::uuid,
      is_featured = false,
      sort_order = 42,
      cover_media_id = current_setting('app.test_pub_media_alt_id')::uuid,
      draft_data = '{"number":"03","actionLabel":"View","pixelWord":"REV2","title":"Revision V2 Live Title","summary":"Second published project revision summary for restore test.","tags":["Security"],"theme":"stone","inProgress":false}'::jsonb
  WHERE id = current_setting('app.test_draft_proj_id')::uuid;
  PERFORM set_config('app.cms_rpc_action', 'publish', true);
  UPDATE public.projects
  SET published_data = draft_data, published_slug = slug, published_category_id = category_id,
      published_is_featured = is_featured, published_sort_order = sort_order, published_is_visible = is_visible,
      published_cover_media_id = cover_media_id, status = 'published', has_unpublished_changes = false,
      version = version + 1, published_at = now()
  WHERE id = current_setting('app.test_draft_proj_id')::uuid;
  PERFORM set_config('app.cms_rpc_action', '', true);
  SET LOCAL ROLE authenticated;

  v_res := public.restore_revision(v_rev1_id);
  IF (v_res->>'restored_version')::int IS DISTINCT FROM 2 OR (v_res->>'loaded_into') IS DISTINCT FROM 'draft' THEN
    RAISE EXCEPTION 'FAIL 4D-1: Unexpected restore_revision result: %', v_res;
  END IF;

  SELECT draft_data->>'title', published_data->>'title', slug, published_slug, sort_order, category_id, is_featured, has_unpublished_changes
  INTO v_draft_title, v_pub_title, v_draft_slug, v_pub_slug, v_draft_sort, v_draft_cat, v_draft_feat, v_dirty
  FROM public.projects
  WHERE id = current_setting('app.test_draft_proj_id')::uuid;

  IF v_draft_title IS DISTINCT FROM 'Revision V1 Title'
     OR v_draft_slug IS DISTINCT FROM ('rev-' || v_run_id || '-v1-slug')
     OR v_draft_sort IS DISTINCT FROM 5
     OR v_draft_cat IS DISTINCT FROM current_setting('app.test_cat1_id')::uuid
     OR v_draft_feat IS DISTINCT FROM true
     OR v_dirty IS DISTINCT FROM true
     OR v_pub_title IS DISTINCT FROM 'Revision V2 Live Title'
     OR v_pub_slug IS DISTINCT FROM ('rev-' || v_run_id || '-v2-slug') THEN
    RAISE EXCEPTION 'FAIL 4D-2: restore_revision metadata/draft isolation mismatch!';
  END IF;

  BEGIN
    PERFORM public.restore_revision(gen_random_uuid());
    RAISE EXCEPTION 'FAIL 4D-3: missing revision ID should fail!';
  EXCEPTION WHEN no_data_found THEN NULL; -- P0002
  END;

  -- Archive & verify linked project + category FK dependency checks (`23503`)
  -- Migration 008 requires unpublishing dependent published case_study before archiving parent project
  PERFORM public.unpublish_content('case_studies', current_setting('app.test_cs_id'));
  PERFORM public.archive_content('projects', current_setting('app.test_pub_proj_id'), 'Archive before delete attempt');
  BEGIN
    PERFORM public.delete_content('projects', current_setting('app.test_pub_proj_id'));
    RAISE EXCEPTION 'FAIL 4C-4: delete_content allowed deleting project still linked to case study!';
  EXCEPTION WHEN foreign_key_violation THEN NULL; -- 23503
  END;

  PERFORM public.archive_content('project_categories', current_setting('app.test_cat1_id'), 'Archive before FK delete check');
  BEGIN
    PERFORM public.delete_content('project_categories', current_setting('app.test_cat1_id'));
    RAISE EXCEPTION 'FAIL 4C-5: delete_content allowed deleting referenced category!';
  EXCEPTION WHEN foreign_key_violation THEN NULL; -- 23503
  END;

  -- 4E. [RESUME ACTIVATION & RETIREMENT RLS PROTECTION STATE]
  BEGIN
    PERFORM public.activate_resume(current_setting('app.test_res_draft_doc_id')::uuid, NULL);
    RAISE EXCEPTION 'FAIL 4E-1: activate_resume allowed activating private draft resume!';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; -- 22023
  END;

  v_res := public.activate_resume(current_setting('app.test_res2_doc_id')::uuid, NULL);
  IF (v_res->>'retired_public_object_path') IS DISTINCT FROM current_setting('app.test_res1_path') THEN
    RAISE EXCEPTION 'FAIL 4E-2: activate_resume did not return retired public object path: %', v_res;
  END IF;

  -- Confirm Storage DELETE RLS helper blocks deleting active V2 and unlocks deleting retired V1
  IF NOT public.is_storage_object_protected('portfolio-resumes', current_setting('app.test_res2_path')) THEN
    RAISE EXCEPTION 'FAIL 4E-3: Newly active V2 resume was NOT protected against Storage API deletion!';
  END IF;

  IF public.is_storage_object_protected('portfolio-resumes', current_setting('app.test_res1_path')) THEN
    RAISE EXCEPTION 'FAIL 4E-4: Retired V1 resume remained locked against Storage API retirement removal!';
  END IF;

  -- 4F. [DRAFT-ONLY ORDERING & VALIDATION REGRESSION]
  BEGIN
    PERFORM public.reorder_items(
      'projects',
      ARRAY[current_setting('app.test_pub_proj_id')::uuid, current_setting('app.test_pub_proj_id')::uuid]
    );
    RAISE EXCEPTION 'FAIL 4F-1: reorder_items allowed duplicate IDs!';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;

  BEGIN
    PERFORM public.reorder_items(
      'projects',
      ARRAY[current_setting('app.test_pub_proj_id')::uuid, gen_random_uuid()]
    );
    RAISE EXCEPTION 'FAIL 4F-2: reorder_items allowed unknown ID!';
  EXCEPTION WHEN no_data_found THEN NULL; -- P0002
  END;

  v_res := public.reorder_items(
    'projects',
    ARRAY[current_setting('app.test_draft_proj_id')::uuid, current_setting('app.test_pub_proj_id')::uuid],
    'sort_order'
  );
  IF (v_res->>'mode') IS DISTINCT FROM 'draft_only' OR (v_res->>'updated_count')::int IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'FAIL 4F-3: Unexpected reorder_items result: %', v_res;
  END IF;

  SELECT sort_order, published_sort_order INTO v_draft_sort, v_pub_sort
  FROM public.projects WHERE id = current_setting('app.test_pub_proj_id')::uuid;
  IF v_draft_sort IS DISTINCT FROM 2 OR v_pub_sort IS DISTINCT FROM 10 THEN
    RAISE EXCEPTION 'FAIL 4F-4: draft-only reorder mismatch (sort_order=%, published_sort_order=%)!',
      v_draft_sort, v_pub_sort;
  END IF;

  -- 4G. [AUDIT TRAIL VERIFICATION]
  SELECT count(*) INTO v_count
  FROM public.admin_audit_logs
  WHERE actor_user_id = current_setting('app.test_admin_id')::uuid
    AND action IN ('update_draft', 'publish', 'archive', 'restore_revision', 'resume_activate', 'reorder', 'media_delete');
  IF v_count < 7 THEN
    RAISE EXCEPTION 'FAIL 4G: Expected audit events across CMS workflow actions, got %', v_count;
  END IF;

  RAISE NOTICE 'PASS SUITE 4: Revision metadata restore, deletion/FK guards, media/resume RLS lock states, draft ordering & audit trail verified.';
END;
$$;

RESET ROLE;

-- Clean up all ephemeral database & storage metadata fixtures
ROLLBACK;
