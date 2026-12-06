-- ============================================================================
-- Migration: 001_initial_schema.sql
-- Project:   midhy-portfolio (South Asia - Mumbai / ap-south-1)
-- Target:    Supabase PostgreSQL 15+
-- Notes:     Defines normalized tables, constraints, RESTRICT foreign keys on
--            published references, metadata snapshots, dirty-draft/DML audit
--            triggers, and fail-closed default security prior to 002.
-- ============================================================================

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- Trigger Functions: Timestamps, Draft Change Tracking & DML Audit Logging
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.handle_draft_dirty_flag()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_ctx TEXT := current_setting('app.cms_rpc_action', true);
  v_ignored CONSTANT TEXT[] := ARRAY[
    'updated_at', 'updated_by', 'has_unpublished_changes',
    'published_at', 'version', 'status', 'published_data',
    'published_slug', 'published_route_key', 'published_section_key',
    'published_kind', 'published_category_id', 'published_project_id',
    'published_cover_media_id', 'published_media_asset_id',
    'published_is_featured', 'published_is_home_selected',
    'published_home_sort_order', 'published_sort_order',
    'published_is_visible'
  ];
BEGIN
  IF v_ctx IN ('publish', 'discard_draft', 'archive') THEN
    RETURN NEW;
  END IF;

  IF (to_jsonb(NEW) - v_ignored) IS DISTINCT FROM (to_jsonb(OLD) - v_ignored) THEN
    NEW.has_unpublished_changes = true;
  END IF;

  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.audit_content_dml()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_ctx TEXT := current_setting('app.cms_rpc_action', true);
  v_actor UUID := auth.uid();
  v_action TEXT;
  v_entity_id TEXT;
BEGIN
  -- Workflow RPCs emit rich contextual audit logs; skip duplicate row logs.
  IF v_ctx IS NOT NULL AND v_ctx <> '' THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  -- Skip non-user seed/migration scripts when no authenticated actor exists.
  IF v_actor IS NULL THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  IF TG_OP = 'INSERT' THEN
    v_action := 'create';
    v_entity_id := NEW.id::text;
  ELSIF TG_OP = 'UPDATE' THEN
    v_action := 'update_draft';
    v_entity_id := NEW.id::text;
  ELSIF TG_OP = 'DELETE' THEN
    v_action := 'delete';
    v_entity_id := OLD.id::text;
  END IF;

  INSERT INTO public.admin_audit_logs (
    actor_user_id,
    action,
    entity_type,
    entity_id,
    metadata
  )
  VALUES (
    v_actor,
    v_action,
    TG_TABLE_NAME,
    v_entity_id,
    jsonb_build_object('source', 'direct_dml', 'op', TG_OP)
  );

  RETURN COALESCE(NEW, OLD);
END;
$$;

-- ----------------------------------------------------------------------------
-- 0. ADMIN IDENTITY ALLOWLIST
-- ----------------------------------------------------------------------------
CREATE TABLE public.admin_users (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email TEXT NOT NULL UNIQUE CHECK (email ~* '^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$'),
  display_name TEXT NOT NULL DEFAULT 'Midhun M.' CHECK (char_length(display_name) BETWEEN 1 AND 80),
  role TEXT NOT NULL DEFAULT 'owner' CHECK (role = 'owner'),
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_admin_users_updated_at
  BEFORE UPDATE ON public.admin_users
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- ----------------------------------------------------------------------------
-- 1. MEDIA METADATA & RÉSUMÉ DOCUMENTS
-- ----------------------------------------------------------------------------
CREATE TABLE public.media_assets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  bucket_name TEXT NOT NULL CHECK (
    bucket_name IN (
      'portfolio-media-published',
      'portfolio-media-drafts',
      'portfolio-resumes',
      'portfolio-resumes-drafts'
    )
  ),
  visibility_scope TEXT NOT NULL DEFAULT 'draft' CHECK (
    visibility_scope IN ('published', 'draft', 'resume', 'resume_draft')
  ),
  object_path TEXT NOT NULL UNIQUE CHECK (char_length(object_path) BETWEEN 3 AND 300),
  public_url TEXT CHECK (public_url IS NULL OR public_url ~ '^https://'),
  mime_type TEXT NOT NULL CHECK (
    mime_type IN ('image/png', 'image/jpeg', 'image/webp', 'image/avif', 'application/pdf')
  ),
  byte_size INTEGER NOT NULL CHECK (byte_size > 0 AND byte_size <= 10485760),
  width INTEGER CHECK (width IS NULL OR (width > 0 AND width <= 12000)),
  height INTEGER CHECK (height IS NULL OR (height > 0 AND height <= 12000)),
  alt_text TEXT NOT NULL DEFAULT '' CHECK (char_length(alt_text) <= 240),
  folder TEXT NOT NULL DEFAULT 'general' CHECK (folder ~ '^[a-z0-9/_-]+$'),
  uploaded_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_media_bucket_scope_mime CHECK (
    (
      bucket_name = 'portfolio-media-published'
      AND visibility_scope = 'published'
      AND mime_type <> 'application/pdf'
      AND byte_size <= 5242880
    )
    OR (
      bucket_name = 'portfolio-media-drafts'
      AND visibility_scope = 'draft'
      AND mime_type <> 'application/pdf'
      AND byte_size <= 5242880
    )
    OR (
      bucket_name = 'portfolio-resumes'
      AND visibility_scope = 'resume'
      AND mime_type = 'application/pdf'
      AND byte_size <= 10485760
    )
    OR (
      bucket_name = 'portfolio-resumes-drafts'
      AND visibility_scope = 'resume_draft'
      AND mime_type = 'application/pdf'
      AND byte_size <= 10485760
    )
  )
);

