-- ============================================================================
-- Stage 6 / Phase D.3.2 — Read-Only Post-Migration Verification for Migration 009
-- Target: Supabase PostgreSQL qyamdhztbktqdmzxbpfg (execute manually AFTER 009)
-- Safety: Strictly SELECT-only; 0 writes; zero sensitive raw data exposed.
--         Fingerprints match Query 050 bit-for-bit when zero data/history
--         changed; operator must explicitly compare 050 vs 051 outputs.
-- ============================================================================

WITH view_counts AS (
  SELECT
    (SELECT count(*) FROM public.v_published_site_settings) AS c_site_settings,
    (SELECT count(*) FROM public.v_published_social_links) AS c_social_links,
    (SELECT count(*) FROM public.v_published_seo_metadata) AS c_seo_metadata,
    (SELECT count(*) FROM public.v_published_personal_sections) AS c_personal_sections,
    (SELECT count(*) FROM public.v_published_impact_metrics) AS c_impact_metrics,
    (SELECT count(*) FROM public.v_published_experience_items) AS c_experience_items,
    (SELECT count(*) FROM public.v_published_capability_groups) AS c_capability_groups,
    (SELECT count(*) FROM public.v_published_tool_categories) AS c_tool_categories,
    (SELECT count(*) FROM public.v_published_credential_items) AS c_credential_items,
    (SELECT count(*) FROM public.v_published_project_categories) AS c_project_categories,
    (SELECT count(*) FROM public.v_published_projects) AS c_projects,
    (SELECT count(*) FROM public.v_published_case_studies) AS c_case_studies,
    (SELECT count(*) FROM public.v_published_archive_pins) AS c_archive_pins,
    (SELECT count(*) FROM public.v_published_active_resume) AS c_active_resume
),
content_hashes AS (
  SELECT string_agg(tbl || ':' || row_hash, '|' ORDER BY tbl) AS all_rows_digest_input
  FROM (
    SELECT '01_site_settings' AS tbl, COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id), '') AS row_hash
    FROM public.site_settings
    UNION ALL
    SELECT '02_social_links', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      sort_order::text || '|' || published_sort_order::text || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.social_links
    UNION ALL
    SELECT '03_seo_metadata', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      route_key || '|' || COALESCE(published_route_key, '') || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.seo_metadata
    UNION ALL
    SELECT '04_personal_sections', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      section_key || '|' || COALESCE(published_section_key, '') || '|' ||
      sort_order::text || '|' || published_sort_order::text || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.personal_sections
    UNION ALL
    SELECT '05_impact_metrics', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      sort_order::text || '|' || published_sort_order::text || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.impact_metrics
    UNION ALL
    SELECT '06_experience_items', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      sort_order::text || '|' || published_sort_order::text || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.experience_items
    UNION ALL
    SELECT '07_capability_groups', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      sort_order::text || '|' || published_sort_order::text || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.capability_groups
    UNION ALL
    SELECT '08_tool_categories', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      sort_order::text || '|' || published_sort_order::text || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.tool_categories
    UNION ALL
    SELECT '09_credential_items', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      kind || '|' || COALESCE(published_kind, '') || '|' ||
      sort_order::text || '|' || published_sort_order::text || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.credential_items
    UNION ALL
    SELECT '10_project_categories', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      slug || '|' || COALESCE(published_slug, '') || '|' ||
      sort_order::text || '|' || published_sort_order::text || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.project_categories
    UNION ALL
    SELECT '11_projects', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      slug || '|' || COALESCE(published_slug, '') || '|' ||
      COALESCE(category_id::text, '') || '|' || COALESCE(published_category_id::text, '') || '|' ||
      is_featured::text || '|' || published_is_featured::text || '|' ||
      is_home_selected::text || '|' || published_is_home_selected::text || '|' ||
      home_sort_order::text || '|' || published_home_sort_order::text || '|' ||
      sort_order::text || '|' || published_sort_order::text || '|' ||
      COALESCE(cover_media_id::text, '') || '|' || COALESCE(published_cover_media_id::text, '') || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.projects
    UNION ALL
    SELECT '12_case_studies', COALESCE(string_agg(encode(digest(
      id::text || '|' || project_id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      slug || '|' || COALESCE(published_slug, '') || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.case_studies
    UNION ALL
    SELECT '13_archive_pins', COALESCE(string_agg(encode(digest(
      id::text || '|' || status || '|' || version::text || '|' || has_unpublished_changes::text || '|' ||
      COALESCE(project_id::text, '') || '|' || COALESCE(published_project_id::text, '') || '|' ||
      COALESCE(category_id::text, '') || '|' || COALESCE(published_category_id::text, '') || '|' ||
      COALESCE(media_asset_id::text, '') || '|' || COALESCE(published_media_asset_id::text, '') || '|' ||
      sort_order::text || '|' || published_sort_order::text || '|' ||
      is_visible::text || '|' || COALESCE(published_is_visible::text, '') || '|' ||
      COALESCE(updated_at::text, '') || '|' || COALESCE(published_at::text, '') || '|' ||
      draft_data::text || '|' || COALESCE(published_data::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.archive_pins
    UNION ALL
    SELECT '14_resume_documents', COALESCE(string_agg(encode(digest(
      id::text || '|' || media_asset_id::text || '|' || version_label || '|' || COALESCE(public_url, '') || '|' ||
      is_active::text || '|' || COALESCE(created_at::text, ''), 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.resume_documents
    UNION ALL
    SELECT '15_media_assets', COALESCE(string_agg(encode(digest(
      id::text || '|' || bucket_name || '|' || visibility_scope || '|' || object_path || '|' ||
      public_url || '|' || mime_type || '|' || byte_size::text, 'sha256'), 'hex'), ',' ORDER BY id::text), '')
    FROM public.media_assets
  ) s
),
fingerprints AS (
  SELECT
    encode(digest(COALESCE((SELECT all_rows_digest_input FROM content_hashes), ''), 'sha256'), 'hex') AS fp_content_rows,
    encode(digest(COALESCE((
      SELECT string_agg(
        id::text || '|' || entity_type || '|' || entity_id || '|' || version_number::text || '|' ||
        snapshot_json::text || '|' || COALESCE(metadata_snapshot::text, '') || '|' ||
        COALESCE(change_note, '') || '|' || created_at::text,
        '||' ORDER BY created_at, id::text
      )
      FROM public.content_revisions
    ), ''), 'sha256'), 'hex') AS fp_content_revisions,
    encode(digest(COALESCE((
      SELECT string_agg(
        id::text || '|' || action || '|' || entity_type || '|' || COALESCE(entity_id, '') || '|' ||
        COALESCE(metadata::text, '') || '|' || created_at::text,
        '||' ORDER BY created_at, id::text
      )
      FROM public.admin_audit_logs
      WHERE entity_type IS DISTINCT FROM 'admin_session'
        AND action NOT IN ('login', 'logout', 'mfa_verify')
    ), ''), 'sha256'), 'hex') AS fp_non_session_audits
),
known_retired_fixture_specs(expected_media_id, expected_bucket, expected_path, expected_scope, expected_resume_id) AS (
  VALUES
    (
      '1bf81f32-e2af-400f-b16c-811d80ca7a98'::uuid,
      'portfolio-resumes'::text,
      'sec_api_test/disposable_1796500830184_b86eab/active-resume.pdf'::text,
      'resume'::text,
      '12914d5a-9518-4d34-b76c-c41b55bb8e5b'::uuid
    ),
    (
      'd823955b-f7ec-40f4-93d2-b91246d63755'::uuid,
      'portfolio-resumes'::text,
      'sec_api_test/disposable_1796500836184_a963df/active-resume.pdf'::text,
      'resume'::text,
      '1cfa9ac5-e815-4772-964e-1346c81cefe0'::uuid
    )
),
qualified_known_retired_fixtures AS (
  SELECT ma.id AS media_id
  FROM public.media_assets ma
  JOIN known_retired_fixture_specs spec
    ON ma.id = spec.expected_media_id
   AND ma.bucket_name = spec.expected_bucket
   AND ma.object_path = spec.expected_path
   AND ma.visibility_scope = spec.expected_scope
  JOIN public.resume_documents rd
    ON rd.media_asset_id = ma.id
   AND rd.id = spec.expected_resume_id
   AND rd.is_active = false
  WHERE NOT EXISTS (
      SELECT 1 FROM public.resume_documents rd_other
      WHERE rd_other.media_asset_id = ma.id
        AND rd_other.id IS DISTINCT FROM rd.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM storage.objects so
      WHERE so.bucket_id = ma.bucket_name
        AND so.name = ma.object_path
    )
    AND NOT public.is_media_asset_protected(ma.id)
    AND NOT EXISTS (SELECT 1 FROM public.site_settings s WHERE COALESCE(s.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(s.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(s.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.personal_sections ps WHERE COALESCE(ps.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ps.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ps.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.projects p WHERE COALESCE(p.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(p.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(p.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.case_studies cs WHERE COALESCE(cs.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(cs.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(cs.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.archive_pins ap WHERE COALESCE(ap.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ap.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ap.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.seo_metadata sm WHERE COALESCE(sm.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(sm.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(sm.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.experience_items ei WHERE COALESCE(ei.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ei.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ei.published_data::text, '') LIKE '%' || ma.id::text || '%')
),
m009_checks AS (
  SELECT
    -- 1. Migration 009 helper: signature, return type (void), SECURITY DEFINER, search_path=public, revoked ACLs
    EXISTS (
      SELECT 1 FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND p.proname = '_assert_publish_has_effective_changes'
        AND pg_catalog.pg_get_function_identity_arguments(p.oid) = 'p_table text, p_id text'
        AND pg_catalog.pg_get_function_result(p.oid) = 'void'
        AND p.prosecdef = true
        AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public']
        AND NOT pg_catalog.has_function_privilege('public', p.oid, 'EXECUTE')
        AND NOT pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE')
        AND NOT pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE')
    ) AS noop_helper_locked_ok,

    -- 2. Authoritative publish_content: return type, invocation after lock, SECURITY DEFINER, grants
    COALESCE((
      SELECT
        pg_catalog.pg_get_function_identity_arguments(p.oid) = 'p_table text, p_id text, p_note text'
        AND pg_catalog.pg_get_function_result(p.oid) = 'jsonb'
        AND p.prosecdef = true
        AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public, auth']
        AND position('_lock_cms_mutation_scope' IN pg_catalog.pg_get_functiondef(p.oid)) > 0
        AND position('_assert_publish_has_effective_changes' IN pg_catalog.pg_get_functiondef(p.oid)) > 0
        AND position('_assert_publish_has_effective_changes' IN pg_catalog.pg_get_functiondef(p.oid))
            > position('_lock_cms_mutation_scope' IN pg_catalog.pg_get_functiondef(p.oid))
        AND NOT pg_catalog.has_function_privilege('public', p.oid, 'EXECUTE')
        AND NOT pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE')
        AND pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE')
      FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public' AND p.proname = 'publish_content'
    ), false) AS publish_content_guarded_by_m009_ok,

    -- 3. publish_content_guarded: return type, delegation to publish_content, SECURITY DEFINER, grants
    COALESCE((
      SELECT
        pg_catalog.pg_get_function_identity_arguments(p.oid) = 'p_table text, p_id text, p_expected_version integer, p_expected_updated_at timestamp with time zone, p_note text'
        AND pg_catalog.pg_get_function_result(p.oid) = 'jsonb'
        AND p.prosecdef = true
        AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public, auth']
        AND position('_lock_cms_mutation_scope' IN pg_catalog.pg_get_functiondef(p.oid)) > 0
        AND position('public.publish_content(' IN pg_catalog.pg_get_functiondef(p.oid)) > 0
        AND NOT pg_catalog.has_function_privilege('public', p.oid, 'EXECUTE')
        AND NOT pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE')
        AND pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE')
      FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public' AND p.proname = 'publish_content_guarded'
    ), false) AS publish_content_guarded_delegation_ok,

    -- 4. Existing M007/M008 triggers & RLS/permission baseline
    (SELECT count(*) FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND c.relname IN ('site_settings', 'personal_sections')
        AND t.tgname IN ('trg_site_settings_core_guard', 'trg_personal_sections_core_guard')
        AND t.tgenabled = 'O'
    ) = 2
    AND (SELECT count(*) FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND c.relname IN (
          'social_links', 'seo_metadata', 'impact_metrics', 'experience_items',
          'capability_groups', 'tool_categories', 'credential_items',
          'project_categories', 'projects', 'case_studies', 'archive_pins'
        )
        AND t.tgname = 'trg_m008_pub_integrity'
        AND t.tgenabled = 'O'
    ) = 11
    AND EXISTS (SELECT 1 FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid WHERE c.relname = 'media_assets' AND t.tgname = 'trg_m008_media_integrity' AND t.tgenabled = 'O')
    AND EXISTS (SELECT 1 FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid WHERE c.relname = 'resume_documents' AND t.tgname = 'trg_m008_resume_integrity' AND t.tgenabled = 'O') AS existing_triggers_intact,
    (
      (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
       WHERE n.nspname = 'public' AND c.relkind = 'r' AND c.relrowsecurity = true) = 18
      AND NOT pg_catalog.has_table_privilege('anon', 'public.admin_users', 'SELECT')
      AND NOT pg_catalog.has_table_privilege('service_role', 'public.admin_users', 'SELECT')
      AND NOT EXISTS (
        SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public' AND c.relkind IN ('r', 'v')
          AND (pg_catalog.has_table_privilege('service_role', c.oid, 'INSERT')
            OR pg_catalog.has_table_privilege('service_role', c.oid, 'UPDATE')
            OR pg_catalog.has_table_privilege('service_role', c.oid, 'DELETE')
            OR pg_catalog.has_table_privilege('service_role', c.oid, 'TRUNCATE'))
      )
      AND NOT EXISTS (
        SELECT 1 FROM information_schema.column_privileges
        WHERE grantee = 'anon' AND table_schema = 'public' AND column_name = 'draft_data'
      )
    ) AS rls_and_service_role_baseline_ok,

    -- 5. Exact 14-view inventory (97 records) + exact projects (9) & case studies (9)
    vc.*,
    (vc.c_site_settings + vc.c_social_links + vc.c_seo_metadata + vc.c_personal_sections +
     vc.c_impact_metrics + vc.c_experience_items + vc.c_capability_groups + vc.c_tool_categories +
     vc.c_credential_items + vc.c_project_categories + vc.c_projects + vc.c_case_studies +
     vc.c_archive_pins + vc.c_active_resume) AS total_published_view_rows,
    (vc.c_site_settings = 1 AND vc.c_social_links = 3 AND vc.c_seo_metadata = 6 AND
     vc.c_personal_sections = 11 AND vc.c_impact_metrics = 3 AND vc.c_experience_items = 4 AND
     vc.c_capability_groups = 4 AND vc.c_tool_categories = 4 AND vc.c_credential_items = 15 AND
     vc.c_project_categories = 5 AND vc.c_projects = 9 AND vc.c_case_studies = 9 AND
     vc.c_archive_pins = 22 AND vc.c_active_resume = 1) AS exact_14_views_97_ok,

    -- 6. Zero unexpected pending drafts + exact experience versions
    (
      (SELECT count(*) FROM public.site_settings WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.social_links WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.seo_metadata WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.personal_sections WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.impact_metrics WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.experience_items WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.capability_groups WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.tool_categories WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.credential_items WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.project_categories WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.projects WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.case_studies WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published') +
      (SELECT count(*) FROM public.archive_pins WHERE has_unpublished_changes = true OR status IS DISTINCT FROM 'published')
    ) AS unexpected_unpublished_drafts,
    (SELECT version FROM public.experience_items WHERE id = '04aae8fd-e737-5b4e-b8ff-d84f17ec6c86'::uuid) AS techgentsia_version,
    (SELECT version FROM public.experience_items WHERE id = 'fe27a7ad-ab53-5d5e-ae9a-c6482caa1244'::uuid) AS sasp_version,
    (SELECT version FROM public.experience_items WHERE id = 'aa117045-c2da-502f-b613-7b7fdcf8d5f1'::uuid) AS opesmount_version,
    (SELECT version FROM public.experience_items WHERE id = '3ba07614-ee2d-5681-b803-cdf71662a73d'::uuid) AS rendeztech_version,

    -- 7. Marker classification + cross-record integrity
    (SELECT count(*) FROM qualified_known_retired_fixtures) AS known_retired_test_fixtures_count,
    (
      (SELECT count(*) FROM public.experience_items WHERE draft_data::text ~* 'Draft verification check|__sec_test__' OR COALESCE(published_data::text, '') ~* 'Draft verification check|__sec_test__') +
      (SELECT count(*) FROM public.projects WHERE slug ~ '^(disposable-|sec-|rev-)' OR draft_data::text ~ 'portfolio-(media|resumes)-drafts' OR COALESCE(published_data::text, '') ~ 'portfolio-(media|resumes)-drafts') +
      (SELECT count(*) FROM public.case_studies WHERE slug ~ '^(disposable-|sec-)' OR draft_data::text ~ 'portfolio-(media|resumes)-drafts' OR COALESCE(published_data::text, '') ~ 'portfolio-(media|resumes)-drafts') +
      (SELECT count(*) FROM public.site_settings WHERE draft_data::text ~ 'portfolio-(media|resumes)-drafts' OR COALESCE(published_data::text, '') ~ 'portfolio-(media|resumes)-drafts') +
      (SELECT count(*) FROM public.personal_sections WHERE draft_data::text ~ 'portfolio-(media|resumes)-drafts' OR COALESCE(published_data::text, '') ~ 'portfolio-(media|resumes)-drafts') +
      (SELECT count(*) FROM public.archive_pins WHERE draft_data::text ~ 'portfolio-(media|resumes)-drafts' OR COALESCE(published_data::text, '') ~ 'portfolio-(media|resumes)-drafts') +
      (SELECT count(*) FROM public.media_assets ma
        WHERE (ma.bucket_name IN ('portfolio-media-drafts', 'portfolio-resumes-drafts')
            OR ma.object_path LIKE 'sec\_%' ESCAPE '\'
            OR ma.object_path ~* 'disposable_|__sec_test__')
          AND ma.id NOT IN (SELECT media_id FROM qualified_known_retired_fixtures)) +
      (SELECT count(*) FROM storage.objects so
        WHERE so.name LIKE 'sec\_%' ESCAPE '\'
           OR so.name ~* 'disposable_|__sec_test__'
           OR so.bucket_id IN ('portfolio-media-drafts', 'portfolio-resumes-drafts')) +
      (SELECT count(*) FROM public.resume_documents rd
        WHERE (rd.version_label LIKE 'disposable-%' OR rd.version_label LIKE 'SecTest%')
          AND (rd.is_active = true OR rd.media_asset_id NOT IN (SELECT media_id FROM qualified_known_retired_fixtures)))
    ) AS unexpected_temp_verification_markers_count,
    (SELECT count(*) FROM public.case_studies cs
      LEFT JOIN public.projects p ON p.id = cs.project_id
      WHERE cs.status = 'published' AND cs.published_is_visible = true
        AND (p.id IS NULL OR p.status IS DISTINCT FROM 'published' OR p.published_is_visible IS DISTINCT FROM true OR p.published_slug IS DISTINCT FROM cs.published_slug)
    ) AS broken_case_studies,
    (SELECT count(*) FROM public.archive_pins ap
      LEFT JOIN public.projects p ON p.id = ap.published_project_id
      LEFT JOIN public.case_studies cs ON cs.project_id = ap.published_project_id AND cs.status = 'published' AND cs.published_is_visible = true
      WHERE ap.status = 'published' AND ap.published_is_visible = true
        AND COALESCE((ap.published_data->>'hasCaseStudy')::boolean, false) = true
        AND (p.id IS NULL OR p.status IS DISTINCT FROM 'published' OR p.published_is_visible IS DISTINCT FROM true OR cs.id IS NULL OR (ap.published_data->>'slug') IS DISTINCT FROM cs.published_slug)
    ) AS broken_archive_links,

    -- 8. Deterministic content-state fingerprints (compare directly with Query 050)
    fp.fp_content_rows,
    fp.fp_content_revisions,
    fp.fp_non_session_audits,
    encode(digest(fp.fp_content_rows || '|' || fp.fp_content_revisions || '|' || fp.fp_non_session_audits, 'sha256'), 'hex') AS fp_combined_state
  FROM view_counts vc
  CROSS JOIN fingerprints fp
)
SELECT
  *,
  CASE
    WHEN noop_helper_locked_ok
      AND publish_content_guarded_by_m009_ok
      AND publish_content_guarded_delegation_ok
      AND existing_triggers_intact
      AND rls_and_service_role_baseline_ok
      AND exact_14_views_97_ok
      AND total_published_view_rows = 97
      AND c_projects = 9
      AND c_case_studies = 9
      AND unexpected_unpublished_drafts = 0
      AND unexpected_temp_verification_markers_count = 0
      AND broken_case_studies = 0
      AND broken_archive_links = 0
      AND techgentsia_version = 4 AND sasp_version = 1 AND opesmount_version = 1 AND rendeztech_version = 1
    THEN 'M009_NOOP_PUBLICATION_GUARD_VERIFIED_ACTIVE'
    WHEN noop_helper_locked_ok
      AND publish_content_guarded_by_m009_ok
      AND publish_content_guarded_delegation_ok
      AND existing_triggers_intact
      AND rls_and_service_role_baseline_ok
      AND exact_14_views_97_ok
      AND total_published_view_rows = 97
      AND c_projects = 9
      AND c_case_studies = 9
      AND unexpected_unpublished_drafts = 0
      AND unexpected_temp_verification_markers_count = 0
      AND broken_case_studies = 0
      AND broken_archive_links = 0
      AND techgentsia_version = 1 AND sasp_version = 1 AND opesmount_version = 1 AND rendeztech_version = 1
    THEN 'M009_NOOP_PUBLICATION_GUARD_VERIFIED_ACTIVE_LOCAL_SEED'
    ELSE 'VERIFY_FAILED'
  END AS verification_verdict
FROM m009_checks;
