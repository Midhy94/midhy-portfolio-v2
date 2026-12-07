-- ============================================================================
-- Stage 5 / Phase D.3 — Read-Only Rendeztech Audit & Revision Diagnostics
-- File:   supabase/operations/stage5_m008_validation/043_rendeztech_audit_diagnostics.sql
-- Target: Hosted Supabase PostgreSQL (Manual execution in SQL Editor ONLY)
-- Scope:  Strictly read-only SELECT statements for experience_items record
--         3ba07614-ee2d-5681-b803-cdf71662a73d (Rendeztech) plus sanitized
--         attribution of recent dashboard experience_items activity.
-- Safety: Zero writes, zero DDL, zero admin emails/UUIDs/tokens/credentials.
-- Note:   Written as a single WITH ... SELECT CTE query so Supabase Dashboard
--         SQL Editor returns all sections in one result grid instead of hiding
--         earlier queries behind a trailing COMMIT. For CLI psql runs, this
--         query may optionally be wrapped inside BEGIN READ ONLY; ... ROLLBACK;.
-- ============================================================================

WITH target_record AS (
  SELECT
    e.id::text AS record_id,
    COALESCE(e.published_data->>'company', e.draft_data->>'company', 'Rendeztech') AS company,
    e.status,
    e.version,
    e.has_unpublished_changes,
    (e.draft_data IS NOT DISTINCT FROM e.published_data) AS draft_equals_published,
    e.is_visible,
    e.published_is_visible,
    e.sort_order,
    e.published_sort_order,
    char_length(COALESCE(e.published_data->>'description', '')) AS published_desc_len,
    char_length(COALESCE(e.draft_data->>'description', '')) AS draft_desc_len,
    (COALESCE(e.draft_data->>'description', '') LIKE '%Draft verification check%') AS temp_suffix_in_draft,
    (COALESCE(e.published_data->>'description', '') LIKE '%Draft verification check%') AS temp_suffix_in_published,
    e.updated_at,
    e.published_at
  FROM public.experience_items e
  WHERE e.id = '3ba07614-ee2d-5681-b803-cdf71662a73d'::uuid
),
rendeztech_audits AS (
  SELECT
    a.id::text AS audit_id,
    a.action,
    a.entity_type,
    a.entity_id,
    a.metadata,
    a.created_at
  FROM public.admin_audit_logs a
  WHERE a.entity_type = 'experience_items'
    AND a.entity_id = '3ba07614-ee2d-5681-b803-cdf71662a73d'
),
rendeztech_revisions AS (
  SELECT
    r.id::text AS revision_id,
    r.entity_type,
    r.entity_id,
    r.version_number,
    r.change_note,
    char_length(COALESCE(r.snapshot_json->>'description', '')) AS snapshot_desc_len,
    (COALESCE(r.snapshot_json->>'description', '') LIKE '%Draft verification check%') AS temp_suffix_in_snapshot,
    r.created_at
  FROM public.content_revisions r
  WHERE r.entity_type = 'experience_items'
    AND r.entity_id = '3ba07614-ee2d-5681-b803-cdf71662a73d'
),
audit_summary AS (
  SELECT
    count(*) FILTER (WHERE action = 'update_draft') AS update_draft_count,
    count(*) FILTER (WHERE action = 'discard_draft') AS discard_draft_count,
    count(*) FILTER (WHERE action = 'publish') AS publish_count,
    count(*) FILTER (WHERE action NOT IN ('update_draft', 'discard_draft', 'publish')) AS other_action_count,
    max(created_at) FILTER (WHERE action = 'update_draft') AS latest_update_draft_at,
    max(created_at) FILTER (WHERE action = 'discard_draft') AS latest_discard_draft_at,
    max(created_at) FILTER (WHERE action = 'publish') AS latest_publish_at
  FROM rendeztech_audits
),
revision_summary AS (
  SELECT
    count(*) AS total_revisions,
    COALESCE(max(version_number), 0) AS max_revision_version,
    count(*) FILTER (WHERE version_number > 1) AS revisions_above_v1
  FROM rendeztech_revisions
),
recent_dashboard_audits AS (
  SELECT
    a.action,
    a.entity_type,
    COALESCE(a.entity_id, '(session)') AS entity_id,
    COALESCE(e.published_data->>'company', e.draft_data->>'company', a.entity_type) AS entity_label,
    a.metadata,
    a.created_at,
    row_number() OVER (ORDER BY a.created_at DESC) AS feed_rank
  FROM public.admin_audit_logs a
  LEFT JOIN public.experience_items e
    ON a.entity_type = 'experience_items'
   AND a.entity_id = e.id::text
  ORDER BY a.created_at DESC
  LIMIT 20
),
recent_experience_revisions AS (
  SELECT
    r.entity_type,
    r.entity_id,
    COALESCE(e.published_data->>'company', e.draft_data->>'company', 'experience_items') AS company,
    r.version_number,
    r.change_note,
    char_length(COALESCE(r.snapshot_json->>'description', '')) AS snapshot_desc_len,
    r.created_at,
    row_number() OVER (ORDER BY r.created_at DESC) AS rev_rank
  FROM public.content_revisions r
  LEFT JOIN public.experience_items e
    ON r.entity_type = 'experience_items'
   AND r.entity_id = e.id::text
  WHERE r.entity_type = 'experience_items'
  ORDER BY r.created_at DESC
  LIMIT 10
),
combined_output AS (
  -- 1. Current persisted row state for Rendeztech
  SELECT
    1 AS sort_group,
    COALESCE(t.updated_at, t.published_at) AS event_time,
    1 AS tie_rank,
    '1_TARGET_RECORD_STATE'::text AS section,
    t.record_id,
    t.company,
    t.status AS action_or_status,
    format(
      'v%s | dirty=%s | draft_eq_pub=%s',
      t.version,
      t.has_unpublished_changes,
      t.draft_equals_published
    ) AS version_or_flag,
    jsonb_build_object(
      'current_version', t.version,
      'status', t.status,
      'has_unpublished_changes', t.has_unpublished_changes,
      'draft_equals_published', t.draft_equals_published,
      'is_visible', t.is_visible,
      'published_is_visible', t.published_is_visible,
      'sort_order', t.sort_order,
      'published_sort_order', t.published_sort_order,
      'published_desc_len', t.published_desc_len,
      'draft_desc_len', t.draft_desc_len,
      'temp_suffix_in_draft', t.temp_suffix_in_draft,
      'temp_suffix_in_published', t.temp_suffix_in_published,
      'updated_at', t.updated_at,
      'published_at', t.published_at
    ) AS details_json
  FROM target_record t

  UNION ALL

  -- 2. Summary checks specifically for Rendeztech audit & revision history
  SELECT
    2 AS sort_group,
    GREATEST(a.latest_update_draft_at, a.latest_discard_draft_at, a.latest_publish_at) AS event_time,
    1 AS tie_rank,
    '2_RENDEZTECH_SUMMARY'::text AS section,
    '3ba07614-ee2d-5681-b803-cdf71662a73d'::text AS record_id,
    'Rendeztech'::text AS company,
    CASE
      WHEN a.update_draft_count > 0
       AND a.discard_draft_count > 0
       AND a.publish_count <= 1
       AND r.revisions_above_v1 = 0
      THEN 'EXPECTED_DRAFT_DISCARD_ONLY'
      WHEN a.publish_count > 1 OR r.revisions_above_v1 > 0
      THEN 'UNEXPECTED_PUBLISH_OR_EXTRA_REVISION_FOUND'
      WHEN a.update_draft_count > 0 AND a.discard_draft_count = 0
      THEN 'MISSING_DISCARD_DRAFT_AUDIT_EVENT'
      ELSE 'INSPECT_DETAILED_ROWS'
    END AS action_or_status,
    format(
      'upd=%s | disc=%s | pub=%s | rev=%s (max v%s)',
      a.update_draft_count,
      a.discard_draft_count,
      a.publish_count,
      r.total_revisions,
      r.max_revision_version
    ) AS version_or_flag,
    jsonb_build_object(
      'has_update_draft', (a.update_draft_count > 0),
      'has_discard_draft', (a.discard_draft_count > 0),
      'update_draft_count', a.update_draft_count,
      'discard_draft_count', a.discard_draft_count,
      'publish_count', a.publish_count,
      'other_action_count', a.other_action_count,
      'total_revisions', r.total_revisions,
      'max_revision_version', r.max_revision_version,
      'revisions_above_v1', r.revisions_above_v1,
      'unexpected_publish_occurred', (a.publish_count > 1 OR r.revisions_above_v1 > 0),
      'latest_update_draft_at', a.latest_update_draft_at,
      'latest_discard_draft_at', a.latest_discard_draft_at,
      'latest_publish_at', a.latest_publish_at
    ) AS details_json
  FROM audit_summary a
  CROSS JOIN revision_summary r

  UNION ALL

  -- 3. Complete record-specific audit timeline for Rendeztech (newest first)
  SELECT
    3 AS sort_group,
    ra.created_at AS event_time,
    1 AS tie_rank,
    '3_RENDEZTECH_AUDIT_EVENTS'::text AS section,
    ra.entity_id AS record_id,
    'Rendeztech'::text AS company,
    ra.action AS action_or_status,
    'audit_log'::text AS version_or_flag,
    jsonb_build_object(
      'audit_id', ra.audit_id,
      'created_at', ra.created_at,
      'metadata', ra.metadata
    ) AS details_json
  FROM rendeztech_audits ra

  UNION ALL

  -- 4. Complete record-specific revision history for Rendeztech (version desc)
  SELECT
    4 AS sort_group,
    rr.created_at AS event_time,
    -rr.version_number AS tie_rank,
    '4_RENDEZTECH_REVISIONS'::text AS section,
    rr.entity_id AS record_id,
    'Rendeztech'::text AS company,
    'revision_snapshot'::text AS action_or_status,
    format('v%s', rr.version_number) AS version_or_flag,
    jsonb_build_object(
      'revision_id', rr.revision_id,
      'version_number', rr.version_number,
      'change_note', rr.change_note,
      'snapshot_desc_len', rr.snapshot_desc_len,
      'temp_suffix_in_snapshot', rr.temp_suffix_in_snapshot,
      'created_at', rr.created_at
    ) AS details_json
  FROM rendeztech_revisions rr

  UNION ALL

  -- 5. Top 20 recent audit events across dashboard feed with experience company attribution
  SELECT
    5 AS sort_group,
    da.created_at AS event_time,
    da.feed_rank::integer AS tie_rank,
    '5_RECENT_DASHBOARD_AUDITS_TOP20'::text AS section,
    da.entity_id AS record_id,
    da.entity_label AS company,
    da.action AS action_or_status,
    format('rank #%s (%s)', da.feed_rank, CASE WHEN da.feed_rank <= 8 THEN 'visible_in_dash' ELSE 'beyond_dash_limit_8' END) AS version_or_flag,
    jsonb_build_object(
      'feed_rank', da.feed_rank,
      'entity_type', da.entity_type,
      'entity_id', da.entity_id,
      'created_at', da.created_at,
      'metadata', da.metadata
    ) AS details_json
  FROM recent_dashboard_audits da

  UNION ALL

  -- 6. Top 10 recent experience_items snapshots with exact record attribution
  SELECT
    6 AS sort_group,
    er.created_at AS event_time,
    er.rev_rank::integer AS tie_rank,
    '6_RECENT_EXPERIENCE_SNAPSHOTS_TOP10'::text AS section,
    er.entity_id AS record_id,
    er.company AS company,
    'snapshot'::text AS action_or_status,
    format('v%s (rank #%s)', er.version_number, er.rev_rank) AS version_or_flag,
    jsonb_build_object(
      'rev_rank', er.rev_rank,
      'entity_id', er.entity_id,
      'version_number', er.version_number,
      'change_note', er.change_note,
      'snapshot_desc_len', er.snapshot_desc_len,
      'created_at', er.created_at
    ) AS details_json
  FROM recent_experience_revisions er
)
SELECT
  section,
  event_time,
  record_id,
  company,
  action_or_status,
  version_or_flag,
  details_json
FROM combined_output
ORDER BY sort_group ASC, event_time DESC NULLS LAST, tie_rank ASC;
