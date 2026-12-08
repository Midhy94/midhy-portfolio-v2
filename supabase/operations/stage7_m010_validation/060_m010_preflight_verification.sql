-- ============================================================================
-- STAGE 7 — QUERY 060: MIGRATION 010 PREFLIGHT & FULL-ROW BASELINE FINGERPRINTS
-- ============================================================================
-- Strictly READ-ONLY.
-- Enforces:
--   1. Exact counts for all 14 published views (total = 97 rows).
--   2. Zero unexpected draft or dirty published records across all 13 tables.
--   3. Exact experience versions (Techgentsia v4; SASP/Opesmount/Rendeztech v1).
--   4. Exact featured project (payment-platform) & 4 homepage-selected projects.
--   5. Valid project/category/case-study/archive relationships.
--   6. Exact 2 qualified retired Stage 2 fixtures (no broad exclusions).
--   7. Legitimate Rendeztech update_draft & discard_draft audit history.
--   8. M007/M008/M009 protections, 18-table RLS, pre-010 RPC signatures & ACLs,
--      and absence of partially installed M010 RPCs.
--   9. Deterministic full-row SHA-256 fingerprints across ALL 13 content tables,
--      media_assets, resume_documents, content_revisions (incl. snapshots),
--      non-session admin_audit_logs (incl. metadata; volatile login/logout/mfa_verify
--      excluded), storage.objects, and featured/home state.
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
    AND NOT EXISTS (SELECT 1 FROM public.site_settings s WHERE COALESCE(s.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(s.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(s.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.personal_sections ps WHERE COALESCE(ps.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ps.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ps.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.projects p WHERE COALESCE(p.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(p.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(p.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.case_studies cs WHERE COALESCE(cs.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(cs.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(cs.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.archive_pins ap WHERE COALESCE(ap.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ap.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ap.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.seo_metadata sm WHERE COALESCE(sm.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(sm.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(sm.published_data::text, '') LIKE '%' || ma.id::text || '%')
    AND NOT EXISTS (SELECT 1 FROM public.experience_items ei WHERE COALESCE(ei.published_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ei.draft_data::text, '') LIKE '%' || ma.object_path || '%' OR COALESCE(ei.published_data::text, '') LIKE '%' || ma.id::text || '%')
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
checks AS (
  SELECT
    (vc.c_site_settings + vc.c_social_links + vc.c_seo_metadata + vc.c_personal_sections +
     vc.c_impact_metrics + vc.c_experience_items + vc.c_capability_groups + vc.c_tool_categories +
     vc.c_credential_items + vc.c_project_categories + vc.c_projects + vc.c_case_studies +
     vc.c_archive_pins + vc.c_active_resume) AS total_published_rows,
    (vc.c_site_settings = 1 AND vc.c_social_links = 3 AND vc.c_seo_metadata = 6 AND
     vc.c_personal_sections = 11 AND vc.c_impact_metrics = 3 AND vc.c_experience_items = 4 AND
     vc.c_capability_groups = 4 AND vc.c_tool_categories = 4 AND vc.c_credential_items = 15 AND
     vc.c_project_categories = 5 AND vc.c_projects = 9 AND vc.c_case_studies = 9 AND
     vc.c_archive_pins = 22 AND vc.c_active_resume = 1) AS exact_14_views_97_ok,
    (
      (SELECT count(*) FROM public.site_settings WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.social_links WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.seo_metadata WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.personal_sections WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.impact_metrics WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.experience_items WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.capability_groups WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.tool_categories WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.credential_items WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.project_categories WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.projects WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.case_studies WHERE has_unpublished_changes OR status <> 'published') +
      (SELECT count(*) FROM public.archive_pins WHERE has_unpublished_changes OR status <> 'published')
    ) = 0 AS zero_dirty_or_unpublished,
    (
      (SELECT version FROM public.experience_items WHERE id = '04aae8fd-e737-5b4e-b8ff-d84f17ec6c86') = 4 AND
      (SELECT version FROM public.experience_items WHERE id = 'fe27a7ad-ab53-5d5e-ae9a-c6482caa1244') = 1 AND
      (SELECT version FROM public.experience_items WHERE id = 'aa117045-c2da-502f-b613-7b7fdcf8d5f1') = 1 AND
      (SELECT version FROM public.experience_items WHERE id = '3ba07614-ee2d-5681-b803-cdf71662a73d') = 1
    ) AS exact_exp_versions_ok,
    (
      SELECT count(*) = 1 AND bool_and(id = '285d1cf6-101d-5d8a-a1c9-1a3f66d2d5e7'::uuid AND published_slug = 'payment-platform')
      FROM public.projects WHERE published_is_featured = true AND status = 'published'
    ) AS exact_featured_ok,
    (
      SELECT string_agg(id::text || ':' || published_home_sort_order, ',' ORDER BY published_home_sort_order) =
        '285d1cf6-101d-5d8a-a1c9-1a3f66d2d5e7:1,f295ca1e-c67d-5798-9076-8a49ad9c02e6:2,2ff32228-c6bb-5842-b028-8140a1441df6:3,a9199c8c-76ef-5c73-bc13-d574a97e818b:4'
      FROM public.projects WHERE published_is_home_selected = true AND status = 'published'
    ) AS exact_home_4_ok,
    (
      (SELECT count(*) FROM public.case_studies cs LEFT JOIN public.projects p ON p.id = cs.project_id WHERE cs.status = 'published' AND (p.id IS NULL OR p.status <> 'published' OR p.published_slug IS DISTINCT FROM cs.published_slug)) +
      (SELECT count(*) FROM public.projects p LEFT JOIN public.project_categories pc ON pc.id = p.published_category_id WHERE p.status = 'published' AND p.published_category_id IS NOT NULL AND (pc.id IS NULL OR pc.status <> 'published'))
    ) = 0 AS relationships_ok,
    (SELECT count(*) FROM qualified_known_retired_fixtures) = 2 AS qualified_retired_2_ok,
    (
      SELECT count(*) FROM public.media_assets ma
      WHERE (ma.object_path ILIKE '%sec_api_test%' OR ma.object_path ILIKE '%disposable_%')
        AND ma.id NOT IN (SELECT media_id FROM qualified_known_retired_fixtures)
    ) = 0 AS zero_unexpected_fixtures,
    (
      SELECT count(*) >= 1 FROM public.admin_audit_logs
      WHERE entity_type = 'experience_items' AND entity_id = '3ba07614-ee2d-5681-b803-cdf71662a73d' AND action = 'update_draft'
    ) AND (
      SELECT count(*) >= 1 FROM public.admin_audit_logs
      WHERE entity_type = 'experience_items' AND entity_id = '3ba07614-ee2d-5681-b803-cdf71662a73d' AND action = 'discard_draft'
    ) AS rendeztech_audit_history_ok,
    (
      (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relkind = 'r' AND c.relrowsecurity) = 18 AND
      EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_assert_publish_has_effective_changes' AND p.prosecdef) AND
      EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_m008_pub_integrity') AND
      EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_site_settings_core_guard')
    ) AS guards_and_rls_18_ok,
    (
      NOT EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname IN ('create_content_draft_guarded', 'assign_featured_project_draft_guarded', 'publish_featured_project_guarded')) AND
      EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = 'save_draft_guarded') AND
      has_column_privilege('authenticated', 'public.projects', 'is_featured', 'UPDATE')
    ) AS pre_010_state_ok
  FROM view_counts vc
)
SELECT
  c.*,
  fp.*,
  encode(digest(convert_to(
    fp.fp_all_13_content_tables || '|' || fp.fp_media_assets || '|' || fp.fp_resume_documents || '|' ||
    fp.fp_content_revisions || '|' || fp.fp_non_session_audits || '|' || fp.fp_storage_objects || '|' || fp.fp_featured_and_home_state,
    'UTF8'
  ), 'sha256'), 'hex') AS fp_combined_state,
  CASE
    WHEN c.exact_14_views_97_ok AND c.zero_dirty_or_unpublished AND c.exact_exp_versions_ok
      AND c.exact_featured_ok AND c.exact_home_4_ok AND c.relationships_ok
      AND c.qualified_retired_2_ok AND c.zero_unexpected_fixtures AND c.rendeztech_audit_history_ok
      AND c.guards_and_rls_18_ok AND c.pre_010_state_ok
    THEN 'READY_FOR_STAGE7_M010_MIGRATION'
    ELSE 'BLOCKED_INSPECT_STATE'
  END AS preflight_verdict
FROM checks c, fp;
