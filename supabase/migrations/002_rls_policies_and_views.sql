-- ============================================================================
-- Migration: 002_rls_policies_and_views.sql
-- Project:   midhy-portfolio (South Asia - Mumbai / ap-south-1)
-- Target:    Supabase PostgreSQL 15+
-- Notes:     Defines security predicates (`is_admin`, `is_admin_mfa`,
--            `is_media_asset_protected`, `is_storage_object_protected`),
--            configures column-level grants blocking direct publish, deletion,
--            media tampering, or resume activation via client API, enables RLS
--            policies, and creates masked `security_invoker` `v_published_*` views.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. AUTHORIZATION & PROTECTION PREDICATES (Active Allowlist + AAL2 MFA)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.admin_users au
    WHERE au.user_id = auth.uid()
      AND au.is_active = true
  );
$$;

CREATE OR REPLACE FUNCTION public.is_admin_mfa()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT
    public.is_admin()
    AND COALESCE(auth.jwt()->>'aal', '') = 'aal2';
$$;

-- Checks whether a media_assets row is actively referenced by published
-- content, active/pending resumes, or draft links (protects live media).
CREATE OR REPLACE FUNCTION public.is_media_asset_protected(p_media_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    EXISTS (
      SELECT 1 FROM public.projects p
      WHERE p.cover_media_id = p_media_id
         OR p.published_cover_media_id = p_media_id
    )
    OR EXISTS (
      SELECT 1 FROM public.archive_pins ap
      WHERE ap.media_asset_id = p_media_id
         OR ap.published_media_asset_id = p_media_id
    )
    OR EXISTS (
      SELECT 1 FROM public.resume_documents rd
      WHERE rd.media_asset_id = p_media_id
        AND rd.is_active = true
    )
    OR EXISTS (
      SELECT 1 FROM public.media_assets ma
      WHERE ma.id = p_media_id
        AND ma.visibility_scope = 'published'
        AND (
          EXISTS (SELECT 1 FROM public.site_settings s WHERE s.published_data::text LIKE '%' || ma.object_path || '%' OR s.draft_data::text LIKE '%' || ma.object_path || '%')
          OR EXISTS (SELECT 1 FROM public.personal_sections ps WHERE ps.published_data::text LIKE '%' || ma.object_path || '%' OR ps.draft_data::text LIKE '%' || ma.object_path || '%')
          OR EXISTS (SELECT 1 FROM public.projects pr WHERE pr.published_data::text LIKE '%' || ma.object_path || '%' OR pr.draft_data::text LIKE '%' || ma.object_path || '%')
          OR EXISTS (SELECT 1 FROM public.case_studies cs WHERE cs.published_data::text LIKE '%' || ma.object_path || '%' OR cs.draft_data::text LIKE '%' || ma.object_path || '%')
          OR EXISTS (SELECT 1 FROM public.archive_pins ap2 WHERE ap2.published_data::text LIKE '%' || ma.object_path || '%' OR ap2.draft_data::text LIKE '%' || ma.object_path || '%')
          OR EXISTS (SELECT 1 FROM public.seo_metadata sm WHERE sm.published_data::text LIKE '%' || ma.object_path || '%' OR sm.draft_data::text LIKE '%' || ma.object_path || '%')
        )
    );
$$;

-- Storage-layer helper invoked by storage.objects DELETE policies so a live
-- published image or active CV PDF cannot be deleted directly from Storage.
CREATE OR REPLACE FUNCTION public.is_storage_object_protected(p_bucket_id TEXT, p_object_path TEXT)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.media_assets ma
    WHERE ma.bucket_name = p_bucket_id
      AND ma.object_path = p_object_path
      AND (
        public.is_media_asset_protected(ma.id)
        OR EXISTS (
          SELECT 1 FROM public.resume_documents rd
          WHERE rd.media_asset_id = ma.id
            AND rd.is_active = true
        )
      )
  );
$$;

