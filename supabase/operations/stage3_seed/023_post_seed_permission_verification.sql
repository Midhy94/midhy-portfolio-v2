-- ============================================================================
-- Operational SQL: 023_post_seed_permission_verification.sql (Strictly Read-Only)
-- Stage:           Milestone B — Stage 3 Post-Revocation Baseline Audit
-- Execution:       Manual in Supabase Dashboard -> SQL Editor IMMEDIATELY AFTER
--                  `022_seed_permission_revocation.sql` (or `022b`).
-- Verdict Rule:    status = 'BASELINE_RESTORED' ONLY if ALL required checks pass:
--                    - schema_usage = true
--                    - 17/17 readable tables & 14/14 readable published views
--                    - 18/18 RLS-enabled tables
--                    - 0 admin_users table/column privileges
--                    - 0 table-level or column-level INSERT/UPDATE/DELETE/TRUNCATE/DDL
--                    - 0 inherited service_role parent roles & 0 PUBLIC write ACLs
--                    - 0 anon restricted-column or write exposure
--                    - Restored anon (15 SELECT tables) & authenticated (17 SELECT,
--                      15 column-scoped draft writes, 0 DELETE/TRUNCATE/published writes)
-- ============================================================================

WITH metrics AS (
  SELECT
    pg_catalog.has_schema_privilege('service_role', 'public', 'USAGE') AS schema_usage,
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p') AND c.relname <> 'admin_users'
       AND pg_catalog.has_table_privilege('service_role', c.oid, 'SELECT')) AS preflight_select_tables,
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public' AND c.relkind = 'v' AND c.relname LIKE 'v_published\_%' ESCAPE '\'
       AND pg_catalog.has_table_privilege('service_role', c.oid, 'SELECT')) AS published_views_select,
    (
      (SELECT count(*) FROM (VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) AS p(priv)
       WHERE pg_catalog.has_table_privilege('service_role', 'public.admin_users', p.priv))
      +
      (SELECT count(*) FROM pg_catalog.pg_attribute a CROSS JOIN (VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('REFERENCES')) AS cp(priv)
       WHERE a.attrelid = 'public.admin_users'::regclass AND a.attnum > 0 AND NOT a.attisdropped
         AND pg_catalog.has_column_privilege('service_role', 'public.admin_users', a.attname, cp.priv))
    ) AS admin_users_any_priv,
    (
      (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
       CROSS JOIN (VALUES ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) AS p(priv)
       WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm')
         AND pg_catalog.has_table_privilege('service_role', c.oid, p.priv))
      +
      (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
       CROSS JOIN (VALUES ('INSERT'), ('UPDATE'), ('REFERENCES')) AS cp(priv)
       WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm')
         AND pg_catalog.has_any_column_privilege('service_role', c.oid, cp.priv))
    ) AS any_write_or_truncate,
    (SELECT count(*) FROM pg_catalog.pg_auth_members am JOIN pg_catalog.pg_roles m ON m.oid = am.member WHERE m.rolname = 'service_role') AS inherited_roles,
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace,
     LATERAL pg_catalog.aclexplode(c.relacl) acl
     WHERE n.nspname = 'public' AND c.relacl IS NOT NULL AND acl.grantee = 0
       AND acl.privilege_type IN ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER')) AS public_write_acls,
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p') AND c.relrowsecurity = true) AS rls_enabled_tables,
    (SELECT count(*) FROM information_schema.column_privileges
     WHERE table_schema = 'public' AND grantee = 'anon'
       AND column_name IN ('draft_data', 'has_unpublished_changes', 'updated_by')) AS anon_col_leak_count,
    (SELECT count(*) FROM information_schema.role_table_grants
     WHERE table_schema = 'public' AND grantee = 'anon'
       AND privilege_type IN ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE')) AS anon_write_count,
    (SELECT count(DISTINCT table_name) FROM information_schema.column_privileges
     WHERE table_schema = 'public' AND grantee = 'anon' AND privilege_type = 'SELECT'
       AND table_name NOT LIKE 'v\_published\_%' ESCAPE '\') AS anon_select_table_count,
    (SELECT count(DISTINCT table_name) FROM information_schema.role_table_grants
     WHERE table_schema = 'public' AND grantee = 'anon' AND privilege_type = 'SELECT'
       AND table_name LIKE 'v\_published\_%' ESCAPE '\') AS anon_select_view_count,
    (SELECT count(*) FROM information_schema.role_table_grants
     WHERE table_schema = 'public' AND grantee = 'authenticated'
       AND privilege_type IN ('DELETE', 'TRUNCATE')) AS auth_del_trunc_count,
    (SELECT count(*) FROM information_schema.column_privileges
     WHERE table_schema = 'public' AND grantee = 'authenticated' AND privilege_type IN ('INSERT', 'UPDATE')
       AND column_name IN ('published_data', 'published_is_visible', 'status', 'is_active', 'published_at')) AS auth_protected_cols_count,
    (SELECT count(DISTINCT table_name) FROM information_schema.role_table_grants
     WHERE table_schema = 'public' AND grantee = 'authenticated' AND privilege_type = 'SELECT'
       AND table_name NOT LIKE 'v\_published\_%' ESCAPE '\') AS auth_select_table_count
),
table_state AS (
  SELECT
    '1_service_role_tables'::text AS section,
    ('public.' || c.relname)::text AS subject,
    format(
      'rls=%s | SELECT=%s | any_col_INSERT=%s | any_col_UPDATE=%s | DELETE=%s | TRUNCATE=%s',
      c.relrowsecurity,
      pg_catalog.has_table_privilege('service_role', c.oid, 'SELECT'),
      pg_catalog.has_any_column_privilege('service_role', c.oid, 'INSERT'),
      pg_catalog.has_any_column_privilege('service_role', c.oid, 'UPDATE'),
      pg_catalog.has_table_privilege('service_role', c.oid, 'DELETE'),
      pg_catalog.has_table_privilege('service_role', c.oid, 'TRUNCATE')
    ) AS details
  FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p')
),
verdict AS (
  SELECT
    '2_post_revocation_verdict'::text AS section,
    'service_role_restored_baseline'::text AS subject,
    format(
      'schema_usage=%s | select_tables=%s/17 | views=%s/14 | admin_users_privs=%s | writes_or_truncate=%s | inherited=%s | public_writes=%s | rls=%s/18 | anon_leaks=%s | anon_writes=%s | anon_select_tables=%s/15 | anon_views=%s/14 | auth_del_trunc=%s | auth_protected_cols=%s | auth_select_tables=%s/18 | status=%s',
      m.schema_usage, m.preflight_select_tables, m.published_views_select,
      m.admin_users_any_priv, m.any_write_or_truncate, m.inherited_roles,
      m.public_write_acls, m.rls_enabled_tables, m.anon_col_leak_count,
      m.anon_write_count, m.anon_select_table_count, m.anon_select_view_count,
      m.auth_del_trunc_count, m.auth_protected_cols_count, m.auth_select_table_count,
      CASE
        WHEN m.schema_usage
         AND m.preflight_select_tables = 17
         AND m.published_views_select = 14
         AND m.admin_users_any_priv = 0
         AND m.any_write_or_truncate = 0
         AND m.inherited_roles = 0
         AND m.public_write_acls = 0
         AND m.rls_enabled_tables = 18
         AND m.anon_col_leak_count = 0
         AND m.anon_write_count = 0
         AND m.anon_select_table_count = 15
         AND m.anon_select_view_count = 14
         AND m.auth_del_trunc_count = 0
         AND m.auth_protected_cols_count = 0
         AND m.auth_select_table_count = 18
        THEN 'BASELINE_RESTORED'
        ELSE 'RESIDUAL_PRIVILEGE_DETECTED'
      END
    ) AS details
  FROM metrics m
)
SELECT section, subject, details FROM (SELECT * FROM table_state UNION ALL SELECT * FROM verdict) AS q ORDER BY section, subject;
