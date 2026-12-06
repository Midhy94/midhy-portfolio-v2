-- ============================================================================
-- Migration: 006_service_role_permission_fix.sql (Hosted snippet: 015_service_role_permission_fix)
-- Project:   midhy-portfolio (South Asia - Mumbai / ap-south-1)
-- Target:    Supabase PostgreSQL 15+
-- Status:    APPLIED REMOTELY on hosted Supabase via Query 015_service_role_permission_fix
--            and verified via read-only Query 016_service_role_permission_verification.
--            Reconciled locally with transactional effective-privilege and
--            column-level boundary assertions (do NOT reapply remotely).
-- Notes:     Targeted least-privilege fix for Stage 1 `--preflight`:
--              1. Revokes leftover default/direct write & TRUNCATE privileges
--                 from `service_role` (and `PUBLIC`) across all 18 CMS tables
--                 and all 14 `v_published_*` views.
--              2. Grants strictly read-only `SELECT` to `service_role` on the
--                 17 non-admin CMS/media/revision/audit tables + 14 published
--                 views required for `--preflight`.
--              3. Asserts effective privileges, RLS posture, and `anon` /
--                 `authenticated` column-level isolation transactionally
--                 prior to COMMIT.
--              4. Keeps `INSERT` revoked until Stage 2 seeding authorization,
--                 grants zero privileges on `public.admin_users`, keeps RLS
--                 enabled, preserves `anon`/`authenticated` grants, and does NOT
--                 alter automatic Data API defaults.
-- ============================================================================

BEGIN;

GRANT USAGE ON SCHEMA public TO service_role;

-- 1. Strip any leftover TRUNCATE or write grants from PUBLIC and service_role
REVOKE TRUNCATE ON
  public.admin_users,
  public.media_assets,
  public.resume_documents,
  public.site_settings,
  public.social_links,
  public.seo_metadata,
  public.personal_sections,
  public.impact_metrics,
  public.experience_items,
  public.capability_groups,
  public.tool_categories,
  public.credential_items,
  public.project_categories,
  public.projects,
  public.case_studies,
  public.archive_pins,
  public.content_revisions,
  public.admin_audit_logs,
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
FROM PUBLIC, service_role;

REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER ON
  public.admin_users,
  public.media_assets,
  public.resume_documents,
  public.site_settings,
  public.social_links,
  public.seo_metadata,
  public.personal_sections,
  public.impact_metrics,
  public.experience_items,
  public.capability_groups,
  public.tool_categories,
  public.credential_items,
  public.project_categories,
  public.projects,
  public.case_studies,
  public.archive_pins,
  public.content_revisions,
  public.admin_audit_logs,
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
FROM service_role;

-- Explicitly ensure `admin_users` grants zero access to `service_role`
REVOKE SELECT ON public.admin_users FROM service_role;

-- 2. Stage 1 Read-Only Preflight SELECT Grants (17 CMS tables + 14 published views)
GRANT SELECT ON
  public.media_assets,
  public.resume_documents,
  public.site_settings,
  public.social_links,
  public.seo_metadata,
  public.personal_sections,
  public.impact_metrics,
  public.experience_items,
  public.capability_groups,
  public.tool_categories,
  public.credential_items,
  public.project_categories,
  public.projects,
  public.case_studies,
  public.archive_pins,
  public.content_revisions,
  public.admin_audit_logs,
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
TO service_role;

-- 3. Transactional Effective-Privilege & Column-Level Boundary Assertions
DO $$
DECLARE
  v_readable_tables INTEGER;
  v_readable_views INTEGER;
  v_admin_privs INTEGER;
  v_unexpected_writes INTEGER;
  v_rls_tables INTEGER;
  v_anon_draft_cols INTEGER;
  v_auth_protected_cols INTEGER;
BEGIN
  IF NOT pg_catalog.has_schema_privilege('service_role', 'public', 'USAGE') THEN
    RAISE EXCEPTION 'ASSERT FAIL: service_role missing USAGE on schema public';
  END IF;

  SELECT count(*) INTO v_readable_tables
  FROM pg_catalog.pg_class c
  JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p')
    AND c.relname <> 'admin_users'
    AND pg_catalog.has_table_privilege('service_role', c.oid, 'SELECT');

  IF v_readable_tables <> 17 THEN
    RAISE EXCEPTION 'ASSERT FAIL: expected 17 readable preflight tables for service_role, got %', v_readable_tables;
  END IF;

  SELECT count(*) INTO v_readable_views
  FROM pg_catalog.pg_class c
  JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind = 'v'
    AND c.relname LIKE 'v_published\_%' ESCAPE '\'
    AND pg_catalog.has_table_privilege('service_role', c.oid, 'SELECT');

  IF v_readable_views <> 14 THEN
    RAISE EXCEPTION 'ASSERT FAIL: expected 14 readable v_published_* views for service_role, got %', v_readable_views;
  END IF;

  SELECT count(*) INTO v_admin_privs
  FROM (VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) AS p(priv)
  WHERE pg_catalog.has_table_privilege('service_role', 'public.admin_users', p.priv);

  IF v_admin_privs <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: service_role holds % unexpected privilege(s) on public.admin_users', v_admin_privs;
  END IF;

  SELECT count(*) INTO v_unexpected_writes
  FROM pg_catalog.pg_class c
  JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  CROSS JOIN (VALUES ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) AS p(priv)
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p', 'v', 'm')
    AND pg_catalog.has_table_privilege('service_role', c.oid, p.priv);

  IF v_unexpected_writes <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: service_role retains % unexpected write/TRUNCATE/DDL privilege(s)', v_unexpected_writes;
  END IF;

  SELECT count(*) INTO v_rls_tables
  FROM pg_catalog.pg_class c
  JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p')
    AND c.relrowsecurity = true;

  IF v_rls_tables <> 18 THEN
    RAISE EXCEPTION 'ASSERT FAIL: expected 18 RLS-enabled tables in public schema, got %', v_rls_tables;
  END IF;

  -- Column-level isolation checks: `anon` cannot read draft/internal columns
  SELECT count(*) INTO v_anon_draft_cols
  FROM information_schema.column_privileges
  WHERE table_schema = 'public'
    AND grantee = 'anon'
    AND column_name IN ('draft_data', 'has_unpublished_changes', 'updated_by');

  IF v_anon_draft_cols <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: anon holds % unexpected privilege(s) on draft/internal columns', v_anon_draft_cols;
  END IF;

  -- Column-level isolation checks: `authenticated` cannot directly mutate published/governance columns
  SELECT count(*) INTO v_auth_protected_cols
  FROM information_schema.column_privileges
  WHERE table_schema = 'public'
    AND grantee = 'authenticated'
    AND privilege_type IN ('INSERT', 'UPDATE')
    AND column_name IN ('published_data', 'published_is_visible', 'published_sort_order', 'published_home_sort_order', 'published_is_featured', 'published_is_home_selected', 'status', 'is_active', 'published_at');

  IF v_auth_protected_cols <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: authenticated holds % unexpected write privilege(s) on published/governance columns', v_auth_protected_cols;
  END IF;
END $$;

COMMIT;
