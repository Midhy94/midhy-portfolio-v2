-- ============================================================================
-- Migration: 008_publication_schema_integrity.sql (PROPOSED FOR STAGE 5 REVIEW)
-- Milestone: D — Phase D.3.0 Complete Server-Side Publication Validation
-- Project:   midhy-portfolio (South Asia - Mumbai / ap-south-1)
-- Target:    Supabase PostgreSQL 15+ (Depends on Migrations 001–007)
-- Purpose:
--   1. Closes all remaining core Zod parity gaps from migration 007 (exact JS
--      UTF-16 min/max string lengths, optional key null/type/length checks,
--      array upper bounds, marquee string element validation, strict email
--      bounds, and zero-bypass trigger guards).
--   2. Enforces full server-side published_data validation across ALL 11
--      remaining content tables (`social_links`, `seo_metadata`,
--      `impact_metrics`, `experience_items`, `capability_groups`,
--      `tool_categories`, `credential_items`, `project_categories`,
--      `projects`, `case_studies`, `archive_pins`) plus `resume_documents`.
--   3. Enforces concurrency-safe cross-record publication integrity with
--      canonical parent-before-child row locks (`project_categories` ->
--      `media_assets` -> `projects` -> `case_studies` -> `archive_pins`),
--      preventing orphaned/mismatched published case studies, invalid archive
--      links, unpromoted media references, or concurrent conflicting publishes.
--   4. Adds optimistic concurrency-guarded RPCs (`save_draft_guarded`,
--      `publish_content_guarded`, `discard_draft_guarded`) while keeping all
--      004/007 RPC contracts, RLS policies, and least-privilege grants intact.
--
-- Rollback Package:
--   supabase/operations/stage5_m008_validation/042_m008_rollback.sql
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Private Scalar, UTF-16 Length, Email, URL, Optional & Enum Helpers
-- ----------------------------------------------------------------------------

-- Computes JavaScript String.prototype.length parity (BMP = 1 unit, U+10000+ = 2)
CREATE OR REPLACE FUNCTION public._js_utf16_len(p_val TEXT)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
DECLARE
  v_total INTEGER := 0;
  v_ch TEXT;
BEGIN
  IF p_val IS NULL OR p_val = '' THEN
    RETURN 0;
  END IF;

  -- Fast path for pure 7-bit ASCII (1 UTF-8 byte = 1 UTF-16 code unit)
  IF octet_length(p_val) = char_length(p_val) THEN
    RETURN char_length(p_val);
  END IF;

  FOR v_ch IN SELECT ch FROM regexp_split_to_table(p_val, '') AS ch LOOP
    IF ascii(v_ch) > 65535 THEN
      v_total := v_total + 2;
    ELSE
      v_total := v_total + 1;
    END IF;
  END LOOP;

  RETURN v_total;
END;
$$;

REVOKE ALL ON FUNCTION public._js_utf16_len(TEXT) FROM PUBLIC, anon, authenticated;

-- Strict JSONB string field check matching Zod `.string().min(m).max(n)`
-- with non-whitespace enforcement when `p_min > 0`
CREATE OR REPLACE FUNCTION public._jsonb_str_ok(
  p_obj JSONB,
  p_field TEXT,
  p_min INTEGER,
  p_max INTEGER,
  p_trim BOOLEAN DEFAULT false
)
RETURNS BOOLEAN
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
DECLARE
  v_raw TEXT;
  v_measured TEXT;
  v_len INTEGER;
BEGIN
  IF p_obj IS NULL OR jsonb_typeof(p_obj) IS DISTINCT FROM 'object' THEN
    RETURN false;
  END IF;
  IF NOT (p_obj ? p_field) OR jsonb_typeof(p_obj->p_field) IS DISTINCT FROM 'string' THEN
    RETURN false;
  END IF;

  v_raw := p_obj->>p_field;
  IF p_min > 0 AND char_length(btrim(v_raw)) = 0 THEN
    RETURN false;
  END IF;

  v_measured := CASE WHEN p_trim THEN btrim(v_raw) ELSE v_raw END;
  v_len := public._js_utf16_len(v_measured);

  RETURN v_len BETWEEN p_min AND p_max;
END;
$$;

REVOKE ALL ON FUNCTION public._jsonb_str_ok(JSONB, TEXT, INTEGER, INTEGER, BOOLEAN) FROM PUBLIC, anon, authenticated;

-- Strict optional JSONB string check: allows omitted key ONLY (`undefined`),
-- rejects JSON `null`, rejects non-strings, and enforces `min..max` if present
CREATE OR REPLACE FUNCTION public._jsonb_opt_str_ok(
  p_obj JSONB,
  p_field TEXT,
  p_min INTEGER,
  p_max INTEGER
)
RETURNS BOOLEAN
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
BEGIN
  IF p_obj IS NULL OR jsonb_typeof(p_obj) IS DISTINCT FROM 'object' THEN
    RETURN false;
  END IF;
  IF NOT (p_obj ? p_field) THEN
    RETURN true;
  END IF;
  RETURN public._jsonb_str_ok(p_obj, p_field, p_min, p_max, false);
END;
$$;

