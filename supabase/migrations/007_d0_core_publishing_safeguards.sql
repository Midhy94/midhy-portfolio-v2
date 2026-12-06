-- ============================================================================
-- Migration: 007_d0_core_publishing_safeguards.sql (FINAL REVIEW PACKAGE)
-- Milestone: D — Phase D.0 Publishing Policy Preparation
-- Project:   midhy-portfolio (South Asia - Mumbai / ap-south-1)
-- Target:    Supabase PostgreSQL 15+
-- Purpose:
--   Hardens core singleton (`site_settings`) and all 11 required
--   `personal_sections` rows against accidental/malicious unpublishing, deletion,
--   key mutation, visibility loss, or corrupt `published_data` publication while
--   preserving incomplete `draft_data` edits, first-time draft creation/publish,
--   non-core workflows, and 100% compatibility with migration 004 RPC contracts.
--
-- Rollback Package:
--   Exact atomic revert script provided in:
--     supabase/operations/stage4_d0_safeguards/032_d0_rollback.sql
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Core Protected Section Allowlist (Matches src/schemas/portfolioSchemas.ts)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._is_protected_core_section(p_section_key TEXT)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT COALESCE(p_section_key, '') IN (
    'hero',
    'statement',
    'identity',
    'philosophy',
    'legacy',
    'career_bridge',
    'about_hero',
    'about_story',
    'works_hero',
    'works_bridge',
    'archive_hero'
  );
$$;

REVOKE ALL ON FUNCTION public._is_protected_core_section(TEXT) FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. Private Core JSON Structural Helpers (Null-Safe, Zero Extra Extensions)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._jsonb_is_nonempty_str(p_obj JSONB, p_field TEXT)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT jsonb_typeof(p_obj) = 'object'
    AND (p_obj ? p_field)
    AND jsonb_typeof(p_obj->p_field) = 'string'
    AND char_length(btrim(p_obj->>p_field)) > 0;
$$;

REVOKE ALL ON FUNCTION public._jsonb_is_nonempty_str(JSONB, TEXT) FROM PUBLIC, anon, authenticated;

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

  -- Reject control characters or backslashes before trimming
  IF p_val ~ E'[\\x01-\\x1F\\x7F]' OR position(E'\\' IN p_val) > 0 THEN
    RETURN false;
  END IF;

  v_trimmed := btrim(p_val);
  IF char_length(v_trimmed) NOT BETWEEN 1 AND 600 THEN
    RETURN false;
  END IF;

  -- Reject embedded whitespace anywhere inside URL
  IF v_trimmed ~ '[[:space:]]' THEN
    RETURN false;
  END IF;

  -- Reject private draft Storage bucket references (case-insensitive)
  IF v_trimmed ~* 'portfolio-(media|resumes)-drafts' THEN
    RETURN false;
  END IF;

  -- Permit safe root-relative internal asset/route paths (never protocol-relative `//`)
  IF v_trimmed ~ '^/' THEN
    IF v_trimmed ~ '^//' OR v_trimmed ~ E'[<>"{}|^`]' THEN
      RETURN false;
    END IF;
    -- Reject scheme-like first path segments such as `/javascript:alert(1)`
    IF position(':' IN split_part(substring(v_trimmed FROM 2), '/', 1)) > 0 THEN
      RETURN false;
    END IF;
    RETURN true;
  END IF;

  -- Reject non-HTTPS schemes (`javascript:`, `data:`, `http://`, `vbscript:`, `file:`, etc.)
  IF v_trimmed !~ '^https://' OR v_trimmed ~ E'[<>"{}|^`]' THEN
    RETURN false;
  END IF;

  v_authority := substring(v_trimmed FROM '^https://([^/?#]+)');
  IF v_authority IS NULL OR position('@' IN v_authority) > 0 THEN
    RETURN false;
  END IF;

  -- Require valid dotted hostname (no single-label host, no embedded credentials) + optional numeric port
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

-- Enforces core structural integrity ONLY when writing/publishing `published_data`.
-- Draft editing (`draft_data`) remains unconstrained beyond JSON object shape.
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

-- ----------------------------------------------------------------------------
-- 3. Revoke Direct Client `section_key` Mutation on `personal_sections`
-- ----------------------------------------------------------------------------
REVOKE UPDATE (section_key) ON public.personal_sections FROM authenticated;

-- ----------------------------------------------------------------------------
-- 4. Null-Safe `SECURITY DEFINER` Trigger on `site_settings` & `personal_sections`
--    Note: SECURITY DEFINER ensures authenticated draft updates execute this
--    trigger seamlessly even while helper functions have zero client EXECUTE.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_core_records_immutable()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_ctx TEXT := COALESCE(current_setting('app.cms_rpc_action', true), '');
  v_is_core_section BOOLEAN := false;
  v_was_live BOOLEAN := false;
  v_is_publishing_or_live BOOLEAN := false;
