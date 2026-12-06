# Phase 5 — Supabase PostgreSQL Schema, Storage & Draft/Publish Architecture

**Database Engine**: PostgreSQL 15+ (Supabase Managed Postgres)  
**Primary Design Goal**: Strict separation between **unpublished draft work** (`draft_*`) and **live public content** (`published_*`), enforced directly at the database row & view layer with full audit history and referential integrity.

---

## 1. Draft vs. Published Isolation Model

**Recommended Pattern for a Single-Admin Portfolio**: **Dual-Payload Columns + Read-Only Published Public Views (`published_*`)**:
- Every editable content entity (`site_settings`, `personal_sections`, `projects`, `case_studies`, `archive_pins`, `experience_items`, `capability_groups`, `tool_categories`, `credential_items`) stores:
  - `status`: `'draft' | 'published' | 'archived'`
  - `is_visible`: `BOOLEAN NOT NULL DEFAULT true`
  - `draft_data` (or mutable working columns + `published_snapshot JSONB`)
  - `published_data`: JSONB snapshot representing the **exact approved public state**
  - `has_unpublished_changes`: `BOOLEAN NOT NULL DEFAULT false`
  - `version`: `INTEGER NOT NULL DEFAULT 1`
  - `published_at`, `updated_at`, `updated_by`
- **Why Dual-Payload + Published Views?**:
  1. Editing an already-published Case Study updates `draft_data` ONLY—live visitors keep seeing the untouched `published_data` until you explicitly click **Publish** (invoking `publish_entity(table_name, record_id)` RPC!).
  2. Public frontend queries select strictly from **`published_*` database views** or `published_data` columns, where RLS denies anonymous roles access to any unpublished row (`status <> 'published' OR is_visible = false`) and strips `draft_data` from public views!

---

## 2. Entity-Relationship Overview

```text
auth.users ──1:1──► admin_users
auth.users ──1:N──► admin_audit_logs / content_revisions

media_assets (Storage metadata)
   ├── referenced by ──► personal_sections (hero portrait, identity frames, principle images)
   ├── referenced by ──► projects (cover media)
   └── referenced by ──► case_studies (hero cover + chapter gallery)

projects (1) ──1:1──► case_studies (draft_data / published_data)
projects (1) ──0:N──► archive_pins (project_id nullable FK)
```

---

## 3. Core PostgreSQL Schema DDL (Proposed Migration Reference)

