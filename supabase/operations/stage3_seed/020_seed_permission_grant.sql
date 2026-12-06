-- ============================================================================
-- Operational SQL: 020_seed_permission_grant.sql
-- Stage:           Milestone B — Stage 3 Live Content Migration (Temporary)
-- Execution:       Manual in Supabase Dashboard -> SQL Editor IMMEDIATELY BEFORE
--                  running `node scripts/seed-supabase.mjs --execute`.
--                  NOT part of normal deployment migrations (001-006).
-- Security Scope:  Grants strictly column-scoped INSERT ONLY to `service_role`
--                  on the exact 191 seed columns across the 17 non-admin tables.
--                  Verifies inside the transaction prior to COMMIT:
--                    1. Exact 191 (table, column) INSERT allowlist via
--                       effective `pg_catalog.has_column_privilege`
--                       (zero unexpected INSERT columns, zero missing columns)
--                    2. ZERO table-level INSERT (`has_table_privilege` = false
--                       and zero relacl INSERT entries on tables or views)
--                    3. ZERO INSERT on views (`relkind = 'v'`)
--                    4. ZERO `public.admin_users` access (table & all columns)
--                    5. ZERO effective UPDATE, DELETE, TRUNCATE, REFERENCES,
--                       or TRIGGER privileges (table, column, inherited, PUBLIC)
--                    6. All 18 public tables retain RLS enabled (`relrowsecurity`)
--                    7. `anon` & `authenticated` ACLs remain identical before/after
-- Mandatory Pair:  ALWAYS run `022_seed_permission_revocation.sql` right after
--                  seeding finishes, fails, or is interrupted!
-- ============================================================================

BEGIN;

-- Capture pre-grant `anon` and `authenticated` table/column privilege snapshot
CREATE TEMP TABLE _stage3_pre_acl_snapshot ON COMMIT DROP AS
SELECT 'table'::text AS scope, grantee::text, table_name::text, ''::text AS column_name, privilege_type::text
FROM information_schema.role_table_grants
WHERE table_schema = 'public' AND grantee IN ('anon', 'authenticated', 'PUBLIC')
UNION ALL
SELECT 'column'::text, grantee::text, table_name::text, column_name::text, privilege_type::text
FROM information_schema.column_privileges
WHERE table_schema = 'public' AND grantee IN ('anon', 'authenticated', 'PUBLIC');

GRANT INSERT (id, bucket_name, visibility_scope, object_path, public_url, mime_type, byte_size, alt_text, folder)
  ON public.media_assets TO service_role;

GRANT INSERT (id, media_asset_id, version_label, public_url, is_active, notes)
  ON public.resume_documents TO service_role;

