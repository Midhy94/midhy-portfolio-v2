-- ============================================================================
-- Operational SQL: 021_seed_permission_verification.sql (Strictly Read-Only)
-- Stage:           Milestone B — Stage 3 Pre-Seed Verification
-- Execution:       Manual in Supabase Dashboard -> SQL Editor IMMEDIATELY AFTER
--                  `020_seed_permission_grant.sql` and BEFORE `--execute`.
-- Verdict Rule:    status = 'READY_FOR_STAGE3_SEED' ONLY if EVERY required
--                  metric, exact 191-column allowlist, zero forbidden grants,
--                  18/18 RLS, and anon/authenticated baselines ALL pass.
-- ============================================================================

WITH expected_allowlist AS (
  SELECT unnest(ARRAY[
    'media_assets.id','media_assets.bucket_name','media_assets.visibility_scope','media_assets.object_path','media_assets.public_url','media_assets.mime_type','media_assets.byte_size','media_assets.alt_text','media_assets.folder',
    'resume_documents.id','resume_documents.media_asset_id','resume_documents.version_label','resume_documents.public_url','resume_documents.is_active','resume_documents.notes',
    'site_settings.id','site_settings.status','site_settings.is_visible','site_settings.published_is_visible','site_settings.has_unpublished_changes','site_settings.draft_data','site_settings.published_data','site_settings.version','site_settings.published_at',
    'social_links.id','social_links.sort_order','social_links.published_sort_order','social_links.is_visible','social_links.published_is_visible','social_links.status','social_links.has_unpublished_changes','social_links.draft_data','social_links.published_data','social_links.version','social_links.published_at',
    'seo_metadata.id','seo_metadata.route_key','seo_metadata.published_route_key','seo_metadata.status','seo_metadata.is_visible','seo_metadata.published_is_visible','seo_metadata.has_unpublished_changes','seo_metadata.draft_data','seo_metadata.published_data','seo_metadata.version','seo_metadata.published_at',
    'personal_sections.id','personal_sections.section_key','personal_sections.published_section_key','personal_sections.sort_order','personal_sections.published_sort_order','personal_sections.is_visible','personal_sections.published_is_visible','personal_sections.status','personal_sections.has_unpublished_changes','personal_sections.draft_data','personal_sections.published_data','personal_sections.version','personal_sections.published_at',
    'impact_metrics.id','impact_metrics.sort_order','impact_metrics.published_sort_order','impact_metrics.is_visible','impact_metrics.published_is_visible','impact_metrics.status','impact_metrics.has_unpublished_changes','impact_metrics.draft_data','impact_metrics.published_data','impact_metrics.version','impact_metrics.published_at',
    'experience_items.id','experience_items.sort_order','experience_items.published_sort_order','experience_items.is_visible','experience_items.published_is_visible','experience_items.status','experience_items.has_unpublished_changes','experience_items.draft_data','experience_items.published_data','experience_items.version','experience_items.published_at',
    'capability_groups.id','capability_groups.sort_order','capability_groups.published_sort_order','capability_groups.is_visible','capability_groups.published_is_visible','capability_groups.status','capability_groups.has_unpublished_changes','capability_groups.draft_data','capability_groups.published_data','capability_groups.version','capability_groups.published_at',
    'tool_categories.id','tool_categories.sort_order','tool_categories.published_sort_order','tool_categories.is_visible','tool_categories.published_is_visible','tool_categories.status','tool_categories.has_unpublished_changes','tool_categories.draft_data','tool_categories.published_data','tool_categories.version','tool_categories.published_at',
    'credential_items.id','credential_items.kind','credential_items.published_kind','credential_items.sort_order','credential_items.published_sort_order','credential_items.is_visible','credential_items.published_is_visible','credential_items.status','credential_items.has_unpublished_changes','credential_items.draft_data','credential_items.published_data','credential_items.version','credential_items.published_at',
    'project_categories.id','project_categories.slug','project_categories.published_slug','project_categories.sort_order','project_categories.published_sort_order','project_categories.is_visible','project_categories.published_is_visible','project_categories.status','project_categories.has_unpublished_changes','project_categories.draft_data','project_categories.published_data','project_categories.version','project_categories.published_at',
    'projects.id','projects.slug','projects.published_slug','projects.category_id','projects.published_category_id','projects.is_featured','projects.published_is_featured','projects.is_home_selected','projects.published_is_home_selected','projects.home_sort_order','projects.published_home_sort_order','projects.sort_order','projects.published_sort_order','projects.is_visible','projects.published_is_visible','projects.status','projects.has_unpublished_changes','projects.cover_media_id','projects.published_cover_media_id','projects.draft_data','projects.published_data','projects.version','projects.published_at',
    'case_studies.id','case_studies.project_id','case_studies.slug','case_studies.published_slug','case_studies.is_visible','case_studies.published_is_visible','case_studies.status','case_studies.has_unpublished_changes','case_studies.draft_data','case_studies.published_data','case_studies.version','case_studies.published_at',
    'archive_pins.id','archive_pins.project_id','archive_pins.published_project_id','archive_pins.category_id','archive_pins.published_category_id','archive_pins.media_asset_id','archive_pins.published_media_asset_id','archive_pins.sort_order','archive_pins.published_sort_order','archive_pins.is_visible','archive_pins.published_is_visible','archive_pins.status','archive_pins.has_unpublished_changes','archive_pins.draft_data','archive_pins.published_data','archive_pins.version','archive_pins.published_at',
    'content_revisions.entity_type','content_revisions.entity_id','content_revisions.version_number','content_revisions.snapshot_json','content_revisions.metadata_snapshot','content_revisions.change_note',
    'admin_audit_logs.action','admin_audit_logs.entity_type','admin_audit_logs.entity_id','admin_audit_logs.metadata'
  ]) AS pair
),
metrics AS (
  SELECT
    pg_catalog.has_schema_privilege('service_role', 'public', 'USAGE') AS schema_usage,
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p') AND c.relname <> 'admin_users'
       AND pg_catalog.has_table_privilege('service_role', c.oid, 'SELECT')) AS select_tables,
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public' AND c.relkind = 'v' AND c.relname LIKE 'v_published\_%' ESCAPE '\'
       AND pg_catalog.has_table_privilege('service_role', c.oid, 'SELECT')) AS select_views,
    (SELECT count(*) FROM expected_allowlist e
     WHERE pg_catalog.has_column_privilege('service_role', 'public.' || split_part(e.pair, '.', 1), split_part(e.pair, '.', 2), 'INSERT')) AS allowed_col_inserts,
    (SELECT count(*) FROM expected_allowlist e
     WHERE NOT pg_catalog.has_column_privilege('service_role', 'public.' || split_part(e.pair, '.', 1), split_part(e.pair, '.', 2), 'INSERT')) AS missing_allowed_col_inserts,
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace JOIN pg_catalog.pg_attribute a ON a.attrelid = c.oid
     WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm') AND a.attnum > 0 AND NOT a.attisdropped
       AND pg_catalog.has_column_privilege('service_role', c.oid, a.attname, 'INSERT')
       AND NOT EXISTS (SELECT 1 FROM expected_allowlist e WHERE e.pair = (c.relname || '.' || a.attname))) AS unexpected_col_inserts,
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm')
       AND pg_catalog.has_table_privilege('service_role', c.oid, 'INSERT')) AS table_level_inserts,
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public' AND c.relkind = 'v'
       AND (pg_catalog.has_table_privilege('service_role', c.oid, 'INSERT') OR pg_catalog.has_any_column_privilege('service_role', c.oid, 'INSERT'))) AS insert_views,
    (
      (SELECT count(*) FROM (VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) AS p(priv)
       WHERE pg_catalog.has_table_privilege('service_role', 'public.admin_users', p.priv))
      +
      (SELECT count(*) FROM pg_catalog.pg_attribute a CROSS JOIN (VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('REFERENCES')) AS cp(priv)
       WHERE a.attrelid = 'public.admin_users'::regclass AND a.attnum > 0 AND NOT a.attisdropped
         AND pg_catalog.has_column_privilege('service_role', 'public.admin_users', a.attname, cp.priv))
    ) AS admin_users_privs,
    (
      (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
       CROSS JOIN (VALUES ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) AS p(priv)
       WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm')
         AND pg_catalog.has_table_privilege('service_role', c.oid, p.priv))
      +
      (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
       CROSS JOIN (VALUES ('UPDATE'), ('REFERENCES')) AS cp(priv)
       WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm')
         AND pg_catalog.has_any_column_privilege('service_role', c.oid, cp.priv))
    ) AS forbidden_writes,
    (SELECT count(*) FROM pg_catalog.pg_auth_members am JOIN pg_catalog.pg_roles m ON m.oid = am.member WHERE m.rolname = 'service_role') AS inherited_roles,
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p') AND c.relrowsecurity = true) AS rls_tables,
    (SELECT count(*) FROM information_schema.column_privileges
     WHERE table_schema = 'public' AND grantee = 'anon' AND column_name IN ('draft_data', 'has_unpublished_changes', 'updated_by')) AS anon_restricted_cols,
    (SELECT count(*) FROM information_schema.role_table_grants
     WHERE table_schema = 'public' AND grantee = 'anon' AND privilege_type IN ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE')) AS anon_writes,
    (SELECT count(*) FROM information_schema.role_table_grants
     WHERE table_schema = 'public' AND grantee = 'authenticated' AND privilege_type IN ('DELETE', 'TRUNCATE')) AS auth_del_truncate,
    (SELECT count(*) FROM information_schema.column_privileges
     WHERE table_schema = 'public' AND grantee = 'authenticated' AND privilege_type IN ('INSERT', 'UPDATE')
       AND column_name IN ('published_data', 'published_is_visible', 'status', 'is_active', 'published_at')) AS auth_protected_cols
),
per_table AS (
  SELECT
    '1_table_matrix'::text AS section,
    ('public.' || c.relname)::text AS subject,
    format(
      'rls=%s | SELECT=%s | table_INSERT=%s | col_INSERT_count=%s | any_col_UPDATE=%s | DELETE=%s TRUNCATE=%s',
      c.relrowsecurity,
      pg_catalog.has_table_privilege('service_role', c.oid, 'SELECT'),
      pg_catalog.has_table_privilege('service_role', c.oid, 'INSERT'),
      (SELECT count(*) FROM pg_catalog.pg_attribute a
       WHERE a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
         AND pg_catalog.has_column_privilege('service_role', c.oid, a.attname, 'INSERT')),
      pg_catalog.has_any_column_privilege('service_role', c.oid, 'UPDATE'),
      pg_catalog.has_table_privilege('service_role', c.oid, 'DELETE'),
      pg_catalog.has_table_privilege('service_role', c.oid, 'TRUNCATE')
    ) AS details
  FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p')
),
verdict AS (
  SELECT
    '2_stage3_grant_verdict'::text AS section,
    'service_role_seed_window'::text AS subject,
    format(
      'schema_usage=%s | select_tables=%s/17 | select_views=%s/14 | allowed_col_inserts=%s/191 | missing_allowed=%s | unexpected_col_inserts=%s | table_level_inserts=%s | insert_views=%s | admin_users_privs=%s | forbidden_writes=%s | inherited_roles=%s | rls_tables=%s/18 | anon_restricted=%s | anon_writes=%s | auth_del_trunc=%s | auth_protected_cols=%s | status=%s',
      m.schema_usage, m.select_tables, m.select_views,
      m.allowed_col_inserts, m.missing_allowed_col_inserts, m.unexpected_col_inserts,
      m.table_level_inserts, m.insert_views, m.admin_users_privs, m.forbidden_writes,
      m.inherited_roles, m.rls_tables, m.anon_restricted_cols, m.anon_writes,
      m.auth_del_truncate, m.auth_protected_cols,
      CASE
        WHEN m.schema_usage
         AND m.select_tables = 17
         AND m.select_views = 14
         AND m.allowed_col_inserts = 191
         AND m.missing_allowed_col_inserts = 0
         AND m.unexpected_col_inserts = 0
         AND m.table_level_inserts = 0
         AND m.insert_views = 0
         AND m.admin_users_privs = 0
         AND m.forbidden_writes = 0
         AND m.inherited_roles = 0
         AND m.rls_tables = 18
         AND m.anon_restricted_cols = 0
         AND m.anon_writes = 0
         AND m.auth_del_truncate = 0
         AND m.auth_protected_cols = 0
        THEN 'READY_FOR_STAGE3_SEED'
        ELSE 'VERIFICATION_FAILED'
      END
    ) AS details
  FROM metrics m
)
SELECT section, subject, details FROM (SELECT * FROM per_table UNION ALL SELECT * FROM verdict) AS v ORDER BY section, subject;
