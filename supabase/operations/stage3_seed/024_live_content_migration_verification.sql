-- ============================================================================
-- Operational SQL: 024_live_content_migration_verification.sql (Strictly Read-Only)
-- Stage:           Milestone B — Stage 3 Deep Content & Publishing Invariant Audit
-- Execution:       Manual in Supabase Dashboard -> SQL Editor IMMEDIATELY AFTER
--                  `023_post_seed_permission_verification.sql` confirms BASELINE_RESTORED.
-- Verdict Rule:    `00_migration_verdict` returns `PASS (MIGRATION_VERIFIED)` ONLY
--                  when ALL 103 exact identities, published projections (NULL-safe
--                  `IS DISTINCT FROM`), FKs, media visibility_scope, absence of BOTH
--                  draft buckets (`portfolio-media-drafts` & `portfolio-resumes-drafts`),
--                  6 Storage objects, 96 unique v1 revisions, 103 unique seed audits,
--                  1 active v1.0.0 resume, 2 inactive Stage 2 retired resumes, and 0
--                  test fixtures ALL succeed cleanly.
-- ============================================================================

WITH checks AS (
  -- A. Exact Destination Counts + Published View Parity (103 Inventory Records)
  SELECT '01_site_settings'::text AS check_id,
    (SELECT count(*) FROM public.site_settings WHERE id = 1) AS observed_a,
    (SELECT count(*) FROM public.v_published_site_settings WHERE id = 1) AS observed_b,
    '1,1'::text AS expected,
    ((SELECT count(*) FROM public.site_settings WHERE id = 1) = 1
     AND (SELECT count(*) FROM public.v_published_site_settings WHERE id = 1) = 1) AS passed
  UNION ALL
  SELECT '02_social_links',
    (SELECT count(*) FROM public.social_links),
    (SELECT count(*) FROM public.v_published_social_links),
    '3,3',
    ((SELECT count(*) FROM public.social_links) = 3 AND (SELECT count(*) FROM public.v_published_social_links) = 3)
  UNION ALL
  SELECT '03_seo_metadata_exact_routes',
    (SELECT count(*) FROM public.seo_metadata WHERE route_key IN ('/', '/about', '/work', '/work/archive', '/work/:slug', '/404')),
    (SELECT count(*) FROM public.v_published_seo_metadata WHERE route_key IN ('/', '/about', '/work', '/work/archive', '/work/:slug', '/404')),
    '6,6',
    ((SELECT count(*) FROM public.seo_metadata WHERE route_key IN ('/', '/about', '/work', '/work/archive', '/work/:slug', '/404')) = 6
     AND (SELECT count(*) FROM public.v_published_seo_metadata WHERE route_key IN ('/', '/about', '/work', '/work/archive', '/work/:slug', '/404')) = 6)
  UNION ALL
  SELECT '04_personal_sections_exact_keys',
    (SELECT count(*) FROM public.personal_sections WHERE section_key IN ('hero','statement','identity','philosophy','legacy','career_bridge','about_hero','about_story','works_hero','works_bridge','archive_hero')),
    (SELECT count(*) FROM public.v_published_personal_sections WHERE section_key IN ('hero','statement','identity','philosophy','legacy','career_bridge','about_hero','about_story','works_hero','works_bridge','archive_hero')),
    '11,11',
    ((SELECT count(*) FROM public.personal_sections WHERE section_key IN ('hero','statement','identity','philosophy','legacy','career_bridge','about_hero','about_story','works_hero','works_bridge','archive_hero')) = 11
     AND (SELECT count(*) FROM public.v_published_personal_sections WHERE section_key IN ('hero','statement','identity','philosophy','legacy','career_bridge','about_hero','about_story','works_hero','works_bridge','archive_hero')) = 11)
  UNION ALL
  SELECT '05_impact_metrics',
    (SELECT count(*) FROM public.impact_metrics),
    (SELECT count(*) FROM public.v_published_impact_metrics),
    '3,3',
    ((SELECT count(*) FROM public.impact_metrics) = 3 AND (SELECT count(*) FROM public.v_published_impact_metrics) = 3)
  UNION ALL
  SELECT '06_experience_items',
    (SELECT count(*) FROM public.experience_items),
    (SELECT count(*) FROM public.v_published_experience_items),
    '4,4',
    ((SELECT count(*) FROM public.experience_items) = 4 AND (SELECT count(*) FROM public.v_published_experience_items) = 4)
  UNION ALL
  SELECT '07_capability_groups',
    (SELECT count(*) FROM public.capability_groups),
    (SELECT count(*) FROM public.v_published_capability_groups),
    '4,4',
    ((SELECT count(*) FROM public.capability_groups) = 4 AND (SELECT count(*) FROM public.v_published_capability_groups) = 4)
  UNION ALL
  SELECT '08_tool_categories',
    (SELECT count(*) FROM public.tool_categories),
    (SELECT count(*) FROM public.v_published_tool_categories),
    '4,4',
    ((SELECT count(*) FROM public.tool_categories) = 4 AND (SELECT count(*) FROM public.v_published_tool_categories) = 4)
  UNION ALL
  SELECT '09_credential_items',
    (SELECT count(*) FROM public.credential_items),
    (SELECT count(*) FROM public.v_published_credential_items),
    '15,15',
    ((SELECT count(*) FROM public.credential_items) = 15 AND (SELECT count(*) FROM public.v_published_credential_items) = 15)
  UNION ALL
  SELECT '10_project_categories_exact_slugs',
    (SELECT count(*) FROM public.project_categories WHERE slug IN ('fintech','systems','product','ai','motion')),
    (SELECT count(*) FROM public.v_published_project_categories WHERE slug IN ('fintech','systems','product','ai','motion')),
    '5,5',
    ((SELECT count(*) FROM public.project_categories WHERE slug IN ('fintech','systems','product','ai','motion')) = 5
     AND (SELECT count(*) FROM public.v_published_project_categories WHERE slug IN ('fintech','systems','product','ai','motion')) = 5)
  UNION ALL
  SELECT '11_projects_exact_slugs',
    (SELECT count(*) FROM public.projects WHERE slug IN ('payment-platform','product-design-system','crypto-wallet-vault','clinical-telemetry-dashboard','ai-workflow-canvas','tokens-studio-cli','hospitality-booking-flow','marketing-website','this-portfolio')),
    (SELECT count(*) FROM public.v_published_projects WHERE slug IN ('payment-platform','product-design-system','crypto-wallet-vault','clinical-telemetry-dashboard','ai-workflow-canvas','tokens-studio-cli','hospitality-booking-flow','marketing-website','this-portfolio')),
    '9,9',
    ((SELECT count(*) FROM public.projects WHERE slug IN ('payment-platform','product-design-system','crypto-wallet-vault','clinical-telemetry-dashboard','ai-workflow-canvas','tokens-studio-cli','hospitality-booking-flow','marketing-website','this-portfolio')) = 9
     AND (SELECT count(*) FROM public.v_published_projects WHERE slug IN ('payment-platform','product-design-system','crypto-wallet-vault','clinical-telemetry-dashboard','ai-workflow-canvas','tokens-studio-cli','hospitality-booking-flow','marketing-website','this-portfolio')) = 9)
  UNION ALL
  SELECT '12_case_studies_matched_projects',
    (SELECT count(*) FROM public.case_studies cs JOIN public.projects p ON p.id = cs.project_id WHERE cs.slug = p.slug),
    (SELECT count(*) FROM public.v_published_case_studies),
    '9,9',
    ((SELECT count(*) FROM public.case_studies cs JOIN public.projects p ON p.id = cs.project_id WHERE cs.slug = p.slug) = 9
     AND (SELECT count(*) FROM public.v_published_case_studies) = 9)
  UNION ALL
  SELECT '13_archive_pins',
    (SELECT count(*) FROM public.archive_pins),
    (SELECT count(*) FROM public.v_published_archive_pins),
    '22,22',
    ((SELECT count(*) FROM public.archive_pins) = 22 AND (SELECT count(*) FROM public.v_published_archive_pins) = 22)
  UNION ALL
  SELECT '14_featured_and_home_projects',
    (SELECT count(*) FROM public.v_published_projects WHERE is_featured = true AND slug = 'payment-platform'),
    (SELECT count(*) FROM public.v_published_projects WHERE is_home_selected = true),
    '1,4',
    ((SELECT count(*) FROM public.v_published_projects WHERE is_featured = true AND slug = 'payment-platform') = 1
     AND (SELECT count(*) FROM public.v_published_projects WHERE is_home_selected = true) = 4)
  UNION ALL
  SELECT '15_real_media_assets_and_storage_buckets',
    (SELECT count(*) FROM public.media_assets WHERE
      (bucket_name = 'portfolio-media-published' AND visibility_scope = 'published' AND object_path IN (
        'brand/v1/designer-portrait.png','identity/v1/designer-portrait-legacy.png',
        'identity/v1/designer-portrait-solid-dark.png','identity/v1/designer-portrait-cube-cutout.png',
        'hero/v1/hero-gradient-blue.jpg'
      ))
      OR (bucket_name = 'portfolio-resumes' AND visibility_scope = 'resume' AND mime_type = 'application/pdf' AND object_path = 'resumes/v1/Midhun_M_Resume.pdf')
    ),
    (SELECT count(*) FROM storage.objects WHERE
      (bucket_id = 'portfolio-media-published' AND name IN (
        'brand/v1/designer-portrait.png','identity/v1/designer-portrait-legacy.png',
        'identity/v1/designer-portrait-solid-dark.png','identity/v1/designer-portrait-cube-cutout.png',
        'hero/v1/hero-gradient-blue.jpg'
      ))
      OR (bucket_id = 'portfolio-resumes' AND name = 'resumes/v1/Midhun_M_Resume.pdf')
    ),
    '6,6',
    ((SELECT count(*) FROM public.media_assets WHERE
      (bucket_name = 'portfolio-media-published' AND visibility_scope = 'published' AND object_path IN (
        'brand/v1/designer-portrait.png','identity/v1/designer-portrait-legacy.png',
        'identity/v1/designer-portrait-solid-dark.png','identity/v1/designer-portrait-cube-cutout.png',
        'hero/v1/hero-gradient-blue.jpg'
      ))
      OR (bucket_name = 'portfolio-resumes' AND visibility_scope = 'resume' AND mime_type = 'application/pdf' AND object_path = 'resumes/v1/Midhun_M_Resume.pdf')
    ) = 6
     AND (SELECT count(*) FROM storage.objects WHERE
      (bucket_id = 'portfolio-media-published' AND name IN (
        'brand/v1/designer-portrait.png','identity/v1/designer-portrait-legacy.png',
        'identity/v1/designer-portrait-solid-dark.png','identity/v1/designer-portrait-cube-cutout.png',
        'hero/v1/hero-gradient-blue.jpg'
      ))
      OR (bucket_id = 'portfolio-resumes' AND name = 'resumes/v1/Midhun_M_Resume.pdf')
    ) = 6)
  UNION ALL
  SELECT '16_active_real_resume_v1_exact',
    (SELECT count(*) FROM public.resume_documents rd JOIN public.media_assets ma ON ma.id = rd.media_asset_id
     WHERE rd.is_active = true AND rd.version_label = 'v1.0.0'
       AND ma.bucket_name = 'portfolio-resumes' AND ma.visibility_scope = 'resume' AND ma.mime_type = 'application/pdf'
       AND ma.object_path = 'resumes/v1/Midhun_M_Resume.pdf'),
    (SELECT count(*) FROM public.v_published_active_resume WHERE version_label = 'v1.0.0' AND public_url ~ '^https://'),
    '1,1',
    ((SELECT count(*) FROM public.resume_documents WHERE is_active = true) = 1
     AND (SELECT count(*) FROM public.resume_documents rd JOIN public.media_assets ma ON ma.id = rd.media_asset_id
          WHERE rd.is_active = true AND rd.version_label = 'v1.0.0'
            AND ma.bucket_name = 'portfolio-resumes' AND ma.visibility_scope = 'resume' AND ma.mime_type = 'application/pdf'
            AND ma.object_path = 'resumes/v1/Midhun_M_Resume.pdf') = 1
     AND (SELECT count(*) FROM public.v_published_active_resume WHERE version_label = 'v1.0.0' AND public_url ~ '^https://') = 1)
  UNION ALL
  -- B. NULL-Safe (`IS DISTINCT FROM`) Publishing Projection & Draft-URL Checks
  SELECT '17_null_safe_projection_and_visibility_violations',
    (
      (SELECT count(*) FROM public.site_settings WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data)
      + (SELECT count(*) FROM public.social_links WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_sort_order IS DISTINCT FROM sort_order)
      + (SELECT count(*) FROM public.seo_metadata WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_route_key IS DISTINCT FROM route_key)
      + (SELECT count(*) FROM public.personal_sections WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_section_key IS DISTINCT FROM section_key OR published_sort_order IS DISTINCT FROM sort_order)
      + (SELECT count(*) FROM public.impact_metrics WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_sort_order IS DISTINCT FROM sort_order)
      + (SELECT count(*) FROM public.experience_items WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_sort_order IS DISTINCT FROM sort_order)
      + (SELECT count(*) FROM public.capability_groups WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_sort_order IS DISTINCT FROM sort_order)
      + (SELECT count(*) FROM public.tool_categories WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_sort_order IS DISTINCT FROM sort_order)
      + (SELECT count(*) FROM public.credential_items WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_kind IS DISTINCT FROM kind OR published_sort_order IS DISTINCT FROM sort_order)
      + (SELECT count(*) FROM public.project_categories WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_slug IS DISTINCT FROM slug OR published_sort_order IS DISTINCT FROM sort_order)
      + (SELECT count(*) FROM public.projects WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_slug IS DISTINCT FROM slug OR published_category_id IS DISTINCT FROM category_id OR published_is_featured IS DISTINCT FROM is_featured OR published_is_home_selected IS DISTINCT FROM is_home_selected OR published_home_sort_order IS DISTINCT FROM home_sort_order OR published_sort_order IS DISTINCT FROM sort_order OR published_cover_media_id IS DISTINCT FROM cover_media_id)
      + (SELECT count(*) FROM public.case_studies WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_slug IS DISTINCT FROM slug)
      + (SELECT count(*) FROM public.archive_pins WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_project_id IS DISTINCT FROM project_id OR published_category_id IS DISTINCT FROM category_id OR published_media_asset_id IS DISTINCT FROM media_asset_id OR published_sort_order IS DISTINCT FROM sort_order)
    ),
    (
      (SELECT count(*) FROM public.projects p LEFT JOIN public.media_assets m ON m.id = p.published_cover_media_id WHERE p.published_cover_media_id IS NOT NULL AND m.visibility_scope IS DISTINCT FROM 'published')
      + (SELECT count(*) FROM public.archive_pins ap LEFT JOIN public.media_assets m ON m.id = ap.published_media_asset_id WHERE ap.published_media_asset_id IS NOT NULL AND m.visibility_scope IS DISTINCT FROM 'published')
    ),
    '0,0',
    (
      (SELECT count(*) FROM public.site_settings WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data) = 0
      AND (SELECT count(*) FROM public.social_links WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_sort_order IS DISTINCT FROM sort_order) = 0
      AND (SELECT count(*) FROM public.seo_metadata WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_route_key IS DISTINCT FROM route_key) = 0
      AND (SELECT count(*) FROM public.personal_sections WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_section_key IS DISTINCT FROM section_key OR published_sort_order IS DISTINCT FROM sort_order) = 0
      AND (SELECT count(*) FROM public.impact_metrics WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_sort_order IS DISTINCT FROM sort_order) = 0
      AND (SELECT count(*) FROM public.experience_items WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_sort_order IS DISTINCT FROM sort_order) = 0
      AND (SELECT count(*) FROM public.capability_groups WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_sort_order IS DISTINCT FROM sort_order) = 0
      AND (SELECT count(*) FROM public.tool_categories WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_sort_order IS DISTINCT FROM sort_order) = 0
      AND (SELECT count(*) FROM public.credential_items WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_kind IS DISTINCT FROM kind OR published_sort_order IS DISTINCT FROM sort_order) = 0
      AND (SELECT count(*) FROM public.project_categories WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_slug IS DISTINCT FROM slug OR published_sort_order IS DISTINCT FROM sort_order) = 0
      AND (SELECT count(*) FROM public.projects WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_slug IS DISTINCT FROM slug OR published_category_id IS DISTINCT FROM category_id OR published_is_featured IS DISTINCT FROM is_featured OR published_is_home_selected IS DISTINCT FROM is_home_selected OR published_home_sort_order IS DISTINCT FROM home_sort_order OR published_sort_order IS DISTINCT FROM sort_order OR published_cover_media_id IS DISTINCT FROM cover_media_id) = 0
      AND (SELECT count(*) FROM public.case_studies WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_slug IS DISTINCT FROM slug) = 0
      AND (SELECT count(*) FROM public.archive_pins WHERE status IS DISTINCT FROM 'published' OR published_is_visible IS DISTINCT FROM true OR has_unpublished_changes IS DISTINCT FROM false OR version IS DISTINCT FROM 1 OR published_at IS NULL OR published_data IS NULL OR published_data IS DISTINCT FROM draft_data OR published_project_id IS DISTINCT FROM project_id OR published_category_id IS DISTINCT FROM category_id OR published_media_asset_id IS DISTINCT FROM media_asset_id OR published_sort_order IS DISTINCT FROM sort_order) = 0
      AND (SELECT count(*) FROM public.projects p LEFT JOIN public.media_assets m ON m.id = p.published_cover_media_id WHERE p.published_cover_media_id IS NOT NULL AND m.visibility_scope IS DISTINCT FROM 'published') = 0
      AND (SELECT count(*) FROM public.archive_pins ap LEFT JOIN public.media_assets m ON m.id = ap.published_media_asset_id WHERE ap.published_media_asset_id IS NOT NULL AND m.visibility_scope IS DISTINCT FROM 'published') = 0
    )
  UNION ALL
  -- C. Absence of BOTH private draft buckets across ALL 13 content tables + media/resume URLs
  SELECT '18_no_private_draft_bucket_refs',
    (
      (SELECT count(*) FROM public.site_settings WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.social_links WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.seo_metadata WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.personal_sections WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.impact_metrics WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.experience_items WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.capability_groups WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.tool_categories WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.credential_items WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.project_categories WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.projects WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.case_studies WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.archive_pins WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%')
    ),
    (
      (SELECT count(*) FROM public.media_assets WHERE bucket_name IN ('portfolio-media-drafts','portfolio-resumes-drafts') OR COALESCE(public_url,'') LIKE '%portfolio-media-drafts%' OR COALESCE(public_url,'') LIKE '%portfolio-resumes-drafts%')
      + (SELECT count(*) FROM public.resume_documents WHERE COALESCE(public_url,'') LIKE '%portfolio-media-drafts%' OR COALESCE(public_url,'') LIKE '%portfolio-resumes-drafts%')
    ),
    '0,0',
    (
      (SELECT count(*) FROM public.site_settings WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.social_links WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.seo_metadata WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.personal_sections WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.impact_metrics WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.experience_items WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.capability_groups WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.tool_categories WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.credential_items WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.project_categories WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.projects WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.case_studies WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.archive_pins WHERE COALESCE(draft_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(draft_data::text,'') LIKE '%portfolio-resumes-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-media-drafts%' OR COALESCE(published_data::text,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.media_assets WHERE bucket_name IN ('portfolio-media-drafts','portfolio-resumes-drafts') OR COALESCE(public_url,'') LIKE '%portfolio-media-drafts%' OR COALESCE(public_url,'') LIKE '%portfolio-resumes-drafts%') = 0
      AND (SELECT count(*) FROM public.resume_documents WHERE COALESCE(public_url,'') LIKE '%portfolio-media-drafts%' OR COALESCE(public_url,'') LIKE '%portfolio-resumes-drafts%') = 0
    )
  UNION ALL
  -- D. Revision & Audit Exact Counts + Zero Duplicate Initial Events
  SELECT '19_seed_revisions_count_and_no_dupes',
    (SELECT count(*) FROM public.content_revisions WHERE version_number = 1 AND change_note LIKE 'Milestone B initial seed%'),
    (SELECT count(*) FROM (SELECT entity_type, entity_id FROM public.content_revisions WHERE version_number = 1 AND change_note LIKE 'Milestone B initial seed%' GROUP BY entity_type, entity_id HAVING count(*) > 1) d),
    '96,0',
    ((SELECT count(*) FROM public.content_revisions WHERE version_number = 1 AND change_note LIKE 'Milestone B initial seed%') = 96
     AND (SELECT count(*) FROM (SELECT entity_type, entity_id FROM public.content_revisions WHERE version_number = 1 AND change_note LIKE 'Milestone B initial seed%' GROUP BY entity_type, entity_id HAVING count(*) > 1) d) = 0)
  UNION ALL
  SELECT '20_seed_audits_count_and_no_dupes',
    (SELECT count(*) FROM public.admin_audit_logs WHERE metadata->>'source' = 'milestone_b_seed'),
    (SELECT count(*) FROM (SELECT action, entity_type, entity_id FROM public.admin_audit_logs WHERE metadata->>'source' = 'milestone_b_seed' GROUP BY action, entity_type, entity_id HAVING count(*) > 1) d),
    '103,0',
    ((SELECT count(*) FROM public.admin_audit_logs WHERE metadata->>'source' = 'milestone_b_seed') = 103
     AND (SELECT count(*) FROM public.admin_audit_logs WHERE metadata->>'source' = 'milestone_b_seed' AND action = 'publish') = 96
     AND (SELECT count(*) FROM public.admin_audit_logs WHERE metadata->>'source' = 'milestone_b_seed' AND action = 'media_upload') = 6
     AND (SELECT count(*) FROM public.admin_audit_logs WHERE metadata->>'source' = 'milestone_b_seed' AND action = 'resume_activate') = 1
     AND (SELECT count(*) FROM (SELECT action, entity_type, entity_id FROM public.admin_audit_logs WHERE metadata->>'source' = 'milestone_b_seed' GROUP BY action, entity_type, entity_id HAVING count(*) > 1) d) = 0)
  UNION ALL
  -- E. Retired Stage 2 Resumes Remain Inactive + Zero Test Fixtures in Public Views/Storage
  SELECT '21_retired_stage2_resumes_and_zero_public_test_fixtures',
    (SELECT count(*) FROM public.resume_documents WHERE version_label IN ('disposable-b86eab', 'disposable-a963df') AND is_active = false),
    (
      (SELECT count(*) FROM storage.objects WHERE name LIKE 'sec\_%' ESCAPE '\')
      + (SELECT count(*) FROM public.v_published_active_resume WHERE version_label LIKE 'disposable-%' OR version_label LIKE 'SecTest%')
      + (SELECT count(*) FROM public.v_published_projects WHERE slug LIKE 'disposable-%' OR slug LIKE 'sec-%' OR slug LIKE 'rev-%')
      + (SELECT count(*) FROM public.v_published_case_studies WHERE slug LIKE 'disposable-%' OR slug LIKE 'sec-%')
    ),
    '2,0',
    ((SELECT count(*) FROM public.resume_documents WHERE version_label IN ('disposable-b86eab', 'disposable-a963df') AND is_active = false) = 2
     AND (SELECT count(*) FROM storage.objects WHERE name LIKE 'sec\_%' ESCAPE '\') = 0
     AND (SELECT count(*) FROM public.v_published_active_resume WHERE version_label LIKE 'disposable-%' OR version_label LIKE 'SecTest%') = 0
     AND (SELECT count(*) FROM public.v_published_projects WHERE slug LIKE 'disposable-%' OR slug LIKE 'sec-%' OR slug LIKE 'rev-%') = 0
     AND (SELECT count(*) FROM public.v_published_case_studies WHERE slug LIKE 'disposable-%' OR slug LIKE 'sec-%') = 0)
),
overall AS (
  SELECT
    '00_migration_verdict'::text AS check_id,
    (SELECT count(*) FROM checks WHERE passed) AS observed_a,
    (SELECT count(*) FROM checks WHERE NOT passed) AS observed_b,
    '21,0 (ALL PASS)'::text AS expected,
    (NOT EXISTS (SELECT 1 FROM checks WHERE NOT passed)) AS passed
)
SELECT check_id, observed_a, observed_b, expected, CASE WHEN passed THEN 'PASS' ELSE 'FAIL' END AS status
FROM (
  SELECT * FROM overall
  UNION ALL SELECT * FROM checks
) AS r
ORDER BY check_id;
