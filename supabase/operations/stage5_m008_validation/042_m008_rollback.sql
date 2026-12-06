-- ============================================================================
-- Stage 5 / Phase D.3.0 — Exact Atomic Rollback Script (042_m008_rollback.sql)
-- Purpose:
--   Cleanly reverts `008_publication_schema_integrity.sql` back to the exact
--   Stage 4 (`004` + `007`) baseline without touching any portfolio content,
--   media, résumés, revisions, or audit logs.
-- ============================================================================

BEGIN;

-- 1. Drop 008 triggers & trigger handler functions
DO $$
DECLARE
  v_tbl TEXT;
BEGIN
  FOREACH v_tbl IN ARRAY ARRAY[
    'social_links', 'seo_metadata', 'impact_metrics', 'experience_items',
    'capability_groups', 'tool_categories', 'credential_items',
    'project_categories', 'projects', 'case_studies', 'archive_pins'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_m008_pub_integrity ON public.%I', v_tbl);
  END LOOP;
END $$;

DROP TRIGGER IF EXISTS trg_m008_media_integrity ON public.media_assets;
DROP TRIGGER IF EXISTS trg_m008_resume_integrity ON public.resume_documents;

DROP FUNCTION IF EXISTS public.guard_noncore_publication_integrity();
DROP FUNCTION IF EXISTS public.guard_media_asset_integrity();
DROP FUNCTION IF EXISTS public.guard_resume_publication_integrity();
DROP FUNCTION IF EXISTS public._lock_cms_mutation_scope(TEXT, TEXT);
DROP FUNCTION IF EXISTS public._assert_noncore_published_payload_valid(TEXT, TEXT, JSONB);

-- 2. Drop all 8 guarded concurrency RPCs introduced in 008
DROP FUNCTION IF EXISTS public.save_draft_guarded(TEXT, TEXT, JSONB, INTEGER, TIMESTAMPTZ, INTEGER, BOOLEAN, JSONB);
DROP FUNCTION IF EXISTS public.publish_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ, TEXT);
DROP FUNCTION IF EXISTS public.discard_draft_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ);
DROP FUNCTION IF EXISTS public.unpublish_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ);
DROP FUNCTION IF EXISTS public.archive_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ, TEXT);
DROP FUNCTION IF EXISTS public.delete_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ);
DROP FUNCTION IF EXISTS public.restore_revision_guarded(UUID, INTEGER, TIMESTAMPTZ);
DROP FUNCTION IF EXISTS public.reorder_items_guarded(TEXT, UUID[], JSONB, TEXT);

