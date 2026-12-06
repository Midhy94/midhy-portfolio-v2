# Stage 4 — Hosted D.0 Publishing Safeguards Execution & Review Package

**Target Environment:** Supabase Hosted PostgreSQL — Project `midhy-portfolio` (`qyamdhztbktqdmzxbpfg`, Region: South Asia / Mumbai `ap-south-1`)  
**Phase / Scope:** Milestone D — Stage 4 / Phase D.0 Execution Preparation & SQL Validation Correction ONLY *(Zero remote SQL executed; Milestone D.3 not started; Admin Dashboard untouched; Git working tree uncommitted)*  
**Current Code & Verification Baseline:** Phase D.1 + D.2 complete — `69/69` automated tests passing, `npm run type-check`, `npm run test:security`, and `npm run build` green, plus full seeded PostgreSQL 16 apply / negative test / rollback / re-apply verification passing across all 103 catalog records.

---

## 1. Exact Verified Repository Paths & New SHA-256 Checksums

| File | Exact Repository Path | Lines | Bytes | SHA-256 | Role |
| :--- | :--- | ---: | ---: | :--- | :--- |
| Preflight Audit | [`030_d0_preflight_verification.sql`](file:///Volumes/Delta/GIT Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/030_d0_preflight_verification.sql) | 90 | 3978 | `75ead7aee18fa11f17abe345788dcb4e11728759011f37743189f54adef7f401` | Step 1 read-only preflight before `007` (strengthened) |
| Core Safeguards Migration | [`007_d0_core_publishing_safeguards.sql`](file:///Volumes/Delta/GIT Files/midhy-portfolio-v2/supabase/migrations/007_d0_core_publishing_safeguards.sql) | 1011 | 39563 | `a6dbfffb612ce452e5af43078e803330abcb109e29ed3769c863877664ce6e0a` | Step 3 transactional D.0 hardening migration (hardened) |
| Post-Migration Check | [`031_d0_post_migration_verification.sql`](file:///Volumes/Delta/GIT Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/031_d0_post_migration_verification.sql) | 125 | 7560 | `52bf2d7c43d810642d200588b22e16db38f392b6766beaa0b48acb875e0b27bf` | Step 4 read-only D.0 activation check (strengthened) |
| Live Content Parity Audit | [`024_live_content_migration_verification.sql`](file:///Volumes/Delta/GIT Files/midhy-portfolio-v2/supabase/operations/stage3_seed/024_live_content_migration_verification.sql) | 284 | 36475 | `bc2c0119ae234321696de86e192466560933dacd89175c49ca856ba98488d11b` | Step 5 read-only 21-check / 103-record audit (unchanged) |
| Atomic Rollback | [`032_d0_rollback.sql`](file:///Volumes/Delta/GIT Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/032_d0_rollback.sql) | 457 | 15338 | `69c7c4185fa1eaac365eea72df3e4b7b4ddcda82accd9d691c81ebf3f1bae384` | Separate emergency zero-data-loss revert (unchanged, verified compatible) |
| Execution Runbook | [`HOSTED_EXECUTION_GUIDE.md`](file:///Volumes/Delta/GIT Files/midhy-portfolio-v2/supabase/operations/stage4_d0_safeguards/HOSTED_EXECUTION_GUIDE.md) | 55 | 5617 | `15b193d6bc861635601ec64b8fc71c8a79630a91e2b8757561d59892f5bbb2d7` | Operator runbook & stop gates (updated) |

### Summary of Stage 4 SQL Validation Corrections Applied
1. **NULL-Safe Enum Membership (`007`):** Replaced nullable `NOT IN` checks on `identity.frames[].tint` and `identity.highlights[].icon` with explicit field presence (`?`), JSON string type check (`jsonb_typeof(...) = 'string'`), and non-null membership (`COALESCE(..., '') IN (...)`), eliminating SQL three-valued logic bypasses on missing keys, JSON `null`, empty strings, and non-strings.
2. **Hardened URL & Internal Route Validation (`007`):**
   - Upgraded `_jsonb_is_safe_url(TEXT)` beyond prefix/length checks to reject protocol-relative `//`, backslashes `\`, control characters (`0x01–0x1F`, `0x7F`), embedded whitespace, malformed `https://` authorities (missing host, single-label hosts, invalid ports `< 1` / `> 65535`), embedded credentials (`@`), case-insensitive private draft Storage bucket names (`portfolio-media-drafts`, `portfolio-resumes-drafts`), unsafe angle/brace/backtick chars, scheme-like root segments (`/javascript:...`), and unsafe protocols (`javascript:`, `data:`, `vbscript:`, `file:`, `http://`), while preserving all seeded HTTPS and `/` asset/route URLs.
   - Tightened `career_bridge` and `works_bridge` `ctaRoute` check with `(p_payload->>'ctaRoute') ~ '//'` rejection so protocol-relative paths such as `//example` are rejected while `/`, `/about`, and `/work/archive` pass.
3. **False-Positive Elimination in Verification Queries (`030` & `031`):**
   - `030`: Constrained `core_sections_published_valid` and `core_sections_key_mismatch` strictly to the exact 11 required core `section_key` values, added `site_settings_valid`, and checked both `existing_d0_triggers` and `existing_d0_functions`.
   - `031`: Verified trigger attachment explicitly against `pg_class` (`public.site_settings`, `public.personal_sections`), trigger type (`BEFORE UPDATE OR DELETE FOR EACH ROW`, `tgtype & 27 = 27`), enabled state (`tgenabled = 'O'`), handler `public.guard_core_records_immutable()`, `prosecdef = true`, `proconfig` (`search_path=public` / `search_path=public, auth`), `REVOKE EXECUTE` for `PUBLIC/anon/authenticated` across all 5 internal D.0 functions, RPC grant checks including `PUBLIC` denial, and exact 11-key `v_published_personal_sections` count (`pub_core_sections = 11`).

---

## 2. Final Migration Safety Review (Verified Directly Against `001`–`007` & `032`)

1. **Atomic Transaction Wrapping:** Both `007_d0_core_publishing_safeguards.sql` (`BEGIN;` ... `COMMIT;`) and `032_d0_rollback.sql` (`BEGIN;` ... `COMMIT;`) execute inside single atomic transactions.
2. **Function Privileges, Volatility & `SET search_path`:**
   - Private validators (`_is_protected_core_section(TEXT)`, `_jsonb_is_nonempty_str(JSONB, TEXT)`, `_jsonb_is_safe_url(TEXT)`, `_assert_core_published_payload_valid(TEXT, TEXT, JSONB)`) lock `SET search_path = public`, revoke `EXECUTE` from `PUBLIC, anon, authenticated`, and cannot be called directly by clients.
   - Trigger handler `guard_core_records_immutable()` uses `SECURITY DEFINER` + `SET search_path = public` with `REVOKE ALL ... FROM PUBLIC, anon, authenticated` — allowing authenticated admin draft updates to run trigger validation seamlessly without exposing helper functions via PostgREST RPCs.
   - Hardened RPCs (`unpublish_content(TEXT, TEXT)`, `delete_content(TEXT, TEXT)`, `restore_revision(UUID)`) retain `004` `SECURITY DEFINER` + `SET search_path = public, auth`, fail-closed `IF NOT public.is_admin_mfa()` (`42501`), `REVOKE ALL ... FROM PUBLIC, anon`, and `GRANT EXECUTE ... TO authenticated`.
3. **Comparison Against Frontend Sanitization & `004` Publishing Protections:**
   - Matches `src/utils/seoManager.ts` (`sanitizeMetadataUrl`) on control characters, protocol-relative `//`, unsafe protocols (`javascript:`, `data:`, `vbscript:`, `file:`, `http:`), and private draft bucket rejection (`portfolio-media-drafts`, `portfolio-resumes-drafts`).
   - Exceeds browser `new URL()` permissiveness by explicitly banning embedded `@` credentials, backslashes, internal spaces, and single-label/non-dotted HTTPS hosts in `published_data`.
   - Strengthens `004` `_assert_no_draft_media_urls` (which runs only inside `publish_content()`) by embedding draft-bucket blocking directly inside `_jsonb_is_safe_url` executed by `BEFORE UPDATE` triggers on core `published_data`.
4. **Least-Privilege & Role Boundary Preservation (`005` & `006`):**
   - Keeps `REVOKE UPDATE (section_key) ON public.personal_sections FROM authenticated` and grants **zero** new write or `TRUNCATE` privileges to `anon`, `authenticated`, or `service_role`.
5. **Rollback Compatibility:**
   - Even after changing `_jsonb_is_safe_url(TEXT)` from `LANGUAGE sql` to `LANGUAGE plpgsql`, its parameter signature remains `(TEXT)`. Verified in PostgreSQL 16 that `032_d0_rollback.sql` drops all 2 triggers and 5 functions cleanly, restores `002`/`004` baseline state, and allows clean reapplication of `007`.

---

## 3. Remaining Publication Validation Gaps & Proposed Server-Side Enforcement Strategy Before D.3

### Architectural Premise (Security Boundary)
- Frontend Zod schemas ([portfolioSchemas.ts](file:///Volumes/Delta/GIT Files/midhy-portfolio-v2/src/schemas/portfolioSchemas.ts)) and optional Edge Functions run outside PostgreSQL and **MUST NOT be treated as a security or data-integrity boundary**: an authenticated `aal2` caller invoking PostgREST or `publish_content()` directly bypasses client-side forms completely.
- Meanwhile, the public app ([portfolioService.ts](file:///Volumes/Delta/GIT Files/midhy-portfolio-v2/src/services/portfolioService.ts)) executes `validateAndAssembleRemoteSnapshot()` atomically across all 14 views; **any single row** failing Zod or cross-record integrity triggers `validation_error` / `integrity_error` and forces full-site fallback to bundled static content.

### Remaining Gaps Accepted by PostgreSQL (`007` + `001`) That Frontend Zod Rejects

| Validation Area | Current PostgreSQL Behavior (`007` + `001`) | Frontend Zod / Hydration Requirement | Concrete Risk Before D.3 Publishing |
| :--- | :--- | :--- | :--- |
| **1. String Length Limits (`min > 1` & `max`)** | `_jsonb_is_nonempty_str` checks only `char_length(btrim(...)) > 0` (`>= 1`, no upper cap). `007` enforces `<= 600` only on URLs. | Enforces `min(2..20)` and `max(12..800)` on core strings (e.g., `shortBio` `10..320`, `aboutStory.paragraph` `20..800`, `brandName` `1..60`). | Publishing a 1-char required string or oversized copy passes `007` yet fails Zod and forces public static fallback. |
| **2. Optional Core Fields** | `007` does not validate `hero.scrollCueLabel`, `hero.portraitAlt`, or `identity.frames[].focus`. | Zod `.optional()` forbids JSON `null`, forbids non-strings, and enforces bounds (`scrollCueLabel` `1..60`, `portraitAlt` `2..180`, `focus` `max 40`). | Passing `null`, `""`, `"a"`, `123`, or `> max` in an optional key passes `007` and aborts public hydration. |
| **3. Array Upper Caps & Item Element Checks** | `007` checks lower array bounds only (`>= 1` / `>= 3`) and does not inspect `legacy.marqueeRow1` / `marqueeRow2` element types/lengths. | Enforces `hero.pillars.max(6)`, `identity.frames.max(6)`, `identity.highlights.max(6)`, `philosophy.principles.max(12)`, and `marqueeRow1/2` string items (`2..100` / `2..120`). | Publishing 7 pillars, 13 principles, or `marqueeRow1: [123, true, {}]` passes `007` and fails Zod. |
| **4. Non-Core Tables (`001` Only)** | The 11 non-core tables (`social_links`, `seo_metadata`, `impact_metrics`, `experience_items`, `capability_groups`, `tool_categories`, `credential_items`, `project_categories`, `projects`, `case_studies`, `archive_pins`) have only `001` basic `CHECK`s on `draft_data`. | Full deep Zod schemas on every table, including safe URL checks on `case_studies.cover.heroImage` and `chapters[].media.items[].src`. | Partial/mistyped non-core `published_data` (e.g. `credential_items` missing inner keys, `case_studies` missing `outcomes` or invalid media URL) passes PG and breaks live hydration. |
| **5. Cross-Record Publish Integrity** | `001`/`007` enforce `case_studies.project_id` `UNIQUE NOT NULL`, `idx_projects_single_published_featured`, and `ON DELETE RESTRICT`, **but do not** block publishing a `case_studies` row whose parent `projects` row is `draft`/unpublished or has a mismatched `published_slug`. | `portfolioService.ts` (L335–340) fails hydration with `integrity_error` if any published `case_study` lacks a published parent project with matching `id` and `slug`. | Publishing an orphan/unpublished-parent case study or mismatched slug passes PG and triggers public static fallback. |

### Proposed Server-Side Enforcement Strategy Before Enabling D.3 Publishing
*(Requires explicit approval prior to implementation; uses pure PL/pgSQL inside PostgreSQL with **zero** new DB extensions and **zero** unapproved Edge Functions):*
1. **Follow-up Pure-SQL Parity Migration (`008_server_side_zod_and_relational_parity.sql`) Before D.3 Write/Publish Flows Go Live:**
   - **Core parity:** Extend `_assert_core_published_payload_valid` in `007` with exact Zod `char_length` min/max rules, optional field `null`/type/range checks (`scrollCueLabel`, `portraitAlt`, `focus`), array upper bounds (`pillars <= 6`, `frames <= 6`, `highlights <= 6`, `principles <= 12`), and `marqueeRow1/2` string-element checks.
   - **Non-core `publish_content` / trigger validators:** Add dedicated private PL/pgSQL `_assert_entity_published_payload_valid(p_table, p_payload)` covering all 11 non-core content tables (including `_jsonb_is_safe_url` on `case_studies` media URLs, nested `projects`/`case_studies`/`archive_pins` schemas, and `social_links` HTTPS check).
   - **Relational publish invariants:** Inside `publish_content` + triggers, require a parent `projects` row to be `status = 'published' AND published_is_visible = true` with `published_slug = NEW.published_slug` before any child `case_studies` row can be published, and block unpublishing/renaming a parent `projects` row while its child `case_studies` row remains `status = 'published'`.
2. **D.3 UI Layer Complement:** Run matching frontend Zod validation in D.3 forms purely for immediate editor UX feedback—never as the enforcement control.

---

## 4. Complete Verbatim Corrected SQL Scripts (Untruncated)

### 4.1 `030_d0_preflight_verification.sql` (Step 1 — Read-Only Preflight)

```sql
-- ============================================================================
-- Stage 4 / Phase D.0 — Read-Only Hosted Preflight Verification
-- Target: Supabase PostgreSQL (execute manually BEFORE applying migration 007)
-- Safety: Strictly SELECT-only; 0 writes.
-- ============================================================================

WITH core_checks AS (
  SELECT
    (SELECT count(*) FROM public.site_settings WHERE id = 1) AS site_settings_count,
    (SELECT status FROM public.site_settings WHERE id = 1) AS site_settings_status,
    (SELECT published_is_visible FROM public.site_settings WHERE id = 1) AS site_settings_visible,
    (SELECT count(*) FROM public.site_settings
      WHERE id = 1
        AND status = 'published'
        AND is_visible = true
        AND published_is_visible = true
        AND published_data IS NOT NULL
        AND jsonb_typeof(published_data) = 'object'
        AND published_data <> '{}'::jsonb
    ) AS site_settings_valid,
    (SELECT count(*) FROM public.personal_sections WHERE section_key IN (
      'hero','statement','identity','philosophy','legacy','career_bridge',
      'about_hero','about_story','works_hero','works_bridge','archive_hero'
    )) AS core_sections_count,
    (SELECT count(*) FROM public.personal_sections
      WHERE section_key IN (
        'hero','statement','identity','philosophy','legacy','career_bridge',
        'about_hero','about_story','works_hero','works_bridge','archive_hero'
      )
      AND status = 'published'
      AND is_visible = true
      AND published_is_visible = true
      AND published_section_key = section_key
      AND published_data IS NOT NULL
      AND jsonb_typeof(published_data) = 'object'
      AND published_data <> '{}'::jsonb
    ) AS core_sections_published_valid,
    (SELECT count(*) FROM public.personal_sections
      WHERE (
        section_key IN (
          'hero','statement','identity','philosophy','legacy','career_bridge',
          'about_hero','about_story','works_hero','works_bridge','archive_hero'
        )
        OR published_section_key IN (
          'hero','statement','identity','philosophy','legacy','career_bridge',
          'about_hero','about_story','works_hero','works_bridge','archive_hero'
        )
      )
      AND (status = 'published' OR published_is_visible = true)
      AND (published_section_key IS NULL OR published_section_key IS DISTINCT FROM section_key)
    ) AS core_sections_key_mismatch,
    (SELECT count(*) FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND (
          (c.relname = 'site_settings' AND t.tgname = 'trg_site_settings_core_guard')
          OR (c.relname = 'personal_sections' AND t.tgname = 'trg_personal_sections_core_guard')
        )
    ) AS existing_d0_triggers,
    (SELECT count(*) FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND p.proname IN (
          'guard_core_records_immutable',
          '_is_protected_core_section',
          '_jsonb_is_nonempty_str',
          '_jsonb_is_safe_url',
          '_assert_core_published_payload_valid'
        )
    ) AS existing_d0_functions,
    pg_catalog.has_column_privilege('authenticated', 'public.personal_sections', 'section_key', 'UPDATE') AS auth_has_section_key_update
)
SELECT
  *,
  CASE
    WHEN site_settings_count = 1
      AND site_settings_valid = 1
      AND site_settings_status = 'published'
      AND site_settings_visible = true
      AND core_sections_count = 11
      AND core_sections_published_valid = 11
      AND core_sections_key_mismatch = 0
      AND existing_d0_triggers = 0
      AND existing_d0_functions = 0
    THEN 'READY_FOR_STAGE4_D0_MIGRATION'
    WHEN existing_d0_triggers > 0 OR existing_d0_functions > 0 THEN 'ALREADY_PARTIAL_OR_APPLIED'
    ELSE 'BLOCKED_INSPECT_CORE_STATE'
  END AS preflight_verdict
FROM core_checks;
```

---

### 4.2 `007_d0_core_publishing_safeguards.sql` (Step 3 — Transactional Migration)

```sql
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
```

---

### 4.3 `031_d0_post_migration_verification.sql` (Step 4 — Read-Only Post-Migration Verification)

```sql
-- ============================================================================
-- Stage 4 / Phase D.0 — Read-Only Post-Migration Verification
-- Target: Supabase PostgreSQL (execute manually AFTER applying migration 007)
-- Safety: Strictly SELECT-only; 0 writes.
-- ============================================================================

WITH checks AS (
  SELECT
    EXISTS (
      SELECT 1
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace cn ON cn.oid = c.relnamespace
      JOIN pg_proc p ON p.oid = t.tgfoid
      JOIN pg_namespace pn ON pn.oid = p.pronamespace
      WHERE cn.nspname = 'public'
        AND c.relname = 'site_settings'
        AND t.tgname = 'trg_site_settings_core_guard'
        AND NOT t.tgisinternal
        AND t.tgenabled = 'O'
        AND (t.tgtype & 27) = 27
        AND pn.nspname = 'public'
        AND p.proname = 'guard_core_records_immutable'
    ) AS site_settings_trigger_ok,
    EXISTS (
      SELECT 1
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace cn ON cn.oid = c.relnamespace
      JOIN pg_proc p ON p.oid = t.tgfoid
      JOIN pg_namespace pn ON pn.oid = p.pronamespace
      WHERE cn.nspname = 'public'
        AND c.relname = 'personal_sections'
        AND t.tgname = 'trg_personal_sections_core_guard'
        AND NOT t.tgisinternal
        AND t.tgenabled = 'O'
        AND (t.tgtype & 27) = 27
        AND pn.nspname = 'public'
        AND p.proname = 'guard_core_records_immutable'
    ) AS personal_sections_trigger_ok,
    NOT pg_catalog.has_column_privilege('authenticated', 'public.personal_sections', 'section_key', 'UPDATE') AS section_key_update_revoked,
    EXISTS (
      SELECT 1
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND p.proname = 'guard_core_records_immutable'
        AND p.prosecdef = true
        AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public']
    )
      AND NOT pg_catalog.has_function_privilege('public', 'public.guard_core_records_immutable()', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public.guard_core_records_immutable()', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('authenticated', 'public.guard_core_records_immutable()', 'EXECUTE') AS trigger_fn_security_ok,
    (
      EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_is_protected_core_section' AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_jsonb_is_nonempty_str' AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_jsonb_is_safe_url' AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = '_assert_core_published_payload_valid' AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public'])
      AND NOT pg_catalog.has_function_privilege('public', 'public._is_protected_core_section(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public._is_protected_core_section(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('authenticated', 'public._is_protected_core_section(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('public', 'public._jsonb_is_nonempty_str(jsonb, text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public._jsonb_is_nonempty_str(jsonb, text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('authenticated', 'public._jsonb_is_nonempty_str(jsonb, text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('public', 'public._jsonb_is_safe_url(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public._jsonb_is_safe_url(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('authenticated', 'public._jsonb_is_safe_url(text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('public', 'public._assert_core_published_payload_valid(text, text, jsonb)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public._assert_core_published_payload_valid(text, text, jsonb)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('authenticated', 'public._assert_core_published_payload_valid(text, text, jsonb)', 'EXECUTE')
    ) AS private_helpers_locked_ok,
    (
      EXISTS (
        SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'unpublish_content' AND p.prosecdef = true
          AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public, auth']
      )
      AND NOT pg_catalog.has_function_privilege('public', 'public.unpublish_content(text, text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public.unpublish_content(text, text)', 'EXECUTE')
      AND pg_catalog.has_function_privilege('authenticated', 'public.unpublish_content(text, text)', 'EXECUTE')
    ) AS unpublish_grants_ok,
    (
      EXISTS (
        SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'delete_content' AND p.prosecdef = true
          AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public, auth']
      )
      AND NOT pg_catalog.has_function_privilege('public', 'public.delete_content(text, text)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public.delete_content(text, text)', 'EXECUTE')
      AND pg_catalog.has_function_privilege('authenticated', 'public.delete_content(text, text)', 'EXECUTE')
    ) AS delete_grants_ok,
    (
      EXISTS (
        SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'restore_revision' AND p.prosecdef = true
          AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=public, auth']
      )
      AND NOT pg_catalog.has_function_privilege('public', 'public.restore_revision(uuid)', 'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon', 'public.restore_revision(uuid)', 'EXECUTE')
      AND pg_catalog.has_function_privilege('authenticated', 'public.restore_revision(uuid)', 'EXECUTE')
    ) AS restore_grants_ok,
    (SELECT count(*) FROM public.v_published_site_settings WHERE id = 1) AS pub_site_settings,
    (SELECT count(*) FROM public.v_published_personal_sections WHERE section_key IN (
      'hero','statement','identity','philosophy','legacy','career_bridge',
      'about_hero','about_story','works_hero','works_bridge','archive_hero'
    )) AS pub_core_sections,
    (SELECT count(*) FROM public.projects) AS total_projects
)
SELECT
  *,
  CASE
    WHEN site_settings_trigger_ok
      AND personal_sections_trigger_ok
      AND section_key_update_revoked
      AND trigger_fn_security_ok
      AND private_helpers_locked_ok
      AND unpublish_grants_ok
      AND delete_grants_ok
      AND restore_grants_ok
      AND pub_site_settings = 1
      AND pub_core_sections = 11
    THEN 'D0_SAFEGUARDS_VERIFIED_ACTIVE'
    ELSE 'VERIFY_FAILED'
  END AS verification_verdict
FROM checks;
```

---

### 4.4 `024_live_content_migration_verification.sql` (Step 5 — Read-Only 21-Check / 103-Record Invariant Audit)

```sql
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
```

---

### 4.5 `032_d0_rollback.sql` (Separate Emergency Rollback)

```sql
-- ============================================================================
-- Stage 4 / Phase D.0 — Exact Atomic Rollback Script (032_d0_rollback.sql)
-- Purpose:
--   Reverts 007_d0_core_publishing_safeguards.sql cleanly, restoring exact
--   migration 004 definitions for `unpublish_content`, `delete_content`, and
--   `restore_revision` plus original `authenticated` column update privilege,
--   without touching any existing portfolio content, revisions, or audit logs.
-- ============================================================================

BEGIN;

-- 1. Drop D.0 triggers and trigger/helper functions
DROP TRIGGER IF EXISTS trg_site_settings_core_guard ON public.site_settings;
DROP TRIGGER IF EXISTS trg_personal_sections_core_guard ON public.personal_sections;

DROP FUNCTION IF EXISTS public.guard_core_records_immutable();
DROP FUNCTION IF EXISTS public._assert_core_published_payload_valid(TEXT, TEXT, JSONB);
DROP FUNCTION IF EXISTS public._jsonb_is_safe_url(TEXT);
DROP FUNCTION IF EXISTS public._jsonb_is_nonempty_str(JSONB, TEXT);
DROP FUNCTION IF EXISTS public._is_protected_core_section(TEXT);

-- 2. Restore original column UPDATE privilege from migration 002 baseline
GRANT UPDATE (
  section_key, sort_order, is_visible, draft_data, status, updated_by
) ON public.personal_sections TO authenticated;

-- 3. Restore exact migration 004 definitions for unpublish_content, delete_content, restore_revision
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
BEGIN
  IF NOT public.is_admin_mfa() THEN
    RAISE EXCEPTION 'MFA admin privileges (aal2) required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public._assert_valid_content_table(p_table);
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
  PERFORM set_config('app.cms_rpc_action', 'restore_revision', true);
  v_meta := COALESCE(v_rev.metadata_snapshot, '{}'::jsonb);

  CASE v_rev.entity_type
    WHEN 'site_settings' THEN
      UPDATE public.site_settings
      SET draft_data = v_rev.snapshot_json,
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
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
      UPDATE public.personal_sections
      SET draft_data = v_rev.snapshot_json,
          section_key = COALESCE(NULLIF(v_meta->>'section_key', ''), section_key),
          sort_order = COALESCE((v_meta->>'sort_order')::integer, sort_order),
          is_visible = COALESCE((v_meta->>'is_visible')::boolean, is_visible),
          has_unpublished_changes = true,
          updated_by = v_actor
      WHERE id::text = v_rev.entity_id;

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
```

---

## 5. Exact Expected Verification Outputs

### Step 1 — `030_d0_preflight_verification.sql`
| Column | Expected Value | Meaning |
| :--- | :--- | :--- |
| `site_settings_count` | `1` | Singleton row `id = 1` exists |
| `site_settings_status` | `'published'` | Singleton is published |
| `site_settings_visible` | `true` | `published_is_visible = true` |
| `site_settings_valid` | `1` | Published, visible, non-empty JSON object payload |
| `core_sections_count` | `11` | All 11 exact core `section_key` rows exist |
| `core_sections_published_valid` | `11` | Exact 11 core keys live, visible, matched `published_section_key`, valid JSON object |
| `core_sections_key_mismatch` | `0` | Zero NULL or divergent `published_section_key` on core rows |
| `existing_d0_triggers` | `0` | Neither D.0 guard trigger installed on target tables |
| `existing_d0_functions` | `0` | Zero D.0 guard/helper functions installed |
| `auth_has_section_key_update` | `true` | Baseline `002` grant active prior to `007` |
| `preflight_verdict` | `'READY_FOR_STAGE4_D0_MIGRATION'` | Safe to proceed to Step 2 stop/approval |

### Step 4 — `031_d0_post_migration_verification.sql`
| Column | Expected Value | Meaning |
| :--- | :--- | :--- |
| `site_settings_trigger_ok` | `true` | `trg_site_settings_core_guard` on `public.site_settings`, `BEFORE UPDATE OR DELETE FOR EACH ROW`, enabled, calls `guard_core_records_immutable` |
| `personal_sections_trigger_ok` | `true` | `trg_personal_sections_core_guard` on `public.personal_sections`, `BEFORE UPDATE OR DELETE FOR EACH ROW`, enabled, calls `guard_core_records_immutable` |
| `section_key_update_revoked` | `true` | `authenticated` cannot `UPDATE(section_key)` on `personal_sections` |
| `trigger_fn_security_ok` | `true` | `guard_core_records_immutable()` has `prosecdef = true`, `search_path=public`, zero `PUBLIC/anon/authenticated` `EXECUTE` |
| `private_helpers_locked_ok` | `true` | All 4 helpers lock `search_path=public` and revoke `EXECUTE` from `PUBLIC/anon/authenticated` |
| `unpublish_grants_ok` | `true` | `prosecdef = true`, `search_path=public, auth`, `PUBLIC=false`, `anon=false`, `authenticated=true` |
| `delete_grants_ok` | `true` | `prosecdef = true`, `search_path=public, auth`, `PUBLIC=false`, `anon=false`, `authenticated=true` |
| `restore_grants_ok` | `true` | `prosecdef = true`, `search_path=public, auth`, `PUBLIC=false`, `anon=false`, `authenticated=true` |
| `pub_site_settings` | `1` | Live `v_published_site_settings` (`id = 1`) intact |
| `pub_core_sections` | `11` | Exact 11 core `v_published_personal_sections` keys intact |
| `total_projects` | `9` | Seeded projects preserved |
| `verification_verdict` | `'D0_SAFEGUARDS_VERIFIED_ACTIVE'` | All D.0 safeguards verified active |

### Step 5 — `024_live_content_migration_verification.sql`
- Summary row `00_migration_verdict` returns `observed_a = 21`, `observed_b = 0`, `expected = '21,0 (ALL PASS)'`, `status = 'PASS'` and every row `01`–`21` returns `status = 'PASS'`.

---

## 6. Exact Hosted Execution Order, Stop Conditions & Rollback

Execute manually in Supabase SQL Editor **only after verifying project `midhy-portfolio` (`qyamdhztbktqdmzxbpfg`, Mumbai `ap-south-1`)**:
1. Run `030_d0_preflight_verification.sql`.
2. **STOP GATE:** Proceed only if `preflight_verdict = 'READY_FOR_STAGE4_D0_MIGRATION'`.
3. Run `007_d0_core_publishing_safeguards.sql` in full (`BEGIN; ... COMMIT;`).
4. Run `031_d0_post_migration_verification.sql` and confirm `verification_verdict = 'D0_SAFEGUARDS_VERIFIED_ACTIVE'` (else rollback with `032`).
5. Run `024_live_content_migration_verification.sql` and confirm `00_migration_verdict = 21, 0, '21,0 (ALL PASS)', 'PASS'` (else rollback with `032`).
6. Verify live public routes (`/`, `/about`, `/work`, `/work/archive`) render cleanly from Supabase.
- **Emergency Rollback (`032_d0_rollback.sql`):** Run `032`, then re-run `030` (`existing_d0_triggers = 0`, `existing_d0_functions = 0`, `auth_has_section_key_update = true`, `READY_FOR_STAGE4_D0_MIGRATION`) and `024` (`PASS`).
