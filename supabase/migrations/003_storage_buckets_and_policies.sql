-- ============================================================================
-- MIDHY PORTFOLIO V2 — MILESTONE A: STORAGE BUCKETS & RLS POLICIES
-- ============================================================================
-- Migration: 003_storage_buckets_and_policies.sql
-- Region target: South Asia (Mumbai) / ap-south-1
-- Depends on: 001_initial_schema.sql, 002_rls_policies_and_views.sql
-- Security model:
--   1. portfolio-media-published (public = true,  5 MiB, images only)
--      -> Immutable (write-once per UUID key; NO client FOR UPDATE overwrite).
--      -> Deletion blocked by storage RLS while referenced by published content.
--   2. portfolio-media-drafts    (public = false, 5 MiB, images only)
--      -> Private staging bucket for draft/unpublished images; AAL2 MFA only.
--   3. portfolio-resumes         (public = true,  10 MiB, PDF only)
--      -> Immutable active CV PDF ONLY (NO client FOR UPDATE overwrite).
--      -> Deletion blocked by storage RLS while backing an `is_active` resume.
--   4. portfolio-resumes-drafts  (public = false, 10 MiB, PDF only)
--      -> Private staging & archive bucket for unpublished/superseded CV PDFs.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Bucket provisioning (idempotent upsert)
-- ----------------------------------------------------------------------------
INSERT INTO storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
VALUES
  (
    'portfolio-media-published',
    'portfolio-media-published',
    TRUE,
    5242880, -- 5 MiB
    ARRAY['image/png', 'image/jpeg', 'image/webp', 'image/avif']
  ),
  (
    'portfolio-media-drafts',
    'portfolio-media-drafts',
    FALSE,
    5242880, -- 5 MiB
    ARRAY['image/png', 'image/jpeg', 'image/webp', 'image/avif']
  ),
  (
    'portfolio-resumes',
    'portfolio-resumes',
    TRUE,
    10485760, -- 10 MiB
    ARRAY['application/pdf']
  ),
  (
    'portfolio-resumes-drafts',
    'portfolio-resumes-drafts',
    FALSE,
    10485760, -- 10 MiB
    ARRAY['application/pdf']
  )
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- ----------------------------------------------------------------------------
-- 2. Drop existing policies cleanly for idempotent re-application
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "Published portfolio media public read" ON storage.objects;
DROP POLICY IF EXISTS "Published portfolio media mfa insert" ON storage.objects;
DROP POLICY IF EXISTS "Published portfolio media mfa update" ON storage.objects;
DROP POLICY IF EXISTS "Published portfolio media mfa delete" ON storage.objects;

DROP POLICY IF EXISTS "Draft portfolio media mfa select" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio media mfa insert" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio media mfa update" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio media mfa delete" ON storage.objects;

DROP POLICY IF EXISTS "Portfolio resumes public read" ON storage.objects;
DROP POLICY IF EXISTS "Portfolio resumes mfa insert" ON storage.objects;
DROP POLICY IF EXISTS "Portfolio resumes mfa update" ON storage.objects;
DROP POLICY IF EXISTS "Portfolio resumes mfa delete" ON storage.objects;

DROP POLICY IF EXISTS "Draft portfolio resumes mfa select" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio resumes mfa insert" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio resumes mfa update" ON storage.objects;
DROP POLICY IF EXISTS "Draft portfolio resumes mfa delete" ON storage.objects;

-- ----------------------------------------------------------------------------
-- 3. Bucket: portfolio-media-published
--    - SELECT: public CDN reads
--    - INSERT: AAL2 MFA admin (write-once immutable UUID paths)
--    - UPDATE: INTENTIONALLY OMITTED (cannot overwrite live CDN URLs in-place)
--    - DELETE: AAL2 MFA admin ONLY when unreferenced (`NOT is_storage_object_protected`)
-- ----------------------------------------------------------------------------
CREATE POLICY "Published portfolio media public read"
ON storage.objects FOR SELECT TO public
USING (bucket_id = 'portfolio-media-published');

CREATE POLICY "Published portfolio media mfa insert"
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'portfolio-media-published' AND public.is_admin_mfa());

CREATE POLICY "Published portfolio media mfa delete"
ON storage.objects FOR DELETE TO authenticated
USING (
  bucket_id = 'portfolio-media-published'
  AND public.is_admin_mfa()
  AND NOT public.is_storage_object_protected(bucket_id, name)
);

-- ----------------------------------------------------------------------------
-- 4. Bucket: portfolio-media-drafts (Private, strictly AAL2 MFA)
-- ----------------------------------------------------------------------------
CREATE POLICY "Draft portfolio media mfa select"
ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'portfolio-media-drafts' AND public.is_admin_mfa());

CREATE POLICY "Draft portfolio media mfa insert"
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'portfolio-media-drafts' AND public.is_admin_mfa());

CREATE POLICY "Draft portfolio media mfa update"
ON storage.objects FOR UPDATE TO authenticated
USING (bucket_id = 'portfolio-media-drafts' AND public.is_admin_mfa())
WITH CHECK (bucket_id = 'portfolio-media-drafts' AND public.is_admin_mfa());

CREATE POLICY "Draft portfolio media mfa delete"
ON storage.objects FOR DELETE TO authenticated
USING (bucket_id = 'portfolio-media-drafts' AND public.is_admin_mfa());

-- ----------------------------------------------------------------------------
-- 5. Bucket: portfolio-resumes
--    - SELECT: public active CV PDF download
--    - INSERT: AAL2 MFA admin (immutable versioned paths)
--    - UPDATE: INTENTIONALLY OMITTED (no silent in-place overwrite)
--    - DELETE: AAL2 MFA admin ONLY after DB deactivation/retirement
-- ----------------------------------------------------------------------------
CREATE POLICY "Portfolio resumes public read"
ON storage.objects FOR SELECT TO public
USING (bucket_id = 'portfolio-resumes');

CREATE POLICY "Portfolio resumes mfa insert"
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'portfolio-resumes' AND public.is_admin_mfa());

CREATE POLICY "Portfolio resumes mfa delete"
ON storage.objects FOR DELETE TO authenticated
USING (
  bucket_id = 'portfolio-resumes'
  AND public.is_admin_mfa()
  AND NOT public.is_storage_object_protected(bucket_id, name)
);

-- ----------------------------------------------------------------------------
-- 6. Bucket: portfolio-resumes-drafts (Private 10 MiB PDFs, strictly AAL2 MFA)
-- ----------------------------------------------------------------------------
CREATE POLICY "Draft portfolio resumes mfa select"
ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'portfolio-resumes-drafts' AND public.is_admin_mfa());

CREATE POLICY "Draft portfolio resumes mfa insert"
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'portfolio-resumes-drafts' AND public.is_admin_mfa());

CREATE POLICY "Draft portfolio resumes mfa update"
ON storage.objects FOR UPDATE TO authenticated
USING (bucket_id = 'portfolio-resumes-drafts' AND public.is_admin_mfa())
WITH CHECK (bucket_id = 'portfolio-resumes-drafts' AND public.is_admin_mfa());

CREATE POLICY "Draft portfolio resumes mfa delete"
ON storage.objects FOR DELETE TO authenticated
USING (bucket_id = 'portfolio-resumes-drafts' AND public.is_admin_mfa());

COMMIT;