CREATE TRIGGER trg_media_assets_updated_at
  BEFORE UPDATE ON public.media_assets
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

CREATE TABLE public.resume_documents (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  media_asset_id UUID NOT NULL REFERENCES public.media_assets(id) ON DELETE RESTRICT,
  version_label TEXT NOT NULL CHECK (char_length(version_label) BETWEEN 1 AND 60),
  public_url TEXT CHECK (public_url IS NULL OR public_url ~ '^https://'),
  is_active BOOLEAN NOT NULL DEFAULT false,
  retired_at TIMESTAMPTZ,
  notes TEXT NOT NULL DEFAULT '' CHECK (char_length(notes) <= 240),
  uploaded_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_active_resume_requires_url CHECK (
    is_active = false OR public_url IS NOT NULL
  )
);

CREATE UNIQUE INDEX idx_resume_single_active
  ON public.resume_documents (is_active)
  WHERE is_active = true;

CREATE TRIGGER trg_resume_documents_updated_at
  BEFORE UPDATE ON public.resume_documents
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- ----------------------------------------------------------------------------
-- 2. SITE SETTINGS, SOCIAL LINKS & ROUTE SEO
-- ----------------------------------------------------------------------------
CREATE TABLE public.site_settings (
  id INTEGER PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published')),
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_site_settings_draft_obj CHECK (jsonb_typeof(draft_data) = 'object')
);

CREATE TRIGGER trg_site_settings_dirty
  BEFORE UPDATE ON public.site_settings
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_site_settings_updated_at
  BEFORE UPDATE ON public.site_settings
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

CREATE TABLE public.social_links (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sort_order INTEGER NOT NULL DEFAULT 0,
  published_sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_social_draft_shape CHECK (
    jsonb_typeof(draft_data) = 'object'
    AND (draft_data ? 'label')
    AND (draft_data ? 'url')
    AND (draft_data->>'url') ~ '^https://'
  )
);

CREATE TRIGGER trg_social_links_dirty
  BEFORE UPDATE ON public.social_links
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_social_links_updated_at
  BEFORE UPDATE ON public.social_links
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

CREATE TABLE public.seo_metadata (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  route_key TEXT NOT NULL UNIQUE CHECK (route_key ~ '^/[a-z0-9:/_-]*$'),
  published_route_key TEXT UNIQUE CHECK (
    published_route_key IS NULL OR published_route_key ~ '^/[a-z0-9:/_-]*$'
  ),
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published')),
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_seo_draft_shape CHECK (
    jsonb_typeof(draft_data) = 'object'
    AND char_length(COALESCE(draft_data->>'meta_title', '')) BETWEEN 1 AND 80
    AND char_length(COALESCE(draft_data->>'meta_description', '')) <= 200
  )
);

CREATE TRIGGER trg_seo_metadata_dirty
  BEFORE UPDATE ON public.seo_metadata
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_seo_metadata_updated_at
  BEFORE UPDATE ON public.seo_metadata
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- ----------------------------------------------------------------------------
-- 3. PERSONAL SECTIONS & IMPACT METRICS
-- ----------------------------------------------------------------------------
CREATE TABLE public.personal_sections (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  section_key TEXT NOT NULL UNIQUE CHECK (
    section_key IN (
      'hero', 'statement', 'identity', 'philosophy',
      'legacy', 'career_bridge', 'about_hero', 'about_story',
      'works_hero', 'works_bridge', 'archive_hero'
    )
  ),
  published_section_key TEXT UNIQUE CHECK (
    published_section_key IS NULL OR published_section_key IN (
      'hero', 'statement', 'identity', 'philosophy',
      'legacy', 'career_bridge', 'about_hero', 'about_story',
      'works_hero', 'works_bridge', 'archive_hero'
    )
  ),
  sort_order INTEGER NOT NULL DEFAULT 0,
  published_sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_personal_sections_obj CHECK (jsonb_typeof(draft_data) = 'object')
);

