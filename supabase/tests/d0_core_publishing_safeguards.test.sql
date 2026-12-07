-- ============================================================================
-- MILESTONE D — PHASE D.0 NEGATIVE SECURITY & SAFEGUARD TESTS (HARDENED)
-- ============================================================================
-- Verifies server-side enforcement of 007_d0_core_publishing_safeguards.sql:
--   1. Core site_settings and personal_sections reject unpublish/archive/delete.
--   2. Trigger executes cleanly under authenticated role (direct PostgREST draft
--      UPDATE) despite restricted EXECUTE on private helpers.
--   3. Null-safe checks prevent NULL/divergent published_section_key on published
--      core sections while preserving initial draft creation + first publish.
--   4. Schema integrity blocks publishing {}, missing fields, wrong types,
--      invalid hex/URLs, or invalid nested objects, while still permitting
--      incomplete draft_data saves during editing.
--   5. Migration 004 restore_revision FK cleanup & non-core workflows remain intact.
-- Runs cleanly inside BEGIN; ... ROLLBACK; with ZERO persisted rows.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := gen_random_uuid();
  v_hero_id UUID := gen_random_uuid();
  v_stmt_id UUID := gen_random_uuid();
  v_ident_id UUID := gen_random_uuid();
  v_bridge_id UUID := gen_random_uuid();
  v_proj_id UUID := gen_random_uuid();
  v_deleted_cat_id UUID := gen_random_uuid();
  v_bad_rev_id UUID := gen_random_uuid();
  v_good_rev_id UUID := gen_random_uuid();
  v_proj_rev_id UUID := gen_random_uuid();
  v_caught_code TEXT;
  v_test_url TEXT;
  v_bad_urls TEXT[];
  v_good_urls TEXT[];
  v_bad_routes TEXT[];
  v_good_routes TEXT[];
  v_bad_enum_elem JSONB;
  v_bad_tints JSONB[];
  v_bad_icons JSONB[];
  v_valid_tint TEXT;
  v_valid_icon TEXT;
  v_res JSONB;
  v_valid_hero JSONB := $json${
    "greeting": "Hey, I'm a Senior",
    "roleLine1": "Product",
    "roleLine2": "Designer",
    "statementTitle": "Great design should feel invisible.",
    "statementDesc": "10+ years designing across fintech, SaaS, and hospitality.",
    "pillars": [{"number": "01", "label": "Product & UX Design"}],
    "overline": "PORTFOLIO",
    "headlineStart": "Midhun",
    "headlineMiddle": "Product",
    "headlineEnd": "Designer",
    "headlineAccent": "Studio",
    "bio": "Designing durable interfaces and systems.",
    "primaryCta": "Explore my work",
    "secondaryCta": "Read my CV",
    "resumeUrl": "/Midhun_M_Resume.pdf",
    "portrait": "/images/designer-portrait.png",
    "portraitTag": "Product Designer"
  }$json$::jsonb;
  v_valid_settings JSONB := $json${
    "brandName": "Midhun M.",
    "availabilityLabel": "Available for roles",
    "availabilityActive": true,
    "locationShort": "Kochi, IN",
    "locationFull": "Kochi, Kerala, India",
    "contactEmail": "mnairmidhun@gmail.com",
    "contactPhone": "+91 99999 99999",
    "shortBio": "Senior UI/UX and Product Designer specializing in systems.",
    "footerOverline": "GET IN TOUCH",
    "footerPersonalHeadline": "Let us build something lasting.",
    "footerPersonalSubtext": "Available for select product leadership.",
    "footerWorksHeadline": "Selected product craft.",
    "footerWorksSubtext": "Design systems and end-to-end UX.",
    "copyrightText": "© 2026 Midhun M.",
    "roleLabel": "Senior Product Designer",
    "heroStagePalettes": {
      "home": ["#1E3A5F", "#0D1B2A"],
      "about": ["#1E3A5F", "#0D1B2A"],
      "works": ["#1E3A5F", "#0D1B2A"],
      "archive": ["#1E3A5F", "#0D1B2A"],
      "caseStudy": ["#1E3A5F", "#0D1B2A"],
      "minimal": ["#1E3A5F", "#0D1B2A"]
    },
    "notFound": {
      "badge": "404",
      "title": "Page not found",
      "description": "The page you requested could not be found.",
      "ctaLabel": "Back home"
    }
  }$json$::jsonb;
  v_valid_statement JSONB := $json${
    "text": "Design is clarity at scale across every touchpoint.",
    "tagline": "Precision, craft, and functional systems thinking."
  }$json$::jsonb;
  v_valid_identity JSONB := $json${
    "sectionTag": "01 / ABOUT",
    "metaLabel": "10+ YRS",
    "headlineStart": "Design with",
    "headlineAccent": "intent.",
    "frames": [{
      "id": "f1",
      "image": "https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-media-published/identity/v1/designer-portrait-legacy.png",
      "alt": "Portrait frame",
      "tag": "STUDIO",
      "caption": "Kochi, India",
      "tint": "halftone"
    }],
    "leadColumn": "Designing scalable interfaces across platforms.",
    "detailColumnPrimary": "Focused on measurable usability outcomes.",
    "detailColumnSecondary": "Bridging systems thinking with tactile craft.",
    "storyCtaLabel": "Read story",
    "highlights": [{
      "id": "h1",
      "icon": "award",
      "title": "Design Systems",
      "subtitle": "Multi-brand tokens"
    }]
  }$json$::jsonb;
  v_valid_bridge JSONB := $json${
    "title": "10+ years across fintech and SaaS.",
    "description": "Explore the full timeline and capabilities.",
    "ctaLabel": "Read career story",
    "ctaRoute": "/about"
  }$json$::jsonb;
