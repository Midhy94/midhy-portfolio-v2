-- ============================================================================
-- Stage 6 / Checkpoint 01 — Read-Only Rendeztech & Sibling Experience Diagnostics
-- File:   supabase/operations/stage6_m009_validation/056_rendeztech_checkpoint_diagnostics.sql
-- Target: Hosted Supabase PostgreSQL qyamdhztbktqdmzxbpfg (Manual SQL Editor ONLY)
-- Safety: Strictly SELECT-only; zero writes; zero admin emails/tokens/secrets.
-- Purpose:
--   Read-only operator diagnostic for controlled Rendeztech testing:
--     1. Target record (`3ba07614-ee2d-5681-b803-cdf71662a73d`) state, version,
--        dirty flag, draft/published JSONB parity, and projection parity.
--     2. Record-specific `admin_audit_logs` timeline.
--     3. Record-specific `content_revisions` snapshot history.
--     4. Non-target sibling `experience_items` (`Techgentsia`, `SASP`, `Opesmount`)
--        unchanged baseline check.
-- ============================================================================

WITH target_record AS (
  SELECT
    '1_target_rendeztech'::text AS section,
    e.id::text AS record_id,
    COALESCE(e.published_data->>'company', e.draft_data->>'company') AS company,
    e.version,
    e.status,
    e.has_unpublished_changes,
    (e.draft_data IS NOT DISTINCT FROM e.published_data) AS draft_equals_published,
    e.is_visible,
    e.published_is_visible,
    e.sort_order,
    e.published_sort_order,
    (
      e.is_visible IS NOT DISTINCT FROM e.published_is_visible
      AND e.sort_order IS NOT DISTINCT FROM e.published_sort_order
    ) AS projection_parity_ok,
    e.updated_at,
    e.published_at,
    e.draft_data,
    e.published_data
  FROM public.experience_items e
  WHERE e.id = '3ba07614-ee2d-5681-b803-cdf71662a73d'::uuid
),
target_audits AS (
  SELECT
    '2_rendeztech_audit_events'::text AS section,
    a.id::text AS event_id,
    a.action,
    a.entity_type,
    a.entity_id,
    jsonb_strip_nulls(jsonb_build_object(
      'version', a.metadata->'version',
      'note', a.metadata->'note',
      'source', a.metadata->'source',
      'op', a.metadata->'op',
      'published_at', a.metadata->'published_at'
    )) AS safe_metadata,
    a.created_at
  FROM public.admin_audit_logs a
  WHERE a.entity_type = 'experience_items'
    AND a.entity_id = '3ba07614-ee2d-5681-b803-cdf71662a73d'
),
target_revisions AS (
  SELECT
    '3_rendeztech_revisions'::text AS section,
    r.id::text AS revision_id,
    r.version_number,
    r.change_note,
    r.snapshot_json,
    r.metadata_snapshot,
    r.created_at
  FROM public.content_revisions r
  WHERE r.entity_type = 'experience_items'
    AND r.entity_id = '3ba07614-ee2d-5681-b803-cdf71662a73d'
),
sibling_experiences AS (
  SELECT
    '4_non_target_experience_records'::text AS section,
    e.id::text AS record_id,
    COALESCE(e.published_data->>'company', e.draft_data->>'company') AS company,
    e.version,
    e.status,
    e.has_unpublished_changes,
    (e.draft_data IS NOT DISTINCT FROM e.published_data) AS draft_equals_published,
    e.is_visible,
    e.published_is_visible,
    e.sort_order,
    e.published_sort_order,
    (
      e.is_visible IS NOT DISTINCT FROM e.published_is_visible
      AND e.sort_order IS NOT DISTINCT FROM e.published_sort_order
    ) AS projection_parity_ok,
    e.updated_at,
    e.published_at,
    CASE
      WHEN e.id = '04aae8fd-e737-5b4e-b8ff-d84f17ec6c86'::uuid
        THEN (e.version = 4 AND e.status = 'published' AND e.has_unpublished_changes = false AND e.draft_data IS NOT DISTINCT FROM e.published_data)
      ELSE (e.version = 1 AND e.status = 'published' AND e.has_unpublished_changes = false AND e.draft_data IS NOT DISTINCT FROM e.published_data)
    END AS matches_stage6_untouched_baseline
  FROM public.experience_items e
  WHERE e.id <> '3ba07614-ee2d-5681-b803-cdf71662a73d'::uuid
)
SELECT
  section,
  record_id AS item_id,
  company AS label,
  version::text AS version_or_action,
  status,
  has_unpublished_changes,
  draft_equals_published,
  projection_parity_ok,
  NULL::boolean AS untouched_baseline_ok,
  updated_at AS event_or_updated_at,
  published_at,
  draft_data AS payload_a,
  published_data AS payload_b
FROM target_record

UNION ALL

SELECT
  section,
  event_id,
  entity_type || ':' || entity_id,
  action,
  NULL,
  NULL,
  NULL,
  NULL,
  NULL,
  created_at,
  NULL,
  safe_metadata,
  NULL
FROM target_audits

UNION ALL

SELECT
  section,
  revision_id,
  'v' || version_number::text,
  COALESCE(change_note, ''),
  NULL,
  NULL,
  NULL,
  NULL,
  NULL,
  created_at,
  NULL,
  snapshot_json,
  metadata_snapshot
FROM target_revisions

UNION ALL

SELECT
  section,
  record_id,
  company,
  version::text,
  status,
  has_unpublished_changes,
  draft_equals_published,
  projection_parity_ok,
  matches_stage6_untouched_baseline,
  updated_at,
  published_at,
  NULL,
  NULL
FROM sibling_experiences

ORDER BY section, event_or_updated_at DESC NULLS LAST, item_id;