REVOKE ALL ON FUNCTION public._jsonb_opt_str_ok(JSONB, TEXT, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;

-- Strict array string element check
CREATE OR REPLACE FUNCTION public._jsonb_elem_str_ok(
  p_elem JSONB,
  p_min INTEGER,
  p_max INTEGER
)
RETURNS BOOLEAN
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
DECLARE
  v_raw TEXT;
  v_len INTEGER;
BEGIN
  IF p_elem IS NULL OR jsonb_typeof(p_elem) IS DISTINCT FROM 'string' THEN
    RETURN false;
  END IF;
  v_raw := p_elem #>> '{}';
  IF p_min > 0 AND char_length(btrim(v_raw)) = 0 THEN
    RETURN false;
  END IF;
  v_len := public._js_utf16_len(v_raw);
  RETURN v_len BETWEEN p_min AND p_max;
END;
$$;

REVOKE ALL ON FUNCTION public._jsonb_elem_str_ok(JSONB, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public._jsonb_is_hex_color(p_elem JSONB)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT p_elem IS NOT NULL
    AND jsonb_typeof(p_elem) = 'string'
    AND (p_elem #>> '{}') ~ '^#[0-9A-Fa-f]{6}$';
$$;

REVOKE ALL ON FUNCTION public._jsonb_is_hex_color(JSONB) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public._jsonb_is_valid_email(p_val TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
BEGIN
  IF p_val IS NULL OR public._js_utf16_len(p_val) NOT BETWEEN 5 AND 120 THEN
    RETURN false;
  END IF;
  IF p_val ~ '[[:space:]]' OR p_val ~ E'[\\x01-\\x1F\\x7F]' THEN
    RETURN false;
  END IF;
  RETURN p_val ~ '^[A-Za-z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$';
END;
$$;

REVOKE ALL ON FUNCTION public._jsonb_is_valid_email(TEXT) FROM PUBLIC, anon, authenticated;

-- Strict HTTPS-only URL check matching Zod `httpsUrlSchema` (min 8, max 600, no creds/draft buckets)
CREATE OR REPLACE FUNCTION public._jsonb_is_https_url(p_val TEXT)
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
  IF public._js_utf16_len(v_trimmed) NOT BETWEEN 8 AND 600 THEN
    RETURN false;
  END IF;

  IF v_trimmed ~ '[[:space:]]' OR v_trimmed ~ E'[<>"{}|^`]' THEN
    RETURN false;
  END IF;

  IF v_trimmed ~* 'portfolio-(media|resumes)-drafts' THEN
    RETURN false;
  END IF;

  IF v_trimmed !~ '^https://' THEN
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

REVOKE ALL ON FUNCTION public._jsonb_is_https_url(TEXT) FROM PUBLIC, anon, authenticated;

-- Upgrade `_jsonb_is_safe_url` to use `_js_utf16_len` and delegate `https://` to `_jsonb_is_https_url`
CREATE OR REPLACE FUNCTION public._jsonb_is_safe_url(p_val TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
DECLARE
  v_trimmed TEXT;
BEGIN
  IF p_val IS NULL THEN
    RETURN false;
  END IF;

  IF p_val ~ E'[\\x01-\\x1F\\x7F]' OR position(E'\\' IN p_val) > 0 THEN
    RETURN false;
  END IF;

  v_trimmed := btrim(p_val);
  IF public._js_utf16_len(v_trimmed) NOT BETWEEN 1 AND 600 THEN
    RETURN false;
  END IF;

  IF v_trimmed ~ '[[:space:]]' OR v_trimmed ~ E'[<>"{}|^`]' THEN
    RETURN false;
  END IF;

  IF v_trimmed ~* 'portfolio-(media|resumes)-drafts' THEN
    RETURN false;
  END IF;

  IF v_trimmed ~ '^/' THEN
    IF v_trimmed ~ '^//' THEN
      RETURN false;
    END IF;
    IF position(':' IN split_part(substring(v_trimmed FROM 2), '/', 1)) > 0 THEN
      RETURN false;
    END IF;
    RETURN true;
  END IF;

  RETURN public._jsonb_is_https_url(v_trimmed);
END;
$$;

REVOKE ALL ON FUNCTION public._jsonb_is_safe_url(TEXT) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public._jsonb_is_valid_slug(
  p_val TEXT,
  p_min INTEGER DEFAULT 2,
  p_max INTEGER DEFAULT 100
)
RETURNS BOOLEAN
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
BEGIN
  IF p_val IS NULL THEN
    RETURN false;
  END IF;
  RETURN public._js_utf16_len(p_val) BETWEEN p_min AND p_max
    AND p_val ~ '^[a-z0-9-]+$';
END;
$$;

REVOKE ALL ON FUNCTION public._jsonb_is_valid_slug(TEXT, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. Complete Core Publication Validator (`site_settings` + 11 `personal_sections`)
--    Matches exact field bounds, optional semantics, enums, arrays & URLs from
--    `src/schemas/portfolioSchemas.ts`.
-- ----------------------------------------------------------------------------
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
  v_elem JSONB;
  v_palette_key TEXT;
  v_palette_arr JSONB;
  v_hex JSONB;
  v_k TEXT;
BEGIN
  IF p_payload IS NULL OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' OR p_payload = '{}'::jsonb THEN
    RAISE EXCEPTION 'Published % (%) payload must be a non-empty JSON object', p_table, COALESCE(p_key, 'singleton')
      USING ERRCODE = '22023';
  END IF;

  IF p_table = 'site_settings' THEN
    IF NOT public._jsonb_str_ok(p_payload, 'brandName', 1, 60) THEN RAISE EXCEPTION 'Published site_settings.brandName must be 1..60 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'availabilityLabel', 1, 60) THEN RAISE EXCEPTION 'Published site_settings.availabilityLabel must be 1..60 chars' USING ERRCODE = '22023'; END IF;
    IF NOT (p_payload ? 'availabilityActive') OR jsonb_typeof(p_payload->'availabilityActive') IS DISTINCT FROM 'boolean' THEN
      RAISE EXCEPTION 'Published site_settings.availabilityActive must be a boolean' USING ERRCODE = '22023';
    END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'locationShort', 2, 100) THEN RAISE EXCEPTION 'Published site_settings.locationShort must be 2..100 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'locationFull', 2, 120) THEN RAISE EXCEPTION 'Published site_settings.locationFull must be 2..120 chars' USING ERRCODE = '22023'; END IF;
    IF NOT (p_payload ? 'contactEmail') OR jsonb_typeof(p_payload->'contactEmail') IS DISTINCT FROM 'string' OR NOT public._jsonb_is_valid_email(p_payload->>'contactEmail') THEN
      RAISE EXCEPTION 'Published site_settings.contactEmail must be a valid email (<= 120 chars)' USING ERRCODE = '22023';
    END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'contactPhone', 5, 32) THEN RAISE EXCEPTION 'Published site_settings.contactPhone must be 5..32 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'shortBio', 10, 320) THEN RAISE EXCEPTION 'Published site_settings.shortBio must be 10..320 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'footerOverline', 1, 40) THEN RAISE EXCEPTION 'Published site_settings.footerOverline must be 1..40 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'footerPersonalHeadline', 5, 160) THEN RAISE EXCEPTION 'Published site_settings.footerPersonalHeadline must be 5..160 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'footerPersonalSubtext', 5, 260) THEN RAISE EXCEPTION 'Published site_settings.footerPersonalSubtext must be 5..260 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'footerWorksHeadline', 5, 160) THEN RAISE EXCEPTION 'Published site_settings.footerWorksHeadline must be 5..160 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'footerWorksSubtext', 5, 260) THEN RAISE EXCEPTION 'Published site_settings.footerWorksSubtext must be 5..260 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'copyrightText', 4, 80) THEN RAISE EXCEPTION 'Published site_settings.copyrightText must be 4..80 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload, 'roleLabel', 2, 100) THEN RAISE EXCEPTION 'Published site_settings.roleLabel must be 2..100 chars' USING ERRCODE = '22023'; END IF;

    IF jsonb_typeof(p_payload->'heroStagePalettes') IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'Published site_settings requires object "heroStagePalettes"' USING ERRCODE = '22023';
    END IF;
    FOREACH v_palette_key IN ARRAY ARRAY['home', 'about', 'works', 'archive', 'caseStudy', 'minimal'] LOOP
      v_palette_arr := (p_payload->'heroStagePalettes')->v_palette_key;
      IF v_palette_arr IS NULL OR jsonb_typeof(v_palette_arr) IS DISTINCT FROM 'array' OR jsonb_array_length(v_palette_arr) < 2 THEN
        RAISE EXCEPTION 'Published site_settings.heroStagePalettes.% must contain at least 2 hex colors', v_palette_key USING ERRCODE = '22023';
      END IF;
      FOR v_hex IN SELECT * FROM jsonb_array_elements(v_palette_arr) LOOP
        IF NOT public._jsonb_is_hex_color(v_hex) THEN
          RAISE EXCEPTION 'Published site_settings.heroStagePalettes.% contains invalid hex color', v_palette_key USING ERRCODE = '22023';
        END IF;
      END LOOP;
    END LOOP;

    IF jsonb_typeof(p_payload->'notFound') IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'Published site_settings requires object "notFound"' USING ERRCODE = '22023';
    END IF;
    IF NOT public._jsonb_str_ok(p_payload->'notFound', 'badge', 1, 40) THEN RAISE EXCEPTION 'Published site_settings.notFound.badge must be 1..40 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload->'notFound', 'title', 1, 80) THEN RAISE EXCEPTION 'Published site_settings.notFound.title must be 1..80 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload->'notFound', 'description', 5, 300) THEN RAISE EXCEPTION 'Published site_settings.notFound.description must be 5..300 chars' USING ERRCODE = '22023'; END IF;
    IF NOT public._jsonb_str_ok(p_payload->'notFound', 'ctaLabel', 2, 80) THEN RAISE EXCEPTION 'Published site_settings.notFound.ctaLabel must be 2..80 chars' USING ERRCODE = '22023'; END IF;

    RETURN;
  END IF;

  IF p_table = 'personal_sections' THEN
    CASE p_key
      WHEN 'hero' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'greeting', 1, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'roleLine1', 1, 40)
           OR NOT public._jsonb_str_ok(p_payload, 'roleLine2', 1, 40)
           OR NOT public._jsonb_str_ok(p_payload, 'statementTitle', 2, 120)
           OR NOT public._jsonb_str_ok(p_payload, 'statementDesc', 10, 320)
           OR NOT public._jsonb_str_ok(p_payload, 'overline', 2, 120)
           OR NOT public._jsonb_str_ok(p_payload, 'headlineStart', 1, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'headlineMiddle', 1, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'headlineEnd', 1, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'headlineAccent', 1, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'bio', 10, 360)
           OR NOT public._jsonb_str_ok(p_payload, 'primaryCta', 1, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'secondaryCta', 1, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'portraitTag', 2, 100)
           OR NOT public._jsonb_opt_str_ok(p_payload, 'scrollCueLabel', 1, 60)
           OR NOT public._jsonb_opt_str_ok(p_payload, 'portraitAlt', 2, 180)
           OR jsonb_typeof(p_payload->'resumeUrl') IS DISTINCT FROM 'string'
           OR jsonb_typeof(p_payload->'portrait') IS DISTINCT FROM 'string'
           OR NOT public._jsonb_is_safe_url(p_payload->>'resumeUrl')
           OR NOT public._jsonb_is_safe_url(p_payload->>'portrait') THEN
          RAISE EXCEPTION 'Published personal_sections(hero) failed schema validation' USING ERRCODE = '22023';
        END IF;

        IF jsonb_typeof(p_payload->'pillars') IS DISTINCT FROM 'array'
           OR jsonb_array_length(p_payload->'pillars') NOT BETWEEN 1 AND 6 THEN
          RAISE EXCEPTION 'Published personal_sections(hero).pillars must contain 1..6 items' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'pillars') LOOP
          IF NOT public._jsonb_str_ok(v_elem, 'number', 1, 12)
             OR NOT public._jsonb_str_ok(v_elem, 'label', 2, 80) THEN
            RAISE EXCEPTION 'Published personal_sections(hero).pillars contains invalid item' USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'statement' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'text', 10, 450)
           OR NOT public._jsonb_str_ok(p_payload, 'tagline', 10, 300) THEN
          RAISE EXCEPTION 'Published personal_sections(statement) failed schema validation' USING ERRCODE = '22023';
        END IF;

      WHEN 'identity' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'sectionTag', 2, 100)
           OR NOT public._jsonb_str_ok(p_payload, 'metaLabel', 2, 100)
           OR NOT public._jsonb_str_ok(p_payload, 'headlineStart', 2, 120)
           OR NOT public._jsonb_str_ok(p_payload, 'headlineAccent', 2, 120)
           OR NOT public._jsonb_str_ok(p_payload, 'leadColumn', 10, 400)
           OR NOT public._jsonb_str_ok(p_payload, 'detailColumnPrimary', 10, 500)
           OR NOT public._jsonb_str_ok(p_payload, 'detailColumnSecondary', 10, 500)
           OR NOT public._jsonb_str_ok(p_payload, 'storyCtaLabel', 2, 120) THEN
          RAISE EXCEPTION 'Published personal_sections(identity) narrative fields failed schema validation' USING ERRCODE = '22023';
        END IF;

        IF jsonb_typeof(p_payload->'frames') IS DISTINCT FROM 'array'
           OR jsonb_array_length(p_payload->'frames') NOT BETWEEN 1 AND 6 THEN
          RAISE EXCEPTION 'Published personal_sections(identity).frames must contain 1..6 items' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'frames') LOOP
          IF NOT public._jsonb_str_ok(v_elem, 'id', 1, 60)
             OR jsonb_typeof(v_elem->'image') IS DISTINCT FROM 'string'
             OR NOT public._jsonb_is_safe_url(v_elem->>'image')
             OR NOT public._jsonb_str_ok(v_elem, 'alt', 2, 200)
             OR NOT public._jsonb_str_ok(v_elem, 'tag', 1, 60)
             OR NOT public._jsonb_str_ok(v_elem, 'caption', 1, 120)
             OR NOT (
               (v_elem ? 'tint')
               AND jsonb_typeof(v_elem->'tint') = 'string'
               AND COALESCE(v_elem->>'tint', '') IN ('halftone', 'warm', 'mono', 'editorial')
             )
             OR NOT public._jsonb_opt_str_ok(v_elem, 'focus', 0, 40) THEN
            RAISE EXCEPTION 'Published personal_sections(identity).frames contains invalid frame object' USING ERRCODE = '22023';
          END IF;
        END LOOP;

        IF jsonb_typeof(p_payload->'highlights') IS DISTINCT FROM 'array'
           OR jsonb_array_length(p_payload->'highlights') NOT BETWEEN 1 AND 6 THEN
          RAISE EXCEPTION 'Published personal_sections(identity).highlights must contain 1..6 items' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'highlights') LOOP
          IF NOT public._jsonb_str_ok(v_elem, 'id', 1, 60)
             OR NOT (
               (v_elem ? 'icon')
               AND jsonb_typeof(v_elem->'icon') = 'string'
               AND COALESCE(v_elem->>'icon', '') IN ('award', 'compass', 'layers', 'terminal')
             )
             OR NOT public._jsonb_str_ok(v_elem, 'title', 2, 80)
             OR NOT public._jsonb_str_ok(v_elem, 'subtitle', 2, 100) THEN
            RAISE EXCEPTION 'Published personal_sections(identity).highlights contains invalid highlight object' USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'philosophy' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'sectionTag', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'sidebarHeadlineTop', 1, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'sidebarHeadlineAccent', 1, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'lead', 10, 320) THEN
          RAISE EXCEPTION 'Published personal_sections(philosophy) header fields failed schema validation' USING ERRCODE = '22023';
        END IF;

        IF jsonb_typeof(p_payload->'principles') IS DISTINCT FROM 'array'
           OR jsonb_array_length(p_payload->'principles') NOT BETWEEN 1 AND 12 THEN
          RAISE EXCEPTION 'Published personal_sections(philosophy).principles must contain 1..12 items' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'principles') LOOP
          IF NOT public._jsonb_str_ok(v_elem, 'title', 2, 80)
             OR NOT public._jsonb_str_ok(v_elem, 'description', 5, 260)
             OR jsonb_typeof(v_elem->'image') IS DISTINCT FROM 'string'
             OR NOT public._jsonb_is_safe_url(v_elem->>'image')
             OR NOT public._jsonb_str_ok(v_elem, 'alt', 2, 220) THEN
            RAISE EXCEPTION 'Published personal_sections(philosophy).principles contains invalid principle object' USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'legacy' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'sectionTag', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'headlinePart1', 2, 120)
           OR NOT public._jsonb_str_ok(p_payload, 'headlinePart2', 2, 120)
           OR NOT public._jsonb_str_ok(p_payload, 'statementLead', 5, 240)
           OR NOT public._jsonb_str_ok(p_payload, 'statementDetail', 10, 400) THEN
          RAISE EXCEPTION 'Published personal_sections(legacy) copy fields failed schema validation' USING ERRCODE = '22023';
        END IF;

        IF jsonb_typeof(p_payload->'marqueeRow1') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'marqueeRow1') < 3 THEN
          RAISE EXCEPTION 'Published personal_sections(legacy).marqueeRow1 requires at least 3 items' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'marqueeRow1') LOOP
          IF NOT public._jsonb_elem_str_ok(v_elem, 2, 100) THEN
            RAISE EXCEPTION 'Published personal_sections(legacy).marqueeRow1 elements must be 2..100 char strings' USING ERRCODE = '22023';
          END IF;
        END LOOP;

        IF jsonb_typeof(p_payload->'marqueeRow2') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'marqueeRow2') < 3 THEN
          RAISE EXCEPTION 'Published personal_sections(legacy).marqueeRow2 requires at least 3 items' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'marqueeRow2') LOOP
          IF NOT public._jsonb_elem_str_ok(v_elem, 2, 120) THEN
            RAISE EXCEPTION 'Published personal_sections(legacy).marqueeRow2 elements must be 2..120 char strings' USING ERRCODE = '22023';
          END IF;
        END LOOP;

      WHEN 'career_bridge', 'works_bridge' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'title', 4, 140)
           OR NOT public._jsonb_str_ok(p_payload, 'description', 10, 320)
           OR NOT public._jsonb_str_ok(p_payload, 'ctaLabel', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'ctaRoute', 1, 200) THEN
          RAISE EXCEPTION 'Published personal_sections(%) failed schema validation', p_key USING ERRCODE = '22023';
        END IF;
        IF (p_payload->>'ctaRoute') !~ '^/[a-z0-9/_-]*$' OR (p_payload->>'ctaRoute') ~ '//' THEN
          RAISE EXCEPTION 'Published personal_sections(%) ctaRoute must match internal route format', p_key USING ERRCODE = '22023';
        END IF;

      WHEN 'about_hero' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'title', 4, 140)
           OR NOT public._jsonb_str_ok(p_payload, 'subtext', 10, 360)
           OR NOT public._jsonb_str_ok(p_payload, 'resumeCtaLabel', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'worksCtaLabel', 2, 80) THEN
          RAISE EXCEPTION 'Published personal_sections(about_hero) failed schema validation' USING ERRCODE = '22023';
        END IF;

      WHEN 'about_story' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'sectionTag', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'sidebarHeadlineTop', 2, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'sidebarHeadlineBottom', 2, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'lead', 10, 320)
           OR NOT public._jsonb_str_ok(p_payload, 'paragraph', 20, 800)
           OR NOT public._jsonb_str_ok(p_payload, 'careerSectionTag', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'careerPixelTitle', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'capabilitiesSectionTag', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'capabilitiesHeadline', 2, 100)
           OR NOT public._jsonb_str_ok(p_payload, 'credentialsSectionTag', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'credentialsHeadline', 2, 100) THEN
          RAISE EXCEPTION 'Published personal_sections(about_story) failed schema validation' USING ERRCODE = '22023';
        END IF;

      WHEN 'works_hero' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'overline', 2, 140)
           OR NOT public._jsonb_str_ok(p_payload, 'headlineStart', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'headlineMiddle', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'headlineAccent', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'lead', 10, 320)
           OR NOT public._jsonb_str_ok(p_payload, 'selectedBadge', 2, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'selectedHeadline', 2, 80)
           OR NOT public._jsonb_str_ok(p_payload, 'selectedSubtext', 10, 240)
           OR NOT public._jsonb_str_ok(p_payload, 'selectedCta', 2, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'galleryTitle', 2, 60) THEN
          RAISE EXCEPTION 'Published personal_sections(works_hero) failed schema validation' USING ERRCODE = '22023';
        END IF;

      WHEN 'archive_hero' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'headline', 4, 140)
           OR NOT public._jsonb_str_ok(p_payload, 'description', 10, 360) THEN
          RAISE EXCEPTION 'Published personal_sections(archive_hero) failed schema validation' USING ERRCODE = '22023';
        END IF;

      ELSE
        -- Validate key format if an extra non-core personal_sections row is published
        IF p_key IS NULL OR p_key !~ '^[a-z0-9_]+$' THEN
          RAISE EXCEPTION 'Published personal_sections requires valid section_key' USING ERRCODE = '22023';
        END IF;
    END CASE;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public._assert_core_published_payload_valid(TEXT, TEXT, JSONB) FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 3. Non-Core Publication Schema Validators (All 11 Remaining CMS Tables)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._assert_noncore_published_payload_valid(
  p_table TEXT,
  p_meta_key TEXT,
  p_payload JSONB
)
RETURNS VOID
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
DECLARE
  v_elem JSONB;
  v_cs JSONB;
  v_hs JSONB;
  v_facts JSONB;
  v_cover JSONB;
  v_panel JSONB;
  v_panel_key TEXT;
  v_refl JSONB;
  v_ch JSONB;
  v_st JSONB;
  v_comp_a JSONB;
  v_comp_b JSONB;
  v_sentiment NUMERIC;