CREATE TRIGGER trg_personal_sections_dirty
  BEFORE UPDATE ON public.personal_sections
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_personal_sections_updated_at
  BEFORE UPDATE ON public.personal_sections
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

CREATE TABLE public.impact_metrics (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sort_order INTEGER NOT NULL DEFAULT 0,
  published_sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_impact_metrics_shape CHECK (
    jsonb_typeof(draft_data) = 'object'
    AND char_length(COALESCE(draft_data->>'value', '')) BETWEEN 1 AND 32
    AND char_length(COALESCE(draft_data->>'label', '')) BETWEEN 2 AND 160
  )
);

CREATE TRIGGER trg_impact_metrics_dirty
  BEFORE UPDATE ON public.impact_metrics
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_impact_metrics_updated_at
  BEFORE UPDATE ON public.impact_metrics
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- ----------------------------------------------------------------------------
-- 4. EXPERIENCE, CAPABILITIES, TOOLS & CREDENTIALS
-- ----------------------------------------------------------------------------
CREATE TABLE public.experience_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sort_order INTEGER NOT NULL DEFAULT 0,
  published_sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_experience_shape CHECK (
    jsonb_typeof(draft_data) = 'object'
    AND char_length(COALESCE(draft_data->>'company', '')) BETWEEN 1 AND 120
    AND char_length(COALESCE(draft_data->>'role', '')) BETWEEN 1 AND 120
    AND char_length(COALESCE(draft_data->>'period', '')) BETWEEN 1 AND 60
  )
);

CREATE TRIGGER trg_experience_dirty
  BEFORE UPDATE ON public.experience_items
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_experience_updated_at
  BEFORE UPDATE ON public.experience_items
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

CREATE TABLE public.capability_groups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sort_order INTEGER NOT NULL DEFAULT 0,
  published_sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_capability_shape CHECK (
    jsonb_typeof(draft_data) = 'object'
    AND char_length(COALESCE(draft_data->>'category', '')) BETWEEN 1 AND 80
  )
);

CREATE TRIGGER trg_capability_dirty
  BEFORE UPDATE ON public.capability_groups
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_capability_updated_at
  BEFORE UPDATE ON public.capability_groups
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

CREATE TABLE public.tool_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sort_order INTEGER NOT NULL DEFAULT 0,
  published_sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_tool_category_shape CHECK (
    jsonb_typeof(draft_data) = 'object'
    AND char_length(COALESCE(draft_data->>'title', '')) BETWEEN 1 AND 60
    AND jsonb_typeof(draft_data->'items') = 'array'
  )
);

CREATE TRIGGER trg_tool_categories_dirty
  BEFORE UPDATE ON public.tool_categories
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_tool_categories_updated_at
  BEFORE UPDATE ON public.tool_categories
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

CREATE TABLE public.credential_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  kind TEXT NOT NULL CHECK (kind IN ('achievement', 'education', 'certification', 'language')),
  published_kind TEXT CHECK (
    published_kind IS NULL OR published_kind IN ('achievement', 'education', 'certification', 'language')
  ),
  sort_order INTEGER NOT NULL DEFAULT 0,
  published_sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_credential_shape CHECK (jsonb_typeof(draft_data) = 'object')
);

CREATE TRIGGER trg_credentials_dirty
  BEFORE UPDATE ON public.credential_items
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_credentials_updated_at
  BEFORE UPDATE ON public.credential_items
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- ----------------------------------------------------------------------------
-- 5. PROJECTS, CASE STUDIES & ARCHIVE PINS (RESTRICT FKs ON PUBLISHED REFS)
-- ----------------------------------------------------------------------------
CREATE TABLE public.project_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9-]+$' AND char_length(slug) <= 40),
  published_slug TEXT UNIQUE CHECK (
    published_slug IS NULL OR (published_slug ~ '^[a-z0-9-]+$' AND char_length(published_slug) <= 40)
  ),
  sort_order INTEGER NOT NULL DEFAULT 0,
  published_sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_project_cat_shape CHECK (
    jsonb_typeof(draft_data) = 'object'
    AND char_length(COALESCE(draft_data->>'label', '')) BETWEEN 1 AND 50
  )
);