BEGIN
  IF TG_TABLE_NAME = 'site_settings' THEN
    IF TG_OP = 'DELETE' THEN
      RAISE EXCEPTION 'Core site_settings singleton cannot be deleted'
        USING ERRCODE = '22023';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id OR NEW.id IS DISTINCT FROM 1 THEN
      RAISE EXCEPTION 'Core site_settings primary identifier cannot be altered'
        USING ERRCODE = '22023';
    END IF;

    IF NEW.is_visible IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'Core site_settings must remain visible for public publishing'
        USING ERRCODE = '22023';
    END IF;

    IF NEW.draft_data IS NULL OR jsonb_typeof(NEW.draft_data) IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'Core site_settings draft_data must remain a JSON object'
        USING ERRCODE = '22023';
    END IF;

    v_was_live := (OLD.status = 'published') OR (OLD.published_is_visible IS TRUE);
    v_is_publishing_or_live := v_was_live OR (NEW.status = 'published') OR (NEW.published_is_visible IS TRUE) OR (v_ctx = 'publish');

    IF v_was_live AND (NEW.status IS DISTINCT FROM 'published' OR NEW.published_is_visible IS DISTINCT FROM true) THEN
      RAISE EXCEPTION 'Core site_settings cannot be unpublished, archived, or hidden once live'
        USING ERRCODE = '22023';
    END IF;

    IF v_is_publishing_or_live THEN
      IF NEW.status IS DISTINCT FROM 'published' OR NEW.published_is_visible IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Publishing core site_settings requires published status and visibility'
          USING ERRCODE = '22023';
      END IF;
      PERFORM public._assert_core_published_payload_valid('site_settings', 'singleton', NEW.published_data);
    END IF;

    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'personal_sections' THEN
    v_is_core_section :=
      public._is_protected_core_section(OLD.section_key)
      OR public._is_protected_core_section(OLD.published_section_key);

    IF NOT v_is_core_section THEN
      RETURN COALESCE(NEW, OLD);
    END IF;

    IF TG_OP = 'DELETE' THEN
      RAISE EXCEPTION 'Core personal_section (%) cannot be deleted', OLD.section_key
        USING ERRCODE = '22023';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id THEN
      RAISE EXCEPTION 'Core personal_section primary identifier (%) cannot be altered', OLD.section_key
        USING ERRCODE = '22023';
    END IF;

    IF NEW.section_key IS DISTINCT FROM OLD.section_key THEN
      RAISE EXCEPTION 'Core personal_section key (%) cannot be renamed', OLD.section_key
        USING ERRCODE = '22023';
    END IF;

    IF NEW.is_visible IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'Core personal_section (%) must remain visible for public publishing', OLD.section_key
        USING ERRCODE = '22023';
    END IF;

    IF NEW.draft_data IS NULL OR jsonb_typeof(NEW.draft_data) IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'Core personal_section (%) draft_data must remain a JSON object', OLD.section_key
        USING ERRCODE = '22023';
    END IF;

    v_was_live := (OLD.status = 'published') OR (OLD.published_is_visible IS TRUE);
    v_is_publishing_or_live := v_was_live OR (NEW.status = 'published') OR (NEW.published_is_visible IS TRUE) OR (v_ctx = 'publish');

    IF v_was_live AND (NEW.status IS DISTINCT FROM 'published' OR NEW.published_is_visible IS DISTINCT FROM true) THEN
      RAISE EXCEPTION 'Core personal_section (%) cannot be unpublished, archived, or hidden once live', OLD.section_key
        USING ERRCODE = '22023';
    END IF;

    IF v_is_publishing_or_live THEN
      IF NEW.status IS DISTINCT FROM 'published' OR NEW.published_is_visible IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Publishing core personal_section (%) requires published status and visibility', OLD.section_key
          USING ERRCODE = '22023';
      END IF;

      IF NEW.published_section_key IS NULL OR NEW.published_section_key IS DISTINCT FROM OLD.section_key THEN
        RAISE EXCEPTION 'Published core personal_section key (%) cannot be NULL or diverge from section_key', OLD.section_key
          USING ERRCODE = '22023';
      END IF;

      PERFORM public._assert_core_published_payload_valid('personal_sections', OLD.section_key, NEW.published_data);
    ELSE
      -- Unlive initial draft: permit NULL published_section_key, but disallow divergence
      IF NEW.published_section_key IS NOT NULL AND NEW.published_section_key IS DISTINCT FROM OLD.section_key THEN
        RAISE EXCEPTION 'Draft personal_section published_section_key (%) cannot diverge from section_key (%)',
          NEW.published_section_key, OLD.section_key
          USING ERRCODE = '22023';
      END IF;
    END IF;

    RETURN NEW;
  END IF;

  RETURN COALESCE(NEW, OLD);
END;
$$;

REVOKE ALL ON FUNCTION public.guard_core_records_immutable() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_site_settings_core_guard ON public.site_settings;
CREATE TRIGGER trg_site_settings_core_guard
  BEFORE UPDATE OR DELETE ON public.site_settings
  FOR EACH ROW EXECUTE FUNCTION public.guard_core_records_immutable();

DROP TRIGGER IF EXISTS trg_personal_sections_core_guard ON public.personal_sections;
CREATE TRIGGER trg_personal_sections_core_guard
  BEFORE UPDATE OR DELETE ON public.personal_sections
  FOR EACH ROW EXECUTE FUNCTION public.guard_core_records_immutable();

-- ----------------------------------------------------------------------------
-- 5. Hardened RPCs Preserving Exact Migration 004 Signatures, Behavior & Grants
-- ----------------------------------------------------------------------------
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

REVOKE ALL ON FUNCTION public.unpublish_content(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_content(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.restore_revision(UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.unpublish_content(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_content(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.restore_revision(UUID) TO authenticated;

COMMIT;