BEGIN
  IF p_payload IS NULL OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Published % payload must be a JSON object', p_table USING ERRCODE = '22023';
  END IF;

  CASE p_table
    WHEN 'social_links' THEN
      IF NOT public._jsonb_str_ok(p_payload, 'label', 1, 40) THEN
        RAISE EXCEPTION 'Published social_links.label must be 1..40 chars' USING ERRCODE = '22023';
      END IF;
      IF NOT (p_payload ? 'url') OR jsonb_typeof(p_payload->'url') IS DISTINCT FROM 'string' OR NOT public._jsonb_is_https_url(p_payload->>'url') THEN
        RAISE EXCEPTION 'Published social_links.url must be a valid https:// URL (8..600 chars)' USING ERRCODE = '22023';
      END IF;
      IF (p_payload ? 'placement') AND (
        jsonb_typeof(p_payload->'placement') IS DISTINCT FROM 'string'
        OR COALESCE(p_payload->>'placement', '') NOT IN ('header', 'footer', 'both')
      ) THEN
        RAISE EXCEPTION 'Published social_links.placement must be header, footer, or both' USING ERRCODE = '22023';
      END IF;

    WHEN 'seo_metadata' THEN
      IF p_meta_key IS NULL OR p_meta_key !~ '^/[a-z0-9:/_-]*$' OR p_meta_key ~ '//' THEN
        RAISE EXCEPTION 'Published seo_metadata requires valid route_key' USING ERRCODE = '22023';
      END IF;
      IF NOT public._jsonb_str_ok(p_payload, 'meta_title', 1, 80) THEN
        RAISE EXCEPTION 'Published seo_metadata.meta_title must be 1..80 chars' USING ERRCODE = '22023';
      END IF;
      IF NOT (p_payload ? 'meta_description') OR jsonb_typeof(p_payload->'meta_description') IS DISTINCT FROM 'string' OR public._js_utf16_len(p_payload->>'meta_description') > 200 THEN
        RAISE EXCEPTION 'Published seo_metadata.meta_description must be a string <= 200 chars' USING ERRCODE = '22023';
      END IF;
      IF (p_payload ? 'noindex') AND jsonb_typeof(p_payload->'noindex') IS DISTINCT FROM 'boolean' THEN
        RAISE EXCEPTION 'Published seo_metadata.noindex must be a boolean if provided' USING ERRCODE = '22023';
      END IF;

    WHEN 'impact_metrics' THEN
      IF NOT public._jsonb_str_ok(p_payload, 'value', 1, 32) OR NOT public._jsonb_str_ok(p_payload, 'label', 2, 160) THEN
        RAISE EXCEPTION 'Published impact_metrics failed schema validation' USING ERRCODE = '22023';
      END IF;

    WHEN 'experience_items' THEN
      IF NOT public._jsonb_str_ok(p_payload, 'slugKey', 2, 60)
         OR NOT public._jsonb_str_ok(p_payload, 'company', 1, 120)
         OR NOT public._jsonb_str_ok(p_payload, 'period', 1, 60)
         OR NOT public._jsonb_str_ok(p_payload, 'role', 1, 120)
         OR NOT public._jsonb_str_ok(p_payload, 'description', 10, 600) THEN
        RAISE EXCEPTION 'Published experience_items failed schema validation' USING ERRCODE = '22023';
      END IF;
      IF (p_payload ? 'highlights') THEN
        IF jsonb_typeof(p_payload->'highlights') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'highlights') > 6 THEN
          RAISE EXCEPTION 'Published experience_items.highlights must be an array of at most 6 strings' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'highlights') LOOP
          IF NOT public._jsonb_elem_str_ok(v_elem, 2, 100) THEN
            RAISE EXCEPTION 'Published experience_items.highlights items must be 2..100 chars' USING ERRCODE = '22023';
          END IF;
        END LOOP;
      END IF;

    WHEN 'capability_groups' THEN
      IF NOT public._jsonb_str_ok(p_payload, 'category', 1, 80) OR NOT public._jsonb_str_ok(p_payload, 'details', 5, 400) THEN
        RAISE EXCEPTION 'Published capability_groups failed schema validation' USING ERRCODE = '22023';
      END IF;

    WHEN 'tool_categories' THEN
      IF NOT public._jsonb_str_ok(p_payload, 'title', 1, 60)
         OR jsonb_typeof(p_payload->'items') IS DISTINCT FROM 'array'
         OR jsonb_array_length(p_payload->'items') < 1 THEN
        RAISE EXCEPTION 'Published tool_categories requires title (1..60) and at least 1 tool item' USING ERRCODE = '22023';
      END IF;
      FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'items') LOOP
        IF NOT public._jsonb_elem_str_ok(v_elem, 1, 80) THEN
          RAISE EXCEPTION 'Published tool_categories.items elements must be 1..80 char strings' USING ERRCODE = '22023';
        END IF;
      END LOOP;

    WHEN 'credential_items' THEN
      IF p_meta_key = 'achievement' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'slugKey', 1, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'metric', 1, 40)
           OR NOT public._jsonb_str_ok(p_payload, 'title', 2, 120)
           OR NOT public._jsonb_str_ok(p_payload, 'detail', 5, 320) THEN
          RAISE EXCEPTION 'Published credential_items(achievement) failed schema validation' USING ERRCODE = '22023';
        END IF;
      ELSIF p_meta_key = 'education' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'slugKey', 1, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'degree', 2, 140)
           OR NOT public._jsonb_str_ok(p_payload, 'institution', 2, 140)
           OR NOT public._jsonb_str_ok(p_payload, 'year', 2, 20) THEN
          RAISE EXCEPTION 'Published credential_items(education) failed schema validation' USING ERRCODE = '22023';
        END IF;
      ELSIF p_meta_key = 'certification' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'slugKey', 1, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'title', 2, 140)
           OR NOT public._jsonb_str_ok(p_payload, 'issuer', 2, 120)
           OR NOT ((p_payload ? 'status') AND jsonb_typeof(p_payload->'status') = 'string' AND COALESCE(p_payload->>'status', '') IN ('Completed', 'In Progress')) THEN
          RAISE EXCEPTION 'Published credential_items(certification) failed schema validation' USING ERRCODE = '22023';
        END IF;
      ELSIF p_meta_key = 'language' THEN
        IF NOT public._jsonb_str_ok(p_payload, 'name', 1, 60)
           OR NOT public._jsonb_str_ok(p_payload, 'proficiency', 1, 80) THEN
          RAISE EXCEPTION 'Published credential_items(language) failed schema validation' USING ERRCODE = '22023';
        END IF;
      ELSE
        RAISE EXCEPTION 'Published credential_items requires valid kind' USING ERRCODE = '22023';
      END IF;

    WHEN 'project_categories' THEN
      IF NOT public._jsonb_is_valid_slug(p_meta_key, 1, 40)
         OR NOT public._jsonb_str_ok(p_payload, 'label', 1, 50) THEN
        RAISE EXCEPTION 'Published project_categories failed schema validation' USING ERRCODE = '22023';
      END IF;

    WHEN 'projects' THEN
      IF NOT public._jsonb_is_valid_slug(p_meta_key, 2, 100) THEN
        RAISE EXCEPTION 'Published projects requires valid slug' USING ERRCODE = '22023';
      END IF;
      IF NOT public._jsonb_str_ok(p_payload, 'number', 2, 60)
         OR NOT public._jsonb_opt_str_ok(p_payload, 'category', 1, 60)
         OR NOT public._jsonb_str_ok(p_payload, 'actionLabel', 2, 60)
         OR NOT public._jsonb_str_ok(p_payload, 'pixelWord', 1, 40)
         OR NOT public._jsonb_str_ok(p_payload, 'title', 1, 140)
         OR NOT public._jsonb_str_ok(p_payload, 'summary', 5, 400)
         OR NOT ((p_payload ? 'theme') AND jsonb_typeof(p_payload->'theme') = 'string' AND COALESCE(p_payload->>'theme', '') IN ('dark', 'terracotta', 'stone'))
         OR NOT (p_payload ? 'inProgress') OR jsonb_typeof(p_payload->'inProgress') IS DISTINCT FROM 'boolean' THEN
        RAISE EXCEPTION 'Published projects core fields failed schema validation' USING ERRCODE = '22023';
      END IF;
      IF jsonb_typeof(p_payload->'tags') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'tags') < 1 THEN
        RAISE EXCEPTION 'Published projects.tags requires at least 1 tag' USING ERRCODE = '22023';
      END IF;
      FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'tags') LOOP
        IF NOT public._jsonb_elem_str_ok(v_elem, 1, 50) THEN
          RAISE EXCEPTION 'Published projects.tags elements must be 1..50 char strings' USING ERRCODE = '22023';
        END IF;
      END LOOP;

      IF (p_payload ? 'caseStudy') THEN
        v_cs := p_payload->'caseStudy';
        IF jsonb_typeof(v_cs) IS DISTINCT FROM 'object'
           OR NOT public._jsonb_str_ok(v_cs, 'title', 2, 180)
           OR NOT public._jsonb_str_ok(v_cs, 'subtitle', 5, 320)
           OR NOT public._jsonb_opt_str_ok(v_cs, 'client', 0, 120)
           OR NOT public._jsonb_str_ok(v_cs, 'role', 2, 100)
           OR NOT public._jsonb_str_ok(v_cs, 'timeline', 2, 60)
           OR NOT public._jsonb_str_ok(v_cs, 'overview', 10, 800)
           OR NOT public._jsonb_str_ok(v_cs, 'challenge', 10, 800)
           OR NOT public._jsonb_str_ok(v_cs, 'solution', 10, 800)
           OR NOT public._jsonb_opt_str_ok(v_cs, 'takeaways', 0, 600) THEN
          RAISE EXCEPTION 'Published projects.caseStudy summary fields failed schema validation' USING ERRCODE = '22023';
        END IF;
        IF (v_cs ? 'researchAndInsights') THEN
          IF jsonb_typeof(v_cs->'researchAndInsights') IS DISTINCT FROM 'array' THEN
            RAISE EXCEPTION 'Published projects.caseStudy.researchAndInsights must be an array' USING ERRCODE = '22023';
          END IF;
          FOR v_elem IN SELECT * FROM jsonb_array_elements(v_cs->'researchAndInsights') LOOP
            IF NOT public._jsonb_elem_str_ok(v_elem, 2, 400) THEN
              RAISE EXCEPTION 'Published projects.caseStudy.researchAndInsights items must be 2..400 chars' USING ERRCODE = '22023';
            END IF;
          END LOOP;
        END IF;
        IF jsonb_typeof(v_cs->'keyDecisions') IS DISTINCT FROM 'array' OR jsonb_array_length(v_cs->'keyDecisions') < 1 THEN
          RAISE EXCEPTION 'Published projects.caseStudy.keyDecisions requires at least 1 item' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(v_cs->'keyDecisions') LOOP
          IF NOT public._jsonb_str_ok(v_elem, 'title', 2, 140) OR NOT public._jsonb_str_ok(v_elem, 'detail', 5, 500) THEN
            RAISE EXCEPTION 'Published projects.caseStudy.keyDecisions item invalid' USING ERRCODE = '22023';
          END IF;
        END LOOP;
        IF (v_cs ? 'metrics') THEN
          IF jsonb_typeof(v_cs->'metrics') IS DISTINCT FROM 'array' THEN
            RAISE EXCEPTION 'Published projects.caseStudy.metrics must be an array' USING ERRCODE = '22023';
          END IF;
          FOR v_elem IN SELECT * FROM jsonb_array_elements(v_cs->'metrics') LOOP
            IF NOT public._jsonb_str_ok(v_elem, 'label', 1, 80) OR NOT public._jsonb_str_ok(v_elem, 'value', 1, 60) THEN
              RAISE EXCEPTION 'Published projects.caseStudy.metrics item invalid' USING ERRCODE = '22023';
            END IF;
          END LOOP;
        END IF;
      END IF;

      IF (p_payload ? 'homeShowcase') THEN
        v_hs := p_payload->'homeShowcase';
        IF jsonb_typeof(v_hs) IS DISTINCT FROM 'object'
           OR NOT public._jsonb_str_ok(v_hs, 'number', 1, 16)
           OR NOT public._jsonb_str_ok(v_hs, 'title', 2, 140)
           OR NOT public._jsonb_str_ok(v_hs, 'summary', 10, 400)
           OR NOT public._jsonb_str_ok(v_hs, 'timeline', 2, 60)
           OR NOT public._jsonb_str_ok(v_hs, 'role', 2, 100)
           OR NOT public._jsonb_is_hex_color(v_hs->'accentColor')
           OR NOT public._jsonb_is_hex_color(v_hs->'surfaceBg') THEN
          RAISE EXCEPTION 'Published projects.homeShowcase failed schema validation' USING ERRCODE = '22023';
        END IF;
        IF jsonb_typeof(v_hs->'metrics') IS DISTINCT FROM 'array' OR jsonb_array_length(v_hs->'metrics') < 1 THEN
          RAISE EXCEPTION 'Published projects.homeShowcase.metrics requires at least 1 metric' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(v_hs->'metrics') LOOP
          IF NOT public._jsonb_str_ok(v_elem, 'value', 1, 40) OR NOT public._jsonb_str_ok(v_elem, 'label', 2, 80) THEN
            RAISE EXCEPTION 'Published projects.homeShowcase.metrics item invalid' USING ERRCODE = '22023';
          END IF;
        END LOOP;
        IF jsonb_typeof(v_hs->'tools') IS DISTINCT FROM 'array' OR jsonb_array_length(v_hs->'tools') < 1 THEN
          RAISE EXCEPTION 'Published projects.homeShowcase.tools requires at least 1 tool' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(v_hs->'tools') LOOP
          IF NOT public._jsonb_elem_str_ok(v_elem, 1, 60) THEN
            RAISE EXCEPTION 'Published projects.homeShowcase.tools item must be 1..60 chars' USING ERRCODE = '22023';
          END IF;
        END LOOP;
      END IF;

    WHEN 'case_studies' THEN
      IF NOT public._jsonb_is_valid_slug(p_meta_key, 2, 100) THEN
        RAISE EXCEPTION 'Published case_studies requires valid slug' USING ERRCODE = '22023';
      END IF;

      v_facts := p_payload->'facts';
      IF jsonb_typeof(v_facts) IS DISTINCT FROM 'object'
         OR NOT public._jsonb_str_ok(v_facts, 'role', 2, 140)
         OR NOT public._jsonb_str_ok(v_facts, 'methods', 2, 220)
         OR NOT public._jsonb_str_ok(v_facts, 'platform', 2, 160)
         OR NOT public._jsonb_str_ok(v_facts, 'timeline', 2, 80) THEN
        RAISE EXCEPTION 'Published case_studies.facts failed schema validation' USING ERRCODE = '22023';
      END IF;

      v_cover := p_payload->'cover';
      IF jsonb_typeof(v_cover) IS DISTINCT FROM 'object'
         OR NOT public._jsonb_str_ok(v_cover, 'caption', 2, 220)
         OR NOT public._jsonb_opt_str_ok(v_cover, 'heroAlt', 0, 220) THEN
        RAISE EXCEPTION 'Published case_studies.cover caption/heroAlt invalid' USING ERRCODE = '22023';
      END IF;
      IF (v_cover ? 'heroImage') AND (
        jsonb_typeof(v_cover->'heroImage') IS DISTINCT FROM 'string'
        OR NOT public._jsonb_is_safe_url(v_cover->>'heroImage')
      ) THEN
        RAISE EXCEPTION 'Published case_studies.cover.heroImage must be a safe URL' USING ERRCODE = '22023';
      END IF;
      FOREACH v_panel_key IN ARRAY ARRAY['leftPanel', 'centerPanel', 'rightPanel'] LOOP
        v_panel := v_cover->v_panel_key;
        IF jsonb_typeof(v_panel) IS DISTINCT FROM 'object'
           OR NOT public._jsonb_str_ok(v_panel, 'badge', 1, 80)
           OR NOT public._jsonb_str_ok(v_panel, 'title', 1, 120)
           OR NOT public._jsonb_str_ok(v_panel, 'subtitle', 1, 160)
           OR NOT public._jsonb_str_ok(v_panel, 'highlight', 1, 80)
           OR jsonb_typeof(v_panel->'items') IS DISTINCT FROM 'array' THEN
          RAISE EXCEPTION 'Published case_studies.cover.% failed schema validation', v_panel_key USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(v_panel->'items') LOOP
          IF NOT public._jsonb_str_ok(v_elem, 'label', 1, 80)
             OR NOT public._jsonb_str_ok(v_elem, 'value', 1, 80)
             OR ((v_elem ? 'accent') AND jsonb_typeof(v_elem->'accent') IS DISTINCT FROM 'boolean') THEN
            RAISE EXCEPTION 'Published case_studies.cover.%.items invalid', v_panel_key USING ERRCODE = '22023';
          END IF;
        END LOOP;
      END LOOP;

      IF jsonb_typeof(p_payload->'outcomes') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'outcomes') < 1 THEN
        RAISE EXCEPTION 'Published case_studies.outcomes requires at least 1 outcome' USING ERRCODE = '22023';
      END IF;
      FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'outcomes') LOOP
        IF NOT public._jsonb_str_ok(v_elem, 'value', 1, 40)
           OR NOT public._jsonb_str_ok(v_elem, 'label', 2, 120)
           OR NOT public._jsonb_opt_str_ok(v_elem, 'context', 0, 240) THEN
          RAISE EXCEPTION 'Published case_studies.outcomes contains invalid item' USING ERRCODE = '22023';
        END IF;
      END LOOP;

      IF jsonb_typeof(p_payload->'chapters') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'chapters') < 1 THEN
        RAISE EXCEPTION 'Published case_studies.chapters requires at least 1 chapter' USING ERRCODE = '22023';
      END IF;
      FOR v_ch IN SELECT * FROM jsonb_array_elements(p_payload->'chapters') LOOP
        IF NOT public._jsonb_str_ok(v_ch, 'id', 1, 80)
           OR (v_ch->>'id') !~ '^[a-z0-9-]+$'
           OR NOT public._jsonb_str_ok(v_ch, 'navLabel', 1, 80)
           OR NOT public._jsonb_str_ok(v_ch, 'eyebrow', 1, 80)
           OR NOT public._jsonb_str_ok(v_ch, 'title', 1, 180)
           OR jsonb_typeof(v_ch->'paragraphs') IS DISTINCT FROM 'array'
           OR jsonb_array_length(v_ch->'paragraphs') < 1
           OR NOT public._jsonb_opt_str_ok(v_ch, 'turnCallout', 0, 400) THEN
          RAISE EXCEPTION 'Published case_studies chapter core fields invalid' USING ERRCODE = '22023';
        END IF;
        FOR v_elem IN SELECT * FROM jsonb_array_elements(v_ch->'paragraphs') LOOP
          IF NOT public._jsonb_elem_str_ok(v_elem, 2, 1200) THEN
            RAISE EXCEPTION 'Published case_studies chapter paragraph must be 2..1200 chars' USING ERRCODE = '22023';
          END IF;
        END LOOP;

        IF (v_ch ? 'statsHighlight') THEN
          IF jsonb_typeof(v_ch->'statsHighlight') IS DISTINCT FROM 'array' THEN
            RAISE EXCEPTION 'Published case_studies chapter statsHighlight must be array' USING ERRCODE = '22023';
          END IF;
          FOR v_elem IN SELECT * FROM jsonb_array_elements(v_ch->'statsHighlight') LOOP
            IF NOT public._jsonb_str_ok(v_elem, 'value', 1, 40) OR NOT public._jsonb_str_ok(v_elem, 'label', 1, 120) THEN
              RAISE EXCEPTION 'Published case_studies chapter statsHighlight item invalid' USING ERRCODE = '22023';
            END IF;
          END LOOP;
        END IF;

        IF (v_ch ? 'insights') THEN
          IF jsonb_typeof(v_ch->'insights') IS DISTINCT FROM 'array' THEN
            RAISE EXCEPTION 'Published case_studies chapter insights must be array' USING ERRCODE = '22023';
          END IF;
          FOR v_elem IN SELECT * FROM jsonb_array_elements(v_ch->'insights') LOOP
            IF NOT public._jsonb_elem_str_ok(v_elem, 2, 400) THEN
              RAISE EXCEPTION 'Published case_studies chapter insights item must be 2..400 chars' USING ERRCODE = '22023';
            END IF;
          END LOOP;
        END IF;

        IF (v_ch ? 'comparison') THEN
          IF jsonb_typeof(v_ch->'comparison') IS DISTINCT FROM 'array' OR jsonb_array_length(v_ch->'comparison') <> 2 THEN
            RAISE EXCEPTION 'Published case_studies chapter comparison must be a 2-column tuple' USING ERRCODE = '22023';
          END IF;
          v_comp_a := (v_ch->'comparison')->0;
          v_comp_b := (v_ch->'comparison')->1;
          FOREACH v_elem IN ARRAY ARRAY[v_comp_a, v_comp_b] LOOP
            IF NOT public._jsonb_str_ok(v_elem, 'badge', 1, 60)
               OR NOT public._jsonb_str_ok(v_elem, 'title', 1, 120)
               OR jsonb_typeof(v_elem->'points') IS DISTINCT FROM 'array'
               OR jsonb_array_length(v_elem->'points') < 1
               OR ((v_elem ? 'tone') AND (jsonb_typeof(v_elem->'tone') IS DISTINCT FROM 'string' OR COALESCE(v_elem->>'tone', '') NOT IN ('muted', 'accent'))) THEN
              RAISE EXCEPTION 'Published case_studies chapter comparison column invalid' USING ERRCODE = '22023';
            END IF;
            FOR v_st IN SELECT * FROM jsonb_array_elements(v_elem->'points') LOOP
              IF NOT public._jsonb_elem_str_ok(v_st, 2, 260) THEN
                RAISE EXCEPTION 'Published case_studies comparison point must be 2..260 chars' USING ERRCODE = '22023';
              END IF;
            END LOOP;
          END LOOP;
        END IF;

        IF (v_ch ? 'journey') THEN
          IF jsonb_typeof(v_ch->'journey') IS DISTINCT FROM 'object'
             OR NOT public._jsonb_str_ok(v_ch->'journey', 'subtitle', 2, 240)
             OR jsonb_typeof((v_ch->'journey')->'stages') IS DISTINCT FROM 'array'
             OR jsonb_array_length((v_ch->'journey')->'stages') < 1 THEN
            RAISE EXCEPTION 'Published case_studies chapter journey invalid' USING ERRCODE = '22023';
          END IF;
          FOR v_st IN SELECT * FROM jsonb_array_elements((v_ch->'journey')->'stages') LOOP
            IF NOT public._jsonb_str_ok(v_st, 'step', 1, 16)
               OR NOT public._jsonb_str_ok(v_st, 'stage', 1, 80)
               OR NOT public._jsonb_str_ok(v_st, 'mood', 1, 80)
               OR NOT (v_st ? 'sentiment') OR jsonb_typeof(v_st->'sentiment') IS DISTINCT FROM 'number'
               OR NOT ((v_st ? 'frictionType') AND jsonb_typeof(v_st->'frictionType') = 'string' AND COALESCE(v_st->>'frictionType', '') IN ('decision', 'reliability', 'clarity'))
               OR NOT public._jsonb_str_ok(v_st, 'goal', 2, 300)
               OR NOT public._jsonb_str_ok(v_st, 'friction', 2, 300)
               OR NOT public._jsonb_str_ok(v_st, 'action', 2, 300)
               OR NOT public._jsonb_str_ok(v_st, 'touchpoint', 2, 160)
               OR NOT public._jsonb_str_ok(v_st, 'opportunity', 2, 300) THEN
              RAISE EXCEPTION 'Published case_studies journey stage invalid' USING ERRCODE = '22023';
            END IF;
            v_sentiment := (v_st->>'sentiment')::numeric;
            IF v_sentiment < -1 OR v_sentiment > 1 THEN
              RAISE EXCEPTION 'Published case_studies journey sentiment must be between -1 and 1' USING ERRCODE = '22023';
            END IF;
          END LOOP;
        END IF;

        IF (v_ch ? 'decisions') THEN
          IF jsonb_typeof(v_ch->'decisions') IS DISTINCT FROM 'array' THEN
            RAISE EXCEPTION 'Published case_studies chapter decisions must be array' USING ERRCODE = '22023';
          END IF;
          FOR v_elem IN SELECT * FROM jsonb_array_elements(v_ch->'decisions') LOOP
            IF NOT public._jsonb_opt_str_ok(v_elem, 'num', 0, 16)
               OR NOT public._jsonb_str_ok(v_elem, 'title', 1, 160)
               OR NOT public._jsonb_str_ok(v_elem, 'detail', 2, 500)
               OR NOT public._jsonb_opt_str_ok(v_elem, 'impact', 0, 260) THEN
              RAISE EXCEPTION 'Published case_studies decision item invalid' USING ERRCODE = '22023';
            END IF;
          END LOOP;
        END IF;

        IF (v_ch ? 'media') THEN
          IF jsonb_typeof(v_ch->'media') IS DISTINCT FROM 'object'
             OR NOT (((v_ch->'media') ? 'layout') AND jsonb_typeof((v_ch->'media')->'layout') = 'string' AND COALESCE((v_ch->'media')->>'layout', '') IN ('full', 'two-up', 'three-up'))
             OR jsonb_typeof((v_ch->'media')->'items') IS DISTINCT FROM 'array' THEN
            RAISE EXCEPTION 'Published case_studies chapter media invalid' USING ERRCODE = '22023';
          END IF;
          FOR v_elem IN SELECT * FROM jsonb_array_elements((v_ch->'media')->'items') LOOP
            IF jsonb_typeof(v_elem->'src') IS DISTINCT FROM 'string'
               OR NOT public._jsonb_is_safe_url(v_elem->>'src')
               OR NOT public._jsonb_str_ok(v_elem, 'alt', 1, 220)
               OR NOT public._jsonb_opt_str_ok(v_elem, 'caption', 0, 220)
               OR ((v_elem ? 'tag') AND (jsonb_typeof(v_elem->'tag') IS DISTINCT FROM 'string' OR COALESCE(v_elem->>'tag', '') NOT IN ('Wireframe', 'App Screen', 'User Flow', 'Final UI', 'Prototype', 'Design System')))
               OR ((v_elem ? 'aspect') AND (jsonb_typeof(v_elem->'aspect') IS DISTINCT FROM 'string' OR COALESCE(v_elem->>'aspect', '') NOT IN ('16/10', '4/3', '3/4', '9/16', 'auto'))) THEN
              RAISE EXCEPTION 'Published case_studies chapter media item invalid' USING ERRCODE = '22023';
            END IF;
          END LOOP;
        END IF;

        IF (v_ch ? 'deliverables') THEN
          IF jsonb_typeof(v_ch->'deliverables') IS DISTINCT FROM 'array' THEN
            RAISE EXCEPTION 'Published case_studies chapter deliverables must be array' USING ERRCODE = '22023';
          END IF;
          FOR v_elem IN SELECT * FROM jsonb_array_elements(v_ch->'deliverables') LOOP
            IF NOT public._jsonb_elem_str_ok(v_elem, 1, 180) THEN
              RAISE EXCEPTION 'Published case_studies deliverable item must be 1..180 chars' USING ERRCODE = '22023';
            END IF;
          END LOOP;
        END IF;
      END LOOP;

      v_refl := p_payload->'reflection';
      IF jsonb_typeof(v_refl) IS DISTINCT FROM 'object'
         OR NOT public._jsonb_str_ok(v_refl, 'quote', 5, 500)
         OR NOT public._jsonb_str_ok(v_refl, 'closingNote', 5, 500) THEN
        RAISE EXCEPTION 'Published case_studies.reflection failed schema validation' USING ERRCODE = '22023';
      END IF;

    WHEN 'archive_pins' THEN
      IF NOT (p_payload ? 'pinNumber') OR jsonb_typeof(p_payload->'pinNumber') IS DISTINCT FROM 'number'
         OR (p_payload->'pinNumber')::numeric <> trunc((p_payload->'pinNumber')::numeric)
         OR (p_payload->'pinNumber')::numeric < 1
         OR (p_payload->'pinNumber')::numeric > 2147483647 THEN
        RAISE EXCEPTION 'Published archive_pins.pinNumber must be a positive integer' USING ERRCODE = '22023';
      END IF;
      IF (p_payload ? 'slug') AND (
        jsonb_typeof(p_payload->'slug') IS DISTINCT FROM 'string'
        OR NOT public._jsonb_is_valid_slug(p_payload->>'slug', 2, 100)
      ) THEN
        RAISE EXCEPTION 'Published archive_pins.slug must be valid slug if provided' USING ERRCODE = '22023';
      END IF;
      IF NOT public._jsonb_str_ok(p_payload, 'code', 2, 40)
         OR NOT public._jsonb_str_ok(p_payload, 'title', 1, 140)
         OR NOT ((p_payload ? 'category') AND jsonb_typeof(p_payload->'category') = 'string' AND COALESCE(p_payload->>'category', '') IN ('fintech', 'systems', 'product', 'ai', 'motion'))
         OR NOT public._jsonb_str_ok(p_payload, 'categoryLabel', 1, 60)
         OR NOT public._jsonb_str_ok(p_payload, 'year', 2, 20)
         OR NOT ((p_payload ? 'aspectClass') AND jsonb_typeof(p_payload->'aspectClass') = 'string' AND COALESCE(p_payload->>'aspectClass', '') IN ('aspect-tall', 'aspect-medium', 'aspect-extra-tall', 'aspect-square', 'aspect-wide'))
         OR NOT ((p_payload ? 'theme') AND jsonb_typeof(p_payload->'theme') = 'string' AND COALESCE(p_payload->>'theme', '') IN ('dark', 'terracotta', 'paper', 'moss', 'navy'))
         OR NOT public._jsonb_str_ok(p_payload, 'gradient', 5, 200)
         OR NOT public._jsonb_str_ok(p_payload, 'pixelWord', 1, 40)
         OR NOT ((p_payload ? 'mockupType') AND jsonb_typeof(p_payload->'mockupType') = 'string' AND COALESCE(p_payload->>'mockupType', '') IN ('chart', 'toggle', 'code', 'stats', 'none'))
         OR NOT public._jsonb_opt_str_ok(p_payload, 'statVal', 0, 40)
         OR NOT public._jsonb_opt_str_ok(p_payload, 'statLbl', 0, 60)
         OR NOT (p_payload ? 'hasCaseStudy') OR jsonb_typeof(p_payload->'hasCaseStudy') IS DISTINCT FROM 'boolean'
         OR NOT public._jsonb_str_ok(p_payload, 'summary', 5, 500) THEN
        RAISE EXCEPTION 'Published archive_pins failed schema validation' USING ERRCODE = '22023';
      END IF;
      IF jsonb_typeof(p_payload->'tags') IS DISTINCT FROM 'array' OR jsonb_array_length(p_payload->'tags') < 1 THEN
        RAISE EXCEPTION 'Published archive_pins.tags requires at least 1 tag' USING ERRCODE = '22023';
      END IF;
      FOR v_elem IN SELECT * FROM jsonb_array_elements(p_payload->'tags') LOOP
        IF NOT public._jsonb_elem_str_ok(v_elem, 1, 60) THEN
          RAISE EXCEPTION 'Published archive_pins.tags elements must be 1..60 chars' USING ERRCODE = '22023';
        END IF;
      END LOOP;

    ELSE
      RAISE EXCEPTION 'Unsupported non-core table for publication validation: %', p_table USING ERRCODE = '22023';
  END CASE;