REVOKE ALL ON FUNCTION public.is_admin() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_admin_mfa() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_media_asset_protected(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_storage_object_protected(TEXT, TEXT) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_admin_mfa() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_media_asset_protected(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_storage_object_protected(TEXT, TEXT) TO authenticated;

-- ----------------------------------------------------------------------------
-- 2. ENABLE ROW LEVEL SECURITY ON EVERY TABLE (Idempotent)
-- ----------------------------------------------------------------------------
ALTER TABLE public.admin_users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.media_assets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.resume_documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.site_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.social_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.seo_metadata ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.personal_sections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.impact_metrics ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.experience_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.capability_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tool_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.credential_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.project_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.projects ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.case_studies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.archive_pins ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.content_revisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_audit_logs ENABLE ROW LEVEL SECURITY;

-- ----------------------------------------------------------------------------
-- 3. LOCK DOWN BASE TABLE GRANTS & COLUMN-LEVEL WORKFLOW BOUNDARIES
-- ----------------------------------------------------------------------------
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC, anon, authenticated;

-- 3A. Immutable / Read-Only Governance Tables for `authenticated`
GRANT SELECT ON public.admin_users TO authenticated;
GRANT SELECT ON public.content_revisions TO authenticated;
GRANT SELECT ON public.admin_audit_logs TO authenticated;

-- 3B. Media & Résumé Tables
--     * `media_assets`: client API can SELECT, INSERT new staging/promoted rows,
--       and UPDATE ONLY `alt_text` / `folder` (no bucket/path/URL tampering,
--       no direct DELETE — use `delete_media_asset()` RPC!).
--     * `resume_documents`: client API can SELECT, INSERT (`is_active` defaults
--       to false), UPDATE (`version_label`, `notes`), no direct DELETE or
--       direct `is_active`/`public_url` writes — use `activate_resume()` /
--       `retire_resume()` / `delete_resume_draft()` RPCs!
GRANT SELECT ON public.media_assets TO authenticated;
GRANT INSERT (bucket_name, visibility_scope, object_path, public_url, mime_type, byte_size, width, height, alt_text, folder, uploaded_by) ON public.media_assets TO authenticated;
GRANT UPDATE (alt_text, folder) ON public.media_assets TO authenticated;

GRANT SELECT ON public.resume_documents TO authenticated;
GRANT INSERT (media_asset_id, version_label, notes, uploaded_by) ON public.resume_documents TO authenticated;
GRANT UPDATE (version_label, notes) ON public.resume_documents TO authenticated;

-- 3C. Content Tables — Authenticated Read-Only (`DELETE` Revoked!)
--     Direct `DELETE` is revoked from client roles on ALL content tables so
--     published content can NEVER be deleted without AAL2 `archive_content()`
--     or `delete_content()` workflow RPC checks, snapshots, and audit logging.
GRANT SELECT ON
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
  public.archive_pins
TO authenticated;

-- 3D. Content Tables — Draft-Only Column Grants for `INSERT` & `UPDATE`
GRANT INSERT (draft_data, is_visible, updated_by) ON public.site_settings TO authenticated;
GRANT UPDATE (draft_data, is_visible, updated_by) ON public.site_settings TO authenticated;

GRANT INSERT (sort_order, is_visible, draft_data, updated_by) ON public.social_links TO authenticated;
GRANT UPDATE (sort_order, is_visible, draft_data, updated_by) ON public.social_links TO authenticated;

GRANT INSERT (route_key, is_visible, draft_data, updated_by) ON public.seo_metadata TO authenticated;
GRANT UPDATE (route_key, is_visible, draft_data, updated_by) ON public.seo_metadata TO authenticated;

GRANT INSERT (section_key, sort_order, is_visible, draft_data, updated_by) ON public.personal_sections TO authenticated;
GRANT UPDATE (section_key, sort_order, is_visible, draft_data, updated_by) ON public.personal_sections TO authenticated;

GRANT INSERT (sort_order, is_visible, draft_data, updated_by) ON public.impact_metrics TO authenticated;
GRANT UPDATE (sort_order, is_visible, draft_data, updated_by) ON public.impact_metrics TO authenticated;

GRANT INSERT (sort_order, is_visible, draft_data, updated_by) ON public.experience_items TO authenticated;
GRANT UPDATE (sort_order, is_visible, draft_data, updated_by) ON public.experience_items TO authenticated;

GRANT INSERT (sort_order, is_visible, draft_data, updated_by) ON public.capability_groups TO authenticated;
GRANT UPDATE (sort_order, is_visible, draft_data, updated_by) ON public.capability_groups TO authenticated;

GRANT INSERT (sort_order, is_visible, draft_data, updated_by) ON public.tool_categories TO authenticated;
GRANT UPDATE (sort_order, is_visible, draft_data, updated_by) ON public.tool_categories TO authenticated;

GRANT INSERT (kind, sort_order, is_visible, draft_data, updated_by) ON public.credential_items TO authenticated;
GRANT UPDATE (kind, sort_order, is_visible, draft_data, updated_by) ON public.credential_items TO authenticated;

GRANT INSERT (slug, sort_order, is_visible, draft_data, updated_by) ON public.project_categories TO authenticated;
GRANT UPDATE (slug, sort_order, is_visible, draft_data, updated_by) ON public.project_categories TO authenticated;

GRANT INSERT (slug, category_id, is_featured, is_home_selected, home_sort_order, sort_order, is_visible, cover_media_id, draft_data, updated_by) ON public.projects TO authenticated;
GRANT UPDATE (slug, category_id, is_featured, is_home_selected, home_sort_order, sort_order, is_visible, cover_media_id, draft_data, updated_by) ON public.projects TO authenticated;

GRANT INSERT (project_id, slug, is_visible, draft_data, updated_by) ON public.case_studies TO authenticated;
GRANT UPDATE (slug, is_visible, draft_data, updated_by) ON public.case_studies TO authenticated;

GRANT INSERT (project_id, category_id, media_asset_id, sort_order, is_visible, draft_data, updated_by) ON public.archive_pins TO authenticated;
GRANT UPDATE (project_id, category_id, media_asset_id, sort_order, is_visible, draft_data, updated_by) ON public.archive_pins TO authenticated;

-- 3E. Anonymous (`anon`) Receives ONLY Column-Scoped SELECT on Published Fields
GRANT SELECT (id, status, published_is_visible, published_data, version, published_at) ON public.site_settings TO anon;
GRANT SELECT (id, status, published_is_visible, published_sort_order, published_data) ON public.social_links TO anon;
GRANT SELECT (id, status, published_route_key, published_is_visible, published_data) ON public.seo_metadata TO anon;
GRANT SELECT (id, status, published_section_key, published_sort_order, published_is_visible, published_data, version, published_at) ON public.personal_sections TO anon;
GRANT SELECT (id, status, published_sort_order, published_is_visible, published_data) ON public.impact_metrics TO anon;
GRANT SELECT (id, status, published_sort_order, published_is_visible, published_data) ON public.experience_items TO anon;
GRANT SELECT (id, status, published_sort_order, published_is_visible, published_data) ON public.capability_groups TO anon;
GRANT SELECT (id, status, published_sort_order, published_is_visible, published_data) ON public.tool_categories TO anon;
GRANT SELECT (id, status, published_kind, published_sort_order, published_is_visible, published_data) ON public.credential_items TO anon;
GRANT SELECT (id, status, published_slug, published_sort_order, published_is_visible, published_data) ON public.project_categories TO anon;
GRANT SELECT (id, status, published_slug, published_category_id, published_is_featured, published_is_home_selected, published_home_sort_order, published_sort_order, published_is_visible, published_cover_media_id, published_data, version, published_at) ON public.projects TO anon;
GRANT SELECT (id, project_id, status, published_slug, published_is_visible, published_data, version, published_at) ON public.case_studies TO anon;
GRANT SELECT (id, status, published_project_id, published_category_id, published_media_asset_id, published_sort_order, published_is_visible, published_data) ON public.archive_pins TO anon;
GRANT SELECT (id, version_label, public_url, is_active, created_at) ON public.resume_documents TO anon;
GRANT SELECT (id, bucket_name, visibility_scope, object_path, public_url, width, height, alt_text) ON public.media_assets TO anon;

-- ----------------------------------------------------------------------------
-- 4. ADMIN ALLOWLIST, REVISIONS & IMMUTABLE AUDIT LOG POLICIES
-- ----------------------------------------------------------------------------
CREATE POLICY "admin_users_select_self"
ON public.admin_users FOR SELECT TO authenticated
USING (auth.uid() = user_id AND is_active = true);

CREATE POLICY "revisions_admin_select"
ON public.content_revisions FOR SELECT TO authenticated
USING (public.is_admin_mfa());

CREATE POLICY "audit_logs_admin_select"
ON public.admin_audit_logs FOR SELECT TO authenticated
USING (public.is_admin_mfa());

-- ----------------------------------------------------------------------------
-- 5. MEDIA & RÉSUMÉ POLICIES (Published Public vs Private Draft Isolation)
-- ----------------------------------------------------------------------------
CREATE POLICY "media_public_published_read"
ON public.media_assets FOR SELECT TO anon
USING (visibility_scope IN ('published', 'resume'));

CREATE POLICY "media_auth_read"
ON public.media_assets FOR SELECT TO authenticated
USING (public.is_admin_mfa());

CREATE POLICY "media_admin_insert"
ON public.media_assets FOR INSERT TO authenticated
WITH CHECK (public.is_admin_mfa());

-- Direct client updates are permitted only on non-protected draft media metadata;
-- referenced published assets and active resumes remain immutable at the DB layer.
CREATE POLICY "media_admin_update_meta"
ON public.media_assets FOR UPDATE TO authenticated
USING (public.is_admin_mfa() AND NOT public.is_media_asset_protected(id))
WITH CHECK (public.is_admin_mfa());

CREATE POLICY "resume_public_active_read"
ON public.resume_documents FOR SELECT TO anon
USING (is_active = true AND public_url IS NOT NULL);

CREATE POLICY "resume_auth_read"
ON public.resume_documents FOR SELECT TO authenticated
USING (public.is_admin_mfa());

CREATE POLICY "resume_admin_write"
ON public.resume_documents FOR ALL TO authenticated
USING (public.is_admin_mfa())
WITH CHECK (public.is_admin_mfa());

-- ----------------------------------------------------------------------------
-- 6. CONTENT TABLES RLS POLICIES
-- ----------------------------------------------------------------------------
CREATE POLICY "site_settings_anon_read" ON public.site_settings FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "site_settings_auth_read" ON public.site_settings FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "site_settings_admin_write" ON public.site_settings FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "social_links_anon_read" ON public.social_links FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "social_links_auth_read" ON public.social_links FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "social_links_admin_write" ON public.social_links FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "seo_metadata_anon_read" ON public.seo_metadata FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "seo_metadata_auth_read" ON public.seo_metadata FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "seo_metadata_admin_write" ON public.seo_metadata FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "personal_sections_anon_read" ON public.personal_sections FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "personal_sections_auth_read" ON public.personal_sections FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "personal_sections_admin_write" ON public.personal_sections FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "impact_metrics_anon_read" ON public.impact_metrics FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "impact_metrics_auth_read" ON public.impact_metrics FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "impact_metrics_admin_write" ON public.impact_metrics FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "experience_items_anon_read" ON public.experience_items FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "experience_items_auth_read" ON public.experience_items FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "experience_items_admin_write" ON public.experience_items FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "capability_groups_anon_read" ON public.capability_groups FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "capability_groups_auth_read" ON public.capability_groups FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "capability_groups_admin_write" ON public.capability_groups FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "tool_categories_anon_read" ON public.tool_categories FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "tool_categories_auth_read" ON public.tool_categories FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "tool_categories_admin_write" ON public.tool_categories FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "credential_items_anon_read" ON public.credential_items FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "credential_items_auth_read" ON public.credential_items FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "credential_items_admin_write" ON public.credential_items FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "project_categories_anon_read" ON public.project_categories FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "project_categories_auth_read" ON public.project_categories FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "project_categories_admin_write" ON public.project_categories FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "projects_anon_read" ON public.projects FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "projects_auth_read" ON public.projects FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "projects_admin_write" ON public.projects FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "case_studies_anon_read" ON public.case_studies FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "case_studies_auth_read" ON public.case_studies FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "case_studies_admin_write" ON public.case_studies FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

CREATE POLICY "archive_pins_anon_read" ON public.archive_pins FOR SELECT TO anon
  USING (status = 'published' AND published_is_visible = true AND published_data IS NOT NULL);
CREATE POLICY "archive_pins_auth_read" ON public.archive_pins FOR SELECT TO authenticated
  USING (public.is_admin_mfa());
CREATE POLICY "archive_pins_admin_write" ON public.archive_pins FOR ALL TO authenticated
  USING (public.is_admin_mfa()) WITH CHECK (public.is_admin_mfa());

-- ----------------------------------------------------------------------------
-- 7. PUBLIC READ-ONLY VIEWS (SECURITY INVOKER — ZERO DRAFT DATA/METADATA)
-- ----------------------------------------------------------------------------
CREATE VIEW public.v_published_site_settings WITH (security_invoker = true) AS
SELECT id, published_data AS data, version, published_at
FROM public.site_settings
WHERE status = 'published' AND published_is_visible = true AND published_data IS NOT NULL;

CREATE VIEW public.v_published_social_links WITH (security_invoker = true) AS
SELECT id, published_sort_order AS sort_order, published_data AS data
FROM public.social_links
WHERE status = 'published' AND published_is_visible = true AND published_data IS NOT NULL
ORDER BY published_sort_order ASC;

CREATE VIEW public.v_published_seo_metadata WITH (security_invoker = true) AS
SELECT id, published_route_key AS route_key, published_data AS data
FROM public.seo_metadata
WHERE status = 'published' AND published_is_visible = true AND published_data IS NOT NULL AND published_route_key IS NOT NULL;

CREATE VIEW public.v_published_personal_sections WITH (security_invoker = true) AS
SELECT id, published_section_key AS section_key, published_sort_order AS sort_order, published_data AS data, version, published_at
FROM public.personal_sections
WHERE status = 'published' AND published_is_visible = true AND published_data IS NOT NULL AND published_section_key IS NOT NULL
ORDER BY published_sort_order ASC;

CREATE VIEW public.v_published_impact_metrics WITH (security_invoker = true) AS
SELECT id, published_sort_order AS sort_order, published_data AS data
FROM public.impact_metrics
WHERE status = 'published' AND published_is_visible = true AND published_data IS NOT NULL
ORDER BY published_sort_order ASC;

CREATE VIEW public.v_published_experience_items WITH (security_invoker = true) AS
SELECT id, published_sort_order AS sort_order, published_data AS data
FROM public.experience_items
WHERE status = 'published' AND published_is_visible = true AND published_data IS NOT NULL
ORDER BY published_sort_order ASC;

CREATE VIEW public.v_published_capability_groups WITH (security_invoker = true) AS
SELECT id, published_sort_order AS sort_order, published_data AS data
FROM public.capability_groups
WHERE status = 'published' AND published_is_visible = true AND published_data IS NOT NULL
ORDER BY published_sort_order ASC;

CREATE VIEW public.v_published_tool_categories WITH (security_invoker = true) AS
SELECT id, published_sort_order AS sort_order, published_data AS data
FROM public.tool_categories
WHERE status = 'published' AND published_is_visible = true AND published_data IS NOT NULL
ORDER BY published_sort_order ASC;

CREATE VIEW public.v_published_credential_items WITH (security_invoker = true) AS
SELECT id, published_kind AS kind, published_sort_order AS sort_order, published_data AS data
FROM public.credential_items
WHERE status = 'published' AND published_is_visible = true AND published_data IS NOT NULL AND published_kind IS NOT NULL
ORDER BY published_sort_order ASC;

CREATE VIEW public.v_published_project_categories WITH (security_invoker = true) AS
SELECT id, published_slug AS slug, published_sort_order AS sort_order, published_data AS data
FROM public.project_categories
WHERE status = 'published' AND published_is_visible = true AND published_data IS NOT NULL AND published_slug IS NOT NULL
ORDER BY published_sort_order ASC;

CREATE VIEW public.v_published_projects WITH (security_invoker = true) AS
SELECT
  p.id,
  p.published_slug AS slug,
  CASE
    WHEN pc.status = 'published' AND pc.published_is_visible = true THEN p.published_category_id
    ELSE NULL
  END AS category_id,
  p.published_is_featured AS is_featured,
  p.published_is_home_selected AS is_home_selected,
  p.published_home_sort_order AS home_sort_order,
  p.published_sort_order AS sort_order,
  CASE
    WHEN ma.visibility_scope = 'published' THEN p.published_cover_media_id
    ELSE NULL
  END AS cover_media_id,
  p.published_data AS data,
  p.version,
  p.published_at
FROM public.projects p
LEFT JOIN public.project_categories pc ON pc.id = p.published_category_id
LEFT JOIN public.media_assets ma ON ma.id = p.published_cover_media_id
WHERE p.status = 'published'
  AND p.published_is_visible = true
  AND p.published_data IS NOT NULL
  AND p.published_slug IS NOT NULL
ORDER BY p.published_sort_order ASC;

CREATE VIEW public.v_published_case_studies WITH (security_invoker = true) AS
SELECT
  cs.id,
  cs.project_id,
  cs.published_slug AS slug,
  cs.published_data AS data,
  cs.version,
  cs.published_at
FROM public.case_studies cs
INNER JOIN public.projects p ON p.id = cs.project_id
WHERE cs.status = 'published'
  AND cs.published_is_visible = true
  AND cs.published_data IS NOT NULL
  AND cs.published_slug IS NOT NULL
  AND p.status = 'published'
  AND p.published_is_visible = true;

CREATE VIEW public.v_published_archive_pins WITH (security_invoker = true) AS
SELECT
  ap.id,
  CASE
    WHEN p.status = 'published' AND p.published_is_visible = true THEN ap.published_project_id
    ELSE NULL
  END AS project_id,
  CASE
    WHEN pc.status = 'published' AND pc.published_is_visible = true THEN ap.published_category_id
    ELSE NULL
  END AS category_id,
  CASE
    WHEN ma.visibility_scope = 'published' THEN ap.published_media_asset_id
    ELSE NULL
  END AS media_asset_id,
  ap.published_sort_order AS sort_order,
  ap.published_data AS data
FROM public.archive_pins ap
LEFT JOIN public.projects p ON p.id = ap.published_project_id
LEFT JOIN public.project_categories pc ON pc.id = ap.published_category_id
LEFT JOIN public.media_assets ma ON ma.id = ap.published_media_asset_id
WHERE ap.status = 'published'
  AND ap.published_is_visible = true
  AND ap.published_data IS NOT NULL
ORDER BY ap.published_sort_order ASC;

CREATE VIEW public.v_published_active_resume WITH (security_invoker = true) AS
SELECT id, version_label, public_url, created_at
FROM public.resume_documents
WHERE is_active = true AND public_url IS NOT NULL
LIMIT 1;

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
