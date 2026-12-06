-- ============================================================================
-- Migration: 005_security_privilege_fix.sql
-- Project:   midhy-portfolio (South Asia - Mumbai / ap-south-1)
-- Target:    Supabase PostgreSQL 15+
-- Notes:     Revokes unnecessary default `TRUNCATE` privileges inherited by the
--            14 `v_published_*` views from Supabase schema default privileges
--            while strictly preserving `SELECT` access for public/authenticated
--            consumers.
-- Status:    ALREADY MANUALLY APPLIED on the remote Supabase project after
--            migrations 001–004. Do NOT re-modify migrations 001–004.
-- ============================================================================

BEGIN;

REVOKE TRUNCATE ON
  public.v_published_site_settings,
  public.v_published_social_links,
  public.v_published_seo_metadata,
  public.v_published_personal_sections,
  public.v_published_impact_metrics,
  public.v_published_experience_items,
  public.v_published_capability_groups,
  public.v_published_tool_categories,
  public.v_published_credential_items,
  public.v_published_project_categories,
  public.v_published_projects,
  public.v_published_case_studies,
  public.v_published_archive_pins,
  public.v_published_active_resume
FROM PUBLIC, anon, authenticated;

-- Re-affirm read-only SELECT grants cleanly (idempotent)
GRANT SELECT ON
  public.v_published_site_settings,
  public.v_published_social_links,
  public.v_published_seo_metadata,
  public.v_published_personal_sections,
  public.v_published_impact_metrics,
  public.v_published_experience_items,
  public.v_published_capability_groups,
  public.v_published_tool_categories,
  public.v_published_credential_items,
  public.v_published_project_categories,
  public.v_published_projects,
  public.v_published_case_studies,
  public.v_published_archive_pins,
  public.v_published_active_resume
TO anon, authenticated;

COMMIT;
