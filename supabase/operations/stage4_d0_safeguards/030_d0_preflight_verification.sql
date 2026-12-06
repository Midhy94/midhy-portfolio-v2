-- ============================================================================
-- Stage 4 / Phase D.0 — Read-Only Hosted Preflight Verification
-- Target: Supabase PostgreSQL (execute manually BEFORE applying migration 007)
-- Safety: Strictly SELECT-only; 0 writes.
-- ============================================================================

WITH core_checks AS (
  SELECT
    (SELECT count(*) FROM public.site_settings WHERE id = 1) AS site_settings_count,
    (SELECT status FROM public.site_settings WHERE id = 1) AS site_settings_status,
    (SELECT published_is_visible FROM public.site_settings WHERE id = 1) AS site_settings_visible,
    (SELECT count(*) FROM public.site_settings
      WHERE id = 1
        AND status = 'published'
        AND is_visible = true
        AND published_is_visible = true
        AND published_data IS NOT NULL
        AND jsonb_typeof(published_data) = 'object'
        AND published_data <> '{}'::jsonb
    ) AS site_settings_valid,
    (SELECT count(*) FROM public.personal_sections WHERE section_key IN (
      'hero','statement','identity','philosophy','legacy','career_bridge',
      'about_hero','about_story','works_hero','works_bridge','archive_hero'
    )) AS core_sections_count,
    (SELECT count(*) FROM public.personal_sections
      WHERE section_key IN (
        'hero','statement','identity','philosophy','legacy','career_bridge',
        'about_hero','about_story','works_hero','works_bridge','archive_hero'
      )
      AND status = 'published'
      AND is_visible = true
      AND published_is_visible = true
      AND published_section_key = section_key
      AND published_data IS NOT NULL
      AND jsonb_typeof(published_data) = 'object'
      AND published_data <> '{}'::jsonb
    ) AS core_sections_published_valid,
    (SELECT count(*) FROM public.personal_sections
      WHERE (
        section_key IN (
          'hero','statement','identity','philosophy','legacy','career_bridge',
          'about_hero','about_story','works_hero','works_bridge','archive_hero'
        )
        OR published_section_key IN (
          'hero','statement','identity','philosophy','legacy','career_bridge',
          'about_hero','about_story','works_hero','works_bridge','archive_hero'
        )
      )
      AND (status = 'published' OR published_is_visible = true)
      AND (published_section_key IS NULL OR published_section_key IS DISTINCT FROM section_key)
    ) AS core_sections_key_mismatch,
    (SELECT count(*) FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND (
          (c.relname = 'site_settings' AND t.tgname = 'trg_site_settings_core_guard')
          OR (c.relname = 'personal_sections' AND t.tgname = 'trg_personal_sections_core_guard')
        )
    ) AS existing_d0_triggers,
    (SELECT count(*) FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND p.proname IN (
          'guard_core_records_immutable',
          '_is_protected_core_section',
          '_jsonb_is_nonempty_str',
          '_jsonb_is_safe_url',
          '_assert_core_published_payload_valid'
        )
    ) AS existing_d0_functions,
    pg_catalog.has_column_privilege('authenticated', 'public.personal_sections', 'section_key', 'UPDATE') AS auth_has_section_key_update
)
SELECT
  *,
  CASE
    WHEN site_settings_count = 1
      AND site_settings_valid = 1
      AND site_settings_status = 'published'
      AND site_settings_visible = true
      AND core_sections_count = 11
      AND core_sections_published_valid = 11
      AND core_sections_key_mismatch = 0
      AND existing_d0_triggers = 0
      AND existing_d0_functions = 0
    THEN 'READY_FOR_STAGE4_D0_MIGRATION'
    WHEN existing_d0_triggers > 0 OR existing_d0_functions > 0 THEN 'ALREADY_PARTIAL_OR_APPLIED'
    ELSE 'BLOCKED_INSPECT_CORE_STATE'
  END AS preflight_verdict
FROM core_checks;
