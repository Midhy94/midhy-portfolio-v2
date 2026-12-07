-- ============================================================================
-- Stage 5 / Phase D.3 — Read-Only Techgentsia Revision & Parity Diagnostics
-- File:   supabase/operations/stage5_m008_validation/044_techgentsia_revision_integrity.sql
-- Target: Hosted Supabase PostgreSQL (Manual execution in SQL Editor ONLY)
-- Scope:  Strictly read-only SELECT statements inspecting:
--         - Techgentsia Software Technologies (04aae8fd-e737-5b4e-b8ff-d84f17ec6c86)
--         - v1-v4 snapshot parity, consecutive field diffs & audit timeline
--         - Sanitized summary across all 4 experience_items records
-- Safety: Zero writes, zero DDL, zero admin emails/UUIDs/tokens/credentials.
--         Raw unnecessary audit metadata keys are filtered to safe operational
--         keys only (version, note, published_at, source, op, reverted_to_version).
-- ============================================================================

WITH tech_record AS (
  SELECT
    e.id::text AS record_id,
    COALESCE(e.published_data->>'company', e.draft_data->>'company', 'Techgentsia Software Technologies') AS company,
    e.status,
    e.version,
    e.has_unpublished_changes,
    (e.draft_data IS NOT DISTINCT FROM e.published_data) AS draft_equals_published,
    e.is_visible,
    e.published_is_visible,
    e.sort_order,
    e.published_sort_order,
    e.draft_data,
    e.published_data,
    char_length(COALESCE(e.published_data->>'description', '')) AS published_desc_len,
    char_length(COALESCE(e.draft_data->>'description', '')) AS draft_desc_len,
    (e.draft_data::text LIKE '%Draft verification check%') AS temp_suffix_in_draft,
    (COALESCE(e.published_data::text, '') LIKE '%Draft verification check%') AS temp_suffix_in_published,
    e.updated_at,
    e.published_at
  FROM public.experience_items e
  WHERE e.id = '04aae8fd-e737-5b4e-b8ff-d84f17ec6c86'::uuid
),
tech_revs AS (
  SELECT
    r.id::text AS revision_id,
    r.version_number,
    r.snapshot_json,
    r.metadata_snapshot,
    r.change_note,
    r.created_at,
    jsonb_typeof(r.snapshot_json) AS snapshot_json_type,
    (r.snapshot_json::text LIKE '%Draft verification check%') AS temp_suffix_in_snapshot
  FROM public.content_revisions r
  WHERE r.entity_type = 'experience_items'
    AND r.entity_id = '04aae8fd-e737-5b4e-b8ff-d84f17ec6c86'
),
rev_v1 AS (SELECT * FROM tech_revs WHERE version_number = 1 ORDER BY created_at ASC LIMIT 1),
rev_v2 AS (SELECT * FROM tech_revs WHERE version_number = 2 ORDER BY created_at ASC LIMIT 1),
rev_v3 AS (SELECT * FROM tech_revs WHERE version_number = 3 ORDER BY created_at ASC LIMIT 1),
rev_v4 AS (SELECT * FROM tech_revs WHERE version_number = 4 ORDER BY created_at ASC LIMIT 1),
consecutive_pairs AS (
  SELECT
    r_prev.version_number AS from_version,
    r_curr.version_number AS to_version,
    r_curr.created_at AS transition_time,
    r_prev.snapshot_json AS prev_snap,
    r_curr.snapshot_json AS curr_snap,
    r_prev.metadata_snapshot AS prev_meta,
    r_curr.metadata_snapshot AS curr_meta,
    (r_prev.snapshot_json IS NOT DISTINCT FROM r_curr.snapshot_json) AS snap_identical,
    (r_prev.metadata_snapshot IS NOT DISTINCT FROM r_curr.metadata_snapshot) AS meta_identical
  FROM tech_revs r_prev
  JOIN tech_revs r_curr
    ON r_curr.version_number = r_prev.version_number + 1
),
consecutive_field_diffs AS (
  SELECT
    cp.from_version,
    cp.to_version,
    cp.transition_time,
    diff.field_path,
    diff.before_value,
    diff.after_value
  FROM consecutive_pairs cp
  CROSS JOIN LATERAL (
    SELECT
      'snapshot.' || COALESCE(p.key, c.key) AS field_path,
      p.value AS before_value,
      c.value AS after_value
    FROM jsonb_each(
      CASE WHEN cp.prev_snap IS NOT NULL AND jsonb_typeof(cp.prev_snap) = 'object' THEN cp.prev_snap ELSE '{}'::jsonb END
    ) AS p(key, value)
    FULL OUTER JOIN jsonb_each(
      CASE WHEN cp.curr_snap IS NOT NULL AND jsonb_typeof(cp.curr_snap) = 'object' THEN cp.curr_snap ELSE '{}'::jsonb END
    ) AS c(key, value)
      ON p.key = c.key
    WHERE COALESCE(p.key, c.key) IS NOT NULL
      AND p.value IS DISTINCT FROM c.value

    UNION ALL

    SELECT
      'metadata.' || COALESCE(pm.key, cm.key) AS field_path,
      pm.value AS before_value,
      cm.value AS after_value
    FROM jsonb_each(
      CASE WHEN cp.prev_meta IS NOT NULL AND jsonb_typeof(cp.prev_meta) = 'object' THEN cp.prev_meta ELSE '{}'::jsonb END
    ) AS pm(key, value)
    FULL OUTER JOIN jsonb_each(
      CASE WHEN cp.curr_meta IS NOT NULL AND jsonb_typeof(cp.curr_meta) = 'object' THEN cp.curr_meta ELSE '{}'::jsonb END
    ) AS cm(key, value)
      ON pm.key = cm.key
    WHERE COALESCE(pm.key, cm.key) IS NOT NULL
      AND pm.value IS DISTINCT FROM cm.value
  ) AS diff
),
tech_audits AS (
  SELECT
    a.id::text AS audit_id,
    a.action,
    a.created_at,
    jsonb_strip_nulls(
      jsonb_build_object(
        'version', a.metadata->'version',
        'note', a.metadata->'note',
        'published_at', a.metadata->'published_at',
        'reverted_to_version', a.metadata->'reverted_to_version',
        'source', a.metadata->'source',
        'op', a.metadata->'op'
      )
    ) AS safe_metadata
  FROM public.admin_audit_logs a
  WHERE a.entity_type = 'experience_items'
    AND a.entity_id = '04aae8fd-e737-5b4e-b8ff-d84f17ec6c86'
),
all_experience_summary AS (
  SELECT
    e.id::text AS record_id,
    COALESCE(e.published_data->>'company', e.draft_data->>'company', '(unknown)') AS company,
    COALESCE(e.published_data->>'slugKey', e.draft_data->>'slugKey', '') AS slug_key,
    e.sort_order,
    e.published_sort_order,
    e.status,
    e.is_visible,
    e.published_is_visible,
    e.version,
    e.has_unpublished_changes,
    (e.draft_data IS NOT DISTINCT FROM e.published_data) AS draft_equals_published,
    COALESCE((
      SELECT count(*) FROM public.admin_audit_logs a
      WHERE a.entity_type = 'experience_items' AND a.entity_id = e.id::text AND a.action = 'publish'
    ), 0) AS publish_count,
    COALESCE((
      SELECT count(*) FROM public.admin_audit_logs a
      WHERE a.entity_type = 'experience_items' AND a.entity_id = e.id::text AND a.action = 'update_draft'
    ), 0) AS update_draft_count,
    COALESCE((
      SELECT count(*) FROM public.admin_audit_logs a
      WHERE a.entity_type = 'experience_items' AND a.entity_id = e.id::text AND a.action = 'discard_draft'
    ), 0) AS discard_draft_count,
    COALESCE((
      SELECT count(*) FROM public.content_revisions r
      WHERE r.entity_type = 'experience_items' AND r.entity_id = e.id::text
    ), 0) AS revision_count,
    (e.draft_data::text LIKE '%Draft verification check%' OR COALESCE(e.published_data::text, '') LIKE '%Draft verification check%') AS temp_suffix_present,
    e.updated_at
  FROM public.experience_items e
),
combined_output AS (
  -- 1. Current Techgentsia state
  SELECT
    1 AS sort_group,
    COALESCE(t.updated_at, t.published_at) AS event_time,
    1 AS tie_rank,
    '1_TECHGENTSIA_STATE'::text AS section,
    t.record_id,
    t.company,
    t.status AS metric_or_action,
    format('v%s | dirty=%s | draft_eq_pub=%s', t.version, t.has_unpublished_changes, t.draft_equals_published) AS summary_flag,
    jsonb_build_object(
      'version', t.version,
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
  FROM tech_record t

  UNION ALL

  -- 2. Exact JSON parity checks between v1-v4 and current published_data
  SELECT
    2 AS sort_group,
    t.published_at AS event_time,
    1 AS tie_rank,
    '2_TECHGENTSIA_JSON_PARITY'::text AS section,
    t.record_id,
    t.company,
    CASE
      WHEN v1.snapshot_json IS NOT DISTINCT FROM v2.snapshot_json
       AND v2.snapshot_json IS NOT DISTINCT FROM v3.snapshot_json
       AND v3.snapshot_json IS NOT DISTINCT FROM v4.snapshot_json
       AND t.published_data IS NOT DISTINCT FROM v1.snapshot_json
      THEN 'ALL_SNAPSHOTS_V1_TO_V4_AND_PUBLISHED_IDENTICAL'
      WHEN t.published_data IS NOT DISTINCT FROM v1.snapshot_json
      THEN 'PUBLISHED_MATCHES_V1_WITH_INTERMEDIATE_HISTORY_DIFFS'
      ELSE 'PUBLISHED_DIFFERS_FROM_V1_BASELINE'
    END AS metric_or_action,
    format(
      'pub=v1:%s | pub=v4:%s | suffix_hist:%s',
      (t.published_data IS NOT DISTINCT FROM v1.snapshot_json),
      (t.published_data IS NOT DISTINCT FROM v4.snapshot_json),
      EXISTS (SELECT 1 FROM tech_revs WHERE temp_suffix_in_snapshot)
    ) AS summary_flag,
    jsonb_build_object(
      'v1_equals_v2_snapshot', (v1.snapshot_json IS NOT DISTINCT FROM v2.snapshot_json),
      'v2_equals_v3_snapshot', (v2.snapshot_json IS NOT DISTINCT FROM v3.snapshot_json),
      'v3_equals_v4_snapshot', (v3.snapshot_json IS NOT DISTINCT FROM v4.snapshot_json),
      'v1_equals_v2_metadata', (v1.metadata_snapshot IS NOT DISTINCT FROM v2.metadata_snapshot),
      'v2_equals_v3_metadata', (v2.metadata_snapshot IS NOT DISTINCT FROM v3.metadata_snapshot),
      'v3_equals_v4_metadata', (v3.metadata_snapshot IS NOT DISTINCT FROM v4.metadata_snapshot),
      'published_equals_v1_snapshot', (t.published_data IS NOT DISTINCT FROM v1.snapshot_json),
      'published_equals_v4_snapshot', (t.published_data IS NOT DISTINCT FROM v4.snapshot_json),
      'draft_equals_v1_snapshot', (t.draft_data IS NOT DISTINCT FROM v1.snapshot_json),
      'temp_suffix_in_any_revision', EXISTS (SELECT 1 FROM tech_revs WHERE temp_suffix_in_snapshot),
      'temp_suffix_in_current_row', (t.temp_suffix_in_draft OR t.temp_suffix_in_published)
    ) AS details_json
  FROM tech_record t
  LEFT JOIN rev_v1 v1 ON true
  LEFT JOIN rev_v2 v2 ON true
  LEFT JOIN rev_v3 v3 ON true
  LEFT JOIN rev_v4 v4 ON true

  UNION ALL

  -- 3. Complete v1-v4 revision history
  SELECT
    3 AS sort_group,
    r.created_at AS event_time,
    r.version_number AS tie_rank,
    '3_TECHGENTSIA_REVISIONS'::text AS section,
    '04aae8fd-e737-5b4e-b8ff-d84f17ec6c86'::text AS record_id,
    'Techgentsia Software Technologies'::text AS company,
    'revision'::text AS metric_or_action,
    format(
      'v%s | eq_v1=%s | eq_pub=%s',
      r.version_number,
      (r.snapshot_json IS NOT DISTINCT FROM v1.snapshot_json),
      (r.snapshot_json IS NOT DISTINCT FROM t.published_data)
    ) AS summary_flag,
    jsonb_build_object(
      'version_number', r.version_number,
      'change_note', r.change_note,
      'snapshot_json_type', r.snapshot_json_type,
      'equals_v1_snapshot', (r.snapshot_json IS NOT DISTINCT FROM v1.snapshot_json),
      'equals_published_data', (r.snapshot_json IS NOT DISTINCT FROM t.published_data),
      'metadata_snapshot', r.metadata_snapshot,
      'snapshot_desc_len', char_length(COALESCE(r.snapshot_json->>'description', '')),
      'temp_suffix_in_snapshot', r.temp_suffix_in_snapshot,
      'created_at', r.created_at
    ) AS details_json
  FROM tech_revs r
  CROSS JOIN tech_record t
  LEFT JOIN rev_v1 v1 ON true

  UNION ALL

  -- 4. Consecutive revision comparison summary & field-level differences
  SELECT
    4 AS sort_group,
    cp.transition_time AS event_time,
    cp.from_version * 100 AS tie_rank,
    '4_CONSECUTIVE_REVISION_DIFFS'::text AS section,
    '04aae8fd-e737-5b4e-b8ff-d84f17ec6c86'::text AS record_id,
    'Techgentsia Software Technologies'::text AS company,
    format('v%s -> v%s', cp.from_version, cp.to_version) AS metric_or_action,
    CASE
      WHEN cp.snap_identical AND cp.meta_identical THEN 'NO_FIELD_CHANGES'
      ELSE 'FIELD_DIFFERENCES_DETECTED'
    END AS summary_flag,
    jsonb_build_object(
      'snapshot_identical', cp.snap_identical,
      'metadata_identical', cp.meta_identical,
      'changed_fields', COALESCE((
        SELECT jsonb_agg(
          jsonb_build_object(
            'field', fd.field_path,
            'before', fd.before_value,
            'after', fd.after_value
          )
          ORDER BY fd.field_path
        )
        FROM consecutive_field_diffs fd
        WHERE fd.from_version = cp.from_version
          AND fd.to_version = cp.to_version
      ), '[]'::jsonb)
    ) AS details_json
  FROM consecutive_pairs cp

  UNION ALL

  -- 5. Complete record-specific sanitized audit timeline
  SELECT
    5 AS sort_group,
    a.created_at AS event_time,
    1 AS tie_rank,
    '5_TECHGENTSIA_AUDIT_TIMELINE'::text AS section,
    '04aae8fd-e737-5b4e-b8ff-d84f17ec6c86'::text AS record_id,
    'Techgentsia Software Technologies'::text AS company,
    a.action AS metric_or_action,
    format('audit | v=%s', COALESCE(a.safe_metadata->>'version', '-')) AS summary_flag,
    jsonb_build_object(
      'audit_id', a.audit_id,
      'action', a.action,
      'created_at', a.created_at,
      'metadata', a.safe_metadata
    ) AS details_json
  FROM tech_audits a

  UNION ALL

  -- 6. Sanitized summary across all 4 experience_items records
  SELECT
    6 AS sort_group,
    s.updated_at AS event_time,
    s.sort_order AS tie_rank,
    '6_ALL_EXPERIENCE_ITEMS_SUMMARY'::text AS section,
    s.record_id,
    s.company,
    s.status AS metric_or_action,
    format(
      'order=%s | v%s | dirty=%s | pub=%s | upd=%s | disc=%s',
      s.sort_order,
      s.version,
      s.has_unpublished_changes,
      s.publish_count,
      s.update_draft_count,
      s.discard_draft_count
    ) AS summary_flag,
    jsonb_build_object(
      'slug_key', s.slug_key,
      'sort_order', s.sort_order,
      'published_sort_order', s.published_sort_order,
      'is_visible', s.is_visible,
      'published_is_visible', s.published_is_visible,
      'current_version', s.version,
      'has_unpublished_changes', s.has_unpublished_changes,
      'draft_equals_published', s.draft_equals_published,
      'publish_count', s.publish_count,
      'update_draft_count', s.update_draft_count,
      'discard_draft_count', s.discard_draft_count,
      'revision_count', s.revision_count,
      'temp_suffix_present', s.temp_suffix_present
    ) AS details_json
  FROM all_experience_summary s
)
SELECT
  section,
  event_time,
  record_id,
  company,
  metric_or_action,
  summary_flag,
  details_json
FROM combined_output
ORDER BY sort_group ASC, event_time ASC NULLS LAST, tie_rank ASC;