GRANT INSERT (id, status, is_visible, published_is_visible, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.site_settings TO service_role;

GRANT INSERT (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.social_links TO service_role;

GRANT INSERT (id, route_key, published_route_key, status, is_visible, published_is_visible, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.seo_metadata TO service_role;

GRANT INSERT (id, section_key, published_section_key, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.personal_sections TO service_role;

GRANT INSERT (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.impact_metrics TO service_role;

GRANT INSERT (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.experience_items TO service_role;

GRANT INSERT (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.capability_groups TO service_role;

GRANT INSERT (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.tool_categories TO service_role;

GRANT INSERT (id, kind, published_kind, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.credential_items TO service_role;

GRANT INSERT (id, slug, published_slug, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.project_categories TO service_role;

GRANT INSERT (id, slug, published_slug, category_id, published_category_id, is_featured, published_is_featured, is_home_selected, published_is_home_selected, home_sort_order, published_home_sort_order, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, cover_media_id, published_cover_media_id, draft_data, published_data, version, published_at)
  ON public.projects TO service_role;

GRANT INSERT (id, project_id, slug, published_slug, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.case_studies TO service_role;

GRANT INSERT (id, project_id, published_project_id, category_id, published_category_id, media_asset_id, published_media_asset_id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, draft_data, published_data, version, published_at)
  ON public.archive_pins TO service_role;

GRANT INSERT (entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note)
  ON public.content_revisions TO service_role;

GRANT INSERT (action, entity_type, entity_id, metadata)
  ON public.admin_audit_logs TO service_role;

-- Exhaustive transactional invariant enforcement prior to COMMIT
DO $$
DECLARE
  v_expected_pairs TEXT[] := ARRAY[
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
  ];
  v_missing INTEGER;
  v_unexpected INTEGER;
  v_table_level_inserts INTEGER;
  v_view_inserts INTEGER;
  v_admin_privs INTEGER;
  v_forbidden INTEGER;
  v_rls_tables INTEGER;
  v_inherited_roles INTEGER;
  v_public_writes INTEGER;
  v_acl_diff INTEGER;
BEGIN
  -- 1. Effective column INSERT set must match allowlist 1:1 (191 pairs exact)
  SELECT count(*) INTO v_missing
  FROM unnest(v_expected_pairs) AS exp(pair)
  WHERE NOT pg_catalog.has_column_privilege(
    'service_role',
    'public.' || split_part(exp.pair, '.', 1),
    split_part(exp.pair, '.', 2),
    'INSERT'
  );
  IF v_missing <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: % required column INSERT grant(s) missing for service_role', v_missing;
  END IF;

  SELECT count(*) INTO v_unexpected
  FROM pg_catalog.pg_class c
  JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  JOIN pg_catalog.pg_attribute a ON a.attrelid = c.oid
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p', 'v', 'm')
    AND a.attnum > 0 AND NOT a.attisdropped
    AND pg_catalog.has_column_privilege('service_role', c.oid, a.attname, 'INSERT')
    AND NOT ((c.relname || '.' || a.attname) = ANY(v_expected_pairs));
  IF v_unexpected <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: % unexpected effective column INSERT privilege(s) found on service_role', v_unexpected;
  END IF;

  -- 2. Zero table-level INSERT & zero relacl INSERT grants
  SELECT
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm')
       AND pg_catalog.has_table_privilege('service_role', c.oid, 'INSERT'))
    +
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace,
     LATERAL pg_catalog.aclexplode(c.relacl) acl
     WHERE n.nspname = 'public' AND c.relacl IS NOT NULL
       AND acl.privilege_type = 'INSERT'
       AND (acl.grantee = 0 OR pg_catalog.pg_get_userbyid(acl.grantee) = 'service_role'))
  INTO v_table_level_inserts;
  IF v_table_level_inserts <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: % unexpected table-level INSERT grant(s) detected', v_table_level_inserts;
  END IF;

  -- 3. Zero view INSERT privileges
  SELECT count(*) INTO v_view_inserts
  FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relkind = 'v'
    AND (pg_catalog.has_table_privilege('service_role', c.oid, 'INSERT')
         OR pg_catalog.has_any_column_privilege('service_role', c.oid, 'INSERT'));
  IF v_view_inserts <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: % unexpected INSERT privilege(s) on views', v_view_inserts;
  END IF;

  -- 4. Zero `public.admin_users` access (table & every column)
  SELECT
    (SELECT count(*) FROM (VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) AS p(priv)
     WHERE pg_catalog.has_table_privilege('service_role', 'public.admin_users', p.priv))
    +
    (SELECT count(*) FROM pg_catalog.pg_attribute a CROSS JOIN (VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('REFERENCES')) AS cp(priv)
     WHERE a.attrelid = 'public.admin_users'::regclass AND a.attnum > 0 AND NOT a.attisdropped
       AND pg_catalog.has_column_privilege('service_role', 'public.admin_users', a.attname, cp.priv))
  INTO v_admin_privs;
  IF v_admin_privs <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: service_role holds % unexpected table/column privilege(s) on public.admin_users', v_admin_privs;
  END IF;

  -- 5. Zero UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER (table, column, inherited, PUBLIC)
  SELECT
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     CROSS JOIN (VALUES ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) AS p(priv)
     WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm')
       AND pg_catalog.has_table_privilege('service_role', c.oid, p.priv))
    +
    (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
     CROSS JOIN (VALUES ('UPDATE'), ('REFERENCES')) AS cp(priv)
     WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm')
       AND pg_catalog.has_any_column_privilege('service_role', c.oid, cp.priv))
  INTO v_forbidden;
  IF v_forbidden <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: service_role holds % forbidden UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER privilege(s)', v_forbidden;
  END IF;

  SELECT count(*) INTO v_inherited_roles
  FROM pg_catalog.pg_auth_members am
  JOIN pg_catalog.pg_roles m ON m.oid = am.member
  WHERE m.rolname = 'service_role';
  IF v_inherited_roles <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: service_role unexpectedly inherits % role membership(s)', v_inherited_roles;
  END IF;

  SELECT count(*) INTO v_public_writes
  FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace,
       LATERAL pg_catalog.aclexplode(c.relacl) acl
  WHERE n.nspname = 'public' AND c.relacl IS NOT NULL
    AND acl.grantee = 0
    AND acl.privilege_type IN ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER');
  IF v_public_writes <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: PUBLIC holds % unexpected write/truncate ACL(s)', v_public_writes;
  END IF;

  -- 6. All 18 tables retain RLS
  SELECT count(*) INTO v_rls_tables
  FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p') AND c.relrowsecurity = true;
  IF v_rls_tables <> 18 THEN
    RAISE EXCEPTION 'ASSERT FAIL: expected 18 RLS-enabled tables, got %', v_rls_tables;
  END IF;

  -- 7. `anon` / `authenticated` / `PUBLIC` ACLs unchanged compared to pre-grant snapshot
  WITH current_acls AS (
    SELECT 'table'::text AS scope, grantee::text, table_name::text, ''::text AS column_name, privilege_type::text
    FROM information_schema.role_table_grants
    WHERE table_schema = 'public' AND grantee IN ('anon', 'authenticated', 'PUBLIC')
    UNION ALL
    SELECT 'column'::text, grantee::text, table_name::text, column_name::text, privilege_type::text
    FROM information_schema.column_privileges
    WHERE table_schema = 'public' AND grantee IN ('anon', 'authenticated', 'PUBLIC')
  ),
  sym_diff AS (
    (SELECT * FROM _stage3_pre_acl_snapshot EXCEPT SELECT * FROM current_acls)
    UNION ALL
    (SELECT * FROM current_acls EXCEPT SELECT * FROM _stage3_pre_acl_snapshot)
  )
  SELECT count(*) INTO v_acl_diff FROM sym_diff;
  IF v_acl_diff <> 0 THEN
    RAISE EXCEPTION 'ASSERT FAIL: anon/authenticated/PUBLIC privileges changed during grant (% diff row(s))', v_acl_diff;
  END IF;
END $$;

COMMIT;