CREATE TRIGGER trg_project_cat_dirty
  BEFORE UPDATE ON public.project_categories
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_project_cat_updated_at
  BEFORE UPDATE ON public.project_categories
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

CREATE TABLE public.projects (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9-]+$' AND char_length(slug) BETWEEN 2 AND 100),
  published_slug TEXT UNIQUE CHECK (
    published_slug IS NULL OR (published_slug ~ '^[a-z0-9-]+$' AND char_length(published_slug) BETWEEN 2 AND 100)
  ),
  category_id UUID REFERENCES public.project_categories(id) ON DELETE SET NULL,
  published_category_id UUID REFERENCES public.project_categories(id) ON DELETE RESTRICT,
  is_featured BOOLEAN NOT NULL DEFAULT false,
  published_is_featured BOOLEAN NOT NULL DEFAULT false,
  is_home_selected BOOLEAN NOT NULL DEFAULT false,
  published_is_home_selected BOOLEAN NOT NULL DEFAULT false,
  home_sort_order INTEGER NOT NULL DEFAULT 0,
  published_home_sort_order INTEGER NOT NULL DEFAULT 0,
  sort_order INTEGER NOT NULL DEFAULT 0,
  published_sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  cover_media_id UUID REFERENCES public.media_assets(id) ON DELETE SET NULL,
  published_cover_media_id UUID REFERENCES public.media_assets(id) ON DELETE RESTRICT,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_project_draft_shape CHECK (
    jsonb_typeof(draft_data) = 'object'
    AND char_length(COALESCE(draft_data->>'title', '')) BETWEEN 1 AND 140
    AND (draft_data->>'theme') IN ('dark', 'terracotta', 'stone')
  )
);

CREATE UNIQUE INDEX idx_projects_single_draft_featured
  ON public.projects (is_featured)
  WHERE is_featured = true AND status <> 'archived';

CREATE UNIQUE INDEX idx_projects_single_published_featured
  ON public.projects (published_is_featured)
  WHERE published_is_featured = true AND status = 'published';

CREATE TRIGGER trg_projects_dirty
  BEFORE UPDATE ON public.projects
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_projects_updated_at
  BEFORE UPDATE ON public.projects
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

CREATE TABLE public.case_studies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  -- ON DELETE RESTRICT prevents accidental parent project deletes silently wiping case studies
  project_id UUID NOT NULL UNIQUE REFERENCES public.projects(id) ON DELETE RESTRICT,
  slug TEXT NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9-]+$' AND char_length(slug) BETWEEN 2 AND 100),
  published_slug TEXT UNIQUE CHECK (
    published_slug IS NULL OR (published_slug ~ '^[a-z0-9-]+$' AND char_length(published_slug) BETWEEN 2 AND 100)
  ),
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_case_study_shape CHECK (
    jsonb_typeof(draft_data) = 'object'
    AND jsonb_typeof(draft_data->'facts') = 'object'
    AND jsonb_typeof(draft_data->'chapters') = 'array'
  )
);

CREATE TRIGGER trg_case_studies_dirty
  BEFORE UPDATE ON public.case_studies
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_case_studies_updated_at
  BEFORE UPDATE ON public.case_studies
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

CREATE TABLE public.archive_pins (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id UUID REFERENCES public.projects(id) ON DELETE SET NULL,
  published_project_id UUID REFERENCES public.projects(id) ON DELETE RESTRICT,
  category_id UUID REFERENCES public.project_categories(id) ON DELETE SET NULL,
  published_category_id UUID REFERENCES public.project_categories(id) ON DELETE RESTRICT,
  media_asset_id UUID REFERENCES public.media_assets(id) ON DELETE SET NULL,
  published_media_asset_id UUID REFERENCES public.media_assets(id) ON DELETE RESTRICT,
  sort_order INTEGER NOT NULL DEFAULT 0,
  published_sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  published_is_visible BOOLEAN NOT NULL DEFAULT false,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
  published_at TIMESTAMPTZ,
  updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_archive_pin_shape CHECK (
    jsonb_typeof(draft_data) = 'object'
    AND char_length(COALESCE(draft_data->>'title', '')) BETWEEN 1 AND 140
  )
);

CREATE TRIGGER trg_archive_pins_dirty
  BEFORE UPDATE ON public.archive_pins
  FOR EACH ROW EXECUTE FUNCTION public.handle_draft_dirty_flag();

