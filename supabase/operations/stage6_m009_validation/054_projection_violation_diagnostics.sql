-- ============================================================================
-- Stage 6 / Phase D.3.2 — Read-Only Query 024 Check 17 Failure Diagnostic
-- File:   supabase/operations/stage6_m009_validation/054_projection_violation_diagnostics.sql
-- Target: Hosted Supabase PostgreSQL qyamdhztbktqdmzxbpfg (Manual SQL Editor ONLY)
-- Safety: Strictly SELECT-only; zero writes; zero raw secrets/emails/tokens.
-- Purpose:
--   Decomposes `024_live_content_migration_verification.sql` check
--   `17_null_safe_projection_and_visibility_violations` across all 13 tables
--   to pinpoint the exact table/UUID/predicate causing `observed_a = 1`, and
--   distinguishes legitimate post-seed `version > 1` progression from real
--   projection, visibility, or draft/published parity inconsistencies.
-- ============================================================================

WITH all_candidates AS (
  SELECT
    'site_settings'::text AS table_name,
    id::text AS record_id,
    version,
    status,
    has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data) AS draft_published_jsonb_parity,
    is_visible,
    published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true) AS visibility_consistent,
    jsonb_build_object('is_visible', is_visible) AS draft_projections,
    jsonb_build_object('published_is_visible', published_is_visible) AS published_projections,
    true AS all_projections_match,
    (published_at IS NOT NULL) AS has_published_at,
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END
    ], NULL) AS failed_predicates
  FROM public.site_settings

  UNION ALL
  SELECT
    'social_links', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible),
    jsonb_build_object('published_sort_order', published_sort_order, 'published_is_visible', published_is_visible),
    (published_sort_order IS NOT DISTINCT FROM sort_order),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_sort_order IS DISTINCT FROM sort_order THEN 'sort_order_projection_mismatch' END
    ], NULL)
  FROM public.social_links

  UNION ALL
  SELECT
    'seo_metadata', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('route_key', route_key, 'is_visible', is_visible),
    jsonb_build_object('published_route_key', published_route_key, 'published_is_visible', published_is_visible),
    (published_route_key IS NOT DISTINCT FROM route_key),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_route_key IS DISTINCT FROM route_key THEN 'route_key_projection_mismatch' END
    ], NULL)
  FROM public.seo_metadata

  UNION ALL
  SELECT
    'personal_sections', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('section_key', section_key, 'sort_order', sort_order, 'is_visible', is_visible),
    jsonb_build_object('published_section_key', published_section_key, 'published_sort_order', published_sort_order, 'published_is_visible', published_is_visible),
    (published_section_key IS NOT DISTINCT FROM section_key AND published_sort_order IS NOT DISTINCT FROM sort_order),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_section_key IS DISTINCT FROM section_key THEN 'section_key_projection_mismatch' END,
      CASE WHEN published_sort_order IS DISTINCT FROM sort_order THEN 'sort_order_projection_mismatch' END
    ], NULL)
  FROM public.personal_sections

  UNION ALL
  SELECT
    'impact_metrics', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible),
    jsonb_build_object('published_sort_order', published_sort_order, 'published_is_visible', published_is_visible),
    (published_sort_order IS NOT DISTINCT FROM sort_order),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_sort_order IS DISTINCT FROM sort_order THEN 'sort_order_projection_mismatch' END
    ], NULL)
  FROM public.impact_metrics

  UNION ALL
  SELECT
    'experience_items', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible, 'company', draft_data->>'company'),
    jsonb_build_object('published_sort_order', published_sort_order, 'published_is_visible', published_is_visible, 'company', published_data->>'company'),
    (published_sort_order IS NOT DISTINCT FROM sort_order),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_sort_order IS DISTINCT FROM sort_order THEN 'sort_order_projection_mismatch' END
    ], NULL)
  FROM public.experience_items

  UNION ALL
  SELECT
    'capability_groups', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible),
    jsonb_build_object('published_sort_order', published_sort_order, 'published_is_visible', published_is_visible),
    (published_sort_order IS NOT DISTINCT FROM sort_order),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_sort_order IS DISTINCT FROM sort_order THEN 'sort_order_projection_mismatch' END
    ], NULL)
  FROM public.capability_groups

  UNION ALL
  SELECT
    'tool_categories', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible),
    jsonb_build_object('published_sort_order', published_sort_order, 'published_is_visible', published_is_visible),
    (published_sort_order IS NOT DISTINCT FROM sort_order),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_sort_order IS DISTINCT FROM sort_order THEN 'sort_order_projection_mismatch' END
    ], NULL)
  FROM public.tool_categories

  UNION ALL
  SELECT
    'credential_items', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('kind', kind, 'sort_order', sort_order, 'is_visible', is_visible),
    jsonb_build_object('published_kind', published_kind, 'published_sort_order', published_sort_order, 'published_is_visible', published_is_visible),
    (published_kind IS NOT DISTINCT FROM kind AND published_sort_order IS NOT DISTINCT FROM sort_order),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_kind IS DISTINCT FROM kind THEN 'kind_projection_mismatch' END,
      CASE WHEN published_sort_order IS DISTINCT FROM sort_order THEN 'sort_order_projection_mismatch' END
    ], NULL)
  FROM public.credential_items

  UNION ALL
  SELECT
    'project_categories', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('slug', slug, 'sort_order', sort_order, 'is_visible', is_visible),
    jsonb_build_object('published_slug', published_slug, 'published_sort_order', published_sort_order, 'published_is_visible', published_is_visible),
    (published_slug IS NOT DISTINCT FROM slug AND published_sort_order IS NOT DISTINCT FROM sort_order),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_slug IS DISTINCT FROM slug THEN 'slug_projection_mismatch' END,
      CASE WHEN published_sort_order IS DISTINCT FROM sort_order THEN 'sort_order_projection_mismatch' END
    ], NULL)
  FROM public.project_categories

  UNION ALL
  SELECT
    'projects', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('slug', slug, 'category_id', category_id, 'is_featured', is_featured, 'is_home_selected', is_home_selected, 'home_sort_order', home_sort_order, 'sort_order', sort_order, 'cover_media_id', cover_media_id, 'is_visible', is_visible),
    jsonb_build_object('published_slug', published_slug, 'published_category_id', published_category_id, 'published_is_featured', published_is_featured, 'published_is_home_selected', published_is_home_selected, 'published_home_sort_order', published_home_sort_order, 'published_sort_order', published_sort_order, 'published_cover_media_id', published_cover_media_id, 'published_is_visible', published_is_visible),
    (published_slug IS NOT DISTINCT FROM slug AND published_category_id IS NOT DISTINCT FROM category_id AND published_is_featured IS NOT DISTINCT FROM is_featured AND published_is_home_selected IS NOT DISTINCT FROM is_home_selected AND published_home_sort_order IS NOT DISTINCT FROM home_sort_order AND published_sort_order IS NOT DISTINCT FROM sort_order AND published_cover_media_id IS NOT DISTINCT FROM cover_media_id),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_slug IS DISTINCT FROM slug THEN 'slug_projection_mismatch' END,
      CASE WHEN published_category_id IS DISTINCT FROM category_id THEN 'category_id_projection_mismatch' END,
      CASE WHEN published_is_featured IS DISTINCT FROM is_featured THEN 'is_featured_projection_mismatch' END,
      CASE WHEN published_is_home_selected IS DISTINCT FROM is_home_selected THEN 'is_home_selected_projection_mismatch' END,
      CASE WHEN published_home_sort_order IS DISTINCT FROM home_sort_order THEN 'home_sort_order_projection_mismatch' END,
      CASE WHEN published_sort_order IS DISTINCT FROM sort_order THEN 'sort_order_projection_mismatch' END,
      CASE WHEN published_cover_media_id IS DISTINCT FROM cover_media_id THEN 'cover_media_id_projection_mismatch' END
    ], NULL)
  FROM public.projects

  UNION ALL
  SELECT
    'case_studies', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('slug', slug, 'is_visible', is_visible),
    jsonb_build_object('published_slug', published_slug, 'published_is_visible', published_is_visible),
    (published_slug IS NOT DISTINCT FROM slug),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_slug IS DISTINCT FROM slug THEN 'slug_projection_mismatch' END
    ], NULL)
  FROM public.case_studies

  UNION ALL
  SELECT
    'archive_pins', id::text, version, status, has_unpublished_changes,
    (published_data IS NOT NULL AND draft_data IS NOT DISTINCT FROM published_data),
    is_visible, published_is_visible,
    (is_visible IS NOT DISTINCT FROM published_is_visible AND published_is_visible IS NOT DISTINCT FROM true),
    jsonb_build_object('project_id', project_id, 'category_id', category_id, 'media_asset_id', media_asset_id, 'sort_order', sort_order, 'is_visible', is_visible),
    jsonb_build_object('published_project_id', published_project_id, 'published_category_id', published_category_id, 'published_media_asset_id', published_media_asset_id, 'published_sort_order', published_sort_order, 'published_is_visible', published_is_visible),
    (published_project_id IS NOT DISTINCT FROM project_id AND published_category_id IS NOT DISTINCT FROM category_id AND published_media_asset_id IS NOT DISTINCT FROM media_asset_id AND published_sort_order IS NOT DISTINCT FROM sort_order),
    (published_at IS NOT NULL),
    ARRAY_REMOVE(ARRAY[
      CASE WHEN status IS DISTINCT FROM 'published' THEN 'status_not_published' END,
      CASE WHEN published_is_visible IS DISTINCT FROM true THEN 'published_is_visible_not_true' END,
      CASE WHEN is_visible IS DISTINCT FROM published_is_visible THEN 'visibility_projection_mismatch' END,
      CASE WHEN has_unpublished_changes IS DISTINCT FROM false THEN 'has_unpublished_changes_true' END,
      CASE WHEN version IS DISTINCT FROM 1 THEN 'version_is_distinct_from_1' END,
      CASE WHEN published_at IS NULL THEN 'published_at_is_null' END,
      CASE WHEN published_data IS NULL THEN 'published_data_is_null' END,
      CASE WHEN published_data IS DISTINCT FROM draft_data THEN 'draft_published_jsonb_mismatch' END,
      CASE WHEN published_project_id IS DISTINCT FROM project_id THEN 'project_id_projection_mismatch' END,
      CASE WHEN published_category_id IS DISTINCT FROM category_id THEN 'category_id_projection_mismatch' END,
      CASE WHEN published_media_asset_id IS DISTINCT FROM media_asset_id THEN 'media_asset_id_projection_mismatch' END,
      CASE WHEN published_sort_order IS DISTINCT FROM sort_order THEN 'sort_order_projection_mismatch' END
    ], NULL)
  FROM public.archive_pins
)
SELECT
  table_name,
  record_id,
  version,
  status,
  has_unpublished_changes,
  draft_published_jsonb_parity,
  is_visible,
  published_is_visible,
  visibility_consistent,
  all_projections_match,
  has_published_at,
  draft_projections,
  published_projections,
  failed_predicates,
  CASE
    WHEN failed_predicates = ARRAY['version_is_distinct_from_1']
      AND status = 'published'
      AND has_unpublished_changes = false
      AND draft_published_jsonb_parity
      AND visibility_consistent
      AND all_projections_match
      AND has_published_at
    THEN 'LEGITIMATE_POST_SEED_VERSION_CHANGE'
    ELSE 'ACTUAL_PROJECTION_OR_VISIBILITY_VIOLATION'
  END AS diagnostic_classification
FROM all_candidates
WHERE cardinality(failed_predicates) > 0
ORDER BY table_name, record_id;