END;
$$;

REVOKE ALL ON FUNCTION public._assert_noncore_published_payload_valid(TEXT, TEXT, JSONB) FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 4. Canonical Cross-Record Lock Serializer & Trigger Integrity Guards
--    Fixed Global Lock Acquisition Order (Zero Deadlocks Across All RPCs):
--      1. `cms_work_media_graph_lock` (project_categories, media_assets, projects,
--         case_studies, archive_pins, plus resume_documents parent check)
--      2. `resume_documents_active_lock` (resume_documents active swap/retire)
--      3. Per-record locks (`cms_entity_lock:<table:id>`) + row-level FOR UPDATE
--
--    AND inside BEFORE triggers (even if invoked via direct DML bypassing RPCs):
--      Every cross-table check uses explicit row locking (`FOR SHARE` when reading
--      published targets under READ COMMITTED, or `FOR UPDATE` when protecting
--      against concurrent child publication / parent unpublication races), never
--      unlocked `NOT EXISTS` or unlocked `SELECT count(*)`.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._lock_cms_mutation_scope(
  p_table TEXT,
  p_id TEXT DEFAULT ''
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_table IN ('project_categories', 'media_assets', 'projects', 'case_studies', 'archive_pins') THEN
    PERFORM pg_advisory_xact_lock(hashtext('cms_work_media_graph_lock'));
  ELSIF p_table = 'resume_documents' THEN
    PERFORM pg_advisory_xact_lock(hashtext('cms_work_media_graph_lock'));
    PERFORM pg_advisory_xact_lock(hashtext('resume_documents_active_lock'));
  ELSE
    PERFORM pg_advisory_xact_lock(hashtext('cms_entity_lock:' || COALESCE(p_table, '') || ':' || COALESCE(p_id, '')));
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public._lock_cms_mutation_scope(TEXT, TEXT) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.guard_noncore_publication_integrity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_ctx TEXT := COALESCE(current_setting('app.cms_rpc_action', true), '');
  v_is_publishing_or_live BOOLEAN := false;
  v_was_live BOOLEAN := false;
  v_cat_status TEXT;
  v_cat_vis BOOLEAN;
  v_media_scope TEXT;
  v_media_url TEXT;
  v_proj_status TEXT;
  v_proj_vis BOOLEAN;
  v_proj_slug TEXT;
  v_dep_slug TEXT;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status = 'published' AND OLD.published_is_visible IS TRUE THEN
      RAISE EXCEPTION 'Cannot delete published record from % (%)', TG_TABLE_NAME, OLD.id
        USING ERRCODE = '22023';
    END IF;
    RETURN OLD;
  END IF;

  v_was_live := (TG_OP = 'UPDATE') AND (OLD.status = 'published') AND (OLD.published_is_visible IS TRUE);
  v_is_publishing_or_live := (NEW.status = 'published' AND NEW.published_is_visible IS TRUE) OR (v_ctx = 'publish');

  IF TG_TABLE_NAME IN ('social_links', 'impact_metrics', 'experience_items', 'capability_groups', 'tool_categories') THEN
    IF v_is_publishing_or_live THEN
      IF NEW.status IS DISTINCT FROM 'published' OR NEW.published_is_visible IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Publishing % requires published status and visibility', TG_TABLE_NAME USING ERRCODE = '22023';
      END IF;
      PERFORM public._assert_noncore_published_payload_valid(TG_TABLE_NAME, NULL, NEW.published_data);
    END IF;
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'seo_metadata' THEN
    IF v_is_publishing_or_live THEN
      IF NEW.published_route_key IS NULL THEN
        RAISE EXCEPTION 'Published seo_metadata.published_route_key cannot be NULL' USING ERRCODE = '22023';
      END IF;
      IF v_ctx = 'publish' AND NEW.published_route_key IS DISTINCT FROM NEW.route_key THEN
        RAISE EXCEPTION 'Published seo_metadata.published_route_key must match route_key' USING ERRCODE = '22023';
      END IF;
      PERFORM public._assert_noncore_published_payload_valid('seo_metadata', NEW.published_route_key, NEW.published_data);
    END IF;
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'credential_items' THEN
    IF v_is_publishing_or_live THEN
      IF NEW.published_kind IS NULL THEN
        RAISE EXCEPTION 'Published credential_items.published_kind cannot be NULL' USING ERRCODE = '22023';
      END IF;
      IF v_ctx = 'publish' AND NEW.published_kind IS DISTINCT FROM NEW.kind THEN
        RAISE EXCEPTION 'Published credential_items.published_kind must match kind' USING ERRCODE = '22023';
      END IF;
      PERFORM public._assert_noncore_published_payload_valid('credential_items', NEW.published_kind, NEW.published_data);
    END IF;
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'project_categories' THEN
    IF v_was_live AND (NEW.status IS DISTINCT FROM 'published' OR NEW.published_is_visible IS DISTINCT FROM true) THEN
      PERFORM 1
      FROM public.projects
      WHERE published_category_id = OLD.id
        AND status = 'published'
        AND published_is_visible = true
      FOR UPDATE;
      IF FOUND THEN
        RAISE EXCEPTION 'Cannot unpublish or archive project category %: referenced by published project(s)', OLD.published_slug
          USING ERRCODE = '22023';
      END IF;

      PERFORM 1
      FROM public.archive_pins
      WHERE published_category_id = OLD.id
        AND status = 'published'
        AND published_is_visible = true
      FOR UPDATE;
      IF FOUND THEN
        RAISE EXCEPTION 'Cannot unpublish or archive project category %: referenced by published archive pin(s)', OLD.published_slug
          USING ERRCODE = '22023';
      END IF;
    END IF;

    IF v_is_publishing_or_live THEN
      IF NEW.published_slug IS NULL THEN
        RAISE EXCEPTION 'Published project_categories.published_slug cannot be NULL' USING ERRCODE = '22023';
      END IF;
      IF v_ctx = 'publish' AND NEW.published_slug IS DISTINCT FROM NEW.slug THEN
        RAISE EXCEPTION 'Published project_categories.published_slug must match slug' USING ERRCODE = '22023';
      END IF;
      PERFORM public._assert_noncore_published_payload_valid('project_categories', NEW.published_slug, NEW.published_data);
    END IF;
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'projects' THEN
    IF v_is_publishing_or_live THEN
      IF NEW.published_slug IS NULL THEN
        RAISE EXCEPTION 'Published projects.published_slug cannot be NULL' USING ERRCODE = '22023';
      END IF;
      IF NEW.published_is_featured IS NULL OR NEW.published_is_home_selected IS NULL
         OR NEW.published_home_sort_order IS NULL OR NEW.published_sort_order IS NULL THEN
        RAISE EXCEPTION 'Published projects boolean/sort fields cannot be NULL' USING ERRCODE = '22023';
      END IF;
      IF v_ctx = 'publish' AND NEW.published_slug IS DISTINCT FROM NEW.slug THEN
        RAISE EXCEPTION 'Published projects.published_slug must match slug' USING ERRCODE = '22023';
      END IF;
      IF NEW.published_category_id IS NOT NULL THEN
        SELECT status, published_is_visible INTO v_cat_status, v_cat_vis
        FROM public.project_categories
        WHERE id = NEW.published_category_id
        FOR SHARE;
        IF v_cat_status IS DISTINCT FROM 'published' OR v_cat_vis IS DISTINCT FROM true THEN
          RAISE EXCEPTION 'Cannot publish project "%": referenced category (%) must be published and visible', NEW.published_slug, NEW.published_category_id
            USING ERRCODE = '22023';
        END IF;
      END IF;
      IF NEW.published_cover_media_id IS NOT NULL THEN
        SELECT visibility_scope, public_url INTO v_media_scope, v_media_url
        FROM public.media_assets
        WHERE id = NEW.published_cover_media_id
        FOR SHARE;
        IF v_media_scope IS DISTINCT FROM 'published' OR NOT public._jsonb_is_https_url(v_media_url) THEN
          RAISE EXCEPTION 'Cannot publish project "%": cover media (%) must be published with https URL', NEW.published_slug, NEW.published_cover_media_id
            USING ERRCODE = '22023';
        END IF;
      END IF;
      PERFORM public._assert_noncore_published_payload_valid('projects', NEW.published_slug, NEW.published_data);
    END IF;

    IF v_was_live THEN
      SELECT published_slug INTO v_dep_slug
      FROM public.case_studies
      WHERE project_id = OLD.id
        AND status = 'published'
        AND published_is_visible = true
      FOR UPDATE
      LIMIT 1;

      IF v_dep_slug IS NOT NULL THEN
        IF NEW.status IS DISTINCT FROM 'published' OR NEW.published_is_visible IS DISTINCT FROM true THEN
          RAISE EXCEPTION 'Cannot unpublish or archive project "%": published case study "%" depends on it', OLD.published_slug, v_dep_slug
            USING ERRCODE = '22023';
        END IF;
        IF NEW.published_slug IS DISTINCT FROM v_dep_slug THEN
          RAISE EXCEPTION 'Cannot change published_slug of project "%" to "%" while published case study "%" shares that slug', OLD.published_slug, NEW.published_slug, v_dep_slug
            USING ERRCODE = '22023';
        END IF;
      END IF;

      PERFORM 1
      FROM public.archive_pins
      WHERE published_project_id = OLD.id
        AND status = 'published'
        AND published_is_visible = true
      FOR UPDATE;
      IF FOUND THEN
        IF NEW.status IS DISTINCT FROM 'published' OR NEW.published_is_visible IS DISTINCT FROM true THEN
          RAISE EXCEPTION 'Cannot unpublish or archive project "%": published archive pin(s) actively reference it', OLD.published_slug
            USING ERRCODE = '22023';
        END IF;
        IF NEW.published_slug IS DISTINCT FROM OLD.published_slug THEN
          PERFORM 1
          FROM public.archive_pins
          WHERE published_project_id = OLD.id
            AND status = 'published'
            AND published_is_visible = true
            AND COALESCE((published_data->>'hasCaseStudy')::boolean, false) = true
          FOR UPDATE;
          IF FOUND THEN
            RAISE EXCEPTION 'Cannot change published_slug of project "%" while published archive pin(s) link its case study', OLD.published_slug
              USING ERRCODE = '22023';
          END IF;
        END IF;
      END IF;
    END IF;
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'case_studies' THEN
    IF v_is_publishing_or_live THEN
      IF NEW.published_slug IS NULL THEN
        RAISE EXCEPTION 'Published case_studies.published_slug cannot be NULL' USING ERRCODE = '22023';
      END IF;
      IF v_ctx = 'publish' AND NEW.published_slug IS DISTINCT FROM NEW.slug THEN
        RAISE EXCEPTION 'Published case_studies.published_slug must match slug' USING ERRCODE = '22023';
      END IF;

      SELECT status, published_is_visible, published_slug
      INTO v_proj_status, v_proj_vis, v_proj_slug
      FROM public.projects
      WHERE id = NEW.project_id
      FOR SHARE;

      IF v_proj_status IS DISTINCT FROM 'published' OR v_proj_vis IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Cannot publish case study "%": parent project (%) must be published and visible', NEW.published_slug, NEW.project_id
          USING ERRCODE = '22023';
      END IF;
      IF v_proj_slug IS DISTINCT FROM NEW.published_slug THEN
        RAISE EXCEPTION 'Cannot publish case study "%": slug must match parent project published_slug "%"', NEW.published_slug, v_proj_slug
          USING ERRCODE = '22023';
      END IF;

      PERFORM public._assert_noncore_published_payload_valid('case_studies', NEW.published_slug, NEW.published_data);
    END IF;

    IF v_was_live AND (
      NEW.status IS DISTINCT FROM 'published'
      OR NEW.published_is_visible IS DISTINCT FROM true
      OR NEW.published_slug IS DISTINCT FROM OLD.published_slug
    ) THEN
      PERFORM 1
      FROM public.archive_pins
      WHERE published_project_id = OLD.project_id
        AND status = 'published'
        AND published_is_visible = true
        AND COALESCE((published_data->>'hasCaseStudy')::boolean, false) = true
        AND (published_data->>'slug') = OLD.published_slug
      FOR UPDATE;
      IF FOUND THEN
        RAISE EXCEPTION 'Cannot unpublish, archive, or rename case study "%": published archive pin(s) mark hasCaseStudy=true for it', OLD.published_slug
          USING ERRCODE = '22023';
      END IF;
    END IF;
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'archive_pins' THEN
    IF v_is_publishing_or_live THEN
      IF NEW.published_category_id IS NOT NULL THEN
        SELECT status, published_is_visible INTO v_cat_status, v_cat_vis
        FROM public.project_categories
        WHERE id = NEW.published_category_id
        FOR SHARE;
        IF v_cat_status IS DISTINCT FROM 'published' OR v_cat_vis IS DISTINCT FROM true THEN
          RAISE EXCEPTION 'Cannot publish archive pin: referenced category (%) must be published and visible', NEW.published_category_id
            USING ERRCODE = '22023';
        END IF;
      END IF;

      IF NEW.published_media_asset_id IS NOT NULL THEN
        SELECT visibility_scope, public_url INTO v_media_scope, v_media_url
        FROM public.media_assets
        WHERE id = NEW.published_media_asset_id
        FOR SHARE;
        IF v_media_scope IS DISTINCT FROM 'published' OR NOT public._jsonb_is_https_url(v_media_url) THEN
          RAISE EXCEPTION 'Cannot publish archive pin: referenced media (%) must be published with https URL', NEW.published_media_asset_id
            USING ERRCODE = '22023';
        END IF;
      END IF;

      PERFORM public._assert_noncore_published_payload_valid('archive_pins', NEW.id::text, NEW.published_data);

      IF NEW.published_project_id IS NOT NULL THEN
        SELECT status, published_is_visible, published_slug
        INTO v_proj_status, v_proj_vis, v_proj_slug
        FROM public.projects
        WHERE id = NEW.published_project_id
        FOR SHARE;
        IF v_proj_status IS DISTINCT FROM 'published' OR v_proj_vis IS DISTINCT FROM true THEN
          RAISE EXCEPTION 'Cannot publish archive pin: linked project (%) must be published and visible', NEW.published_project_id
            USING ERRCODE = '22023';
        END IF;
      END IF;

      IF COALESCE((NEW.published_data->>'hasCaseStudy')::boolean, false) = true THEN
        IF NEW.published_project_id IS NULL
           OR NOT (NEW.published_data ? 'slug')
           OR (NEW.published_data->>'slug') IS DISTINCT FROM v_proj_slug THEN
          RAISE EXCEPTION 'Cannot publish archive pin with hasCaseStudy=true unless linked project "%" matches slug "%"', COALESCE(v_proj_slug, ''), COALESCE(NEW.published_data->>'slug', '')
            USING ERRCODE = '22023';
        END IF;

        -- Explicit row-locking FOR SHARE prevents READ COMMITTED race with concurrent case_studies unpublication
        PERFORM 1
        FROM public.case_studies cs
        WHERE cs.project_id = NEW.published_project_id
          AND cs.status = 'published'
          AND cs.published_is_visible = true
          AND cs.published_slug = (NEW.published_data->>'slug')
        FOR SHARE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Cannot publish archive pin with hasCaseStudy=true unless linked case study "%" is published and visible', COALESCE(NEW.published_data->>'slug', '')
            USING ERRCODE = '22023';
        END IF;
      END IF;
    END IF;
    RETURN NEW;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_noncore_publication_integrity() FROM PUBLIC, anon, authenticated;

-- Media asset integrity guard: prevents demoting/mutating/deleting published or active resume assets while live records point to them
CREATE OR REPLACE FUNCTION public.guard_media_asset_integrity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF OLD.visibility_scope = 'published' AND (
    TG_OP = 'DELETE'
    OR NEW.visibility_scope IS DISTINCT FROM 'published'
    OR NEW.bucket_name IS DISTINCT FROM 'portfolio-media-published'
    OR NEW.public_url IS DISTINCT FROM OLD.public_url
    OR NOT public._jsonb_is_https_url(NEW.public_url)
  ) THEN
    PERFORM 1 FROM public.projects
    WHERE published_cover_media_id = OLD.id
      AND status = 'published'
      AND published_is_visible = true
    FOR UPDATE;
    IF FOUND THEN
      RAISE EXCEPTION 'Cannot modify or delete media asset %: actively referenced by published project cover', OLD.id
        USING ERRCODE = '22023';
    END IF;

    PERFORM 1 FROM public.archive_pins
    WHERE published_media_asset_id = OLD.id
      AND status = 'published'
      AND published_is_visible = true
    FOR UPDATE;
    IF FOUND THEN
      RAISE EXCEPTION 'Cannot modify or delete media asset %: actively referenced by published archive pin', OLD.id
        USING ERRCODE = '22023';
    END IF;
  END IF;

  IF OLD.visibility_scope = 'resume' AND (
    TG_OP = 'DELETE'
    OR NEW.visibility_scope IS DISTINCT FROM 'resume'
    OR NEW.bucket_name IS DISTINCT FROM 'portfolio-resumes'
    OR NEW.mime_type IS DISTINCT FROM 'application/pdf'
    OR NEW.public_url IS DISTINCT FROM OLD.public_url
    OR NOT public._jsonb_is_https_url(NEW.public_url)
  ) THEN
    PERFORM 1 FROM public.resume_documents
    WHERE media_asset_id = OLD.id
      AND is_active = true
    FOR UPDATE;
    IF FOUND THEN
      RAISE EXCEPTION 'Cannot modify or delete media asset %: referenced by active resume_documents record', OLD.id
        USING ERRCODE = '22023';
    END IF;
  END IF;

  RETURN COALESCE(NEW, OLD);
END;
$$;

REVOKE ALL ON FUNCTION public.guard_media_asset_integrity() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_m008_media_integrity ON public.media_assets;
CREATE TRIGGER trg_m008_media_integrity
  BEFORE UPDATE OR DELETE ON public.media_assets
  FOR EACH ROW EXECUTE FUNCTION public.guard_media_asset_integrity();

-- Attach publication integrity guard to all 11 non-core content tables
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
    EXECUTE format(
      'CREATE TRIGGER trg_m008_pub_integrity BEFORE INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.guard_noncore_publication_integrity()',
      v_tbl
    );
  END LOOP;
END $$;

-- ----------------------------------------------------------------------------
-- 5. Resume Publication Integrity Guard & Serialized Activation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_resume_publication_integrity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_bucket TEXT;
  v_scope TEXT;
  v_mime TEXT;
  v_media_url TEXT;
BEGIN
  IF NEW.is_active IS TRUE THEN
    IF public._js_utf16_len(NEW.version_label) NOT BETWEEN 1 AND 60 OR char_length(btrim(NEW.version_label)) = 0 THEN
      RAISE EXCEPTION 'Active resume version_label must be 1..60 chars' USING ERRCODE = '22023';
    END IF;
    IF NOT public._jsonb_is_https_url(NEW.public_url) THEN
      RAISE EXCEPTION 'Active resume public_url must be a valid https:// URL (no draft buckets)' USING ERRCODE = '22023';
    END IF;
    SELECT bucket_name, visibility_scope, mime_type, public_url
    INTO v_bucket, v_scope, v_mime, v_media_url
    FROM public.media_assets
    WHERE id = NEW.media_asset_id
    FOR SHARE;

    IF v_bucket IS DISTINCT FROM 'portfolio-resumes'
       OR v_scope IS DISTINCT FROM 'resume'
       OR v_mime IS DISTINCT FROM 'application/pdf'
       OR v_media_url IS DISTINCT FROM NEW.public_url THEN
      RAISE EXCEPTION 'Active resume must reference a promoted PDF asset in portfolio-resumes with matching public_url'
        USING ERRCODE = '22023';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_resume_publication_integrity() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_m008_resume_integrity ON public.resume_documents;
CREATE TRIGGER trg_m008_resume_integrity
  BEFORE INSERT OR UPDATE ON public.resume_documents
  FOR EACH ROW EXECUTE FUNCTION public.guard_resume_publication_integrity();

-- Serialize active resume transitions with transaction-scoped advisory lock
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

  PERFORM public._lock_cms_mutation_scope('resume_documents', p_resume_id::text);
  PERFORM set_config('app.cms_rpc_action', 'resume_activate', true);
  v_actor := auth.uid();

  SELECT rd.version_label, COALESCE(p_promoted_media_id, rd.media_asset_id)
  INTO v_version_label, v_target_media_id
  FROM public.resume_documents rd
  WHERE rd.id = p_resume_id
  FOR UPDATE;

  IF v_version_label IS NULL THEN
    RAISE EXCEPTION 'Resume document not found: %', p_resume_id
      USING ERRCODE = 'P0002';
  END IF;

  SELECT ma.bucket_name, ma.visibility_scope, ma.mime_type, ma.public_url
  INTO v_bucket, v_scope, v_mime, v_public_url
  FROM public.media_assets ma
  WHERE ma.id = v_target_media_id
  FOR SHARE;

  IF v_bucket IS DISTINCT FROM 'portfolio-resumes'
     OR v_scope IS DISTINCT FROM 'resume'
     OR v_mime IS DISTINCT FROM 'application/pdf'
     OR NOT public._jsonb_is_https_url(v_public_url) THEN
    RAISE EXCEPTION 'Cannot activate resume: target asset (%) must reside in portfolio-resumes with PDF MIME type and https public_url', v_target_media_id
      USING ERRCODE = '22023';
  END IF;

  SELECT rd.id, ma.bucket_name, ma.object_path
  INTO v_retired_id, v_retired_bucket, v_retired_path
  FROM public.resume_documents rd
  JOIN public.media_assets ma ON ma.id = rd.media_asset_id
  WHERE rd.is_active = true
    AND rd.id <> p_resume_id
  FOR UPDATE OF rd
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

-- Serialize resume retirement with canonical graph + active resume lock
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

  PERFORM public._lock_cms_mutation_scope('resume_documents', p_resume_id::text);
  PERFORM set_config('app.cms_rpc_action', 'resume_retire', true);
  v_actor := auth.uid();

  SELECT rd.is_active, ma.bucket_name, ma.object_path
  INTO v_was_active, v_bucket, v_path
  FROM public.resume_documents rd
  JOIN public.media_assets ma ON ma.id = rd.media_asset_id
  WHERE rd.id = p_resume_id
  FOR UPDATE OF rd;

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

  PERFORM public._lock_cms_mutation_scope('media_assets', p_media_id::text);

  SELECT bucket_name, object_path
  INTO v_bucket, v_path
  FROM public.media_assets
  WHERE id = p_media_id
  FOR UPDATE;

  IF v_path IS NULL THEN
    RAISE EXCEPTION 'Media asset not found: %', p_media_id
      USING ERRCODE = 'P0002';
  END IF;

  IF public.is_media_asset_protected(p_media_id)
     OR EXISTS (SELECT 1 FROM public.resume_documents WHERE media_asset_id = p_media_id FOR SHARE) THEN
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

-- ----------------------------------------------------------------------------
-- 6. Graph-Serialized Legacy Compatibility RPCs (Preserves 004/007 Signatures)
--    Acquires canonical graph lock BEFORE row locks so concurrent cross-record
--    transitions serialize cleanly without deadlocks or READ COMMITTED races.
--    Note: Legacy RPCs do NOT check client expected_version; UI callers must
--    use the optimistic `*_guarded` RPCs in Section 7.
-- ----------------------------------------------------------------------------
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
  PERFORM public._lock_cms_mutation_scope(p_table, p_id);
  PERFORM set_config('app.cms_rpc_action', 'publish', true);

  v_actor := auth.uid();
  v_note := left(COALESCE(p_note, ''), 240);

  IF p_table = 'projects' THEN
    SELECT cover_media_id INTO v_cover_media_id
    FROM public.projects WHERE id::text = p_id FOR UPDATE;
    IF v_cover_media_id IS NOT NULL THEN
      SELECT visibility_scope INTO v_media_scope
      FROM public.media_assets WHERE id = v_cover_media_id FOR SHARE;
      IF v_media_scope IS DISTINCT FROM 'published' THEN
        RAISE EXCEPTION 'Cannot publish project: cover_media_id (%) must be promoted to portfolio-media-published first', v_cover_media_id
          USING ERRCODE = '22023';
      END IF;
    END IF;
  ELSIF p_table = 'archive_pins' THEN
    SELECT media_asset_id INTO v_pin_media_id
    FROM public.archive_pins WHERE id::text = p_id FOR UPDATE;
    IF v_pin_media_id IS NOT NULL THEN
      SELECT visibility_scope INTO v_media_scope
      FROM public.media_assets WHERE id = v_pin_media_id FOR SHARE;
      IF v_media_scope IS DISTINCT FROM 'published' THEN
        RAISE EXCEPTION 'Cannot publish archive pin: media_asset_id (%) must be promoted to portfolio-media-published first', v_pin_media_id
          USING ERRCODE = '22023';
      END IF;
    END IF;
  END IF;

  CASE p_table
    WHEN 'site_settings' THEN
      UPDATE public.site_settings
      SET published_data = draft_data, published_is_visible = is_visible, status = 'published',
          has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'social_links' THEN
      UPDATE public.social_links
      SET published_data = draft_data, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'seo_metadata' THEN
      UPDATE public.seo_metadata
      SET published_data = draft_data, published_route_key = route_key, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('route_key', route_key, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'personal_sections' THEN
      UPDATE public.personal_sections
      SET published_data = draft_data, published_section_key = section_key, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('section_key', section_key, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'impact_metrics' THEN
      UPDATE public.impact_metrics
      SET published_data = draft_data, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'experience_items' THEN
      UPDATE public.experience_items
      SET published_data = draft_data, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'capability_groups' THEN
      UPDATE public.capability_groups
      SET published_data = draft_data, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'tool_categories' THEN
      UPDATE public.tool_categories
      SET published_data = draft_data, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'credential_items' THEN
      UPDATE public.credential_items
      SET published_data = draft_data, published_kind = kind, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('kind', kind, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'project_categories' THEN
      UPDATE public.project_categories
      SET published_data = draft_data, published_slug = slug, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('slug', slug, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'projects' THEN
      UPDATE public.projects
      SET published_data = draft_data, published_slug = slug, published_category_id = category_id,
          published_is_featured = is_featured, published_is_home_selected = is_home_selected,
          published_home_sort_order = home_sort_order, published_sort_order = sort_order,
          published_is_visible = is_visible, published_cover_media_id = cover_media_id,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('slug', slug, 'category_id', category_id, 'is_featured', is_featured, 'is_home_selected', is_home_selected, 'home_sort_order', home_sort_order, 'sort_order', sort_order, 'is_visible', is_visible, 'cover_media_id', cover_media_id)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'case_studies' THEN
      UPDATE public.case_studies
      SET published_data = draft_data, published_slug = slug, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at, jsonb_build_object('slug', slug, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
    WHEN 'archive_pins' THEN
      UPDATE public.archive_pins
      SET published_data = draft_data, published_project_id = project_id, published_category_id = category_id,
          published_media_asset_id = media_asset_id, published_sort_order = sort_order, published_is_visible = is_visible,
          status = 'published', has_unpublished_changes = false, version = version + 1, published_at = now(), updated_by = v_actor
      WHERE id::text = p_id
      RETURNING published_data, version, published_at,
        jsonb_build_object('project_id', project_id, 'category_id', category_id, 'media_asset_id', media_asset_id, 'sort_order', sort_order, 'is_visible', is_visible)
      INTO v_draft, v_new_version, v_published_at, v_meta;
  END CASE;

  IF v_new_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;

  PERFORM public._assert_no_draft_media_urls(v_draft);

  INSERT INTO public.content_revisions (entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note, created_by)
  VALUES (p_table, p_id, v_new_version, v_draft, COALESCE(v_meta, '{}'::jsonb), v_note, v_actor);

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'publish', p_table, p_id, jsonb_build_object('version', v_new_version, 'note', v_note, 'published_at', v_published_at));

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object('table', p_table, 'id', p_id, 'status', 'published', 'version', v_new_version, 'published_at', v_published_at);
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
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);

  IF p_table = 'site_settings' THEN
    RAISE EXCEPTION 'Core site_settings singleton cannot be unpublished' USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope(p_table, p_id);

  IF p_table = 'personal_sections' THEN
    SELECT section_key INTO v_section_key FROM public.personal_sections WHERE id::text = p_id FOR UPDATE;
    IF v_section_key IS NOT NULL AND public._is_protected_core_section(v_section_key) THEN
      RAISE EXCEPTION 'Core personal_section (%) cannot be unpublished', v_section_key USING ERRCODE = '22023';
    END IF;
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'unpublish', true);
  v_actor := auth.uid();

  EXECUTE format(
    'UPDATE public.%I SET status = ''draft'', published_is_visible = false, updated_by = $1 WHERE id::text = $2 RETURNING version',
    p_table
  )
  INTO v_version
  USING v_actor, p_id;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 OR v_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'unpublish', p_table, p_id, jsonb_build_object('version', v_version));

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object('table', p_table, 'id', p_id, 'status', 'draft', 'version', v_version);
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
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  IF p_table NOT IN (
    'social_links', 'impact_metrics', 'experience_items', 'capability_groups',
    'tool_categories', 'credential_items', 'project_categories', 'projects',
    'case_studies', 'archive_pins'
  ) THEN
    RAISE EXCEPTION 'Table % does not support archival', p_table USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope(p_table, p_id);
  PERFORM set_config('app.cms_rpc_action', 'archive', true);
  v_actor := auth.uid();
  v_note := left(COALESCE(p_note, ''), 240);

  IF p_table = 'projects' THEN
    UPDATE public.projects
    SET status = 'archived', is_visible = false, published_is_visible = false,
        is_featured = false, published_is_featured = false, is_home_selected = false,
        published_is_home_selected = false, updated_by = v_actor
    WHERE id::text = p_id
    RETURNING version INTO v_version;
  ELSE
    EXECUTE format(
      'UPDATE public.%I SET status = ''archived'', is_visible = false, published_is_visible = false, updated_by = $1 WHERE id::text = $2 RETURNING version',
      p_table
    )
    INTO v_version
    USING v_actor, p_id;
  END IF;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 OR v_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'archive', p_table, p_id, jsonb_build_object('version', v_version, 'note', v_note));

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object('table', p_table, 'id', p_id, 'status', 'archived', 'version', v_version);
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
  v_section_key TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  IF p_table = 'site_settings' THEN
    RAISE EXCEPTION 'site_settings singleton cannot be deleted' USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope(p_table, p_id);

  IF p_table = 'personal_sections' THEN
    SELECT section_key INTO v_section_key FROM public.personal_sections WHERE id::text = p_id FOR UPDATE;
    IF v_section_key IS NOT NULL AND public._is_protected_core_section(v_section_key) THEN
      RAISE EXCEPTION 'Core personal_section (%) cannot be deleted', v_section_key USING ERRCODE = '22023';
    END IF;
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'delete', true);
  v_actor := auth.uid();

  EXECUTE format('SELECT status, version, draft_data FROM public.%I WHERE id::text = $1 FOR UPDATE', p_table)
  INTO v_status, v_version, v_draft USING p_id;

  IF v_status IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;

  IF v_status = 'published' THEN
    RAISE EXCEPTION 'Cannot delete published content (%:%); unpublish or archive it first', p_table, p_id USING ERRCODE = '22023';
  END IF;

  IF p_table = 'project_categories' THEN
    PERFORM 1 FROM public.projects WHERE category_id::text = p_id OR published_category_id::text = p_id FOR SHARE;
    IF FOUND THEN
      RAISE EXCEPTION 'Cannot delete category %: referenced by project record(s)', p_id USING ERRCODE = '23503';
    END IF;
    PERFORM 1 FROM public.archive_pins WHERE category_id::text = p_id OR published_category_id::text = p_id FOR SHARE;
    IF FOUND THEN
      RAISE EXCEPTION 'Cannot delete category %: referenced by archive pin record(s)', p_id USING ERRCODE = '23503';
    END IF;
  ELSIF p_table = 'projects' THEN
    PERFORM 1 FROM public.case_studies WHERE project_id::text = p_id FOR SHARE;
    IF FOUND THEN
      RAISE EXCEPTION 'Cannot delete project %: referenced by case study record(s)', p_id USING ERRCODE = '23503';
    END IF;
    PERFORM 1 FROM public.archive_pins WHERE project_id::text = p_id OR published_project_id::text = p_id FOR SHARE;
    IF FOUND THEN
      RAISE EXCEPTION 'Cannot delete project %: referenced by archive pin record(s)', p_id USING ERRCODE = '23503';
    END IF;
  END IF;

  INSERT INTO public.content_revisions (entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note, created_by)
  VALUES (p_table, p_id, GREATEST(v_version, 1), v_draft, jsonb_build_object('pre_delete_status', v_status), 'Pre-delete snapshot', v_actor);

  EXECUTE format('DELETE FROM public.%I WHERE id::text = $1', p_table) USING p_id;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 THEN
    RAISE EXCEPTION 'Expected 1 deleted row in % for id %, got %', p_table, p_id, v_row_count USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'delete', p_table, p_id, jsonb_build_object('previous_status', v_status, 'version', v_version));

  PERFORM set_config('app.cms_rpc_action', '', true);

  RETURN jsonb_build_object('table', p_table, 'id', p_id, 'deleted', true);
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
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM public._lock_cms_mutation_scope(p_table, p_id);
  PERFORM set_config('app.cms_rpc_action', 'discard_draft', true);
  v_actor := auth.uid();

  EXECUTE format('SELECT (published_data IS NOT NULL), version FROM public.%I WHERE id::text = $1 FOR UPDATE', p_table)
  INTO v_has_published, v_version USING p_id;

  IF v_version IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;
  IF NOT COALESCE(v_has_published, false) THEN
    RAISE EXCEPTION 'Cannot discard draft when no published snapshot exists for %:%', p_table, p_id USING ERRCODE = '22023';
  END IF;

  CASE p_table
    WHEN 'site_settings' THEN UPDATE public.site_settings SET draft_data = published_data, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'social_links' THEN UPDATE public.social_links SET draft_data = published_data, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'seo_metadata' THEN UPDATE public.seo_metadata SET draft_data = published_data, route_key = COALESCE(published_route_key, route_key), is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'personal_sections' THEN UPDATE public.personal_sections SET draft_data = published_data, section_key = COALESCE(published_section_key, section_key), sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'impact_metrics' THEN UPDATE public.impact_metrics SET draft_data = published_data, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'experience_items' THEN UPDATE public.experience_items SET draft_data = published_data, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'capability_groups' THEN UPDATE public.capability_groups SET draft_data = published_data, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'tool_categories' THEN UPDATE public.tool_categories SET draft_data = published_data, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'credential_items' THEN UPDATE public.credential_items SET draft_data = published_data, kind = COALESCE(published_kind, kind), sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'project_categories' THEN UPDATE public.project_categories SET draft_data = published_data, slug = COALESCE(published_slug, slug), sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'projects' THEN UPDATE public.projects SET draft_data = published_data, slug = COALESCE(published_slug, slug), category_id = published_category_id, is_featured = published_is_featured, is_home_selected = published_is_home_selected, home_sort_order = published_home_sort_order, sort_order = published_sort_order, is_visible = published_is_visible, cover_media_id = published_cover_media_id, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'case_studies' THEN UPDATE public.case_studies SET draft_data = published_data, slug = COALESCE(published_slug, slug), is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
    WHEN 'archive_pins' THEN UPDATE public.archive_pins SET draft_data = published_data, project_id = published_project_id, category_id = published_category_id, media_asset_id = published_media_asset_id, sort_order = published_sort_order, is_visible = published_is_visible, has_unpublished_changes = false, updated_by = v_actor WHERE id::text = p_id;
  END CASE;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 THEN
    RAISE EXCEPTION 'Expected 1 reverted row in % for id %, got %', p_table, p_id, v_row_count USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'discard_draft', p_table, p_id, jsonb_build_object('reverted_to_version', v_version));

  PERFORM set_config('app.cms_rpc_action', '', true);
  RETURN jsonb_build_object('table', p_table, 'id', p_id, 'has_unpublished_changes', false, 'version', v_version);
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
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  v_actor := auth.uid();
  SELECT * INTO v_rev FROM public.content_revisions WHERE id = p_revision_id;
  IF v_rev.id IS NULL THEN
    RAISE EXCEPTION 'Revision not found: %', p_revision_id USING ERRCODE = 'P0002';
  END IF;

  PERFORM public._assert_valid_content_table(v_rev.entity_type);
  PERFORM public._lock_cms_mutation_scope(v_rev.entity_type, v_rev.entity_id);

  IF v_rev.entity_type IN ('site_settings', 'personal_sections')
     AND (v_rev.snapshot_json IS NULL OR jsonb_typeof(v_rev.snapshot_json) IS DISTINCT FROM 'object') THEN
    RAISE EXCEPTION 'Cannot restore invalid revision snapshot for core entity %', v_rev.entity_type USING ERRCODE = '22023';
  END IF;

  PERFORM set_config('app.cms_rpc_action', 'restore_revision', true);
  v_meta := COALESCE(v_rev.metadata_snapshot, '{}'::jsonb);

  CASE v_rev.entity_type
    WHEN 'site_settings' THEN
      UPDATE public.site_settings SET draft_data = v_rev.snapshot_json, is_visible = true, has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'social_links' THEN
      UPDATE public.social_links SET draft_data = v_rev.snapshot_json, sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'seo_metadata' THEN
      UPDATE public.seo_metadata SET draft_data = v_rev.snapshot_json, route_key = COALESCE(NULLIF(v_meta->>'route_key', ''), route_key), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'personal_sections' THEN
      SELECT section_key INTO v_current_section_key FROM public.personal_sections WHERE id::text = v_rev.entity_id FOR UPDATE;
      v_rev_section_key := NULLIF(v_meta->>'section_key', '');
      IF v_current_section_key IS NOT NULL AND public._is_protected_core_section(v_current_section_key) THEN
        IF v_rev_section_key IS NOT NULL AND v_rev_section_key IS DISTINCT FROM v_current_section_key THEN
          RAISE EXCEPTION 'Cannot restore revision: metadata section_key (%) mismatches core section (%)', v_rev_section_key, v_current_section_key USING ERRCODE = '22023';
        END IF;
        UPDATE public.personal_sections SET draft_data = v_rev.snapshot_json, sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = true, has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
      ELSE
        UPDATE public.personal_sections SET draft_data = v_rev.snapshot_json, section_key = COALESCE(v_rev_section_key, section_key), sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
      END IF;
    WHEN 'impact_metrics' THEN
      UPDATE public.impact_metrics SET draft_data = v_rev.snapshot_json, sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'experience_items' THEN
      UPDATE public.experience_items SET draft_data = v_rev.snapshot_json, sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'capability_groups' THEN
      UPDATE public.capability_groups SET draft_data = v_rev.snapshot_json, sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'tool_categories' THEN
      UPDATE public.tool_categories SET draft_data = v_rev.snapshot_json, sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'credential_items' THEN
      UPDATE public.credential_items SET draft_data = v_rev.snapshot_json, kind = COALESCE(NULLIF(v_meta->>'kind', ''), kind), sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'project_categories' THEN
      UPDATE public.project_categories SET draft_data = v_rev.snapshot_json, slug = COALESCE(NULLIF(v_meta->>'slug', ''), slug), sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'projects' THEN
      v_cat_id := NULLIF(v_meta->>'category_id', '')::uuid;
      IF v_cat_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.project_categories WHERE id = v_cat_id) THEN v_cat_id := NULL; END IF;
      v_cover_id := NULLIF(v_meta->>'cover_media_id', '')::uuid;
      IF v_cover_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.media_assets WHERE id = v_cover_id) THEN v_cover_id := NULL; END IF;
      UPDATE public.projects SET draft_data = v_rev.snapshot_json, slug = COALESCE(NULLIF(v_meta->>'slug', ''), slug), category_id = CASE WHEN v_meta ? 'category_id' THEN v_cat_id ELSE category_id END, is_featured = COALESCE((v_meta->>'is_featured')::boolean, is_featured), is_home_selected = COALESCE((v_meta->>'is_home_selected')::boolean, is_home_selected), home_sort_order = COALESCE((v_meta->>'home_sort_order')::integer, home_sort_order), sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), cover_media_id = CASE WHEN v_meta ? 'cover_media_id' THEN v_cover_id ELSE cover_media_id END, has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'case_studies' THEN
      UPDATE public.case_studies SET draft_data = v_rev.snapshot_json, slug = COALESCE(NULLIF(v_meta->>'slug', ''), slug), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
    WHEN 'archive_pins' THEN
      v_proj_id := NULLIF(v_meta->>'project_id', '')::uuid;
      IF v_proj_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.projects WHERE id = v_proj_id) THEN v_proj_id := NULL; END IF;
      v_cat_id := NULLIF(v_meta->>'category_id', '')::uuid;
      IF v_cat_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.project_categories WHERE id = v_cat_id) THEN v_cat_id := NULL; END IF;
      v_pin_media_id := NULLIF(v_meta->>'media_asset_id', '')::uuid;
      IF v_pin_media_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.media_assets WHERE id = v_pin_media_id) THEN v_pin_media_id := NULL; END IF;
      UPDATE public.archive_pins SET draft_data = v_rev.snapshot_json, project_id = CASE WHEN v_meta ? 'project_id' THEN v_proj_id ELSE project_id END, category_id = CASE WHEN v_meta ? 'category_id' THEN v_cat_id ELSE category_id END, media_asset_id = CASE WHEN v_meta ? 'media_asset_id' THEN v_pin_media_id ELSE media_asset_id END, sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order), is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible), has_unpublished_changes = true, updated_by = v_actor WHERE id::text = v_rev.entity_id;
  END CASE;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 THEN
    RAISE EXCEPTION 'Target record %:% not uniquely matched during restore (updated rows=%)', v_rev.entity_type, v_rev.entity_id, v_row_count USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'restore_revision', v_rev.entity_type, v_rev.entity_id, jsonb_build_object('revision_id', p_revision_id, 'restored_version', v_rev.version_number, 'restored_metadata', (v_meta <> '{}'::jsonb)));

  PERFORM set_config('app.cms_rpc_action', '', true);
  RETURN jsonb_build_object('table', v_rev.entity_type, 'id', v_rev.entity_id, 'restored_version', v_rev.version_number, 'loaded_into', 'draft');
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
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  IF p_table NOT IN (
    'social_links', 'personal_sections', 'impact_metrics', 'experience_items',
    'capability_groups', 'tool_categories', 'credential_items',
    'project_categories', 'projects', 'archive_pins'
  ) THEN
    RAISE EXCEPTION 'Table % does not support batch reordering', p_table USING ERRCODE = '22023';
  END IF;

  IF p_column NOT IN ('sort_order', 'home_sort_order') THEN
    RAISE EXCEPTION 'Invalid sort column: %', p_column USING ERRCODE = '22023';
  END IF;

  IF p_column = 'home_sort_order' AND p_table <> 'projects' THEN
    RAISE EXCEPTION 'home_sort_order is only valid on projects' USING ERRCODE = '22023';
  END IF;

  v_expected := COALESCE(array_length(p_ids, 1), 0);
  IF v_expected = 0 THEN
    RAISE EXCEPTION 'p_ids array must not be empty' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (SELECT 1 FROM unnest(p_ids) AS x WHERE x IS NULL) THEN
    RAISE EXCEPTION 'p_ids array must not contain NULL values' USING ERRCODE = '22023';
  END IF;

  SELECT count(DISTINCT x) INTO v_distinct FROM unnest(p_ids) AS x;
  IF v_distinct <> v_expected THEN
    RAISE EXCEPTION 'Duplicate IDs detected in p_ids (% unique out of %)', v_distinct, v_expected USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope(p_table, 'batch_reorder');
  PERFORM set_config('app.cms_rpc_action', 'reorder', true);
  v_actor := auth.uid();

  EXECUTE format(
    'UPDATE public.%I AS t SET %I = ord.pos, updated_by = $1 FROM unnest($2) WITH ORDINALITY AS ord(item_id, pos) WHERE t.id = ord.item_id',
    p_table, p_column
  )
  USING v_actor, p_ids;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> v_expected THEN
    RAISE EXCEPTION 'Ordering failed: expected % valid IDs in %, matched %', v_expected, p_table, v_updated USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (v_actor, 'reorder', p_table, NULL, jsonb_build_object('column', p_column, 'mode', 'draft_only', 'count', v_updated, 'ordered_ids', to_jsonb(p_ids)));

  PERFORM set_config('app.cms_rpc_action', '', true);
  RETURN jsonb_build_object('table', p_table, 'column', p_column, 'mode', 'draft_only', 'updated_count', v_updated);