-- 3. Restore migration 007 implementations of `_jsonb_is_safe_url` & `_assert_core_published_payload_valid`
CREATE OR REPLACE FUNCTION public._jsonb_is_safe_url(p_val TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
DECLARE
  v_trimmed TEXT;
  v_authority TEXT;
  v_port INTEGER;
BEGIN
  IF p_val IS NULL THEN
    RETURN false;
  END IF;

  IF p_val ~ E'[\\x01-\\x1F\\x7F]' OR position(E'\\' IN p_val) > 0 THEN
    RETURN false;
  END IF;

  v_trimmed := btrim(p_val);
  IF char_length(v_trimmed) NOT BETWEEN 1 AND 600 THEN
    RETURN false;
  END IF;

  IF v_trimmed ~ '[[:space:]]' THEN
    RETURN false;
  END IF;

  IF v_trimmed ~* 'portfolio-(media|resumes)-drafts' THEN
    RETURN false;
  END IF;

  IF v_trimmed ~ '^/' THEN
    IF v_trimmed ~ '^//' OR v_trimmed ~ E'[<>"{}|^`]' THEN
      RETURN false;
    END IF;
    IF position(':' IN split_part(substring(v_trimmed FROM 2), '/', 1)) > 0 THEN
      RETURN false;
    END IF;
    RETURN true;
  END IF;

  IF v_trimmed !~ '^https://' OR v_trimmed ~ E'[<>"{}|^`]' THEN
    RETURN false;
  END IF;

  v_authority := substring(v_trimmed FROM '^https://([^/?#]+)');
  IF v_authority IS NULL OR position('@' IN v_authority) > 0 THEN
    RETURN false;
  END IF;

  IF v_authority !~ '^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+(:[0-9]{1,5})?$' THEN
    RETURN false;
  END IF;

  IF v_authority ~ ':[0-9]+$' THEN
    v_port := substring(v_authority FROM ':([0-9]+)$')::integer;
    IF v_port < 1 OR v_port > 65535 THEN
      RETURN false;
    END IF;
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public._jsonb_is_safe_url(TEXT) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public._assert_core_published_payload_valid(
  p_table TEXT,
  p_key TEXT,
  p_payload JSONB
)
RETURNS VOID
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
DECLARE
  v_req_keys TEXT[];
  v_k TEXT;
  v_elem JSONB;
  v_palette_key TEXT;
  v_palette_arr JSONB;
  v_hex JSONB;
BEGIN
  IF p_payload IS NULL OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' OR p_payload = '{}'::jsonb THEN
    RAISE EXCEPTION 'Published % (%) payload must be a non-empty JSON object', p_table, COALESCE(p_key, 'singleton')
      USING ERRCODE = '22023';
  END IF;

  IF p_table = 'site_settings' THEN
    v_req_keys := ARRAY[
      'brandName', 'availabilityLabel', 'locationShort', 'locationFull',
      'contactEmail', 'contactPhone', 'shortBio', 'footerOverline',
      'footerPersonalHeadline', 'footerPersonalSubtext', 'footerWorksHeadline',
      'footerWorksSubtext', 'copyrightText', 'roleLabel'
    ];
    FOREACH v_k IN ARRAY v_req_keys LOOP
      IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
        RAISE EXCEPTION 'Published site_settings requires non-empty string field "%"', v_k
          USING ERRCODE = '22023';
      END IF;
    END LOOP;

    IF (p_payload->>'contactEmail') !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' THEN
      RAISE EXCEPTION 'Published site_settings field "contactEmail" must be a valid email address'
        USING ERRCODE = '22023';
    END IF;

    IF jsonb_typeof(p_payload->'availabilityActive') IS DISTINCT FROM 'boolean' THEN
      RAISE EXCEPTION 'Published site_settings requires boolean field "availabilityActive"'
        USING ERRCODE = '22023';
    END IF;

    IF jsonb_typeof(p_payload->'heroStagePalettes') IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'Published site_settings requires object "heroStagePalettes"'
        USING ERRCODE = '22023';
    END IF;

    FOREACH v_palette_key IN ARRAY ARRAY['home', 'about', 'works', 'archive', 'caseStudy', 'minimal'] LOOP
      v_palette_arr := (p_payload->'heroStagePalettes')->v_palette_key;
      IF v_palette_arr IS NULL OR jsonb_typeof(v_palette_arr) IS DISTINCT FROM 'array' OR jsonb_array_length(v_palette_arr) < 2 THEN
        RAISE EXCEPTION 'Published site_settings heroStagePalettes.% must contain at least 2 hex colors', v_palette_key
          USING ERRCODE = '22023';
      END IF;
      FOR v_hex IN SELECT * FROM jsonb_array_elements(v_palette_arr) LOOP
        IF jsonb_typeof(v_hex) IS DISTINCT FROM 'string' OR (v_hex #>> '{}') !~ '^#[0-9A-Fa-f]{6}$' THEN
          RAISE EXCEPTION 'Published site_settings heroStagePalettes.% contains invalid hex color', v_palette_key
            USING ERRCODE = '22023';
        END IF;
      END LOOP;
    END LOOP;

    IF jsonb_typeof(p_payload->'notFound') IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'Published site_settings requires object "notFound"'
        USING ERRCODE = '22023';
    END IF;
    FOREACH v_k IN ARRAY ARRAY['badge', 'title', 'description', 'ctaLabel'] LOOP
      IF NOT public._jsonb_is_nonempty_str(p_payload->'notFound', v_k) THEN
        RAISE EXCEPTION 'Published site_settings notFound.% must be a non-empty string', v_k
          USING ERRCODE = '22023';
      END IF;
    END LOOP;

    RETURN;
  END IF;

  IF p_table = 'personal_sections' THEN
    CASE p_key
      WHEN 'hero' THEN
        FOREACH v_k IN ARRAY ARRAY[
          'greeting', 'roleLine1', 'roleLine2', 'statementTitle', 'statementDesc',
          'overline', 'headlineStart', 'headlineMiddle', 'headlineEnd', 'headlineAccent',
          'bio', 'primaryCta', 'secondaryCta', 'resumeUrl', 'portrait', 'portraitTag'
        ] LOOP
          IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
            RAISE EXCEPTION 'Published personal_sections(hero) requires non-empty string "%"', v_k USING ERRCODE = '22023';
          END IF;
        END LOOP;
        IF NOT public._jsonb_is_safe_url(p_payload->>'portrait') OR NOT public._jsonb_is_safe_url(p_payload->>'resumeUrl') THEN
          RAISE EXCEPTION 'Published personal_sections(hero) URLs must use https:// or relative / paths' USING ERRCODE = '22023';
        END IF;
        IF jsonb_typeof(p_payload->'pillars') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'pillars') < 1 THEN
          RAISE EXCEPTION 'Published personal_sections(hero) requires at least 1 pillar item' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'pillars') LOOP
          IF NOT public._jsonb_is_nonempty_str(v_elem, 'number') OR NOT public._jsonb_is_nonempty_str(v_elem, 'label') THEN
            RAISE EXCEPTION 'Published personal_sections(hero).pillars items require "number" and "label"' USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'statement' THEN
        FOREACH v_k IN ARRAY ARRAY['text', 'tagline'] LOOP
          IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
            RAISE EXCEPTION 'Published personal_sections(statement) requires non-empty string "%"', v_k USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'identity' THEN
        FOREACH v_k IN ARRAY ARRAY[
          'sectionTag', 'metaLabel', 'headlineStart', 'headlineAccent',
          'leadColumn', 'detailColumnPrimary', 'detailColumnSecondary', 'storyCtaLabel'
        ] LOOP
          IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
            RAISE EXCEPTION 'Published personal_sections(identity) requires non-empty string "%"', v_k USING ERRCODE = '22023';
          END IF;
        END LOOP;
        IF jsonb_typeof(p_payload->'frames') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'frames') < 1 THEN
          RAISE EXCEPTION 'Published personal_sections(identity) requires at least 1 frame' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'frames') LOOP
          IF NOT public._jsonb_is_nonempty_str(v_elem, 'id')
             OR NOT public._jsonb_is_nonempty_str(v_elem, 'image')
             OR NOT public._jsonb_is_nonempty_str(v_elem, 'alt')
             OR NOT public._jsonb_is_nonempty_str(v_elem, 'tag')
             OR NOT public._jsonb_is_nonempty_str(v_elem, 'caption')
             OR NOT (
               (v_elem ? 'tint')
               AND jsonb_typeof(v_elem->'tint') = 'string'
               AND COALESCE(v_elem->>'tint', '') IN ('halftone', 'warm', 'mono', 'editorial')
             )
             OR NOT public._jsonb_is_safe_url(v_elem->>'image') THEN
            RAISE EXCEPTION 'Published personal_sections(identity).frames contains invalid frame object' USING ERRCODE = '22023';
          END IF;
        END LOOP;
        IF jsonb_typeof(p_payload->'highlights') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'highlights') < 1 THEN
          RAISE EXCEPTION 'Published personal_sections(identity) requires at least 1 highlight' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'highlights') LOOP
          IF NOT public._jsonb_is_nonempty_str(v_elem, 'id')
             OR NOT public._jsonb_is_nonempty_str(v_elem, 'title')
             OR NOT public._jsonb_is_nonempty_str(v_elem, 'subtitle')
             OR NOT (
               (v_elem ? 'icon')
               AND jsonb_typeof(v_elem->'icon') = 'string'
               AND COALESCE(v_elem->>'icon', '') IN ('award', 'compass', 'layers', 'terminal')
             ) THEN
            RAISE EXCEPTION 'Published personal_sections(identity).highlights contains invalid highlight object' USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'philosophy' THEN
        FOREACH v_k IN ARRAY ARRAY['sectionTag', 'sidebarHeadlineTop', 'sidebarHeadlineAccent', 'lead'] LOOP
          IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
            RAISE EXCEPTION 'Published personal_sections(philosophy) requires non-empty string "%"', v_k USING ERRCODE = '22023';
          END IF;
        END LOOP;
        IF jsonb_typeof(p_payload->'principles') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'principles') < 1 THEN
          RAISE EXCEPTION 'Published personal_sections(philosophy) requires at least 1 principle' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'principles') LOOP
          IF NOT public._jsonb_is_nonempty_str(v_elem, 'title')
             OR NOT public._jsonb_is_nonempty_str(v_elem, 'description')
             OR NOT public._jsonb_is_nonempty_str(v_elem, 'image')
             OR NOT public._jsonb_is_nonempty_str(v_elem, 'alt')
             OR NOT public._jsonb_is_safe_url(v_elem->>'image') THEN
            RAISE EXCEPTION 'Published personal_sections(philosophy).principles contains invalid principle object' USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'legacy' THEN
        FOREACH v_k IN ARRAY ARRAY['sectionTag', 'headlinePart1', 'headlinePart2', 'statementLead', 'statementDetail'] LOOP
          IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
            RAISE EXCEPTION 'Published personal_sections(legacy) requires non-empty string "%"', v_k USING ERRCODE = '22023';
          END IF;
        END LOOP;
        IF jsonb_typeof(p_payload->'marqueeRow1') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'marqueeRow1') < 3
           OR jsonb_typeof(p_payload->'marqueeRow2') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'marqueeRow2') < 3 THEN
          RAISE EXCEPTION 'Published personal_sections(legacy) marquee arrays require at least 3 items' USING ERRCODE = '22023';
        END IF;

      WHEN 'career_bridge', 'works_bridge' THEN
        FOREACH v_k IN ARRAY ARRAY['title', 'description', 'ctaLabel', 'ctaRoute'] LOOP
          IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
            RAISE EXCEPTION 'Published personal_sections(%) requires non-empty string "%"', p_key, v_k USING ERRCODE = '22023';
          END IF;
        END LOOP;
        IF (p_payload->>'ctaRoute') !~ '^/[a-z0-9/_-]*$' OR (p_payload->>'ctaRoute') ~ '//' THEN
          RAISE EXCEPTION 'Published personal_sections(%) ctaRoute must match internal route format', p_key USING ERRCODE = '22023';
        END IF;

      WHEN 'about_hero' THEN
        FOREACH v_k IN ARRAY ARRAY['title', 'subtext', 'resumeCtaLabel', 'worksCtaLabel'] LOOP
          IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
            RAISE EXCEPTION 'Published personal_sections(about_hero) requires non-empty string "%"', v_k USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'about_story' THEN
        FOREACH v_k IN ARRAY ARRAY[
          'sectionTag', 'sidebarHeadlineTop', 'sidebarHeadlineBottom', 'lead', 'paragraph',
          'careerSectionTag', 'careerPixelTitle', 'capabilitiesSectionTag', 'capabilitiesHeadline',
          'credentialsSectionTag', 'credentialsHeadline'
        ] LOOP
          IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
            RAISE EXCEPTION 'Published personal_sections(about_story) requires non-empty string "%"', v_k USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'works_hero' THEN
        FOREACH v_k IN ARRAY ARRAY[
          'overline', 'headlineStart', 'headlineMiddle', 'headlineAccent', 'lead',
          'selectedBadge', 'selectedHeadline', 'selectedSubtext', 'selectedCta', 'galleryTitle'
        ] LOOP
          IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
            RAISE EXCEPTION 'Published personal_sections(works_hero) requires non-empty string "%"', v_k USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'archive_hero' THEN
        FOREACH v_k IN ARRAY ARRAY['headline', 'description'] LOOP
          IF NOT public._jsonb_is_nonempty_str(p_payload, v_k) THEN
            RAISE EXCEPTION 'Published personal_sections(archive_hero) requires non-empty string "%"', v_k USING ERRCODE = '22023';
          END IF;
        END LOOP;
    END CASE;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public._assert_core_published_payload_valid(TEXT, TEXT, JSONB) FROM PUBLIC, anon, authenticated;