CREATE TRIGGER trg_archive_pins_updated_at
  BEFORE UPDATE ON public.archive_pins
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- ----------------------------------------------------------------------------
-- 6. VERSIONING REVISIONS & IMMUTABLE AUDIT LOGS
-- ----------------------------------------------------------------------------
CREATE TABLE public.content_revisions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_type TEXT NOT NULL CHECK (char_length(entity_type) BETWEEN 1 AND 60),
  entity_id TEXT NOT NULL CHECK (char_length(entity_id) BETWEEN 1 AND 120),
  version_number INTEGER NOT NULL CHECK (version_number >= 1),
  snapshot_json JSONB NOT NULL,
  metadata_snapshot JSONB NOT NULL DEFAULT '{}'::jsonb,
  change_note TEXT NOT NULL DEFAULT '' CHECK (char_length(change_note) <= 240),
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.admin_audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  action TEXT NOT NULL CHECK (
    action IN (
      'login', 'logout', 'create', 'update_draft', 'publish', 'unpublish',
      'archive', 'discard_draft', 'delete', 'restore_revision', 'reorder',
      'media_upload', 'media_promote', 'media_delete', 'resume_activate',
      'resume_retire', 'seo_update', 'settings_update'
    )
  ),
  entity_type TEXT NOT NULL CHECK (char_length(entity_type) BETWEEN 1 AND 60),
  entity_id TEXT,
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Attach automatic DML audit triggers to every editable CMS table
CREATE TRIGGER trg_site_settings_audit AFTER INSERT OR UPDATE OR DELETE ON public.site_settings FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_social_links_audit AFTER INSERT OR UPDATE OR DELETE ON public.social_links FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_seo_metadata_audit AFTER INSERT OR UPDATE OR DELETE ON public.seo_metadata FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_personal_sections_audit AFTER INSERT OR UPDATE OR DELETE ON public.personal_sections FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_impact_metrics_audit AFTER INSERT OR UPDATE OR DELETE ON public.impact_metrics FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_experience_items_audit AFTER INSERT OR UPDATE OR DELETE ON public.experience_items FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_capability_groups_audit AFTER INSERT OR UPDATE OR DELETE ON public.capability_groups FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_tool_categories_audit AFTER INSERT OR UPDATE OR DELETE ON public.tool_categories FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_credential_items_audit AFTER INSERT OR UPDATE OR DELETE ON public.credential_items FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_project_categories_audit AFTER INSERT OR UPDATE OR DELETE ON public.project_categories FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_projects_audit AFTER INSERT OR UPDATE OR DELETE ON public.projects FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_case_studies_audit AFTER INSERT OR UPDATE OR DELETE ON public.case_studies FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();
CREATE TRIGGER trg_archive_pins_audit AFTER INSERT OR UPDATE OR DELETE ON public.archive_pins FOR EACH ROW EXECUTE FUNCTION public.audit_content_dml();

-- ----------------------------------------------------------------------------
-- 7. PERFORMANCE INDEXES (Published Query Paths)
-- ----------------------------------------------------------------------------
CREATE INDEX idx_social_links_order ON public.social_links (status, published_is_visible, published_sort_order);
CREATE INDEX idx_impact_metrics_order ON public.impact_metrics (status, published_is_visible, published_sort_order);
CREATE INDEX idx_experience_order ON public.experience_items (status, published_is_visible, published_sort_order);
CREATE INDEX idx_capability_order ON public.capability_groups (status, published_is_visible, published_sort_order);
CREATE INDEX idx_tool_categories_order ON public.tool_categories (status, published_is_visible, published_sort_order);
CREATE INDEX idx_credentials_kind_order ON public.credential_items (published_kind, status, published_is_visible, published_sort_order);
CREATE INDEX idx_projects_pub_order ON public.projects (status, published_is_visible, published_sort_order);
CREATE INDEX idx_projects_home_selected ON public.projects (published_is_home_selected, published_home_sort_order)
  WHERE status = 'published' AND published_is_visible = true;
CREATE INDEX idx_archive_pins_order ON public.archive_pins (status, published_is_visible, published_sort_order);
CREATE INDEX idx_archive_pins_project ON public.archive_pins (published_project_id) WHERE published_project_id IS NOT NULL;
CREATE INDEX idx_revisions_lookup ON public.content_revisions (entity_type, entity_id, version_number DESC);
CREATE INDEX idx_audit_logs_recent ON public.admin_audit_logs (created_at DESC);

-- ----------------------------------------------------------------------------
-- 8. FAIL-CLOSED SECURITY BASELINE PRIOR TO MIGRATION 002
--    Prevents Supabase default schema grants from exposing any table or
--    function via PostgREST even during the window between 001 and 002.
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

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC, anon, authenticated;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated;

COMMIT;
