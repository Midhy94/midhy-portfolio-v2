-- ============================================================================
-- Stage 5 / Phase D.3.0 — Read-Only Hosted Preflight Verification for Migration 008
-- Target: Supabase PostgreSQL (execute manually BEFORE applying migration 008)
-- Safety: Strictly SELECT-only; 0 writes.
-- ============================================================================

WITH m008_preflight AS (
  SELECT
    -- Verify Stage 4 / Migration 007 core safeguards are active first
    EXISTS (
      SELECT 1 FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relname = 'site_settings' AND t.tgname = 'trg_site_settings_core_guard' AND t.tgenabled = 'O'
    )
    AND EXISTS (
      SELECT 1 FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relname = 'personal_sections' AND t.tgname = 'trg_personal_sections_core_guard' AND t.tgenabled = 'O'
    ) AS m007_core_guards_active,
    (SELECT count(*) FROM public.site_settings WHERE id = 1 AND status = 'published' AND published_is_visible = true) AS core_settings_live,
    (SELECT count(*) FROM public.personal_sections
      WHERE section_key IN (
        'hero','statement','identity','philosophy','legacy','career_bridge',
        'about_hero','about_story','works_hero','works_bridge','archive_hero'
      )
      AND status = 'published' AND published_is_visible = true AND published_section_key = section_key
    ) AS core_sections_live,
    -- Verify all existing cross-record & media invariants are clean prior to enforcing triggers
    (SELECT count(*) FROM public.case_studies cs
      LEFT JOIN public.projects p ON p.id = cs.project_id
      WHERE cs.status = 'published' AND cs.published_is_visible = true
        AND (p.id IS NULL OR p.status IS DISTINCT FROM 'published' OR p.published_is_visible IS DISTINCT FROM true OR p.published_slug IS DISTINCT FROM cs.published_slug)
    ) AS orphan_or_mismatched_case_studies,
    (SELECT count(*) FROM public.projects p
      LEFT JOIN public.project_categories pc ON pc.id = p.published_category_id
      WHERE p.status = 'published' AND p.published_is_visible = true AND p.published_category_id IS NOT NULL
        AND (pc.id IS NULL OR pc.status IS DISTINCT FROM 'published' OR pc.published_is_visible IS DISTINCT FROM true)
    ) AS invalid_project_categories,
    (SELECT count(*) FROM public.archive_pins ap
      LEFT JOIN public.project_categories pc ON pc.id = ap.published_category_id
      WHERE ap.status = 'published' AND ap.published_is_visible = true AND ap.published_category_id IS NOT NULL
        AND (pc.id IS NULL OR pc.status IS DISTINCT FROM 'published' OR pc.published_is_visible IS DISTINCT FROM true)
    ) AS invalid_archive_pin_categories,
    (SELECT count(*) FROM public.archive_pins ap
      LEFT JOIN public.projects p ON p.id = ap.published_project_id
      WHERE ap.status = 'published' AND ap.published_is_visible = true AND ap.published_project_id IS NOT NULL
        AND (p.id IS NULL OR p.status IS DISTINCT FROM 'published' OR p.published_is_visible IS DISTINCT FROM true)
    ) AS invalid_archive_pin_projects,
    (SELECT count(*) FROM public.archive_pins ap
      LEFT JOIN public.projects p ON p.id = ap.published_project_id
      LEFT JOIN public.case_studies cs ON cs.project_id = ap.published_project_id AND cs.status = 'published' AND cs.published_is_visible = true
      WHERE ap.status = 'published' AND ap.published_is_visible = true
        AND COALESCE((ap.published_data->>'hasCaseStudy')::boolean, false) = true
        AND (p.id IS NULL OR p.status IS DISTINCT FROM 'published' OR p.published_is_visible IS DISTINCT FROM true OR cs.id IS NULL OR (ap.published_data->>'slug') IS DISTINCT FROM cs.published_slug)
    ) AS broken_archive_case_study_links,
    (SELECT count(*) FROM public.projects p
      LEFT JOIN public.media_assets ma ON ma.id = p.published_cover_media_id
      WHERE p.status = 'published' AND p.published_is_visible = true AND p.published_cover_media_id IS NOT NULL
        AND (ma.id IS NULL OR ma.visibility_scope IS DISTINCT FROM 'published')
    ) AS invalid_project_cover_media,
    (SELECT count(*) FROM public.archive_pins ap
      LEFT JOIN public.media_assets ma ON ma.id = ap.published_media_asset_id
      WHERE ap.status = 'published' AND ap.published_is_visible = true AND ap.published_media_asset_id IS NOT NULL
        AND (ma.id IS NULL OR ma.visibility_scope IS DISTINCT FROM 'published')
    ) AS invalid_archive_pin_media,
    GREATEST(
      (SELECT count(*) FROM public.projects WHERE status = 'published' AND published_is_visible = true AND published_is_featured = true) - 1,
      0
    ) AS extra_featured_projects,
    (SELECT count(*) FROM public.resume_documents rd
      LEFT JOIN public.media_assets ma ON ma.id = rd.media_asset_id
      WHERE rd.is_active = true
        AND (
          ma.id IS NULL
          OR ma.bucket_name IS DISTINCT FROM 'portfolio-resumes'
          OR ma.visibility_scope IS DISTINCT FROM 'resume'
          OR ma.mime_type IS DISTINCT FROM 'application/pdf'
          OR ma.public_url IS DISTINCT FROM rd.public_url
        )
    ) AS invalid_active_resumes,
    GREATEST(
      (SELECT count(*) FROM public.resume_documents WHERE is_active = true) - 1,
      0
    ) AS extra_active_resumes,
    -- Verify 008 triggers & new RPCs/helpers are not yet applied
    (SELECT count(*) FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND t.tgname IN ('trg_m008_pub_integrity', 'trg_m008_resume_integrity', 'trg_m008_media_integrity')
    ) AS existing_m008_triggers,
    (SELECT count(*) FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND p.proname IN (
          '_js_utf16_len', '_jsonb_str_ok', '_jsonb_opt_str_ok', '_jsonb_elem_str_ok',
          '_jsonb_is_hex_color', '_jsonb_is_valid_email', '_jsonb_is_https_url', '_jsonb_is_valid_slug',
          '_lock_cms_mutation_scope', '_assert_noncore_published_payload_valid',
          'guard_noncore_publication_integrity', 'guard_media_asset_integrity', 'guard_resume_publication_integrity',
          'save_draft_guarded', 'publish_content_guarded', 'discard_draft_guarded',
          'unpublish_content_guarded', 'archive_content_guarded', 'delete_content_guarded',
          'restore_revision_guarded', 'reorder_items_guarded'
        )
    ) AS existing_m008_functions
)
SELECT
  *,
  CASE
    WHEN m007_core_guards_active
      AND core_settings_live = 1
      AND core_sections_live = 11
      AND orphan_or_mismatched_case_studies = 0
      AND invalid_project_categories = 0
      AND invalid_archive_pin_categories = 0
      AND invalid_archive_pin_projects = 0
      AND broken_archive_case_study_links = 0
      AND invalid_project_cover_media = 0
      AND invalid_archive_pin_media = 0
      AND extra_featured_projects = 0
      AND invalid_active_resumes = 0
      AND extra_active_resumes = 0
      AND existing_m008_triggers = 0
      AND existing_m008_functions = 0
    THEN 'READY_FOR_STAGE5_M008_MIGRATION'
    WHEN existing_m008_triggers > 0 OR existing_m008_functions > 0 THEN 'ALREADY_PARTIAL_OR_APPLIED'
    ELSE 'BLOCKED_INSPECT_STATE'
  END AS preflight_verdict
FROM m008_preflight;