```sql
-- =====================================================================
-- 0. ADMIN IDENTITY & HELPER FUNCTIONS
-- =====================================================================
CREATE TABLE public.admin_users (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email TEXT NOT NULL UNIQUE,
  role TEXT NOT NULL DEFAULT 'owner' CHECK (role = 'owner'),
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Fast SQL authorization predicate evaluated cleanly inside RLS policies
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.admin_users au
    WHERE au.user_id = auth.uid()
      AND au.is_active = true
  );
$$;

-- =====================================================================
-- 1. MEDIA METADATA & RÉSUMÉ VERSIONS
-- =====================================================================
CREATE TABLE public.media_assets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  bucket_name TEXT NOT NULL CHECK (bucket_name IN ('portfolio-media-published', 'portfolio-media-drafts', 'portfolio-resumes', 'portfolio-resumes-drafts')),
  object_path TEXT NOT NULL UNIQUE,
  public_url TEXT NOT NULL,
  mime_type TEXT NOT NULL CHECK (
    mime_type IN ('image/png', 'image/jpeg', 'image/webp', 'image/avif', 'image/svg+xml', 'application/pdf')
  ),
  byte_size INTEGER NOT NULL CHECK (byte_size > 0 AND byte_size <= 10485760),
  width INTEGER CHECK (width IS NULL OR width > 0),
  height INTEGER CHECK (height IS NULL OR height > 0),
  alt_text TEXT NOT NULL DEFAULT '' CHECK (char_length(alt_text) <= 240),
  folder TEXT NOT NULL DEFAULT 'general' CHECK (folder ~ '^[a-z0-9/_-]+$'),
  uploaded_by UUID REFERENCES auth.users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.resume_documents (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  media_asset_id UUID NOT NULL REFERENCES public.media_assets(id) ON DELETE RESTRICT,
  version_label TEXT NOT NULL CHECK (char_length(version_label) BETWEEN 1 AND 60),
  public_url TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT false,
  notes TEXT NOT NULL DEFAULT '' CHECK (char_length(notes) <= 240),
  uploaded_by UUID REFERENCES auth.users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Enforce single active résumé PDF at the database level
CREATE UNIQUE INDEX idx_resume_single_active
  ON public.resume_documents (is_active)
  WHERE is_active = true;

-- =====================================================================
-- 2. SITE SETTINGS, SOCIAL LINKS & ROUTE SEO
-- =====================================================================
CREATE TABLE public.site_settings (
  id INTEGER PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1,
  published_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.social_links (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  label TEXT NOT NULL CHECK (char_length(label) BETWEEN 1 AND 40),
  url TEXT NOT NULL CHECK (url ~ '^https://'),
  placement TEXT NOT NULL DEFAULT 'both' CHECK (placement IN ('header', 'footer', 'both')),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published', 'archived')),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.seo_metadata (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  route_key TEXT NOT NULL UNIQUE CHECK (route_key ~ '^/[a-z0-9:/_-]*$'),
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,      -- { meta_title, meta_description, og_image_url, noindex }
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 3. PERSONAL PROFILE SECTIONS (Hero, Statement, Identity, Philosophy, Legacy, About)
-- =====================================================================
CREATE TABLE public.personal_sections (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  section_key TEXT NOT NULL UNIQUE CHECK (
    section_key IN (
      'hero', 'statement', 'identity', 'philosophy',
      'legacy', 'career_bridge', 'about_hero', 'about_story',
      'works_hero', 'works_bridge', 'archive_hero'
    )
  ),
  is_visible BOOLEAN NOT NULL DEFAULT true,
  sort_order INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1,
  published_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.impact_metrics (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  value_text TEXT NOT NULL CHECK (char_length(value_text) BETWEEN 1 AND 32),
  label TEXT NOT NULL CHECK (char_length(label) BETWEEN 2 AND 160),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published', 'archived')),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 4. EXPERIENCE, CAPABILITIES, TOOLS & CREDENTIALS
-- =====================================================================
CREATE TABLE public.experience_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,      -- { company, role, period, description, highlights[] }
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.capability_groups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,      -- { category, details }
  published_data JSONB,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.tool_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,      -- { title, items[] }
  published_data JSONB,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.credential_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  kind TEXT NOT NULL CHECK (kind IN ('achievement', 'education', 'certification', 'language')),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,      -- payload validated cleanly per `kind`
  published_data JSONB,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 5. PROJECTS, CASE STUDIES & ARCHIVE PINS
-- =====================================================================
CREATE TABLE public.project_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9-]+$'),
  label TEXT NOT NULL CHECK (char_length(label) BETWEEN 1 AND 50),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true
);

CREATE TABLE public.projects (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9-]+$' AND char_length(slug) <= 100),
  category_id UUID REFERENCES public.project_categories(id) ON DELETE SET NULL,
  is_featured BOOLEAN NOT NULL DEFAULT false,
  is_home_selected BOOLEAN NOT NULL DEFAULT false,
  home_sort_order INTEGER NOT NULL DEFAULT 0,
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,      -- { number, categoryLabel, actionLabel, pixelWord, title, summary, tags[], theme, inProgress, role, timeline, accentColor, surfaceBg, metrics[], tools[] }
  published_data JSONB,
  cover_media_id UUID REFERENCES public.media_assets(id) ON DELETE SET NULL,
  version INTEGER NOT NULL DEFAULT 1,
  published_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Guarantee at most 1 featured project when active
CREATE UNIQUE INDEX idx_projects_single_featured
  ON public.projects (is_featured)
  WHERE is_featured = true AND status <> 'archived';

CREATE TABLE public.case_studies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id UUID NOT NULL UNIQUE REFERENCES public.projects(id) ON DELETE CASCADE,
  slug TEXT NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9-]+$' AND char_length(slug) <= 100),
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,      -- Full DetailedCaseStudy JSON: { title, subtitle, facts, cover, outcomes[], chapters[], reflection }
  published_data JSONB,
  version INTEGER NOT NULL DEFAULT 1,
  published_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.archive_pins (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id UUID REFERENCES public.projects(id) ON DELETE SET NULL,
  category_id UUID REFERENCES public.project_categories(id) ON DELETE SET NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_visible BOOLEAN NOT NULL DEFAULT true,
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published', 'archived')),
  has_unpublished_changes BOOLEAN NOT NULL DEFAULT false,
  draft_data JSONB NOT NULL,      -- { code, title, categoryLabel, year, aspectClass, theme, gradient, pixelWord, mockupType, statVal, statLbl, hasCaseStudy, summary, tags[], slug }
  published_data JSONB,
  media_asset_id UUID REFERENCES public.media_assets(id) ON DELETE SET NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 6. VERSIONING REVISIONS & AUDIT LOGS
-- =====================================================================
CREATE TABLE public.content_revisions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_type TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  version_number INTEGER NOT NULL,
  snapshot_json JSONB NOT NULL,
  change_note TEXT NOT NULL DEFAULT '',
  created_by UUID REFERENCES auth.users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.admin_audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID REFERENCES auth.users(id),
  action TEXT NOT NULL CHECK (
    action IN ('login', 'logout', 'create', 'update_draft', 'publish', 'unpublish', 'delete', 'restore_revision', 'media_upload', 'media_delete', 'resume_activate')
  ),
  entity_type TEXT NOT NULL,
  entity_id TEXT,
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Performance & Lookup Indexes
CREATE INDEX idx_projects_pub_order ON public.projects (status, is_visible, sort_order);
CREATE INDEX idx_projects_home ON public.projects (is_home_selected, home_sort_order) WHERE status = 'published' AND is_visible = true;
CREATE INDEX idx_archive_pub_order ON public.archive_pins (status, is_visible, sort_order);
CREATE INDEX idx_credentials_kind ON public.credential_items (kind, sort_order);
CREATE INDEX idx_revisions_entity ON public.content_revisions (entity_type, entity_id, version_number DESC);
CREATE INDEX idx_audit_recent ON public.admin_audit_logs (created_at DESC);
```

