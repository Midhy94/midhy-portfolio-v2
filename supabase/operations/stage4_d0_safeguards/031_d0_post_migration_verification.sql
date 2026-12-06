-- ============================================================================
-- Stage 4 / Phase D.0 — Read-Only Post-Migration Verification
-- Target: Supabase PostgreSQL (execute manually AFTER applying migration 007)
-- Safety: Strictly SELECT-only; 0 writes.
-- ============================================================================

WITH checks AS (
  SELECT
    EXISTS (
      SELECT 1
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace cn ON cn.oid = c.relnamespace
      JOIN pg_proc p ON p.oid = t.tgfoid
      JOIN pg_namespace pn ON pn.oid = p.pronamespace
      WHERE cn.nspname = 'public'
        AND c.relname = 'site_settings'
        AND t.tgname = 'trg_site_settings_core_guard'
        AND NOT t.tgisinternal
        AND t.tgenabled = 'O'
        AND (t.tgtype & 27) = 27
        AND pn.nspname = 'public'
        AND p.proname = 'guard_core_records_immutable'
    ) AS site_settings_trigger_ok,
    EXISTS (
      SELECT 1
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace cn ON cn.oid = c.relnamespace
      JOIN pg_proc p ON p.oid = t.tgfoid
      JOIN pg_namespace pn ON pn.oid = p.pronamespace
      WHERE cn.nspname = 'public'
        AND c.relname = 'personal_sections'
        AND t.tgname = 'trg_personal_sections_core_guard'
        AND NOT t.tgisinternal
        AND t.tgenabled = 'O'
        AND (t.tgtype & 27) = 27
        AND pn.nspname = 'public'
        AND p.proname = 'guard_core_records_immutable'
    ) AS personal_sections_trigger_ok,
    NOT pg_catalog.has_column_privilege('authenticated', 'public.personal_sections', 'section_key', 'UPDATE') AS section_key_update_revoked,
    EXISTS (
      SELECT 1
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND p.proname = 'guard_core_records_immutable'
        AND p.prosecdef = true
        AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public']
    )
      AND NOT pg_catalog.has_function_privilege('public', 'public.guard_core_records_immutable()', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public.guard_core_records_immutable()', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('authenticated', 'public.guard_core_records_immutable()', 'EXECUTE') AS trigger_fn_security_ok,
    (
      EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_is_protected_core_section' AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_jsonb_is_nonempty_str' AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_jsonb_is_safe_url' AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_assert_core_published_payload_valid' AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND NOT pg_catalog.has_function_privilege('public', 'public._is_protected_core_section(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public._is_protected_core_section(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('authenticated', 'public._is_protected_core_section(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('public', 'public._jsonb_is_nonempty_str(jsonb, text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public._jsonb_is_nonempty_str(jsonb, text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('authenticated', 'public._jsonb_is_nonempty_str(jsonb, text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('public', 'public._jsonb_is_safe_url(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public._jsonb_is_safe_url(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('authenticated', 'public._jsonb_is_safe_url(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('public', 'public._assert_core_published_payload_valid(text, text, jsonb)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public._assert_core_published_payload_valid(text, text, jsonb)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('authenticated', 'public._assert_core_published_payload_valid(text, text, jsonb)', 'EXECUTE')
    ) AS private_helpers_locked_ok,
    (
      EXISTS (
        SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'unpublish_content' AND p.prosecdef = true
          AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public, auth']
      )
      AND NOT pg_catalog.has_function_privilege('public', 'public.unpublish_content(text, text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public.unpublish_content(text, text)', 'EXECUTE')
      AND pg_catalog.has_function_privilege('authenticated', 'public.unpublish_content(text, text)', 'EXECUTE')
    ) AS unpublish_grants_ok,
    (
      EXISTS (
        SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'delete_content' AND p.prosecdef = true
          AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public, auth']
      )
      AND NOT pg_catalog.has_function_privilege('public', 'public.delete_content(text, text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public.delete_content(text, text)', 'EXECUTE')
      AND pg_catalog.has_function_privilege('authenticated', 'public.delete_content(text, text)', 'EXECUTE')
    ) AS delete_grants_ok,
    (
      EXISTS (
        SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'restore_revision' AND p.prosecdef = true
          AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public, auth']
      )
      AND NOT pg_catalog.has_function_privilege('public', 'public.restore_revision(uuid)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public.restore_revision(uuid)', 'EXECUTE')
      AND pg_catalog.has_function_privilege('authenticated', 'public.restore_revision(uuid)', 'EXECUTE')
    ) AS restore_grants_ok,
    (SELECT count(*) FROM public.v_published_site_settings WHERE id = 1) AS pub_site_settings,
    (SELECT count(*) FROM public.v_published_personal_sections WHERE section_key IN (
      'hero','statement','identity','philosophy','legacy','career_bridge',
      'about_hero','about_story','works_hero','works_bridge','archive_hero'
    )) AS pub_core_sections,
    (SELECT count(*) FROM public.projects) AS total_projects
)
SELECT
  *,
  CASE
    WHEN site_settings_trigger_ok
      AND personal_sections_trigger_ok
      AND section_key_update_revoked
      AND trigger_fn_security_ok
      AND private_helpers_locked_ok
      AND unpublish_grants_ok
      AND delete_grants_ok
      AND restore_grants_ok
      AND pub_site_settings = 1
      AND pub_core_sections = 11
    THEN 'D0_SAFEGUARDS_VERIFIED_ACTIVE'
    ELSE 'VERIFY_FAILED'
  END AS verification_verdict
FROM checks;
