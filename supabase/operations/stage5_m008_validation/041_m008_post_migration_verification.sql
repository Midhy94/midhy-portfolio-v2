-- ============================================================================
-- Stage 5 / Phase D.3.0 — Read-Only Post-Migration Verification for Migration 008
-- Target: Supabase PostgreSQL (execute manually AFTER applying migration 008)
-- Safety: Strictly SELECT-only; 0 writes.
-- ============================================================================

WITH checks AS (
  SELECT
    -- 1. Core D.0 (007) triggers + all 13 new 008 triggers & exact event bitmasks
    (SELECT count(*) FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND c.relname IN ('site_settings', 'personal_sections')
        AND t.tgname IN ('trg_site_settings_core_guard', 'trg_personal_sections_core_guard')
        AND t.tgenabled = 'O'
    ) AS core_triggers_ok,
    (SELECT count(*) FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace cn ON cn.oid = c.relnamespace
      JOIN pg_proc p ON p.oid = t.tgfoid
      JOIN pg_namespace pn ON pn.oid = p.pronamespace
      WHERE cn.nspname = 'public'
        AND c.relname IN (
          'social_links', 'seo_metadata', 'impact_metrics', 'experience_items',
          'capability_groups', 'tool_categories', 'credential_items',
          'project_categories', 'projects', 'case_studies', 'archive_pins'
        )
        AND t.tgname = 'trg_m008_pub_integrity'
        AND NOT t.tgisinternal
        AND t.tgenabled = 'O'
        AND (t.tgtype & 31) = 31 -- BEFORE (2) | ROW (1) | INSERT (4) | DELETE (8) | UPDATE (16)
        AND pn.nspname = 'public'
        AND p.proname = 'guard_noncore_publication_integrity'
    ) AS noncore_trigger_count,
    EXISTS (
      SELECT 1 FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace cn ON cn.oid = c.relnamespace
      JOIN pg_proc p ON p.oid = t.tgfoid
      JOIN pg_namespace pn ON pn.oid = p.pronamespace
      WHERE cn.nspname = 'public'
        AND c.relname = 'media_assets'
        AND t.tgname = 'trg_m008_media_integrity'
        AND NOT t.tgisinternal
        AND t.tgenabled = 'O'
        AND (t.tgtype & 31) = 27 -- BEFORE (2) | ROW (1) | DELETE (8) | UPDATE (16)
        AND pn.nspname = 'public'
        AND p.proname = 'guard_media_asset_integrity'
    ) AS media_trigger_ok,
    EXISTS (
      SELECT 1 FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace cn ON cn.oid = c.relnamespace
      JOIN pg_proc p ON p.oid = t.tgfoid
      JOIN pg_namespace pn ON pn.oid = p.pronamespace
      WHERE cn.nspname = 'public'
        AND c.relname = 'resume_documents'
        AND t.tgname = 'trg_m008_resume_integrity'
        AND NOT t.tgisinternal
        AND t.tgenabled = 'O'
        AND (t.tgtype & 31) = 23 -- BEFORE (2) | ROW (1) | INSERT (4) | UPDATE (16)
        AND pn.nspname = 'public'
        AND p.proname = 'guard_resume_publication_integrity'
    ) AS resume_trigger_ok,

    -- 2. Private helpers & trigger handlers: SECURITY DEFINER / search_path=public / revoked from PUBLIC, anon, authenticated
    (
      EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = 'guard_noncore_publication_integrity' AND p.prosecdef = true AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = 'guard_media_asset_integrity' AND p.prosecdef = true AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = 'guard_resume_publication_integrity' AND p.prosecdef = true AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_lock_cms_mutation_scope' AND p.prosecdef = true AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_assert_noncore_published_payload_valid' AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_assert_core_published_payload_valid' AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND NOT EXISTS (
        SELECT 1
        FROM unnest(ARRAY[
          'public._js_utf16_len(text)',
          'public._jsonb_str_ok(jsonb, text, integer, integer, boolean)',
          'public._jsonb_opt_str_ok(jsonb, text, integer, integer)',
          'public._jsonb_elem_str_ok(jsonb, integer, integer)',
          'public._jsonb_is_hex_color(jsonb)',
          'public._jsonb_is_valid_email(text)',
          'public._jsonb_is_https_url(text)',
          'public._jsonb_is_safe_url(text)',
          'public._jsonb_is_valid_slug(text, integer, integer)',
          'public._assert_core_published_payload_valid(text, text, jsonb)',
          'public._assert_noncore_published_payload_valid(text, text, jsonb)',
          'public._lock_cms_mutation_scope(text, text)',
          'public.guard_noncore_publication_integrity()',
          'public.guard_media_asset_integrity()',
          'public.guard_resume_publication_integrity()'
        ]) AS sig
        WHERE pg_catalog.has_function_privilege('public', sig, 'EXECUTE')
           OR pg_catalog.has_function_privilege('anon', sig, 'EXECUTE')
           OR pg_catalog.has_function_privilege('authenticated', sig, 'EXECUTE')
      )
    ) AS private_helpers_locked_ok,

    -- 3. All 8 Guarded RPCs preserve SECURITY DEFINER, search_path=public, auth, & authenticated-only grants
    (
      (SELECT count(*) FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND p.proname IN (
            'save_draft_guarded', 'publish_content_guarded', 'discard_draft_guarded',
            'unpublish_content_guarded', 'archive_content_guarded', 'delete_content_guarded',
            'restore_revision_guarded', 'reorder_items_guarded'
          )
          AND p.prosecdef = true
          AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public, auth']
      ) = 8
      AND NOT EXISTS (
        SELECT 1
        FROM unnest(ARRAY[
          'public.save_draft_guarded(text, text, jsonb, integer, timestamptz, integer, boolean, jsonb)',
          'public.publish_content_guarded(text, text, integer, timestamptz, text)',
          'public.discard_draft_guarded(text, text, integer, timestamptz)',
          'public.unpublish_content_guarded(text, text, integer, timestamptz)',
          'public.archive_content_guarded(text, text, integer, timestamptz, text)',
          'public.delete_content_guarded(text, text, integer, timestamptz)',
          'public.restore_revision_guarded(uuid, integer, timestamptz)',
          'public.reorder_items_guarded(text, uuid[], jsonb, text)'
        ]) AS sig
        WHERE pg_catalog.has_function_privilege('public', sig, 'EXECUTE')
           OR pg_catalog.has_function_privilege('anon', sig, 'EXECUTE')
           OR NOT pg_catalog.has_function_privilege('authenticated', sig, 'EXECUTE')
      )
    ) AS guarded_rpcs_ok,

    -- 4. Legacy CMS RPCs & audit RPC preserve SECURITY DEFINER, search_path=public, auth, & authenticated-only grants
    (
      (SELECT count(*) FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND p.proname IN (
            'publish_content', 'unpublish_content', 'archive_content', 'delete_content',
            'discard_draft', 'restore_revision', 'reorder_items', 'delete_media_asset',
            'activate_resume', 'retire_resume', 'log_admin_event'
          )
          AND p.prosecdef = true
          AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public, auth']
      ) = 11
      AND NOT EXISTS (
        SELECT 1
        FROM unnest(ARRAY[
          'public.publish_content(text, text, text)',
          'public.unpublish_content(text, text)',
          'public.archive_content(text, text, text)',
          'public.delete_content(text, text)',
          'public.discard_draft(text, text)',
          'public.restore_revision(uuid)',
          'public.reorder_items(text, uuid[], text)',
          'public.delete_media_asset(uuid)',
          'public.activate_resume(uuid, uuid)',
          'public.retire_resume(uuid)',
          'public.log_admin_event(text, text, text, jsonb)'
        ]) AS sig
        WHERE pg_catalog.has_function_privilege('public', sig, 'EXECUTE')
           OR pg_catalog.has_function_privilege('anon', sig, 'EXECUTE')
           OR NOT pg_catalog.has_function_privilege('authenticated', sig, 'EXECUTE')
      )
    ) AS legacy_rpcs_ok,

    -- 5. Live published graph & resume integrity checks remain spotless
    (SELECT count(*) FROM public.v_published_site_settings WHERE id = 1) AS pub_site_settings,
    (SELECT count(*) FROM public.v_published_personal_sections WHERE section_key IN (
      'hero','statement','identity','philosophy','legacy','career_bridge',
      'about_hero','about_story','works_hero','works_bridge','archive_hero'
    )) AS pub_core_sections,
    (SELECT count(*) FROM public.v_published_projects) AS pub_projects,
    (SELECT count(*) FROM public.v_published_case_studies) AS pub_case_studies,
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
    (SELECT count(*) FROM public.resume_documents rd
      LEFT JOIN public.media_assets ma ON ma.id = rd.media_asset_id
      WHERE rd.is_active = true
        AND (
          ma.id IS NULL OR ma.bucket_name IS DISTINCT FROM 'portfolio-resumes'
          OR ma.visibility_scope IS DISTINCT FROM 'resume'
          OR ma.mime_type IS DISTINCT FROM 'application/pdf'
          OR ma.public_url IS DISTINCT FROM rd.public_url
        )
    ) AS invalid_active_resumes,
    GREATEST((SELECT count(*) FROM public.resume_documents WHERE is_active = true) - 1, 0) AS extra_active_resumes
)
SELECT
  *,
  CASE
    WHEN core_triggers_ok = 2
      AND noncore_trigger_count = 11
      AND media_trigger_ok
      AND resume_trigger_ok
      AND private_helpers_locked_ok
      AND guarded_rpcs_ok
      AND legacy_rpcs_ok
      AND pub_site_settings = 1
      AND pub_core_sections = 11
      AND broken_case_studies = 0
      AND broken_archive_links = 0
      AND invalid_active_resumes = 0
      AND extra_active_resumes = 0
    THEN 'M008_SCHEMA_INTEGRITY_VERIFIED_ACTIVE'
    ELSE 'VERIFY_FAILED'
  END AS verification_verdict
FROM checks;
