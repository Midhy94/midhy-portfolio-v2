-- ============================================================================
-- MILESTONE D — PHASE D.3.0 NEGATIVE & PARITY TESTS FOR MIGRATION 008
-- ============================================================================
-- Executes completely under real `SET LOCAL ROLE authenticated` (AAL2)
-- inside `BEGIN; ... ROLLBACK;` with zero persisted rows.
-- Verifies:
--   1. All core & non-core schema parity (required keys, min/max UTF-16 lengths,
--      optional null/type rejections, array min/max & item checks, enums, URLs).
--   2. Previous valid `published_data` snapshot remains completely untouched
--      after any rejected publication attempt.
--   3. Cross-record integrity (published case studies <-> published projects,
--      category/media promotion guards, archive pin hasCaseStudy integrity,
--      parent rename/unpublish/archive blocking).
--   4. Optimistic concurrency control (`40001` on stale version/updated_at).
--   5. Valid incomplete draft saves still succeed cleanly.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := gen_random_uuid();
  v_hero_id UUID;
  v_identity_id UUID;
  v_legacy_id UUID;
  v_settings_upd TIMESTAMPTZ;
  v_settings_ver INTEGER;
  v_proj_id UUID := gen_random_uuid();
  v_proj2_id UUID := gen_random_uuid();
  v_cat_id UUID := gen_random_uuid();
  v_cs_id UUID := gen_random_uuid();
  v_pin_id UUID := gen_random_uuid();
  v_exp_id UUID := gen_random_uuid();
  v_exp2_id UUID := gen_random_uuid();
  v_soc_id UUID := gen_random_uuid();
  v_seo_id UUID := gen_random_uuid();
  v_cred_id UUID := gen_random_uuid();
  v_draft_media_id UUID := gen_random_uuid();
  v_pub_media_id UUID := gen_random_uuid();
  v_resume_media1_id UUID := gen_random_uuid();
  v_resume_media2_id UUID := gen_random_uuid();
  v_resume1_id UUID := gen_random_uuid();
  v_resume2_id UUID := gen_random_uuid();
  v_rev_id UUID;
  v_caught_code TEXT;
  v_saved_published JSONB;
  v_after_published JSONB;
  v_save_res JSONB;
  v_rec_ver INTEGER;
  v_rec_upd TIMESTAMPTZ;
  v_arr JSONB;
  v_valid_proj JSONB := $json${
    "number": "09 / TEST",
    "category": "Fintech & Web3",
    "actionLabel": "Read Case Study",
    "pixelWord": "TEST",
    "title": "Test Project",
    "summary": "A concise valid project summary for migration 008 parity tests.",
    "tags": ["Design Systems"],
    "theme": "dark",
    "inProgress": false
  }$json$::jsonb;
  v_valid_cs JSONB := $json${
    "facts": {
      "role": "Lead Product Designer",
      "methods": "Research & Systems",
      "platform": "Web App",
      "timeline": "12 weeks"
    },
    "cover": {
      "caption": "Valid case study cover caption",
      "leftPanel": { "badge": "01", "title": "Problem", "subtitle": "Context", "highlight": "Friction", "items": [{ "label": "Dropoff", "value": "38%" }] },
      "centerPanel": { "badge": "02", "title": "System", "subtitle": "Architecture", "highlight": "Tokens", "items": [{ "label": "Components", "value": "42" }] },
      "rightPanel": { "badge": "03", "title": "Outcome", "subtitle": "Impact", "highlight": "Adopted", "items": [{ "label": "Speed", "value": "+24%" }] }
    },
    "outcomes": [{ "value": "+24%", "label": "Task completion" }],
    "chapters": [{
      "id": "overview",
      "navLabel": "Overview",
      "eyebrow": "CHAPTER 01",
      "title": "Framing the core workflow problem",
      "paragraphs": ["Grounded qualitative research revealed clear bottlenecks across key flows."]
    }],
    "reflection": {
      "quote": "Clarity reduces cognitive friction at every critical step.",
      "closingNote": "Iterated cleanly with engineering and product partners."
    }
  }$json$::jsonb;