BEGIN
  -- 1. Provision isolated admin fixture in transaction
  INSERT INTO auth.users (id, email)
  VALUES (v_admin_id, 'd0-admin-test@example.com');

  INSERT INTO public.admin_users (user_id, email, display_name, role, is_active)
  VALUES (v_admin_id, 'd0-admin-test@example.com', 'D0 Test Admin', 'owner', true);

  -- Impersonate AAL2 admin JWT claims
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin_id::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);

  -- Create clean initial drafts (legitimate first-creation flow with NULL published_section_key / NULL published_data)
  IF NOT EXISTS (SELECT 1 FROM public.site_settings WHERE id = 1) THEN
    INSERT INTO public.site_settings (id, status, is_visible, published_is_visible, draft_data, published_data)
    VALUES (1, 'draft', true, false, v_valid_settings, NULL);
  ELSE
    UPDATE public.site_settings
    SET draft_data = jsonb_set(v_valid_settings, '{availabilityLabel}', '"D0 Temp Safeguard Test"'::jsonb)
    WHERE id = 1;
  END IF;

  INSERT INTO public.personal_sections (id, section_key, sort_order, is_visible, published_is_visible, status, draft_data, published_section_key)
  VALUES
    (v_hero_id, 'hero', 1, true, false, 'draft', v_valid_hero, NULL)
  ON CONFLICT (section_key) DO UPDATE SET draft_data = jsonb_set(v_valid_hero, '{greeting}', '"Hey, D0 Test Initial"'::jsonb) RETURNING id INTO v_hero_id;

  INSERT INTO public.personal_sections (id, section_key, sort_order, is_visible, published_is_visible, status, draft_data, published_section_key)
  VALUES
    (v_stmt_id, 'statement', 2, true, false, 'draft', '{}'::jsonb, NULL)
  ON CONFLICT (section_key) DO UPDATE SET draft_data = EXCLUDED.draft_data RETURNING id INTO v_stmt_id;

  INSERT INTO public.personal_sections (id, section_key, sort_order, is_visible, published_is_visible, status, draft_data, published_section_key)
  VALUES
    (v_ident_id, 'identity', 3, true, false, 'draft', v_valid_identity, NULL)
  ON CONFLICT (section_key) DO UPDATE SET draft_data = EXCLUDED.draft_data RETURNING id INTO v_ident_id;

  INSERT INTO public.personal_sections (id, section_key, sort_order, is_visible, published_is_visible, status, draft_data, published_section_key)
  VALUES
    (v_bridge_id, 'career_bridge', 6, true, false, 'draft', v_valid_bridge, NULL)
  ON CONFLICT (section_key) DO UPDATE SET draft_data = EXCLUDED.draft_data RETURNING id INTO v_bridge_id;

  INSERT INTO public.project_categories (id, slug, sort_order, is_visible, status, draft_data)
  VALUES (v_deleted_cat_id, 'd0-temp-cat', 98, true, 'draft', '{"label":"Temp Cat"}'::jsonb);

  INSERT INTO public.projects (id, slug, category_id, sort_order, is_visible, status, draft_data)
  VALUES (
    v_proj_id,
    'd0-disposable-proj',
    v_deleted_cat_id,
    99,
    true,
    'draft',
    '{"number":"99","category":"Temp Cat","actionLabel":"View","pixelWord":"TMP","title":"Disposable","summary":"Temporary project summary for tests.","tags":["Test"],"theme":"dark","inProgress":false}'::jsonb
  );

  -- Publish core + non-core items as AAL2 admin
  PERFORM public.publish_content('site_settings', '1', 'Initial live settings');
  PERFORM public.publish_content('personal_sections', v_hero_id::text, 'Initial live hero');
  PERFORM public.publish_content('project_categories', v_deleted_cat_id::text, 'Initial live temp category');
  PERFORM public.publish_content('projects', v_proj_id::text, 'Initial live project');

  -- A. Test incomplete draft edit under real AUTHENTICATED role (PostgREST path)
  SET LOCAL ROLE authenticated;

  -- Must succeed even though EXECUTE on private helpers is revoked from authenticated!
  UPDATE public.personal_sections
  SET draft_data = '{"greeting":"Work in progress incomplete draft"}'::jsonb
  WHERE id = v_hero_id;

  -- Column privilege must reject direct authenticated section_key rename
  BEGIN
    UPDATE public.personal_sections SET section_key = 'works_hero' WHERE id = v_hero_id;
    RAISE EXCEPTION 'FAIL D0-AUTH-KEY: authenticated updated section_key';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected 42501
  END;

  -- Publishing incomplete draft must fail schema integrity check cleanly (`22023`)
  BEGIN
    PERFORM public.publish_content('personal_sections', v_hero_id::text, 'Incomplete draft publish attempt');
    RAISE EXCEPTION 'FAIL D0-SCHEMA-1: publishing incomplete hero draft must fail';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN
      RAISE EXCEPTION 'FAIL D0-SCHEMA-1: expected 22023, got % (%)', v_caught_code, SQLERRM;
    END IF;
  END;

  -- Publishing invalid nested pillar type / javascript URL on hero must fail (`22023`)
  UPDATE public.personal_sections
  SET draft_data = jsonb_set(v_valid_hero, '{portrait}', '"javascript:alert(1)"'::jsonb)
  WHERE id = v_hero_id;
  BEGIN
    PERFORM public.publish_content('personal_sections', v_hero_id::text, 'Unsafe URL publish attempt');
    RAISE EXCEPTION 'FAIL D0-SCHEMA-2: unsafe URL publish must fail';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN
      RAISE EXCEPTION 'FAIL D0-SCHEMA-2: expected 22023, got % (%)', v_caught_code, SQLERRM;
    END IF;
  END;

  -- Publishing empty statement (`{}`) must fail (`22023`), then valid statement succeeds
  BEGIN
    PERFORM public.publish_content('personal_sections', v_stmt_id::text, 'Empty statement');
    RAISE EXCEPTION 'FAIL D0-SCHEMA-3: publishing empty {} statement must fail';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN
      RAISE EXCEPTION 'FAIL D0-SCHEMA-3: expected 22023, got % (%)', v_caught_code, SQLERRM;
    END IF;
  END;

  UPDATE public.personal_sections
  SET draft_data = jsonb_set(v_valid_statement, '{tagline}', '"D0 validated statement tagline"'::jsonb)
  WHERE id = v_stmt_id;
  PERFORM public.publish_content('personal_sections', v_stmt_id::text, 'First-time valid statement publish');

  -- Publish valid hero draft and verify normal authenticated draft+publish succeeds
  UPDATE public.personal_sections
  SET draft_data = jsonb_set(v_valid_hero, '{greeting}', '"Hey, D0 Authenticated Publish"'::jsonb)
  WHERE id = v_hero_id;
  PERFORM public.publish_content('personal_sections', v_hero_id::text, 'Publish valid hero as authenticated');

  -- D. Negative & positive tests for NULL-safe enum membership (identity.frames[].tint & highlights[].icon)
  v_bad_tints := ARRAY[
    (v_valid_identity->'frames'->0) - 'tint',
    jsonb_set(v_valid_identity->'frames'->0, '{tint}', 'null'::jsonb),
    jsonb_set(v_valid_identity->'frames'->0, '{tint}', '""'::jsonb),
    jsonb_set(v_valid_identity->'frames'->0, '{tint}', '"   "'::jsonb),
    jsonb_set(v_valid_identity->'frames'->0, '{tint}', '123'::jsonb),
    jsonb_set(v_valid_identity->'frames'->0, '{tint}', 'true'::jsonb),
    jsonb_set(v_valid_identity->'frames'->0, '{tint}', '{"bad":1}'::jsonb),
    jsonb_set(v_valid_identity->'frames'->0, '{tint}', '"neon"'::jsonb)
  ];

  FOREACH v_bad_enum_elem IN ARRAY v_bad_tints LOOP
    UPDATE public.personal_sections
    SET draft_data = jsonb_set(v_valid_identity, '{frames}', jsonb_build_array(v_bad_enum_elem))
    WHERE id = v_ident_id;

    BEGIN
      PERFORM public.publish_content('personal_sections', v_ident_id::text, 'Invalid tint test');
      RAISE EXCEPTION 'FAIL D0-ENUM-TINT: invalid frame tint (%) was accepted!', v_bad_enum_elem->'tint';
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
      IF v_caught_code <> '22023' THEN
        RAISE EXCEPTION 'FAIL D0-ENUM-TINT: expected 22023 for %, got % (%)', v_bad_enum_elem->'tint', v_caught_code, SQLERRM;
      END IF;
    END;
  END LOOP;

  FOREACH v_valid_tint IN ARRAY ARRAY['halftone', 'warm', 'mono', 'editorial'] LOOP
    UPDATE public.personal_sections
    SET draft_data = jsonb_set(v_valid_identity, '{frames,0,tint}', to_jsonb(v_valid_tint))
    WHERE id = v_ident_id;
    PERFORM public.publish_content('personal_sections', v_ident_id::text, 'Valid tint test: ' || v_valid_tint);
  END LOOP;

  v_bad_icons := ARRAY[
    (v_valid_identity->'highlights'->0) - 'icon',
    jsonb_set(v_valid_identity->'highlights'->0, '{icon}', 'null'::jsonb),
    jsonb_set(v_valid_identity->'highlights'->0, '{icon}', '""'::jsonb),
    jsonb_set(v_valid_identity->'highlights'->0, '{icon}', '"   "'::jsonb),
    jsonb_set(v_valid_identity->'highlights'->0, '{icon}', '123'::jsonb),
    jsonb_set(v_valid_identity->'highlights'->0, '{icon}', 'false'::jsonb),
    jsonb_set(v_valid_identity->'highlights'->0, '{icon}', '[]'::jsonb),
    jsonb_set(v_valid_identity->'highlights'->0, '{icon}', '"star"'::jsonb)
  ];

  FOREACH v_bad_enum_elem IN ARRAY v_bad_icons LOOP
    UPDATE public.personal_sections
    SET draft_data = jsonb_set(v_valid_identity, '{highlights}', jsonb_build_array(v_bad_enum_elem))
    WHERE id = v_ident_id;

    BEGIN
      PERFORM public.publish_content('personal_sections', v_ident_id::text, 'Invalid icon test');
      RAISE EXCEPTION 'FAIL D0-ENUM-ICON: invalid highlight icon (%) was accepted!', v_bad_enum_elem->'icon';
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
      IF v_caught_code <> '22023' THEN
        RAISE EXCEPTION 'FAIL D0-ENUM-ICON: expected 22023 for %, got % (%)', v_bad_enum_elem->'icon', v_caught_code, SQLERRM;
      END IF;
    END;
  END LOOP;

  FOREACH v_valid_icon IN ARRAY ARRAY['award', 'compass', 'layers', 'terminal'] LOOP
    UPDATE public.personal_sections
    SET draft_data = jsonb_set(v_valid_identity, '{highlights,0,icon}', to_jsonb(v_valid_icon))
    WHERE id = v_ident_id;
    PERFORM public.publish_content('personal_sections', v_ident_id::text, 'Valid icon test: ' || v_valid_icon);
  END LOOP;

  -- E. Negative & positive tests for hardened URL validation & ctaRoute regex
  v_bad_urls := ARRAY[
    '//evil.com/portrait.png',
    ' //evil.com/portrait.png ',
    '/\evil.com/portrait.png',
    '/images/\bad.png',
    'https://example.com\bad.png',
    'https://example.com/a' || E'\n' || 'b.png',
    '/images/a' || E'\t' || 'b.png',
    '/images/a' || E'\x7F' || 'b.png',
    'https://example.com/has space.png',
    'https://',
    'https:///missing-host.png',
    'https://singlelabel/portrait.png',
    'https://-bad.com/portrait.png',
    'https://example.com:99999/portrait.png',
    'https://user:pass@example.com/portrait.png',
    'https://admin@example.com/portrait.png',
    'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-media-drafts/test.png',
    'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-resumes-drafts/test.pdf',
    'https://example.com/PORTFOLIO-MEDIA-DRAFTS/test.png',
    'javascript:alert(1)',
    '/javascript:alert(1)',
    'data:text/html,<svg/>',
    'vbscript:msgbox(1)',
    'file:///etc/passwd',
    'http://example.com/insecure.png'
  ];

  FOREACH v_test_url IN ARRAY v_bad_urls LOOP
    UPDATE public.personal_sections
    SET draft_data = jsonb_set(v_valid_hero, '{portrait}', to_jsonb(v_test_url))
    WHERE id = v_hero_id;

    BEGIN
      PERFORM public.publish_content('personal_sections', v_hero_id::text, 'Bad URL test');
      RAISE EXCEPTION 'FAIL D0-URL-NEG: unsafe URL (%) was accepted!', v_test_url;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
      IF v_caught_code <> '22023' THEN
        RAISE EXCEPTION 'FAIL D0-URL-NEG: expected 22023 for %, got % (%)', v_test_url, v_caught_code, SQLERRM;
      END IF;
    END;
  END LOOP;

  v_good_urls := ARRAY[
    '/images/designer-portrait.png',
    '/Midhun_M_Resume.pdf',
    'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-media-published/brand/v1/designer-portrait.png',
    'https://qyamdhztbktqdmzxbpfg.supabase.co/storage/v1/object/public/portfolio-resumes/resumes/v1/Midhun_M_Resume.pdf',
    'https://images.unsplash.com/photo-1581291518857-4e27b48ff24e?auto=format&fit=crop&w=480&h=600&q=80'
  ];

  FOREACH v_test_url IN ARRAY v_good_urls LOOP
    UPDATE public.personal_sections
    SET draft_data = jsonb_set(
      jsonb_set(v_valid_hero, '{portrait}', to_jsonb(v_test_url)),
      '{greeting}',
      to_jsonb('Hey D0 ' || left(md5(v_test_url), 8))
    )
    WHERE id = v_hero_id;
    PERFORM public.publish_content('personal_sections', v_hero_id::text, 'Valid URL test');
  END LOOP;

  v_bad_routes := ARRAY['//example', '///evil', '/about//team', '/\evil', 'about', '/about?next=1', '/about '];
  FOREACH v_test_url IN ARRAY v_bad_routes LOOP
    UPDATE public.personal_sections
    SET draft_data = jsonb_set(v_valid_bridge, '{ctaRoute}', to_jsonb(v_test_url))
    WHERE id = v_bridge_id;

    BEGIN
      PERFORM public.publish_content('personal_sections', v_bridge_id::text, 'Bad ctaRoute test');
      RAISE EXCEPTION 'FAIL D0-ROUTE-NEG: unsafe ctaRoute (%) was accepted!', v_test_url;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
      IF v_caught_code <> '22023' THEN
        RAISE EXCEPTION 'FAIL D0-ROUTE-NEG: expected 22023 for %, got % (%)', v_test_url, v_caught_code, SQLERRM;
      END IF;
    END;
  END LOOP;

  v_good_routes := ARRAY['/', '/about', '/work', '/work/archive'];
  FOREACH v_test_url IN ARRAY v_good_routes LOOP
    UPDATE public.personal_sections
    SET draft_data = jsonb_set(
      jsonb_set(v_valid_bridge, '{ctaRoute}', to_jsonb(v_test_url)),
      '{ctaLabel}',
      to_jsonb('Route ' || v_test_url)
    )
    WHERE id = v_bridge_id;
    PERFORM public.publish_content('personal_sections', v_bridge_id::text, 'Valid ctaRoute test: ' || v_test_url);
  END LOOP;

  -- Restore clean valid hero draft/published before continuing
  UPDATE public.personal_sections
  SET draft_data = jsonb_set(v_valid_hero, '{greeting}', '"Hey, D0 Restored Hero"'::jsonb)
  WHERE id = v_hero_id;
  PERFORM public.publish_content('personal_sections', v_hero_id::text, 'Restore valid hero');

  -- Unpublish / delete core rows must fail
  BEGIN
    PERFORM public.unpublish_content('site_settings', '1');
    RAISE EXCEPTION 'FAIL D0-1: unpublish_content(site_settings) must fail';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL D0-1: got %', v_caught_code; END IF;
  END;

  BEGIN
    PERFORM public.unpublish_content('personal_sections', v_hero_id::text);
    RAISE EXCEPTION 'FAIL D0-2: unpublish_content(personal_sections) must fail';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL D0-2: got %', v_caught_code; END IF;
  END;

  BEGIN
    PERFORM public.delete_content('personal_sections', v_hero_id::text);
    RAISE EXCEPTION 'FAIL D0-3: delete_content(personal_sections) must fail';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL D0-3: got %', v_caught_code; END IF;
  END;

  RESET ROLE;

  -- B. Verify trigger null-safety: setting published_section_key = NULL or is_visible = false on live core row fails
  BEGIN
    UPDATE public.personal_sections SET published_section_key = NULL WHERE id = v_hero_id;
    RAISE EXCEPTION 'FAIL D0-NULL-1: setting published_section_key = NULL on published core section must fail';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL D0-NULL-1: got %', v_caught_code; END IF;
  END;

  BEGIN
    UPDATE public.site_settings SET is_visible = false WHERE id = 1;
    RAISE EXCEPTION 'FAIL D0-NULL-2: site_settings.is_visible = false must fail';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL D0-NULL-2: got %', v_caught_code; END IF;
  END;

  -- C. Verify restore_revision preserves 004 missing-FK safety & mismatched core metadata guard
  INSERT INTO public.content_revisions (id, entity_type, entity_id, version_number, snapshot_json, metadata_snapshot, change_note, created_by)
  VALUES
    (v_bad_rev_id, 'personal_sections', v_hero_id::text, 99, v_valid_hero, '{"section_key":"about_hero"}'::jsonb, 'Tampered', v_admin_id),
    (v_good_rev_id, 'personal_sections', v_hero_id::text, 98, v_valid_hero, '{"section_key":"hero","sort_order":1,"is_visible":false}'::jsonb, 'Good', v_admin_id),
    (v_proj_rev_id, 'projects', v_proj_id::text, 1, '{"title":"Restored Proj"}'::jsonb, jsonb_build_object('slug', 'd0-disposable-proj', 'category_id', gen_random_uuid()), 'Deleted FK metadata', v_admin_id);

  BEGIN
    PERFORM public.restore_revision(v_bad_rev_id);
    RAISE EXCEPTION 'FAIL D0-REV-1: tampered core metadata must fail';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL D0-REV-1: got %', v_caught_code; END IF;
  END;

  v_res := public.restore_revision(v_good_rev_id);
  IF v_res->>'loaded_into' <> 'draft' THEN
    RAISE EXCEPTION 'FAIL D0-REV-2: restore_revision payload contract broken';
  END IF;

  -- Project restore with deleted category UUID degrades category_id to NULL cleanly (004 parity)
  v_res := public.restore_revision(v_proj_rev_id);
  IF NOT EXISTS (SELECT 1 FROM public.projects WHERE id = v_proj_id AND category_id IS NULL) THEN
    RAISE EXCEPTION 'FAIL D0-REV-3: restore_revision missing category FK degradation failed';
  END IF;

  -- Non-core full unpublish -> archive -> delete still succeeds
  PERFORM public.unpublish_content('projects', v_proj_id::text);
  PERFORM public.archive_content('projects', v_proj_id::text, 'Retired');
  PERFORM public.delete_content('projects', v_proj_id::text);
  PERFORM public.unpublish_content('project_categories', v_deleted_cat_id::text);
  PERFORM public.delete_content('project_categories', v_deleted_cat_id::text);

  -- Verify public/anon/authenticated have zero EXECUTE on internal helpers or write RPCs without MFA
  IF pg_catalog.has_function_privilege('public', 'public.unpublish_content(text, text)', 'EXECUTE')
     OR pg_catalog.has_function_privilege('anon', 'public.restore_revision(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL D0-PRIV-1: unexpected PUBLIC/anon EXECUTE grant found';
  END IF;

  RAISE NOTICE 'D0_SAFEGUARDS_PASS: All hardened D.0 assertions verified (including authenticated draft edits & full seeded compatibility).';
END $$;

ROLLBACK;