-- 4. Restore Stage 4 (004 + 007) implementations of all legacy RPCs modified in 008
CREATE OR REPLACE FUNCTION public.publish_content(
  p_table TEXT,
  p_id TEXT,
  p_note TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_draft JSONB;
  v_meta JSONB := '{}'::jsonb;
  v_new_version INTEGER;
  v_published_at TIMESTAMPTZ;
  v_note TEXT;
  v_media_scope TEXT;
  v_cover_media_id UUID;
  v_pin_media_id UUID;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM set_config('app.cms_rpc_action', 'publish', true);

  v_actor := auth.uid();
  v_note := left(COALESCE(p_note, ''), 240);

  IF p_table = 'projects' THEN
    SELECT cover_media_id INTO v_cover_media_id
    FROM public.projects WHERE id::text = p_id;
    IF v_cover_media_id IS NOT NULL THEN
      SELECT visibility_scope INTO v_media_scope
      FROM public.media_assets WHERE id = v_cover_media_id;
      IF v_media_scope IS DISTINCT FROM 'published' THEN
        RAISE EXCEPTION 'Cannot publish project: cover_media_id (%) must be promoted to portfolio-media-published first', v_cover_media_id
          USING ERRCODE = '22023';
      END IF;
    END IF;
  ELSIF p_table = 'archive_pins' THEN
    SELECT media_asset_id INTO v_pin_media_id
    FROM public.archive_pins WHERE id::text = p_id;
    IF v_pin_media_id IS NOT NULL THEN
      SELECT visibility_scope INTO v_media_scope
      FROM public.media_assets WHERE id = v_pin_media_id;
      IF v_media_scope IS DISTINCT FROM 'published' THEN
        RAISE EXCEPTION 'Cannot publish archive pin: media_asset_id (%) must be promoted to portfolio-media-published first', v_pin_media_id
          USING ERRCODE = '22023';
      END IF;
    END IF;
  END IF;

  CASE p_table
    WHEN 'site_settings' THEN
      UPDATE public.site_settings
      SET published_data = draft_data,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'social_links' THEN
      UPDATE public.social_links
      SET published_data = draft_data,
          published_sort_order = sort_order,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'seo_metadata' THEN
      UPDATE public.seo_metadata
      SET published_data = draft_data,
          published_route_key = route_key,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('route_key', route_key, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'personal_sections' THEN
      UPDATE public.personal_sections
      SET published_data = draft_data,
          published_section_key = section_key,
          published_sort_order = sort_order,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('section_key', section_key, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'impact_metrics' THEN
      UPDATE public.impact_metrics
      SET published_data = draft_data,
          published_sort_order = sort_order,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'experience_items' THEN
      UPDATE public.experience_items
      SET published_data = draft_data,
          published_sort_order = sort_order,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'capability_groups' THEN
      UPDATE public.capability_groups
      SET published_data = draft_data,
          published_sort_order = sort_order,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'tool_categories' THEN
      UPDATE public.tool_categories
      SET published_data = draft_data,
          published_sort_order = sort_order,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'credential_items' THEN
      UPDATE public.credential_items
      SET published_data = draft_data,
          published_kind = kind,
          published_sort_order = sort_order,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('kind', kind, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'project_categories' THEN
      UPDATE public.project_categories
      SET published_data = draft_data,
          published_slug = slug,
          published_sort_order = sort_order,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('slug', slug, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'projects' THEN
      UPDATE public.projects
      SET published_data = draft_data,
          published_slug = slug,
          published_category_id = category_id,
          published_is_featured = is_featured,
          published_is_home_selected = is_home_selected,
          published_home_sort_order = home_sort_order,
          published_sort_order = sort_order,
          published_is_visible = is_visible,
          published_cover_media_id = cover_media_id,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object(
          'slug', slug,
          'category_id', category_id,
          'is_featured', is_featured,
          'is_home_selected', is_home_selected,
          'home_sort_order', home_sort_order,
          'sort_order', sort_order,
          'is_visible', is_visible,
          'cover_media_id', cover_media_id
        )
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'case_studies' THEN
      UPDATE public.case_studies
      SET published_data = draft_data,
          published_slug = slug,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('slug', slug, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;

    WHEN 'archive_pins' THEN
      UPDATE public.archive_pins
      SET published_data = draft_data,
          published_project_id = project_id,
          published_category_id = category_id,
          published_media_asset_id = media_asset_id,
          published_sort_order = sort_order,
          published_is_visible = is_visible,
          status = 'published',
          has_unpublished_changes = false,
          version = version + 1,
          published_at = now(),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object(
          'project_id', project_id,
          'category_id', category_id,
          'media_asset_id', media_asset_id,
          'sort_order', sort_order,
          'is_visible', is_visible
        )
      INTO v_draft, v_new_version, v_published_at, v_meta;
  END CASE;

  IF v_new_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
  END IF;

  PERFORM public._assert_no_draft_media_urls(v_draft);

  INSERT INTO public.content_revisions (
    entity_type,
    entity_id,
    version_number,
    snapshot_json,
    metadata_snapshot,
    change_note,
    created_by
  )
  VALUES (
    p_table,
    p_id,
    v_new_version,
    v_draft,
    COALESCE(v_meta, '{}'::jsonb),
    v_note,
    v_actor
  );

  INSERT INTO public.admin_audit_logs (
    actor_user_id,
    action,
    entity_type,
    entity_id,
    metadata
  )
  VALUES (
    v_actor,
    'publish',
    p_table,
    p_id,
    jsonb_build_object(
      'version', v_new_version,
      'note', v_note,
      'published_at', v_published_at
    )
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', p_table,
    'id', p_id,
    'status', 'published',
    'version', v_new_version,
    'published_at', v_published_at
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.unpublish_content(
  p_table TEXT,
  p_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_version INTEGER;
  v_row_count INTEGER := 0;
  v_section_key TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);

  IF p_table = 'site_settings' THEN
    RAISE EXCEPTION 'Core site_settings singleton cannot be unpublished'
      USING ERRCODE = '22023';
  END IF;

  IF p_table = 'personal_sections' THEN
    SELECT section_key INTO v_section_key
    FROM public.personal_sections
    WHERE id::text = p_id;

    IF v_section_key IS NOT NULL AND public._is_protected_core_section(v_section_key) THEN
      RAISE EXCEPTION 'Core personal_section (%) cannot be unpublished', v_section_key
        USING ERRCODE = '22023';
    END IF;
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'unpublish', true);
  v_actor := auth.uid();

  EXECUTE format(
    'UPDATE public.%I
     SET status = ''draft'',
         published_is_visible = false,
         updated_by = $1
     WHERE id::text = $2
     RETURNING version',
    p_table
  )
  INTO v_version
  USING v_actor, p_id;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 OR v_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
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
    'unpublish',
    p_table,
    p_id,
    jsonb_build_object('version', v_version)
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', p_table,
    'id', p_id,
    'status', 'draft',
    'version', v_version
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.archive_content(
  p_table TEXT,
  p_id TEXT,
  p_note TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_version INTEGER;
  v_row_count INTEGER := 0;
  v_note TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  IF p_table NOT IN (
    'social_links',
    'impact_metrics',
    'experience_items',
    'capability_groups',
    'tool_categories',
    'credential_items',
    'project_categories',
    'projects',
    'case_studies',
    'archive_pins'
  ) THEN
    RAISE EXCEPTION 'Table % does not support archival', p_table
      USING ERRCODE = '22023';
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'archive', true);
  v_actor := auth.uid();
  v_note := left(COALESCE(p_note, ''), 240);

  IF p_table = 'projects' THEN
    UPDATE public.projects
    SET status = 'archived',
        is_visible = false,
        published_is_visible = false,
        is_featured = false,
        published_is_featured = false,
        is_home_selected = false,
        published_is_home_selected = false,
        updated_by = v_actor
    WHERE id::text = p_id
    RETURNING version INTO v_version;
  ELSE
    EXECUTE format(
      'UPDATE public.%I
       SET status = ''archived'',
           is_visible = false,
           published_is_visible = false,
           updated_by = $1
       WHERE id::text = $2
       RETURNING version',
      p_table
    )
    INTO v_version
    USING v_actor, p_id;
  END IF;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 OR v_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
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
    'archive',
    p_table,
    p_id,
    jsonb_build_object('version', v_version, 'note', v_note)
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', p_table,
    'id', p_id,
    'status', 'archived',
    'version', v_version
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_content(
  p_table TEXT,
  p_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_status TEXT;
  v_version INTEGER;
  v_draft JSONB;
  v_row_count INTEGER := 0;
  v_dep_count INTEGER := 0;
  v_section_key TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);

  IF p_table = 'site_settings' THEN
    RAISE EXCEPTION 'site_settings singleton cannot be deleted'
      USING ERRCODE = '22023';
  END IF;

  IF p_table = 'personal_sections' THEN
    SELECT section_key INTO v_section_key
    FROM public.personal_sections
    WHERE id::text = p_id;

    IF v_section_key IS NOT NULL AND public._is_protected_core_section(v_section_key) THEN
      RAISE EXCEPTION 'Core personal_section (%) cannot be deleted', v_section_key
        USING ERRCODE = '22023';
    END IF;
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'delete', true);
  v_actor := auth.uid();

  EXECUTE format(
    'SELECT status, version, draft_data FROM public.%I WHERE id::text = $1',
    p_table
  )
  INTO v_status, v_version, v_draft
  USING p_id;

  IF v_status IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
  END IF;

  IF v_status = 'published' THEN
    RAISE EXCEPTION 'Cannot delete published content (%:%); unpublish or archive it first', p_table, p_id
      USING ERRCODE = '22023';
  END IF;

  IF p_table = 'project_categories' THEN
    SELECT
      (SELECT count(*) FROM public.projects WHERE category_id::text = p_id OR published_category_id::text = p_id)
      + (SELECT count(*) FROM public.archive_pins WHERE category_id::text = p_id OR published_category_id::text = p_id)
    INTO v_dep_count;

    IF v_dep_count > 0 THEN
      RAISE EXCEPTION 'Cannot delete category %: referenced by % project/pin record(s)', p_id, v_dep_count
        USING ERRCODE = '23503';
    END IF;
  ELSIF p_table = 'projects' THEN
    SELECT
      (SELECT count(*) FROM public.case_studies WHERE project_id::text = p_id)
      + (SELECT count(*) FROM public.archive_pins WHERE project_id::text = p_id OR published_project_id::text = p_id)
    INTO v_dep_count;

    IF v_dep_count > 0 THEN
      RAISE EXCEPTION 'Cannot delete project %: referenced by % case study or archive pin record(s)', p_id, v_dep_count
        USING ERRCODE = '23503';
    END IF;
  END IF;

  INSERT INTO public.content_revisions (
    entity_type,
    entity_id,
    version_number,
    snapshot_json,
    metadata_snapshot,
    change_note,
    created_by
  )
  VALUES (
    p_table,
    p_id,
    GREATEST(v_version, 1),
    v_draft,
    jsonb_build_object('pre_delete_status', v_status),
    'Pre-delete snapshot',
    v_actor
  );

  EXECUTE format('DELETE FROM public.%I WHERE id::text = $1', p_table)
  USING p_id;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 THEN
    RAISE EXCEPTION 'Expected 1 deleted row in % for id %, got %', p_table, p_id, v_row_count
      USING ERRCODE = 'P0002';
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
    'delete',
    p_table,
    p_id,
    jsonb_build_object('previous_status', v_status, 'version', v_version)
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', p_table,
    'id', p_id,
    'deleted', true
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.discard_draft(
  p_table TEXT,
  p_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_version INTEGER;
  v_has_published BOOLEAN;
  v_row_count INTEGER := 0;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM set_config('app.cms_rpc_action', 'discard_draft', true);
  v_actor := auth.uid();

  EXECUTE format(
    'SELECT (published_data IS NOT NULL), version FROM public.%I WHERE id::text = $1',
    p_table
  )
  INTO v_has_published, v_version
  USING p_id;

  IF v_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT COALESCE(v_has_published, false) THEN
    RAISE EXCEPTION 'Cannot discard draft when no published snapshot exists for %:%', p_table, p_id
      USING ERRCODE = '22023';
  END IF;

  CASE p_table
    WHEN 'site_settings' THEN
      UPDATE public.site_settings
      SET draft_data = published_data, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'social_links' THEN
      UPDATE public.social_links
      SET draft_data = published_data, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'seo_metadata' THEN
      UPDATE public.seo_metadata
      SET draft_data = published_data, route_key = COALESCE(published_route_key, route_key), is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'personal_sections' THEN
      UPDATE public.personal_sections
      SET draft_data = published_data, section_key = COALESCE(published_section_key, section_key), sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'impact_metrics' THEN
      UPDATE public.impact_metrics
      SET draft_data = published_data, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'experience_items' THEN
      UPDATE public.experience_items
      SET draft_data = published_data, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'capability_groups' THEN
      UPDATE public.capability_groups
      SET draft_data = published_data, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'tool_categories' THEN
      UPDATE public.tool_categories
      SET draft_data = published_data, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'credential_items' THEN
      UPDATE public.credential_items
      SET draft_data = published_data, kind = COALESCE(published_kind, kind), sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'project_categories' THEN
      UPDATE public.project_categories
      SET draft_data = published_data, slug = COALESCE(published_slug, slug), sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'projects' THEN
      UPDATE public.projects
      SET draft_data = published_data, slug = COALESCE(published_slug, slug), category_id = published_category_id,
          is_featured = published_is_featured, is_home_selected = published_is_home_selected,
          home_sort_order = published_home_sort_order, sort_order = published_sort_order,
          is_visible = published_is_visible, cover_media_id = published_cover_media_id,
          has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'case_studies' THEN
      UPDATE public.case_studies
      SET draft_data = published_data, slug = COALESCE(published_slug, slug), is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
    WHEN 'archive_pins' THEN
      UPDATE public.archive_pins
      SET draft_data = published_data, project_id = published_project_id, category_id = published_category_id,
          media_asset_id = published_media_asset_id, sort_order = published_sort_order, is_visible = published_is_visible,
          has_unpublished_changes = false, updated_by = v_actor
      WHERE id::text = p_id;
  END CASE;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 THEN
    RAISE EXCEPTION 'Expected 1 reverted row in % for id %, got %', p_table, p_id, v_row_count
      USING ERRCODE = 'P0002';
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
    'discard_draft',
    p_table,
    p_id,
    jsonb_build_object('reverted_to_version', v_version)
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', p_table,
    'id', p_id,
    'has_unpublished_changes', false,
    'version', v_version
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.restore_revision(
  p_revision_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_rev public.content_revisions%ROWTYPE;
  v_meta JSONB;
  v_row_count INTEGER := 0;
  v_current_section_key TEXT;
  v_rev_section_key TEXT;
  v_cat_id UUID;
  v_cover_id UUID;
  v_proj_id UUID;
  v_pin_media_id UUID;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  v_actor := auth.uid();

  SELECT * INTO v_rev
  FROM public.content_revisions
  WHERE id = p_revision_id;

  IF v_rev.id IS NULL THEN
    RAISE EXCEPTION 'Revision not found: %', p_revision_id
      USING ERRCODE = 'P0002';
  END IF;

  PERFORM public._assert_valid_content_table(v_rev.entity_type);

  IF v_rev.entity_type IN ('site_settings', 'personal_sections')
     AND (v_rev.snapshot_json IS NULL OR jsonb_typeof(v_rev.snapshot_json) IS DISTINCT FROM 'object') THEN
    RAISE EXCEPTION 'Cannot restore invalid revision snapshot for core entity %', v_rev.entity_type
      USING ERRCODE = '22023';
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'restore_revision', true);
  v_meta := COALESCE(v_rev.metadata_snapshot, '{}'::jsonb);

  CASE v_rev.entity_type
    WHEN 'site_settings' THEN
      UPDATE public.site_settings
      SET draft_data = v_rev.snapshot_json,
          is_visible = true,
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'social_links' THEN
      UPDATE public.social_links
      SET draft_data = v_rev.snapshot_json,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'seo_metadata' THEN
      UPDATE public.seo_metadata
      SET draft_data = v_rev.snapshot_json,
          route_key = COALESCE(NULLIF(v_meta->>'route_key', ''), route_key),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'personal_sections' THEN
      SELECT section_key INTO v_current_section_key
      FROM public.personal_sections
      WHERE id::text = v_rev.entity_id;

      v_rev_section_key := NULLIF(v_meta->>'section_key', '');
      IF v_current_section_key IS NOT NULL
         AND public._is_protected_core_section(v_current_section_key) THEN
        IF v_rev_section_key IS NOT NULL AND v_rev_section_key IS DISTINCT FROM v_current_section_key THEN
          RAISE EXCEPTION 'Cannot restore revision: metadata section_key (%) mismatches core section (%)', v_rev_section_key, v_current_section_key
            USING ERRCODE = '22023';
        END IF;

        UPDATE public.personal_sections
        SET draft_data = v_rev.snapshot_json,
            sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
            is_visible = true,
            has_unpublished_changes = true,
            updated_by = v_actor
        WHERE id::text = v_rev.entity_id;
      ELSE
        UPDATE public.personal_sections
        SET draft_data = v_rev.snapshot_json,
            section_key = COALESCE(v_rev_section_key, section_key),
            sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
            is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
            has_unpublished_changes = true,
            updated_by = v_actor
        WHERE id::text = v_rev.entity_id;
      END IF;

    WHEN 'impact_metrics' THEN
      UPDATE public.impact_metrics
      SET draft_data = v_rev.snapshot_json,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'experience_items' THEN
      UPDATE public.experience_items
      SET draft_data = v_rev.snapshot_json,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'capability_groups' THEN
      UPDATE public.capability_groups
      SET draft_data = v_rev.snapshot_json,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'tool_categories' THEN
      UPDATE public.tool_categories
      SET draft_data = v_rev.snapshot_json,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'credential_items' THEN
      UPDATE public.credential_items
      SET draft_data = v_rev.snapshot_json,
          kind = COALESCE(NULLIF(v_meta->>'kind', ''), kind),
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'project_categories' THEN
      UPDATE public.project_categories
      SET draft_data = v_rev.snapshot_json,
          slug = COALESCE(NULLIF(v_meta->>'slug', ''), slug),
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'projects' THEN
      v_cat_id := NULLIF(v_meta->>'category_id', '')::uuid;
      IF v_cat_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.project_categories WHERE id = v_cat_id) THEN
        v_cat_id := NULL;
      END IF;

      v_cover_id := NULLIF(v_meta->>'cover_media_id', '')::uuid;
      IF v_cover_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.media_assets WHERE id = v_cover_id) THEN
        v_cover_id := NULL;
      END IF;

      UPDATE public.projects
      SET draft_data = v_rev.snapshot_json,
          slug = COALESCE(NULLIF(v_meta->>'slug', ''), slug),
          category_id = CASE WHEN v_meta ? 'category_id' THEN v_cat_id ELSE category_id END,
          is_featured = COALESCE((v_meta->>'is_featured')::boolean, is_featured),
          is_home_selected = COALESCE((v_meta->>'is_home_selected')::boolean, is_home_selected),
          home_sort_order = COALESCE((v_meta->>'home_sort_order')::integer, home_sort_order),
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          cover_media_id = CASE WHEN v_meta ? 'cover_media_id' THEN v_cover_id ELSE cover_media_id END,
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'case_studies' THEN
      UPDATE public.case_studies
      SET draft_data = v_rev.snapshot_json,
          slug = COALESCE(NULLIF(v_meta->>'slug', ''), slug),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

    WHEN 'archive_pins' THEN
      v_proj_id := NULLIF(v_meta->>'project_id', '')::uuid;
      IF v_proj_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.projects WHERE id = v_proj_id) THEN
        v_proj_id := NULL;
      END IF;

      v_cat_id := NULLIF(v_meta->>'category_id', '')::uuid;
      IF v_cat_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.project_categories WHERE id = v_cat_id) THEN
        v_cat_id := NULL;
      END IF;

      v_pin_media_id := NULLIF(v_meta->>'media_asset_id', '')::uuid;
      IF v_pin_media_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.media_assets WHERE id = v_pin_media_id) THEN
        v_pin_media_id := NULL;
      END IF;

      UPDATE public.archive_pins
      SET draft_data = v_rev.snapshot_json,
          project_id = CASE WHEN v_meta ? 'project_id' THEN v_proj_id ELSE project_id END,
          category_id = CASE WHEN v_meta ? 'category_id' THEN v_cat_id ELSE category_id END,
          media_asset_id = CASE WHEN v_meta ? 'media_asset_id' THEN v_pin_media_id ELSE media_asset_id END,
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;
  END CASE;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 THEN
    RAISE EXCEPTION 'Target record %:% not uniquely matched during restore (updated rows=%)',
      v_rev.entity_type, v_rev.entity_id, v_row_count
      USING ERRCODE = 'P0002';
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
    'restore_revision',
    v_rev.entity_type,
    v_rev.entity_id,
    jsonb_build_object(
      'revision_id', p_revision_id,
      'restored_version', v_rev.version_number,
      'restored_metadata', (v_meta <> '{}'::jsonb)
    )
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', v_rev.entity_type,
    'id', v_rev.entity_id,
    'restored_version', v_rev.version_number,
    'loaded_into', 'draft'
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.reorder_items(
  p_table TEXT,
  p_ids UUID[],
  p_column TEXT DEFAULT 'sort_order'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_expected INTEGER;
  v_distinct INTEGER;
  v_updated INTEGER := 0;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  IF p_table NOT IN (
    'social_links',
    'personal_sections',
    'impact_metrics',
    'experience_items',
    'capability_groups',
    'tool_categories',
    'credential_items',
    'project_categories',
    'projects',
    'archive_pins'
  ) THEN
    RAISE EXCEPTION 'Table % does not support batch reordering', p_table
      USING ERRCODE = '22023';
  END IF;

  IF p_column NOT IN ('sort_order', 'home_sort_order') THEN
    RAISE EXCEPTION 'Invalid sort column: %', p_column
      USING ERRCODE = '22023';
  END IF;

  IF p_column = 'home_sort_order' AND p_table <> 'projects' THEN
    RAISE EXCEPTION 'home_sort_order is only valid on projects'
      USING ERRCODE = '22023';
  END IF;

  v_expected := COALESCE(array_length(p_ids, 1), 0);
  IF v_expected = 0 THEN
    RAISE EXCEPTION 'p_ids array must not be empty'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (SELECT 1 FROM unnest(p_ids) AS x WHERE x IS NULL) THEN
    RAISE EXCEPTION 'p_ids array must not contain NULL values'
      USING ERRCODE = '22023';
  END IF;

  SELECT count(DISTINCT x) INTO v_distinct FROM unnest(p_ids) AS x;
  IF v_distinct <> v_expected THEN
    RAISE EXCEPTION 'Duplicate IDs detected in p_ids (% unique out of %)', v_distinct, v_expected
      USING ERRCODE = '22023';
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'reorder', true);
  v_actor := auth.uid();

  EXECUTE format(
    'UPDATE public.%I AS t
     SET %I = ord.pos,
         updated_by = $1
     FROM unnest($2) WITH ORDINALITY AS ord(item_id, pos)
     WHERE t.id = ord.item_id',
    p_table,
    p_column
  )
  USING v_actor, p_ids;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> v_expected THEN
    RAISE EXCEPTION 'Ordering failed: expected % valid IDs in %, matched %',
      v_expected, p_table, v_updated
      USING ERRCODE = 'P0002';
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
    'reorder',
    p_table,
    NULL,
    jsonb_build_object(
      'column', p_column,
      'mode', 'draft_only',
      'count', v_updated,
      'ordered_ids', to_jsonb(p_ids)
    )
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'table', p_table,
    'column', p_column,
    'mode', 'draft_only',
    'updated_count', v_updated
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_media_asset(
  p_media_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_bucket TEXT;
  v_path TEXT;
  v_row_count INTEGER := 0;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  SELECT bucket_name, object_path
  INTO v_bucket, v_path
  FROM public.media_assets
  WHERE id = p_media_id;

  IF v_path IS NULL THEN
    RAISE EXCEPTION 'Media asset not found: %', p_media_id
      USING ERRCODE = 'P0002';
  END IF;

  IF public.is_media_asset_protected(p_media_id)
     OR EXISTS (SELECT 1 FROM public.resume_documents WHERE media_asset_id = p_media_id) THEN
    RAISE EXCEPTION 'Cannot delete media asset %: actively referenced by portfolio content or resume record', p_media_id
      USING ERRCODE = '22023';
  END IF;

  v_actor := auth.uid();

  DELETE FROM public.media_assets WHERE id = p_media_id;
  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 THEN
    RAISE EXCEPTION 'Failed to delete media asset % (rows=%)', p_media_id, v_row_count
      USING ERRCODE = 'P0002';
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
    'media_delete',
    'media_assets',
    p_media_id::text,
    jsonb_build_object('bucket_name', v_bucket, 'object_path', v_path)
  );

  RETURN jsonb_build_object(
    'id', p_media_id,
    'bucket_name', v_bucket,
    'object_path', v_path,
    'deleted', true
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.activate_resume(
  p_resume_id UUID,
  p_promoted_media_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_version_label TEXT;
  v_target_media_id UUID;
  v_public_url TEXT;
  v_bucket TEXT;
  v_scope TEXT;
  v_mime TEXT;
  v_retired_id UUID;
  v_retired_path TEXT;
  v_retired_bucket TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'resume_activate', true);
  v_actor := auth.uid();

  SELECT rd.version_label, COALESCE(p_promoted_media_id, rd.media_asset_id)
  INTO v_version_label, v_target_media_id
  FROM public.resume_documents rd
  WHERE rd.id = p_resume_id;

  IF v_version_label IS NULL THEN
    RAISE EXCEPTION 'Resume document not found: %', p_resume_id
      USING ERRCODE = 'P0002';
  END IF;

  SELECT ma.bucket_name, ma.visibility_scope, ma.mime_type, ma.public_url
  INTO v_bucket, v_scope, v_mime, v_public_url
  FROM public.media_assets ma
  WHERE ma.id = v_target_media_id;

  IF v_bucket IS DISTINCT FROM 'portfolio-resumes'
     OR v_scope IS DISTINCT FROM 'resume'
     OR v_mime IS DISTINCT FROM 'application/pdf'
     OR v_public_url IS NULL THEN
    RAISE EXCEPTION 'Cannot activate resume: target asset (%) must reside in portfolio-resumes with PDF MIME type and https public_url', v_target_media_id
      USING ERRCODE = '22023';
  END IF;

  SELECT rd.id, ma.bucket_name, ma.object_path
  INTO v_retired_id, v_retired_bucket, v_retired_path
  FROM public.resume_documents rd
  JOIN public.media_assets ma ON ma.id = rd.media_asset_id
  WHERE rd.is_active = true
    AND rd.id <> p_resume_id
  LIMIT 1;

  IF v_retired_id IS NOT NULL THEN
    UPDATE public.resume_documents
    SET is_active = false,
        retired_at = now()
    WHERE id = v_retired_id;
  END IF;

  UPDATE public.resume_documents
  SET media_asset_id = v_target_media_id,
      public_url = v_public_url,
      is_active = true,
      retired_at = NULL
  WHERE id = p_resume_id;

  INSERT INTO public.admin_audit_logs (
    actor_user_id,
    action,
    entity_type,
    entity_id,
    metadata
  )
  VALUES (
    v_actor,
    'resume_activate',
    'resume_documents',
    p_resume_id::text,
    jsonb_build_object(
      'version_label', v_version_label,
      'public_url', v_public_url,
      'retired_resume_id', v_retired_id,
      'retired_public_object_to_remove', v_retired_path
    )
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'id', p_resume_id,
    'version_label', v_version_label,
    'public_url', v_public_url,
    'is_active', true,
    'retired_resume_id', v_retired_id,
    'retired_public_bucket', v_retired_bucket,
    'retired_public_object_path', v_retired_path
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.retire_resume(
  p_resume_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_bucket TEXT;
  v_path TEXT;
  v_was_active BOOLEAN;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'resume_retire', true);
  v_actor := auth.uid();

  SELECT rd.is_active, ma.bucket_name, ma.object_path
  INTO v_was_active, v_bucket, v_path
  FROM public.resume_documents rd
  JOIN public.media_assets ma ON ma.id = rd.media_asset_id
  WHERE rd.id = p_resume_id;

  IF v_path IS NULL THEN
    RAISE EXCEPTION 'Resume document not found: %', p_resume_id
      USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.resume_documents
  SET is_active = false,
      retired_at = now()
  WHERE id = p_resume_id;

  INSERT INTO public.admin_audit_logs (
    actor_user_id,
    action,
    entity_type,
    entity_id,
    metadata
  )
  VALUES (
    v_actor,
    'resume_retire',
    'resume_documents',
    p_resume_id::text,
    jsonb_build_object(
      'was_active', v_was_active,
      'public_bucket_to_remove', CASE WHEN v_bucket = 'portfolio-resumes' THEN v_path ELSE NULL END
    )
  );

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object(
    'id', p_resume_id,
    'is_active', false,
    'public_bucket', v_bucket,
    'public_object_path_to_remove', CASE WHEN v_bucket = 'portfolio-resumes' THEN v_path ELSE NULL END
  );
END;
$$;

REVOKE ALL ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.unpublish_content(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.archive_content(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_content(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.discard_draft(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.restore_revision(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reorder_items(TEXT, UUID[], TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_media_asset(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.activate_resume(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.retire_resume(UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.publish_content(TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unpublish_content(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.archive_content(TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_content(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.discard_draft(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.restore_revision(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reorder_items(TEXT, UUID[], TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_media_asset(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.activate_resume(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.retire_resume(UUID) TO authenticated;

-- 5. Drop 008-only helper functions
DROP FUNCTION IF EXISTS public._jsonb_is_valid_slug(TEXT, INTEGER, INTEGER);
DROP FUNCTION IF EXISTS public._jsonb_is_https_url(TEXT);
DROP FUNCTION IF EXISTS public._jsonb_is_valid_email(TEXT);
DROP FUNCTION IF EXISTS public._jsonb_is_hex_color(JSONB);
DROP FUNCTION IF EXISTS public._jsonb_elem_str_ok(JSONB, INTEGER, INTEGER);
DROP FUNCTION IF EXISTS public._jsonb_opt_str_ok(JSONB, TEXT, INTEGER, INTEGER);
DROP FUNCTION IF EXISTS public._jsonb_str_ok(JSONB, TEXT, INTEGER, INTEGER, BOOLEAN);
DROP FUNCTION IF EXISTS public._js_utf16_len(TEXT);

COMMIT;
