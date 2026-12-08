-- ============================================================================
-- STAGE 7 — QUERY 061: MIGRATION 010 POST-MIGRATION VERIFICATION (READ-ONLY)
-- ============================================================================
-- Strictly READ-ONLY.
-- Verifies:
--   1. Structural M010 RPC signatures, SECURITY DEFINER, search_path, EXECUTE ACLs.
--   2. Complete table-level AND column-level DML denial on all 4 D.4 tables for
--      PUBLIC, anon, and authenticated (preserving SELECT).
--   3. Exact 14-view 97-row inventory, featured/home invariants, zero unexpected
--      fixtures, zero broken relationships, M007/M008/M009 guards, 18-table RLS.
--   4. Identical full-row SHA-256 fingerprints for operator comparison with 060.
-- ============================================================================

WITH view_counts AS (
  SELECT
    (SELECT count(*) FROM public.v_published_site_settings)::integer AS c_site_settings,
    (SELECT count(*) FROM public.v_published_social_links)::integer AS c_social_links,
    (SELECT count(*) FROM public.v_published_seo_metadata)::integer AS c_seo_metadata,
    (SELECT count(*) FROM public.v_published_personal_sections)::integer AS c_personal_sections,
    (SELECT count(*) FROM public.v_published_impact_metrics)::integer AS c_impact_metrics,
    (SELECT count(*) FROM public.v_published_experience_items)::integer AS c_experience_items,
    (SELECT count(*) FROM public.v_published_capability_groups)::integer AS c_capability_groups,
    (SELECT count(*) FROM public.v_published_tool_categories)::integer AS c_tool_categories,
    (SELECT count(*) FROM public.v_published_credential_items)::integer AS c_credential_items,
    (SELECT count(*) FROM public.v_published_project_categories)::integer AS c_project_categories,
    (SELECT count(*) FROM public.v_published_projects)::integer AS c_projects,
    (SELECT count(*) FROM public.v_published_case_studies)::integer AS c_case_studies,
    (SELECT count(*) FROM public.v_published_archive_pins)::integer AS c_archive_pins,
    (SELECT count(*) FROM public.v_published_active_resume)::integer AS c_active_resume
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
),
fp AS (
  SELECT
    encode(digest(convert_to(COALESCE((
      SELECT string_agg(tbl || ':' || row_id || ':' || row_json::text, '|' ORDER BY tbl, row_id)
      FROM (
        SELECT 'site_settings' AS tbl, id::text AS row_id, to_jsonb(t) AS row_json FROM public.site_settings t
        UNION ALL SELECT 'social_links', id::text, to_jsonb(t) FROM public.social_links t
        UNION ALL SELECT 'seo_metadata', id::text, to_jsonb(t) FROM public.seo_metadata t
        UNION ALL SELECT 'personal_sections', id::text, to_jsonb(t) FROM public.personal_sections t
        UNION ALL SELECT 'impact_metrics', id::text, to_jsonb(t) FROM public.impact_metrics t
        UNION ALL SELECT 'experience_items', id::text, to_jsonb(t) FROM public.experience_items t
        UNION ALL SELECT 'capability_groups', id::text, to_jsonb(t) FROM public.capability_groups t
        UNION ALL SELECT 'tool_categories', id::text, to_jsonb(t) FROM public.tool_categories t
        UNION ALL SELECT 'credential_items', id::text, to_jsonb(t) FROM public.credential_items t
        UNION ALL SELECT 'project_categories', id::text, to_jsonb(t) FROM public.project_categories t
        UNION ALL SELECT 'projects', id::text, to_jsonb(t) FROM public.projects t
        UNION ALL SELECT 'case_studies', id::text, to_jsonb(t) FROM public.case_studies t
        UNION ALL SELECT 'archive_pins', id::text, to_jsonb(t) FROM public.archive_pins t
      ) all_cms
    ), ''), 'UTF8'), 'sha256'), 'hex') AS fp_all_13_content_tables,

    encode(digest(convert_to(COALESCE((
      SELECT string_agg(id::text || ':' || to_jsonb(ma)::text, '|' ORDER BY id::text)
      FROM public.media_assets ma
    ), ''), 'UTF8'), 'sha256'), 'hex') AS fp_media_assets,

    encode(digest(convert_to(COALESCE((
      SELECT string_agg(id::text || ':' || to_jsonb(rd)::text, '|' ORDER BY id::text)
      FROM public.resume_documents rd
    ), ''), 'UTF8'), 'sha256'), 'hex') AS fp_resume_documents,

    encode(digest(convert_to(COALESCE((
      SELECT string_agg(id::text || ':' || to_jsonb(cr)::text, '|' ORDER BY id::text)
      FROM public.content_revisions cr
    ), ''), 'UTF8'), 'sha256'), 'hex') AS fp_content_revisions,

    encode(digest(convert_to(COALESCE((
      SELECT string_agg(id::text || ':' || to_jsonb(al)::text, '|' ORDER BY id::text)
      FROM public.admin_audit_logs al
      WHERE al.entity_type IS DISTINCT FROM 'admin_session'
        AND al.action NOT IN ('login', 'logout', 'mfa_verify')
    ), ''), 'UTF8'), 'sha256'), 'hex') AS fp_non_session_audits,

    encode(digest(convert_to(COALESCE((
      SELECT string_agg(bucket_id || '/' || name || ':' || to_jsonb(so)::text, '|' ORDER BY bucket_id, name)
      FROM storage.objects so
      WHERE bucket_id IN ('portfolio-media-published', 'portfolio-media-drafts', 'portfolio-resumes', 'portfolio-resumes-drafts')
    ), ''), 'UTF8'), 'sha256'), 'hex') AS fp_storage_objects,

    encode(digest(convert_to(COALESCE((
      SELECT string_agg(
        id::text || ':' || COALESCE(slug,'') || ':' || COALESCE(published_slug,'') || ':' ||
        COALESCE(category_id::text,'') || ':' || COALESCE(published_category_id::text,'') || ':' ||
        is_featured::text || ':' || published_is_featured::text || ':' ||
        is_home_selected::text || ':' || published_is_home_selected::text || ':' ||
        home_sort_order::text || ':' || published_home_sort_order::text,
        '|' ORDER BY id::text
      )
      FROM public.projects
    ), ''), 'UTF8'), 'sha256'), 'hex') AS fp_featured_and_home_state
),
rpc_checks AS (
  SELECT
    (
      SELECT count(*) = 3
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND p.proname IN ('create_content_draft_guarded', 'assign_featured_project_draft_guarded', 'publish_featured_project_guarded')
        AND p.prosecdef = true
        AND array_to_string(p.proconfig, ',') LIKE '%search_path=public, auth%'
    ) AS m010_rpcs_secdef_search_path_ok,
    NOT has_function_privilege('anon', 'public.create_content_draft_guarded(text,jsonb,jsonb)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.assign_featured_project_draft_guarded(uuid,integer,timestamptz,uuid,integer,timestamptz)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.publish_featured_project_guarded(uuid,integer,timestamptz,uuid,integer,timestamptz,text)', 'EXECUTE')
      AND NOT has_function_privilege('public', 'public.create_content_draft_guarded(text,jsonb,jsonb)', 'EXECUTE')
      AND NOT has_function_privilege('public', 'public.assign_featured_project_draft_guarded(uuid,integer,timestamptz,uuid,integer,timestamptz)', 'EXECUTE')
      AND NOT has_function_privilege('public', 'public.publish_featured_project_guarded(uuid,integer,timestamptz,uuid,integer,timestamptz,text)', 'EXECUTE')
      AS anon_public_blocked_rpcs,
    has_function_privilege('authenticated', 'public.create_content_draft_guarded(text,jsonb,jsonb)', 'EXECUTE')
      AND has_function_privilege('authenticated', 'public.assign_featured_project_draft_guarded(uuid,integer,timestamptz,uuid,integer,timestamptz)', 'EXECUTE')
      AND has_function_privilege('authenticated', 'public.publish_featured_project_guarded(uuid,integer,timestamptz,uuid,integer,timestamptz,text)', 'EXECUTE')
      AS auth_exec_rpcs_ok
),
acl_checks AS (
  SELECT
    NOT EXISTS (
      SELECT 1
      FROM (VALUES ('authenticated'), ('anon'), ('public')) AS r(rolname)
      CROSS JOIN (VALUES ('project_categories'), ('projects'), ('case_studies'), ('archive_pins')) AS t(tbl)
      CROSS JOIN (VALUES ('INSERT'), ('UPDATE'), ('DELETE')) AS p(priv)
      WHERE has_table_privilege(r.rolname, 'public.' || t.tbl, p.priv)
         OR (p.priv <> 'DELETE' AND has_any_column_privilege(r.rolname, 'public.' || t.tbl, p.priv))
    ) AND NOT EXISTS (
      SELECT 1
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      JOIN pg_attribute a ON a.attrelid = c.oid
      CROSS JOIN (VALUES ('authenticated'), ('anon'), ('public')) AS r(rolname)
      WHERE n.nspname = 'public'
        AND c.relname IN ('project_categories', 'projects', 'case_studies', 'archive_pins')
        AND a.attnum > 0
        AND NOT a.attisdropped
        AND (
          has_column_privilege(r.rolname, 'public.' || c.relname, a.attname, 'INSERT')
          OR has_column_privilege(r.rolname, 'public.' || c.relname, a.attname, 'UPDATE')
        )
    ) AS d4_table_and_column_dml_revoked,
    has_table_privilege('authenticated', 'public.projects', 'SELECT')
      AND has_table_privilege('authenticated', 'public.project_categories', 'SELECT')
      AND has_table_privilege('authenticated', 'public.case_studies', 'SELECT')
      AND has_table_privilege('authenticated', 'public.archive_pins', 'SELECT') AS d4_select_preserved
),
state_checks AS (
  SELECT
    (vc.c_site_settings = 1 AND vc.c_social_links = 3 AND vc.c_seo_metadata = 6 AND
     vc.c_personal_sections = 11 AND vc.c_impact_metrics = 3 AND vc.c_experience_items = 4 AND
     vc.c_capability_groups = 4 AND vc.c_tool_categories = 4 AND vc.c_credential_items = 15 AND
     vc.c_project_categories = 5 AND vc.c_projects = 9 AND vc.c_case_studies = 9 AND
     vc.c_archive_pins = 22 AND vc.c_active_resume = 1) AS exact_14_views_97_ok,
    (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relkind = 'r' AND c.relrowsecurity) = 18 AS rls_18_tables_ok,
    EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_assert_publish_has_effective_changes' AND p.prosecdef)
      AND EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_m008_pub_integrity')
      AND EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_site_settings_core_guard') AS m007_m008_m009_active,
    (SELECT count(*) = 1 AND bool_and(id = '285d1cf6-101d-5d8a-a1c9-1a3f66d2d5e7'::uuid) FROM public.projects WHERE published_is_featured = true AND status = 'published') AS exact_featured_ok,
    (
      SELECT string_agg(id::text || ':' || published_home_sort_order, ',' ORDER BY published_home_sort_order) =
        '285d1cf6-101d-5d8a-a1c9-1a3f66d2d5e7:1,f295ca1e-c67d-5798-9076-8a49ad9c02e6:2,2ff32228-c6bb-5842-b028-8140a1441df6:3,a9199c8c-76ef-5c73-bc13-d574a97e818b:4'
      FROM public.projects WHERE published_is_home_selected = true AND status = 'published'
    ) AS exact_home_4_ok,
    (
      SELECT count(*) FROM public.media_assets ma
      WHERE (ma.object_path ILIKE '%sec_api_test%' OR ma.object_path ILIKE '%disposable_%')
        AND ma.id NOT IN (SELECT media_id FROM qualified_known_retired_fixtures)
    ) = 0 AS zero_unexpected_fixtures
  FROM view_counts vc
)
SELECT
  rc.*, ac.*, sc.*,
  fp.*,
  encode(digest(convert_to(
    fp.fp_all_13_content_tables || '|' || fp.fp_media_assets || '|' || fp.fp_resume_documents || '|' ||
    fp.fp_content_revisions || '|' || fp.fp_non_session_audits || '|' || fp.fp_storage_objects || '|' || fp.fp_featured_and_home_state,
    'UTF8'
  ), 'sha256'), 'hex') AS fp_combined_state,
  CASE
    WHEN rc.m010_rpcs_secdef_search_path_ok AND rc.anon_public_blocked_rpcs AND rc.auth_exec_rpcs_ok
      AND ac.d4_table_and_column_dml_revoked AND ac.d4_select_preserved
      AND sc.exact_14_views_97_ok AND sc.rls_18_tables_ok AND sc.m007_m008_m009_active
      AND sc.exact_featured_ok AND sc.exact_home_4_ok AND sc.zero_unexpected_fixtures
    THEN 'M010_STRUCTURAL_AND_SECURITY_VERIFIED_COMPARE_FINGERPRINTS'
    ELSE 'M010_VERIFICATION_FAILED'
  END AS post_migration_verdict
FROM rpc_checks rc, acl_checks ac, state_checks sc, fp;
