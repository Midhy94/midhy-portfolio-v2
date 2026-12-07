-- ============================================================================
-- Stage 6 / Phase D.3.2 — Read-Only Diagnostic Query 053
-- Purpose: Inspect & classify the two historical Stage 2 retired test résumé
--          fixtures referenced by Query 050 / Query 051 without mutating any data.
-- Safety:  Strictly SELECT-only; zero writes; zero raw emails/tokens/secrets.
-- ============================================================================

WITH expected_fixtures(expected_media_id, expected_bucket, expected_path, expected_scope, expected_resume_id) AS (
  VALUES
    (
      '1bf81f32-e2af-400f-b16c-811d80ca7a98'::uuid,
      'portfolio-resumes'::text,
      'sec_api_test/disposable_1796500830184_b86eab/active-resume.pdf'::text,
      'resume'::text,
      '12914d5a-9518-4d34-b76c-c41b55bb8e5b'::uuid
    ),
    (
      'd823955b-f7ec-40f4-93d2-b91246d63755'::uuid,
      'portfolio-resumes'::text,
      'sec_api_test/disposable_1796500836184_a963df/active-resume.pdf'::text,
      'resume'::text,
      '1cfa9ac5-e815-4772-964e-1346c81cefe0'::uuid
    )
)
SELECT
  ma.id AS media_asset_id,
  ma.bucket_name,
  ma.object_path,
  ma.visibility_scope,
  rd.id AS resume_id,
  rd.version_label AS resume_version_label,
  rd.is_active AS resume_is_active,
  (SELECT count(*) FROM public.resume_documents r2 WHERE r2.media_asset_id = ma.id) AS total_resume_refs,
  EXISTS (
    SELECT 1 FROM storage.objects so
    WHERE so.bucket_id = ma.bucket_name
      AND so.name = ma.object_path
  ) AS storage_object_exists,
  public.is_media_asset_protected(ma.id) AS is_media_protected,
  (
    ma.id = ef.expected_media_id
    AND ma.bucket_name = ef.expected_bucket
    AND ma.object_path = ef.expected_path
    AND ma.visibility_scope = ef.expected_scope
    AND rd.id = ef.expected_resume_id
    AND rd.is_active = false
    AND NOT EXISTS (SELECT 1 FROM public.resume_documents r3 WHERE r3.media_asset_id = ma.id AND r3.id IS DISTINCT FROM rd.id)
    AND NOT EXISTS (SELECT 1 FROM storage.objects so WHERE so.bucket_id = ma.bucket_name AND so.name = ma.object_path)
    AND NOT public.is_media_asset_protected(ma.id)
  ) AS qualifies_known_retired_fixture
FROM public.media_assets ma
LEFT JOIN public.resume_documents rd ON rd.media_asset_id = ma.id
LEFT JOIN expected_fixtures ef ON ef.expected_media_id = ma.id
WHERE ma.object_path LIKE 'sec\_%' ESCAPE '\'
   OR ma.id IN (SELECT expected_media_id FROM expected_fixtures)
ORDER BY ma.created_at, ma.id;