END;
$$;

-- ----------------------------------------------------------------------------
-- 7. Optimistic Concurrency-Guarded Admin CMS RPCs (Prevent Stale Overwrites)
--    Covers save, publish, discard, unpublish, archive, delete, restore, reorder.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.save_draft_guarded(
  p_table TEXT,
  p_id TEXT,
  p_draft_data JSONB,
  p_expected_version INTEGER,
  p_expected_updated_at TIMESTAMPTZ,
  p_sort_order INTEGER DEFAULT NULL,
  p_is_visible BOOLEAN DEFAULT NULL,
  p_extra JSONB DEFAULT '{}'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_actor UUID;
  v_cur_ver INTEGER;
  v_cur_upd TIMESTAMPTZ;
  v_new_upd TIMESTAMPTZ;
  v_dirty BOOLEAN;
  v_route_key TEXT;
  v_kind TEXT;
  v_slug TEXT;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);

  IF p_draft_data IS NULL OR jsonb_typeof(p_draft_data) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Draft payload for % must be a JSON object', p_table
      USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope(p_table, p_id);
  v_actor := auth.uid();

  EXECUTE format(
    'SELECT version, updated_at FROM public.%I WHERE id::text = $1 FOR UPDATE',
    p_table
  )
  INTO v_cur_ver, v_cur_upd
  USING p_id;

  IF v_cur_ver IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
  END IF;

  IF v_cur_ver IS DISTINCT FROM p_expected_version OR v_cur_upd IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'Concurrent modification detected on %:% (expected v% @ %, current v% @ %)',
      p_table, p_id, p_expected_version, p_expected_updated_at, v_cur_ver, v_cur_upd
      USING ERRCODE = '40001';
  END IF;

  CASE p_table
    WHEN 'site_settings' THEN
      UPDATE public.site_settings
      SET draft_data = p_draft_data,
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    WHEN 'personal_sections' THEN
      UPDATE public.personal_sections
      SET draft_data = p_draft_data,
          sort_order = COALESCE(p_sort_order, sort_order),
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    WHEN 'seo_metadata' THEN
      v_route_key := NULLIF(COALESCE(p_extra->>'route_key', ''), '');
      UPDATE public.seo_metadata
      SET draft_data = p_draft_data,
          route_key = COALESCE(v_route_key, route_key),
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    WHEN 'credential_items' THEN
      v_kind := NULLIF(COALESCE(p_extra->>'kind', ''), '');
      UPDATE public.credential_items
      SET draft_data = p_draft_data,
          kind = COALESCE(v_kind, kind),
          sort_order = COALESCE(p_sort_order, sort_order),
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    WHEN 'social_links', 'impact_metrics', 'experience_items', 'capability_groups', 'tool_categories' THEN
      EXECUTE format(
        'UPDATE public.%I SET draft_data = $1, sort_order = COALESCE($2, sort_order), is_visible = COALESCE($3, is_visible), updated_by = $4 WHERE id::text = $5 RETURNING updated_at, has_unpublished_changes',
        p_table
      )
      INTO v_new_upd, v_dirty
      USING p_draft_data, p_sort_order, p_is_visible, v_actor, p_id;

    WHEN 'project_categories' THEN
      v_slug := NULLIF(COALESCE(p_extra->>'slug', ''), '');
      UPDATE public.project_categories
      SET draft_data = p_draft_data,
          slug = COALESCE(v_slug, slug),
          sort_order = COALESCE(p_sort_order, sort_order),
          is_visible = COALESCE(p_is_visible, is_visible),
          updated_by = v_actor
      WHERE id::text = p_id
      RETURNING updated_at, has_unpublished_changes INTO v_new_upd, v_dirty;

    ELSE
      RAISE EXCEPTION 'Table % must use its dedicated module save flow', p_table
        USING ERRCODE = '22023';
  END CASE;

  RETURN jsonb_build_object(
    'table', p_table,
    'id', p_id,
    'version', v_cur_ver,
    'updated_at', v_new_upd,
    'has_unpublished_changes', v_dirty
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.publish_content_guarded(
  p_table TEXT,
  p_id TEXT,
  p_expected_version INTEGER,
  p_expected_updated_at TIMESTAMPTZ,
  p_note TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_cur_ver INTEGER;
  v_cur_upd TIMESTAMPTZ;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM public._lock_cms_mutation_scope(p_table, p_id);

  EXECUTE format(
    'SELECT version, updated_at FROM public.%I WHERE id::text = $1 FOR UPDATE',
    p_table
  )
  INTO v_cur_ver, v_cur_upd
  USING p_id;

  IF v_cur_ver IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
  END IF;

  IF v_cur_ver IS DISTINCT FROM p_expected_version OR v_cur_upd IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'Concurrent modification detected before publish on %:% (expected v% @ %, current v% @ %)',
      p_table, p_id, p_expected_version, p_expected_updated_at, v_cur_ver, v_cur_upd
      USING ERRCODE = '40001';
  END IF;

  RETURN public.publish_content(p_table, p_id, p_note);
END;
$$;

CREATE OR REPLACE FUNCTION public.discard_draft_guarded(
  p_table TEXT,
  p_id TEXT,
  p_expected_version INTEGER,
  p_expected_updated_at TIMESTAMPTZ
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_cur_ver INTEGER;
  v_cur_upd TIMESTAMPTZ;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM public._lock_cms_mutation_scope(p_table, p_id);

  EXECUTE format(
    'SELECT version, updated_at FROM public.%I WHERE id::text = $1 FOR UPDATE',
    p_table
  )
  INTO v_cur_ver, v_cur_upd
  USING p_id;

  IF v_cur_ver IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id
      USING ERRCODE = 'P0002';
  END IF;

  IF v_cur_ver IS DISTINCT FROM p_expected_version OR v_cur_upd IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'Concurrent modification detected before discard on %:% (expected v% @ %, current v% @ %)',
      p_table, p_id, p_expected_version, p_expected_updated_at, v_cur_ver, v_cur_upd
      USING ERRCODE = '40001';
  END IF;

  RETURN public.discard_draft(p_table, p_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.unpublish_content_guarded(
  p_table TEXT,
  p_id TEXT,
  p_expected_version INTEGER,
  p_expected_updated_at TIMESTAMPTZ
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_cur_ver INTEGER;
  v_cur_upd TIMESTAMPTZ;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM public._lock_cms_mutation_scope(p_table, p_id);

  EXECUTE format('SELECT version, updated_at FROM public.%I WHERE id::text = $1 FOR UPDATE', p_table)
  INTO v_cur_ver, v_cur_upd USING p_id;

  IF v_cur_ver IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;

  IF v_cur_ver IS DISTINCT FROM p_expected_version OR v_cur_upd IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'Concurrent modification detected before unpublish on %:% (expected v% @ %, current v% @ %)',
      p_table, p_id, p_expected_version, p_expected_updated_at, v_cur_ver, v_cur_upd
      USING ERRCODE = '40001';
  END IF;

  RETURN public.unpublish_content(p_table, p_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.archive_content_guarded(
  p_table TEXT,
  p_id TEXT,
  p_expected_version INTEGER,
  p_expected_updated_at TIMESTAMPTZ,
  p_note TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_cur_ver INTEGER;
  v_cur_upd TIMESTAMPTZ;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM public._lock_cms_mutation_scope(p_table, p_id);

  EXECUTE format('SELECT version, updated_at FROM public.%I WHERE id::text = $1 FOR UPDATE', p_table)
  INTO v_cur_ver, v_cur_upd USING p_id;

  IF v_cur_ver IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;

  IF v_cur_ver IS DISTINCT FROM p_expected_version OR v_cur_upd IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'Concurrent modification detected before archive on %:% (expected v% @ %, current v% @ %)',
      p_table, p_id, p_expected_version, p_expected_updated_at, v_cur_ver, v_cur_upd
      USING ERRCODE = '40001';
  END IF;

  RETURN public.archive_content(p_table, p_id, p_note);
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_content_guarded(
  p_table TEXT,
  p_id TEXT,
  p_expected_version INTEGER,
  p_expected_updated_at TIMESTAMPTZ
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_cur_ver INTEGER;
  v_cur_upd TIMESTAMPTZ;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
  PERFORM public._lock_cms_mutation_scope(p_table, p_id);

  EXECUTE format('SELECT version, updated_at FROM public.%I WHERE id::text = $1 FOR UPDATE', p_table)
  INTO v_cur_ver, v_cur_upd USING p_id;

  IF v_cur_ver IS NULL THEN
    RAISE EXCEPTION 'Record not found in % for id %', p_table, p_id USING ERRCODE = 'P0002';
  END IF;

  IF v_cur_ver IS DISTINCT FROM p_expected_version OR v_cur_upd IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'Concurrent modification detected before delete on %:% (expected v% @ %, current v% @ %)',
      p_table, p_id, p_expected_version, p_expected_updated_at, v_cur_ver, v_cur_upd
      USING ERRCODE = '40001';
  END IF;

  RETURN public.delete_content(p_table, p_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.restore_revision_guarded(
  p_revision_id UUID,
  p_expected_version INTEGER,
  p_expected_updated_at TIMESTAMPTZ
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_entity_type TEXT;
  v_entity_id TEXT;
  v_cur_ver INTEGER;
  v_cur_upd TIMESTAMPTZ;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  SELECT entity_type, entity_id INTO v_entity_type, v_entity_id
  FROM public.content_revisions WHERE id = p_revision_id;
  IF v_entity_type IS NULL THEN
    RAISE EXCEPTION 'Revision not found: %', p_revision_id USING ERRCODE = 'P0002';
  END IF;

  PERFORM public._assert_valid_content_table(v_entity_type);
  PERFORM public._lock_cms_mutation_scope(v_entity_type, v_entity_id);

  EXECUTE format('SELECT version, updated_at FROM public.%I WHERE id::text = $1 FOR UPDATE', v_entity_type)
  INTO v_cur_ver, v_cur_upd USING v_entity_id;

  IF v_cur_ver IS NULL THEN
    RAISE EXCEPTION 'Target record not found in % for id %', v_entity_type, v_entity_id USING ERRCODE = 'P0002';
  END IF;

  IF v_cur_ver IS DISTINCT FROM p_expected_version OR v_cur_upd IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'Concurrent modification detected before revision restore on %:% (expected v% @ %, current v% @ %)',
      v_entity_type, v_entity_id, p_expected_version, p_expected_updated_at, v_cur_ver, v_cur_upd
      USING ERRCODE = '40001';
  END IF;

  RETURN public.restore_revision(p_revision_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.reorder_items_guarded(
  p_table TEXT,
  p_ids UUID[],
  p_expected_versions JSONB DEFAULT '{}'::jsonb,
  p_column TEXT DEFAULT 'sort_order'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_expected INTEGER;
  v_locked_count INTEGER := 0;
  v_rec RECORD;
  v_exp_item JSONB;
  v_exp_ver INTEGER;
  v_exp_upd TIMESTAMPTZ;
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required' USING ERRCODE = '42501';
  END IF;

  IF p_table NOT IN (
    'social_links', 'personal_sections', 'impact_metrics', 'experience_items',
    'capability_groups', 'tool_categories', 'credential_items',
    'project_categories', 'projects', 'archive_pins'
  ) THEN
    RAISE EXCEPTION 'Table % does not support batch reordering', p_table USING ERRCODE = '22023';
  END IF;

  v_expected := COALESCE(array_length(p_ids, 1), 0);
  IF v_expected = 0 THEN
    RAISE EXCEPTION 'p_ids array must not be empty' USING ERRCODE = '22023';
  END IF;

  PERFORM public._lock_cms_mutation_scope(p_table, 'batch_reorder');

  FOR v_rec IN EXECUTE format(
    'SELECT id::text AS row_id, version, updated_at FROM public.%I WHERE id = ANY($1) ORDER BY id ASC FOR UPDATE',
    p_table
  ) USING p_ids LOOP
    v_locked_count := v_locked_count + 1;
    v_exp_item := p_expected_versions -> v_rec.row_id;
    IF v_exp_item IS NULL OR jsonb_typeof(v_exp_item) IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'Concurrent modification or missing concurrency token for %:% during reorder', p_table, v_rec.row_id
        USING ERRCODE = '40001';
    END IF;
    v_exp_ver := (v_exp_item->>'version')::integer;
    v_exp_upd := (v_exp_item->>'updated_at')::timestamptz;
    IF v_rec.version IS DISTINCT FROM v_exp_ver OR v_rec.updated_at IS DISTINCT FROM v_exp_upd THEN
      RAISE EXCEPTION 'Concurrent modification detected during batch reorder on %:% (expected v% @ %, current v% @ %)',
        p_table, v_rec.row_id, v_exp_ver, v_exp_upd, v_rec.version, v_rec.updated_at
        USING ERRCODE = '40001';
    END IF;
  END LOOP;

  IF v_locked_count <> v_expected THEN
    RAISE EXCEPTION 'Concurrent deletion or missing ID detected during reorder on % (expected %, found %)',
      p_table, v_expected, v_locked_count USING ERRCODE = '40001';
  END IF;

  RETURN public.reorder_items(p_table, p_ids, p_column);
END;
$$;

-- Tighten grants cleanly (zero PUBLIC/anon access; authenticated AAL2 only)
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

REVOKE ALL ON FUNCTION public.save_draft_guarded(TEXT, TEXT, JSONB, INTEGER, TIMESTAMPTZ, INTEGER, BOOLEAN, JSONB) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.publish_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.discard_draft_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.unpublish_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.archive_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.restore_revision_guarded(UUID, INTEGER, TIMESTAMPTZ) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reorder_items_guarded(TEXT, UUID[], JSONB, TEXT) FROM PUBLIC, anon;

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

GRANT EXECUTE ON FUNCTION public.save_draft_guarded(TEXT, TEXT, JSONB, INTEGER, TIMESTAMPTZ, INTEGER, BOOLEAN, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.publish_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.discard_draft_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unpublish_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ) TO authenticated;
GRANT EXECUTE ON FUNCTION public.archive_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_content_guarded(TEXT, TEXT, INTEGER, TIMESTAMPTZ) TO authenticated;
GRANT EXECUTE ON FUNCTION public.restore_revision_guarded(UUID, INTEGER, TIMESTAMPTZ) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reorder_items_guarded(TEXT, UUID[], JSONB, TEXT) TO authenticated;

-- ----------------------------------------------------------------------------
-- 8. Pre-Commit Validation of ALL Existing Published Payloads & Relationships
--    Strictly read-only checks (0 content modifications, 0 generated revisions).
-- ----------------------------------------------------------------------------
DO $$
DECLARE
  v_row RECORD;
  v_featured_count INTEGER := 0;
  v_active_resume_count INTEGER := 0;
  v_cat_status TEXT;
  v_cat_vis BOOLEAN;
  v_media_scope TEXT;
  v_media_url TEXT;
  v_proj_status TEXT;
  v_proj_vis BOOLEAN;
  v_proj_slug TEXT;
BEGIN
  FOR v_row IN SELECT id, published_data FROM public.site_settings WHERE status = 'published' AND published_is_visible = true LOOP
    PERFORM public._assert_core_published_payload_valid('site_settings', 'singleton', v_row.published_data);
  END LOOP;

  FOR v_row IN SELECT id, published_section_key, published_data FROM public.personal_sections WHERE status = 'published' AND published_is_visible = true LOOP
    IF v_row.published_section_key IS NULL THEN
      RAISE EXCEPTION 'Existing published personal_sections % has NULL published_section_key', v_row.id USING ERRCODE = '22023';
    END IF;
    PERFORM public._assert_core_published_payload_valid('personal_sections', v_row.published_section_key, v_row.published_data);
  END LOOP;

  FOR v_row IN SELECT id, published_data FROM public.social_links WHERE status = 'published' AND published_is_visible = true LOOP
    PERFORM public._assert_noncore_published_payload_valid('social_links', NULL, v_row.published_data);
  END LOOP;
  FOR v_row IN SELECT id, published_route_key, published_data FROM public.seo_metadata WHERE status = 'published' AND published_is_visible = true LOOP
    PERFORM public._assert_noncore_published_payload_valid('seo_metadata', v_row.published_route_key, v_row.published_data);
  END LOOP;
  FOR v_row IN SELECT id, published_data FROM public.impact_metrics WHERE status = 'published' AND published_is_visible = true LOOP
    PERFORM public._assert_noncore_published_payload_valid('impact_metrics', NULL, v_row.published_data);
  END LOOP;
  FOR v_row IN SELECT id, published_data FROM public.experience_items WHERE status = 'published' AND published_is_visible = true LOOP
    PERFORM public._assert_noncore_published_payload_valid('experience_items', NULL, v_row.published_data);
  END LOOP;
  FOR v_row IN SELECT id, published_data FROM public.capability_groups WHERE status = 'published' AND published_is_visible = true LOOP
    PERFORM public._assert_noncore_published_payload_valid('capability_groups', NULL, v_row.published_data);
  END LOOP;
  FOR v_row IN SELECT id, published_data FROM public.tool_categories WHERE status = 'published' AND published_is_visible = true LOOP
    PERFORM public._assert_noncore_published_payload_valid('tool_categories', NULL, v_row.published_data);
  END LOOP;
  FOR v_row IN SELECT id, published_kind, published_data FROM public.credential_items WHERE status = 'published' AND published_is_visible = true LOOP
    PERFORM public._assert_noncore_published_payload_valid('credential_items', v_row.published_kind, v_row.published_data);
  END LOOP;
  FOR v_row IN SELECT id, published_slug, published_data FROM public.project_categories WHERE status = 'published' AND published_is_visible = true LOOP
    PERFORM public._assert_noncore_published_payload_valid('project_categories', v_row.published_slug, v_row.published_data);
  END LOOP;

  FOR v_row IN
    SELECT id, published_slug, published_category_id, published_cover_media_id, published_is_featured, published_data
    FROM public.projects WHERE status = 'published' AND published_is_visible = true
  LOOP
    PERFORM public._assert_noncore_published_payload_valid('projects', v_row.published_slug, v_row.published_data);
    IF v_row.published_is_featured THEN
      v_featured_count := v_featured_count + 1;
    END IF;
    IF v_row.published_category_id IS NOT NULL THEN
      SELECT status, published_is_visible INTO v_cat_status, v_cat_vis
      FROM public.project_categories WHERE id = v_row.published_category_id;
      IF v_cat_status IS DISTINCT FROM 'published' OR v_cat_vis IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Existing published project "%" references non-published category %', v_row.published_slug, v_row.published_category_id USING ERRCODE = '22023';
      END IF;
    END IF;
    IF v_row.published_cover_media_id IS NOT NULL THEN
      SELECT visibility_scope, public_url INTO v_media_scope, v_media_url
      FROM public.media_assets WHERE id = v_row.published_cover_media_id;
      IF v_media_scope IS DISTINCT FROM 'published' OR NOT public._jsonb_is_https_url(v_media_url) THEN
        RAISE EXCEPTION 'Existing published project "%" references non-published media %', v_row.published_slug, v_row.published_cover_media_id USING ERRCODE = '22023';
      END IF;
    END IF;
  END LOOP;

  IF v_featured_count > 1 THEN
    RAISE EXCEPTION 'Multiple published featured projects detected (%)', v_featured_count USING ERRCODE = '22023';
  END IF;

  FOR v_row IN
    SELECT id, project_id, published_slug, published_data
    FROM public.case_studies WHERE status = 'published' AND published_is_visible = true
  LOOP
    PERFORM public._assert_noncore_published_payload_valid('case_studies', v_row.published_slug, v_row.published_data);
    SELECT status, published_is_visible, published_slug INTO v_proj_status, v_proj_vis, v_proj_slug
    FROM public.projects WHERE id = v_row.project_id;
    IF v_proj_status IS DISTINCT FROM 'published' OR v_proj_vis IS DISTINCT FROM true OR v_proj_slug IS DISTINCT FROM v_row.published_slug THEN
      RAISE EXCEPTION 'Existing published case study "%" fails parent project linkage check', v_row.published_slug USING ERRCODE = '22023';
    END IF;
  END LOOP;

  FOR v_row IN
    SELECT id, published_project_id, published_category_id, published_media_asset_id, published_data
    FROM public.archive_pins WHERE status = 'published' AND published_is_visible = true
  LOOP
    PERFORM public._assert_noncore_published_payload_valid('archive_pins', v_row.id::text, v_row.published_data);
    IF v_row.published_category_id IS NOT NULL THEN
      SELECT status, published_is_visible INTO v_cat_status, v_cat_vis
      FROM public.project_categories WHERE id = v_row.published_category_id;
      IF v_cat_status IS DISTINCT FROM 'published' OR v_cat_vis IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Existing published archive pin % references non-published category %', v_row.id, v_row.published_category_id USING ERRCODE = '22023';
      END IF;
    END IF;
    IF v_row.published_media_asset_id IS NOT NULL THEN
      SELECT visibility_scope, public_url INTO v_media_scope, v_media_url
      FROM public.media_assets WHERE id = v_row.published_media_asset_id;
      IF v_media_scope IS DISTINCT FROM 'published' OR NOT public._jsonb_is_https_url(v_media_url) THEN
        RAISE EXCEPTION 'Existing published archive pin % references non-published media %', v_row.id, v_row.published_media_asset_id USING ERRCODE = '22023';
      END IF;
    END IF;
    IF v_row.published_project_id IS NOT NULL THEN
      SELECT status, published_is_visible, published_slug INTO v_proj_status, v_proj_vis, v_proj_slug
      FROM public.projects WHERE id = v_row.published_project_id;
      IF v_proj_status IS DISTINCT FROM 'published' OR v_proj_vis IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Existing published archive pin % references non-published project %', v_row.id, v_row.published_project_id USING ERRCODE = '22023';
      END IF;
    END IF;
    IF COALESCE((v_row.published_data->>'hasCaseStudy')::boolean, false) = true THEN
      IF v_row.published_project_id IS NULL
         OR (v_row.published_data->>'slug') IS DISTINCT FROM v_proj_slug
         OR NOT EXISTS (
           SELECT 1 FROM public.case_studies cs
           WHERE cs.project_id = v_row.published_project_id
             AND cs.status = 'published'
             AND cs.published_is_visible = true
             AND cs.published_slug = (v_row.published_data->>'slug')
         ) THEN
        RAISE EXCEPTION 'Existing published archive pin % marks hasCaseStudy=true without published case study match', v_row.id USING ERRCODE = '22023';
      END IF;
    END IF;
  END LOOP;

  FOR v_row IN
    SELECT rd.id, rd.version_label, rd.public_url, ma.bucket_name, ma.visibility_scope, ma.mime_type, ma.public_url AS asset_url
    FROM public.resume_documents rd
    LEFT JOIN public.media_assets ma ON ma.id = rd.media_asset_id
    WHERE rd.is_active = true
  LOOP
    v_active_resume_count := v_active_resume_count + 1;
    IF public._js_utf16_len(v_row.version_label) NOT BETWEEN 1 AND 60
       OR v_row.bucket_name IS DISTINCT FROM 'portfolio-resumes'
       OR v_row.visibility_scope IS DISTINCT FROM 'resume'
       OR v_row.mime_type IS DISTINCT FROM 'application/pdf'
       OR v_row.asset_url IS DISTINCT FROM v_row.public_url
       OR NOT public._jsonb_is_https_url(v_row.public_url) THEN
      RAISE EXCEPTION 'Existing active resume % fails Stage 5 publication integrity', v_row.id USING ERRCODE = '22023';
    END IF;
  END LOOP;

  IF v_active_resume_count > 1 THEN
    RAISE EXCEPTION 'Multiple active resume records detected (%)', v_active_resume_count USING ERRCODE = '22023';
  END IF;
END $$;

COMMIT;