---

## 4. Published Read-Only SQL Views (Public Frontend Contract)

Create SQL views exposing **strictly `published_data`** (never `draft_data`) with `security_invoker = true`:
- `public.v_published_site_settings`
- `public.v_published_personal_sections`
- `public.v_published_projects`
- `public.v_published_case_studies`
- `public.v_published_archive_pins`
- `public.v_published_experience`, `v_published_capabilities`, `v_published_credentials`

Each view filters `WHERE status = 'published' AND is_visible = true AND published_data IS NOT NULL`.

---

## 5. Supabase Storage Buckets

| Bucket Name | Access Level | Allowed MIME Types | Max Object Size | Naming & Cache Policy |
|---|---|---|---|---|
| `portfolio-media-published` | Public read, AAL2 Admin-only write/delete | `image/png`, `image/jpeg`, `image/webp`, `image/avif` | `5 MiB` | `sections/<key>/<uuid>.<ext>`, `case-studies/<slug>/<uuid>.<ext>`; immutable filename per upload cleanly invalidates CDN caches on replace. |
| `portfolio-media-drafts` | Private (`public = false`), AAL2 Admin-only read/write/delete | `image/png`, `image/jpeg`, `image/webp`, `image/avif` | `5 MiB` | Private staging folder; promoted to `portfolio-media-published` on publish. |
| `portfolio-resumes` | Public read (active CV PDF ONLY), AAL2 Admin-only write | `application/pdf` | `10 MiB` | Active published resume PDF ONLY (`resumes/<timestamp>_Midhun_M_Resume.pdf`). |
| `portfolio-resumes-drafts` | Private (`public = false`), AAL2 Admin-only read/write/delete | `application/pdf` | `10 MiB` | Draft, unapproved, and superseded/archived résumé PDFs remain strictly private here. |

---

## 6. Backup & Recovery Strategy

1. **Automated Daily Backups**: Rely on Supabase daily database backups + Point-in-Time Recovery (PITR on Pro plan if enabled).
2. **Application-Level Revisions (`content_revisions`)**: Every publish action snapshots the previous JSON payload into `content_revisions`, enabling instant self-service undo directly inside `/admin` without DB restores.
3. **Static Fallback Safety Net**: Keep typed snapshot JSON / TS exports in Git (`src/data/portfolioData.ts`, `src/data/caseStudies.ts`) as fallback defaults so the public portfolio still renders cleanly even during upstream Supabase maintenance.
4. **Scheduled Weekly Export**: Optional CLI/GitHub Action or admin "Export Full JSON Backup" button downloading a non-secret content archive JSON (`projects`, `case_studies`, `sections`, `experience`, `settings`) to local disk before major edits.