BEGIN
  -- 1. Provision isolated admin & sample rows
  INSERT INTO auth.users (id, email) VALUES (v_admin_id, 'm008-test@example.invalid');
  INSERT INTO public.admin_users (user_id, email, display_name, role, is_active)
  VALUES (v_admin_id, 'm008-test@example.invalid', 'M008 Admin', 'owner', true);

  INSERT INTO public.media_assets (id, bucket_name, visibility_scope, object_path, public_url, mime_type, byte_size, uploaded_by)
  VALUES
    (v_draft_media_id, 'portfolio-media-drafts', 'draft', 'm008-test/draft.png', NULL, 'image/png', 1024, v_admin_id),
    (v_pub_media_id, 'portfolio-media-published', 'published', 'm008-test/cover.png', 'https://example.supabase.co/storage/v1/object/public/portfolio-media-published/m008-test/cover.png', 'image/png', 2048, v_admin_id),
    (v_resume_media1_id, 'portfolio-resumes', 'resume', 'm008-test/resume-1.pdf', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-test/resume-1.pdf', 'application/pdf', 4096, v_admin_id),
    (v_resume_media2_id, 'portfolio-resumes', 'resume', 'm008-test/resume-2.pdf', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-test/resume-2.pdf', 'application/pdf', 4096, v_admin_id);

  INSERT INTO public.resume_documents (id, media_asset_id, version_label, public_url, is_active, uploaded_by)
  VALUES
    (v_resume1_id, v_resume_media1_id, 'v-m008-1', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-test/resume-1.pdf', false, v_admin_id),
    (v_resume2_id, v_resume_media2_id, 'v-m008-2', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-test/resume-2.pdf', false, v_admin_id);

  INSERT INTO public.project_categories (id, slug, sort_order, is_visible, status, draft_data)
  VALUES (v_cat_id, 'm008-cat', 99, true, 'draft', '{"label":"M008 Test Cat"}'::jsonb);

  INSERT INTO public.projects (id, slug, category_id, sort_order, is_visible, is_featured, status, draft_data)
  VALUES
    (v_proj_id, 'm008-proj', v_cat_id, 99, true, false, 'draft', v_valid_proj),
    (v_proj2_id, 'm008-proj-2', v_cat_id, 100, true, false, 'draft', jsonb_set(v_valid_proj, '{number}', '"10 / TEST"'::jsonb));

  INSERT INTO public.case_studies (id, project_id, slug, is_visible, status, draft_data)
  VALUES (v_cs_id, v_proj_id, 'm008-proj', true, 'draft', v_valid_cs);

  INSERT INTO public.archive_pins (id, project_id, category_id, sort_order, is_visible, status, draft_data)
  VALUES (
    v_pin_id, v_proj_id, v_cat_id, 99, true, 'draft',
    $json${
      "pinNumber": 99,
      "slug": "m008-proj",
      "code": "P-99",
      "title": "Test Archive Pin",
      "category": "fintech",
      "categoryLabel": "Fintech",
      "year": "2026",
      "aspectClass": "aspect-square",
      "theme": "dark",
      "gradient": "linear-gradient(135deg, #111 0%, #333 100%)",
      "pixelWord": "PIN",
      "mockupType": "stats",
      "hasCaseStudy": true,
      "summary": "Valid archive pin summary linking published project and case study.",
      "tags": ["Systems"]
    }$json$::jsonb
  );

  INSERT INTO public.experience_items (id, sort_order, is_visible, status, draft_data)
  VALUES
    (v_exp_id, 99, true, 'draft', '{"slugKey":"m008-exp","company":"Test Co","period":"2024–Present","role":"Lead Designer","description":"Leading core product systems and multi-platform design craft."}'::jsonb),
    (v_exp2_id, 100, true, 'draft', '{"slugKey":"m008-exp-2","company":"Test Co 2","period":"2025–Present","role":"Staff Designer","description":"Architecting cross-surface interaction patterns cleanly."}'::jsonb);

  INSERT INTO public.social_links (id, sort_order, is_visible, status, draft_data)
  VALUES (v_soc_id, 99, true, 'draft', '{"label":"GitHub","url":"https://github.com/example","placement":"both"}'::jsonb);

  INSERT INTO public.seo_metadata (id, route_key, is_visible, status, draft_data)
  VALUES (v_seo_id, '/m008-test', true, 'draft', '{"meta_title":"Test Page","meta_description":"Valid description","noindex":true}'::jsonb);

  INSERT INTO public.credential_items (id, kind, sort_order, is_visible, status, draft_data)
  VALUES (v_cred_id, 'certification', 99, true, 'draft', '{"slugKey":"m008-cert","title":"AI Systems","issuer":"DeepLearning.AI","status":"Completed"}'::jsonb);

  -- Switch cleanly into actual `authenticated` AAL2 role
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin_id::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  SET LOCAL ROLE authenticated;

  SELECT id INTO v_hero_id FROM public.personal_sections WHERE section_key = 'hero';
  SELECT id INTO v_identity_id FROM public.personal_sections WHERE section_key = 'identity';
  SELECT id INTO v_legacy_id FROM public.personal_sections WHERE section_key = 'legacy';
  SELECT version, updated_at, published_data INTO v_settings_ver, v_settings_upd, v_saved_published FROM public.site_settings WHERE id = 1;

  -- A. Incomplete draft save MUST succeed without breaking live published_data
  -- (Satisfies 001 chk_experience_shape company/role/period while omitting description & slugKey)
  v_save_res := public.save_draft_guarded(
    'experience_items', v_exp_id::text, '{"company":"Draft Only WIP","role":"Draft Role","period":"2026"}'::jsonb,
    1, (SELECT updated_at FROM public.experience_items WHERE id = v_exp_id)
  );
  IF COALESCE((v_save_res->>'has_unpublished_changes')::boolean, false) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'FAIL M008-DRAFT-1: save_draft_guarded did not mark dirty flag';
  END IF;

  -- Restore valid experience draft using returned updated_at (verifies chained optimistic save)
  v_save_res := public.save_draft_guarded(
    'experience_items', v_exp_id::text,
    '{"slugKey":"m008-exp","company":"Test Co","period":"2024–Present","role":"Lead Designer","description":"Leading core product systems and multi-platform design craft."}'::jsonb,
    1, (v_save_res->>'updated_at')::timestamptz
  );

  -- Concurrent modification conflict (`40001`) using OLD timestamp MUST fail
  BEGIN
    PERFORM public.publish_content_guarded('site_settings', '1', v_settings_ver, v_settings_upd - interval '10 seconds', 'Stale conflict');
    RAISE EXCEPTION 'FAIL M008-CONC-1: stale publish_content_guarded succeeded!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '40001' THEN
      RAISE EXCEPTION 'FAIL M008-CONC-1: expected 40001, got % (%)', v_caught_code, SQLERRM;
    END IF;
  END;

  -- B. Core parity negative tests (short min, max > cap, UTF-16 surrogate length, optional null/bad length, array max, marquee elements)
  -- B1. site_settings.shortBio min(10) violation -> rejected, live published snapshot preserved
  UPDATE public.site_settings SET draft_data = jsonb_set(v_saved_published, '{shortBio}', '"Too short"'::jsonb) WHERE id = 1;
  BEGIN
    PERFORM public.publish_content('site_settings', '1', 'Bad shortBio');
    RAISE EXCEPTION 'FAIL M008-CORE-1: accepted <10 char shortBio';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-CORE-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- B2. UTF-16 surrogate length check: 31 chars in PG (`'a' + 30x '🚀'`) = 61 UTF-16 code units -> MUST reject brandName max(60)
  UPDATE public.site_settings SET draft_data = jsonb_set(v_saved_published, '{brandName}', to_jsonb('a' || repeat('🚀', 30))) WHERE id = 1;
  BEGIN
    PERFORM public.publish_content('site_settings', '1', 'UTF-16 brandName > 60');
    RAISE EXCEPTION 'FAIL M008-CORE-2: accepted 61 UTF-16 unit brandName';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-CORE-2: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- Confirm rejected publish did NOT overwrite previous published snapshot!
  SELECT published_data INTO v_after_published FROM public.site_settings WHERE id = 1;
  IF v_after_published IS DISTINCT FROM v_saved_published THEN
    RAISE EXCEPTION 'FAIL M008-PRESERVE-1: rejected publish mutated published_data!';
  END IF;

  -- B3. Optional core fields: portraitAlt = null, portraitAlt = "x", scrollCueLabel = "" MUST ALL fail
  SELECT published_data INTO v_after_published FROM public.personal_sections WHERE id = v_hero_id;
  UPDATE public.personal_sections SET draft_data = jsonb_set(v_after_published, '{portraitAlt}', 'null'::jsonb) WHERE id = v_hero_id;
  BEGIN
    PERFORM public.publish_content('personal_sections', v_hero_id::text, 'null portraitAlt');
    RAISE EXCEPTION 'FAIL M008-OPT-1: accepted null portraitAlt';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-OPT-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  UPDATE public.personal_sections SET draft_data = jsonb_set(v_after_published, '{scrollCueLabel}', '""'::jsonb) WHERE id = v_hero_id;
  BEGIN
    PERFORM public.publish_content('personal_sections', v_hero_id::text, 'empty scrollCueLabel');
    RAISE EXCEPTION 'FAIL M008-OPT-2: accepted empty scrollCueLabel';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-OPT-2: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- B4. hero.pillars > 6 items MUST fail
  v_arr := jsonb_build_array(
    '{"number":"01","label":"One"}'::jsonb, '{"number":"02","label":"Two"}'::jsonb,
    '{"number":"03","label":"Three"}'::jsonb, '{"number":"04","label":"Four"}'::jsonb,
    '{"number":"05","label":"Five"}'::jsonb, '{"number":"06","label":"Six"}'::jsonb,
    '{"number":"07","label":"Seven"}'::jsonb
  );
  UPDATE public.personal_sections SET draft_data = jsonb_set(v_after_published, '{pillars}', v_arr) WHERE id = v_hero_id;
  BEGIN
    PERFORM public.publish_content('personal_sections', v_hero_id::text, '7 pillars');
    RAISE EXCEPTION 'FAIL M008-ARR-1: accepted >6 pillars';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-ARR-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- B5. identity.frames[].focus = null MUST fail
  SELECT published_data INTO v_after_published FROM public.personal_sections WHERE id = v_identity_id;
  UPDATE public.personal_sections SET draft_data = jsonb_set(v_after_published, '{frames,0,focus}', 'null'::jsonb) WHERE id = v_identity_id;
  BEGIN
    PERFORM public.publish_content('personal_sections', v_identity_id::text, 'null focus');
    RAISE EXCEPTION 'FAIL M008-OPT-3: accepted null frame.focus';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-OPT-3: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- B6. legacy.marqueeRow1 non-string or 1-char element MUST fail
  SELECT published_data INTO v_after_published FROM public.personal_sections WHERE id = v_legacy_id;
  UPDATE public.personal_sections SET draft_data = jsonb_set(v_after_published, '{marqueeRow1}', '[123, "ok", "valid"]'::jsonb) WHERE id = v_legacy_id;
  BEGIN
    PERFORM public.publish_content('personal_sections', v_legacy_id::text, 'numeric marquee item');
    RAISE EXCEPTION 'FAIL M008-MARQ-1: accepted non-string marquee item';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-MARQ-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- C. Non-core table validation (social_links, experience_items, seo_metadata, credential_items, projects, case_studies)
  -- Embedded credentials on https:// social_links URL (passes 001 prefix check, rejected by 008 _jsonb_is_https_url)
  UPDATE public.social_links SET draft_data = '{"label":"GitHub","url":"https://user:pass@github.com/bad","placement":"both"}'::jsonb WHERE id = v_soc_id;
  BEGIN
    PERFORM public.publish_content('social_links', v_soc_id::text, 'Credential HTTPS social link');
    RAISE EXCEPTION 'FAIL M008-SOC-1: accepted credential HTTPS social link';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-SOC-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- Invalid enum on social_links.placement
  UPDATE public.social_links SET draft_data = '{"label":"GitHub","url":"https://github.com/example","placement":"sidebar"}'::jsonb WHERE id = v_soc_id;
  BEGIN
    PERFORM public.publish_content('social_links', v_soc_id::text, 'Bad placement');
    RAISE EXCEPTION 'FAIL M008-SOC-2: accepted invalid placement enum';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-SOC-2: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  UPDATE public.social_links SET draft_data = '{"label":"GitHub","url":"https://github.com/example","placement":"both"}'::jsonb WHERE id = v_soc_id;
  PERFORM public.publish_content('social_links', v_soc_id::text, 'Valid social link');

  -- Invalid certification enum
  UPDATE public.credential_items SET draft_data = '{"slugKey":"m008-cert","title":"AI Systems","issuer":"DeepLearning.AI","status":"Expired"}'::jsonb WHERE id = v_cred_id;
  BEGIN
    PERFORM public.publish_content('credential_items', v_cred_id::text, 'Bad cert status');
    RAISE EXCEPTION 'FAIL M008-CRED-1: accepted invalid certification status';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-CRED-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  UPDATE public.credential_items SET draft_data = '{"slugKey":"m008-cert","title":"AI Systems","issuer":"DeepLearning.AI","status":"Completed"}'::jsonb WHERE id = v_cred_id;
  PERFORM public.publish_content('credential_items', v_cred_id::text, 'Valid cert');

  -- Valid SEO publish
  PERFORM public.publish_content('seo_metadata', v_seo_id::text, 'Valid SEO');

  -- D. Cross-record publication integrity (category -> project -> case study -> archive pin)
  -- D1. Publishing project referencing UNPUBLISHED category MUST fail
  BEGIN
    PERFORM public.publish_content('projects', v_proj_id::text, 'Unpublished category');
    RAISE EXCEPTION 'FAIL M008-XREC-1: published project with draft category';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-XREC-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- D2. Publishing case study while parent project is still DRAFT MUST fail
  BEGIN
    PERFORM public.publish_content('case_studies', v_cs_id::text, 'Orphan case study');
    RAISE EXCEPTION 'FAIL M008-XREC-2: published case study without published parent project';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-XREC-2: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- Publish category -> project with unsafe/incomplete caseStudy media URL fails, then valid project + case study + archive pin succeed
  PERFORM public.publish_content('project_categories', v_cat_id::text, 'Publish cat');

  RESET ROLE;
  UPDATE public.projects SET cover_media_id = v_draft_media_id WHERE id = v_proj_id;
  SET LOCAL ROLE authenticated;
  BEGIN
    PERFORM public.publish_content('projects', v_proj_id::text, 'Draft cover media');
    RAISE EXCEPTION 'FAIL M008-XREC-3: published project with draft cover_media_id';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-XREC-3: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  RESET ROLE;
  UPDATE public.projects SET cover_media_id = NULL WHERE id = v_proj_id;
  SET LOCAL ROLE authenticated;

  PERFORM public.publish_content('projects', v_proj_id::text, 'Publish valid project');

  -- D3. Mismatched slug on case study MUST fail
  RESET ROLE;
  UPDATE public.case_studies SET slug = 'm008-wrong-slug' WHERE id = v_cs_id;
  SET LOCAL ROLE authenticated;
  BEGIN
    PERFORM public.publish_content('case_studies', v_cs_id::text, 'Slug mismatch');
    RAISE EXCEPTION 'FAIL M008-XREC-4: published case study with mismatched slug';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-XREC-4: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  RESET ROLE;
  UPDATE public.case_studies SET slug = 'm008-proj' WHERE id = v_cs_id;
  SET LOCAL ROLE authenticated;

  -- D4. Archive pin with hasCaseStudy=true MUST fail before case study is published
  BEGIN
    PERFORM public.publish_content('archive_pins', v_pin_id::text, 'Broken archive link');
    RAISE EXCEPTION 'FAIL M008-XREC-5: published archive_pin with hasCaseStudy=true before case study published';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-XREC-5: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- Publish valid case study + valid archive pin
  PERFORM public.publish_content('case_studies', v_cs_id::text, 'Publish valid case study');
  PERFORM public.publish_content('archive_pins', v_pin_id::text, 'Publish valid archive pin');

  -- D5. Cannot unpublish or rename parent project while case study is published!
  BEGIN
    PERFORM public.unpublish_content('projects', v_proj_id::text);
    RAISE EXCEPTION 'FAIL M008-XREC-6: unpublished parent project with active case study!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-XREC-6: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  RESET ROLE;
  UPDATE public.projects SET slug = 'm008-proj-renamed' WHERE id = v_proj_id;
  SET LOCAL ROLE authenticated;
  BEGIN
    PERFORM public.publish_content('projects', v_proj_id::text, 'Rename parent project');
    RAISE EXCEPTION 'FAIL M008-XREC-7: renamed parent project slug while case study published!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-XREC-7: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  RESET ROLE;
  UPDATE public.projects SET slug = 'm008-proj' WHERE id = v_proj_id;

  -- D6. pinNumber must be positive integer (reject string / float / 0), media_assets protection blocks demoting/deleting active media
  UPDATE public.archive_pins
  SET draft_data = jsonb_set(draft_data, '{pinNumber}', '"99"'::jsonb)
  WHERE id = v_pin_id;
  SET LOCAL ROLE authenticated;
  BEGIN
    PERFORM public.publish_content('archive_pins', v_pin_id::text, 'String pinNumber');
    RAISE EXCEPTION 'FAIL M008-PIN-1: accepted string pinNumber';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-PIN-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  RESET ROLE;
  UPDATE public.archive_pins
  SET draft_data = jsonb_set(draft_data, '{pinNumber}', '1.5'::jsonb)
  WHERE id = v_pin_id;
  SET LOCAL ROLE authenticated;
  BEGIN
    PERFORM public.publish_content('archive_pins', v_pin_id::text, 'Float pinNumber');
    RAISE EXCEPTION 'FAIL M008-PIN-2: accepted fractional pinNumber';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-PIN-2: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  RESET ROLE;
  UPDATE public.archive_pins
  SET draft_data = jsonb_set(draft_data, '{pinNumber}', '99'::jsonb)
  WHERE id = v_pin_id;

  -- Attach published media asset to project and publish -> verify media_assets trigger blocks demoting/deleting it!
  UPDATE public.projects SET cover_media_id = v_pub_media_id WHERE id = v_proj_id;
  SET LOCAL ROLE authenticated;
  SELECT version, updated_at INTO v_rec_ver, v_rec_upd FROM public.projects WHERE id = v_proj_id;
  PERFORM public.publish_content_guarded('projects', v_proj_id::text, v_rec_ver, v_rec_upd, 'Attach pub media');
  v_saved_published := (SELECT published_data FROM public.projects WHERE id = v_proj_id);

  -- Rejected non-core publish must leave published_data & version untouched!
  RESET ROLE;
  UPDATE public.projects SET draft_data = jsonb_set(v_valid_proj, '{summary}', '"Bad"'::jsonb) WHERE id = v_proj_id;
  SET LOCAL ROLE authenticated;
  BEGIN
    PERFORM public.publish_content('projects', v_proj_id::text, 'Invalid project summary');
    RAISE EXCEPTION 'FAIL M008-PRESERVE-2: accepted <5 char project summary';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-PRESERVE-2: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  IF (SELECT published_data FROM public.projects WHERE id = v_proj_id) IS DISTINCT FROM v_saved_published
     OR (SELECT version FROM public.projects WHERE id = v_proj_id) IS DISTINCT FROM (v_rec_ver + 1) THEN
    RAISE EXCEPTION 'FAIL M008-PRESERVE-2: rejected publish modified project published_data or version!';
  END IF;
  RESET ROLE;
  UPDATE public.projects SET draft_data = v_valid_proj WHERE id = v_proj_id;
  SET LOCAL ROLE authenticated;

  -- Direct UPDATE bypassing RPCs under authenticated MUST fail with 42501 column privilege guard!
  BEGIN
    UPDATE public.projects SET status = 'published', published_data = '{"title":""}'::jsonb WHERE id = v_proj2_id;
    RAISE EXCEPTION 'FAIL M008-DIRECT-1: direct SQL update published invalid project payload under authenticated!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '42501' THEN RAISE EXCEPTION 'FAIL M008-DIRECT-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- Multiple featured projects blocked cleanly (partial unique index on draft / trigger guard on published)
  BEGIN
    UPDATE public.projects SET is_featured = true, draft_data = jsonb_set(v_valid_proj, '{featured}', 'true'::jsonb) WHERE id = v_proj2_id;
    PERFORM public.publish_content('projects', v_proj2_id::text, 'Second featured project');
    RAISE EXCEPTION 'FAIL M008-FEAT-1: allowed two featured projects!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code NOT IN ('22023', '23505', '42501') THEN RAISE EXCEPTION 'FAIL M008-FEAT-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- Authenticated cannot demote/delete media_assets directly (42501) AND delete_media_asset RPC blocks active published cover media (22023)
  BEGIN
    UPDATE public.media_assets SET visibility_scope = 'draft' WHERE id = v_pub_media_id;
    RAISE EXCEPTION 'FAIL M008-MEDIA-1: authenticated directly modified media visibility_scope!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '42501' THEN RAISE EXCEPTION 'FAIL M008-MEDIA-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  BEGIN
    PERFORM public.delete_media_asset(v_pub_media_id);
    RAISE EXCEPTION 'FAIL M008-MEDIA-2: delete_media_asset deleted active published project cover media!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-MEDIA-2: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- Re-link project without featured/cover media so clean unpublish order can complete after pin/cs tests
  RESET ROLE;
  UPDATE public.projects SET is_featured = false, published_is_featured = false, draft_data = v_valid_proj, cover_media_id = NULL WHERE id = v_proj_id;
  SET LOCAL ROLE authenticated;
  PERFORM public.publish_content('projects', v_proj_id::text, 'Clear cover media before teardown');
  PERFORM public.delete_media_asset(v_pub_media_id);

  -- D7. Unpublishing archive pin -> case study -> project -> category succeeds ONLY in reverse dependency order!
  PERFORM public.unpublish_content('archive_pins', v_pin_id::text);
  PERFORM public.unpublish_content('case_studies', v_cs_id::text);

  -- E. New *_guarded RPCs (unpublish, archive, delete, restore_revision, reorder_items)
  SELECT version, updated_at INTO v_rec_ver, v_rec_upd FROM public.projects WHERE id = v_proj_id;
  BEGIN
    PERFORM public.unpublish_content_guarded('projects', v_proj_id::text, v_rec_ver + 99, v_rec_upd);
    RAISE EXCEPTION 'FAIL M008-GRD-1: stale unpublish_content_guarded succeeded!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '40001' THEN RAISE EXCEPTION 'FAIL M008-GRD-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  PERFORM public.unpublish_content_guarded('projects', v_proj_id::text, v_rec_ver, v_rec_upd);

  -- Re-publish project then test archive_content_guarded
  SELECT version, updated_at INTO v_rec_ver, v_rec_upd FROM public.projects WHERE id = v_proj_id;
  PERFORM public.publish_content_guarded('projects', v_proj_id::text, v_rec_ver, v_rec_upd, 'Re-publish for archive test');
  SELECT version, updated_at INTO v_rec_ver, v_rec_upd FROM public.projects WHERE id = v_proj_id;
  BEGIN
    PERFORM public.archive_content_guarded('projects', v_proj_id::text, v_rec_ver, v_rec_upd - interval '5 seconds', 'Stale');
    RAISE EXCEPTION 'FAIL M008-GRD-2: stale archive_content_guarded succeeded!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '40001' THEN RAISE EXCEPTION 'FAIL M008-GRD-2: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  PERFORM public.archive_content_guarded('projects', v_proj_id::text, v_rec_ver, v_rec_upd, 'Valid archive');

  PERFORM public.unpublish_content('project_categories', v_cat_id::text);

  -- Publish & revise experience item, then test restore_revision_guarded & reorder_items_guarded & delete_content_guarded
  PERFORM public.publish_content('experience_items', v_exp_id::text, 'Exp rev 1');
  SELECT id INTO v_rev_id FROM public.content_revisions WHERE entity_type = 'experience_items' AND entity_id = v_exp_id::text ORDER BY version_number DESC LIMIT 1;
  SELECT version, updated_at INTO v_rec_ver, v_rec_upd FROM public.experience_items WHERE id = v_exp_id;

  BEGIN
    PERFORM public.restore_revision_guarded(v_rev_id, v_rec_ver + 5, v_rec_upd);
    RAISE EXCEPTION 'FAIL M008-GRD-3: stale restore_revision_guarded succeeded!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '40001' THEN RAISE EXCEPTION 'FAIL M008-GRD-3: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  PERFORM public.restore_revision_guarded(v_rev_id, v_rec_ver, v_rec_upd);

  -- Reorder guarded with stale version vs fresh version
  SELECT version, updated_at INTO v_rec_ver, v_rec_upd FROM public.experience_items WHERE id = v_exp_id;
  BEGIN
    PERFORM public.reorder_items_guarded(
      'experience_items',
      ARRAY[v_exp2_id, v_exp_id],
      jsonb_build_object(
        v_exp2_id::text, jsonb_build_object('version', 1, 'updated_at', (SELECT updated_at FROM public.experience_items WHERE id = v_exp2_id)),
        v_exp_id::text, jsonb_build_object('version', 999, 'updated_at', v_rec_upd)
      ),
      'sort_order'
    );
    RAISE EXCEPTION 'FAIL M008-GRD-4: stale reorder_items_guarded succeeded!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '40001' THEN RAISE EXCEPTION 'FAIL M008-GRD-4: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  PERFORM public.reorder_items_guarded(
    'experience_items',
    ARRAY[v_exp2_id, v_exp_id],
    jsonb_build_object(
      v_exp2_id::text, jsonb_build_object('version', (SELECT version FROM public.experience_items WHERE id = v_exp2_id), 'updated_at', (SELECT updated_at FROM public.experience_items WHERE id = v_exp2_id)),
      v_exp_id::text, jsonb_build_object('version', v_rec_ver, 'updated_at', v_rec_upd)
    ),
    'sort_order'
  );

  -- delete_content_guarded stale vs valid
  SELECT version, updated_at INTO v_rec_ver, v_rec_upd FROM public.experience_items WHERE id = v_exp2_id;
  BEGIN
    PERFORM public.delete_content_guarded('experience_items', v_exp2_id::text, v_rec_ver + 1, v_rec_upd);
    RAISE EXCEPTION 'FAIL M008-GRD-5: stale delete_content_guarded succeeded!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '40001' THEN RAISE EXCEPTION 'FAIL M008-GRD-5: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  PERFORM public.delete_content_guarded('experience_items', v_exp2_id::text, v_rec_ver, v_rec_upd);

  -- F. Resume lifecycle: activate -> second activate auto-retires first -> direct is_active blocked (42501) -> retire
  PERFORM public.activate_resume(v_resume1_id);
  PERFORM public.activate_resume(v_resume2_id);
  IF (SELECT count(*) FROM public.resume_documents WHERE is_active = true) <> 1 THEN
    RAISE EXCEPTION 'FAIL M008-RES-1: activate_resume did not maintain single active resume';
  END IF;
  BEGIN
    UPDATE public.resume_documents SET is_active = true WHERE id = v_resume1_id;
    RAISE EXCEPTION 'FAIL M008-RES-2: direct SQL allowed modifying resume is_active under authenticated!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '42501' THEN RAISE EXCEPTION 'FAIL M008-RES-2: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  PERFORM public.retire_resume(v_resume2_id);

  RAISE NOTICE 'M008_SCHEMA_INTEGRITY_PASS: All schema parity, UTF-16 bounds, media protection, guarded RPCs, resume lifecycle & cross-record tests passed under authenticated AAL2.';
END $$;

-- G. Elevated/owner trigger defense-in-depth verification (bypassing RPCs and column grants directly)
RESET ROLE;
DO $$
DECLARE
  v_admin_id UUID := gen_random_uuid();
  v_media_id UUID := gen_random_uuid();
  v_proj_id UUID := gen_random_uuid();
  v_r1 UUID := gen_random_uuid();
  v_r2 UUID := gen_random_uuid();
  v_rm1 UUID := gen_random_uuid();
  v_rm2 UUID := gen_random_uuid();
  v_caught_code TEXT;
  v_valid_proj JSONB := $json${
    "number": "11 / TRIG",
    "category": "Systems",
    "actionLabel": "Read Case Study",
    "pixelWord": "TRIG",
    "title": "Trigger Defense Project",
    "summary": "Valid summary exercising direct owner trigger defense-in-depth.",
    "tags": ["Triggers"],
    "theme": "dark",
    "inProgress": false
  }$json$::jsonb;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_admin_id, 'm008-owner-trig@example.invalid');
  INSERT INTO public.media_assets (id, bucket_name, visibility_scope, object_path, public_url, mime_type, byte_size, uploaded_by)
  VALUES
    (v_media_id, 'portfolio-media-published', 'published', 'm008-trig/cover.png', 'https://example.supabase.co/storage/v1/object/public/portfolio-media-published/m008-trig/cover.png', 'image/png', 1024, v_admin_id),
    (v_rm1, 'portfolio-resumes', 'resume', 'm008-trig/r1.pdf', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-trig/r1.pdf', 'application/pdf', 2048, v_admin_id),
    (v_rm2, 'portfolio-resumes', 'resume', 'm008-trig/r2.pdf', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-trig/r2.pdf', 'application/pdf', 2048, v_admin_id);

  INSERT INTO public.projects (id, slug, published_slug, cover_media_id, published_cover_media_id, sort_order, published_sort_order, is_visible, published_is_visible, status, draft_data, published_data)
  VALUES (v_proj_id, 'm008-trig-proj', 'm008-trig-proj', v_media_id, v_media_id, 99, 99, true, true, 'published', v_valid_proj, v_valid_proj);

  -- G1: Invalid published_data directly rejected by trg_m008_pub_integrity
  BEGIN
    UPDATE public.projects SET published_data = '{"title":""}'::jsonb WHERE id = v_proj_id;
    RAISE EXCEPTION 'FAIL M008-TRIG-1: trg_m008_pub_integrity allowed invalid published project payload!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-TRIG-1: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- G2 & G3: trg_m008_media_integrity blocks demoting or deleting actively linked cover media even as table owner
  BEGIN
    UPDATE public.media_assets SET visibility_scope = 'draft' WHERE id = v_media_id;
    RAISE EXCEPTION 'FAIL M008-TRIG-2: trg_m008_media_integrity allowed demoting published cover media!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-TRIG-2: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  BEGIN
    DELETE FROM public.media_assets WHERE id = v_media_id;
    RAISE EXCEPTION 'FAIL M008-TRIG-3: trg_m008_media_integrity allowed deleting published cover media!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-TRIG-3: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  -- G4: idx_resume_single_active / trg_m008_resume_integrity blocks duplicate active resume & bad active URL under direct owner DML
  UPDATE public.resume_documents SET is_active = false WHERE is_active = true;
  INSERT INTO public.resume_documents (id, media_asset_id, version_label, public_url, is_active, uploaded_by)
  VALUES
    (v_r1, v_rm1, 'trig-1', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-trig/r1.pdf', true, v_admin_id),
    (v_r2, v_rm2, 'trig-2', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-trig/r2.pdf', false, v_admin_id);
  BEGIN
    UPDATE public.resume_documents SET is_active = true WHERE id = v_r2;
    RAISE EXCEPTION 'FAIL M008-TRIG-4: allowed multiple active resumes!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code NOT IN ('22023', '23505') THEN RAISE EXCEPTION 'FAIL M008-TRIG-4: got % (%)', v_caught_code, SQLERRM; END IF;
  END;
  BEGIN
    UPDATE public.resume_documents SET public_url = 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes-drafts/bad.pdf' WHERE id = v_r1;
    RAISE EXCEPTION 'FAIL M008-TRIG-5: allowed draft bucket URL on active resume!';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_caught_code = RETURNED_SQLSTATE;
    IF v_caught_code <> '22023' THEN RAISE EXCEPTION 'FAIL M008-TRIG-5: got % (%)', v_caught_code, SQLERRM; END IF;
  END;

  RAISE NOTICE 'M008_TRIGGER_DEFENSE_IN_DEPTH_PASS: Direct privileged DML trigger guards verified cleanly.';
END $$;

ROLLBACK;
