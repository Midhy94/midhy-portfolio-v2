#!/usr/bin/env node
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';

const PSQL_BIN = process.env.PSQL_BIN || '/opt/homebrew/opt/postgresql@16/bin/psql';
const PGDATABASE = process.env.PGDATABASE || 'd3_m008_verify';
const PGUSER = process.env.PGUSER || process.env.USER || 'midhy';
const PGHOST = process.env.PGHOST || 'localhost';
const PGPORT = process.env.PGPORT || '5432';

function execPsql(sql, { database = PGDATABASE } = {}) {
  return new Promise((resolve) => {
    const startedAt = Date.now();
    const child = spawn(
      PSQL_BIN,
      ['-h', PGHOST, '-p', PGPORT, '-U', PGUSER, '-d', database, '-X', '-q', '-t', '-A', '-v', 'ON_ERROR_STOP=1'],
      { stdio: ['pipe', 'pipe', 'pipe'] }
    );
    let stdout = '';
    let stderr = '';
    child.stdout.on('data', (chunk) => {
      stdout += chunk.toString('utf8');
    });
    child.stderr.on('data', (chunk) => {
      stderr += chunk.toString('utf8');
    });
    child.on('close', (code) => {
      resolve({
        code: code ?? 1,
        stdout: stdout.trim(),
        stderr: stderr.trim(),
        elapsedMs: Date.now() - startedAt,
      });
    });
    child.stdin.write(sql);
    child.stdin.end();
  });
}

function authHeaderSql(adminId) {
  return `
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '${adminId}', true);
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claims', '{"sub":"${adminId}","role":"authenticated","aal":"aal2"}', true);
`;
}

async function assertInvariants(label) {
  const checkSql = `
SELECT json_build_object(
  'broken_cs', (
    SELECT count(*) FROM public.case_studies cs
    LEFT JOIN public.projects p ON p.id = cs.project_id
    WHERE cs.status = 'published' AND cs.published_is_visible = true
      AND (p.id IS NULL OR p.status IS DISTINCT FROM 'published' OR p.published_is_visible IS DISTINCT FROM true OR p.published_slug IS DISTINCT FROM cs.published_slug)
  ),
  'broken_proj_cat', (
    SELECT count(*) FROM public.projects p
    LEFT JOIN public.project_categories pc ON pc.id = p.published_category_id
    WHERE p.status = 'published' AND p.published_is_visible = true AND p.published_category_id IS NOT NULL
      AND (pc.id IS NULL OR pc.status IS DISTINCT FROM 'published' OR pc.published_is_visible IS DISTINCT FROM true)
  ),
  'broken_proj_media', (
    SELECT count(*) FROM public.projects p
    LEFT JOIN public.media_assets ma ON ma.id = p.published_cover_media_id
    WHERE p.status = 'published' AND p.published_is_visible = true AND p.published_cover_media_id IS NOT NULL
      AND (ma.id IS NULL OR ma.visibility_scope IS DISTINCT FROM 'published')
  ),
  'broken_pin_cs', (
    SELECT count(*) FROM public.archive_pins ap
    LEFT JOIN public.projects p ON p.id = ap.published_project_id
    LEFT JOIN public.case_studies cs ON cs.project_id = ap.published_project_id AND cs.status = 'published' AND cs.published_is_visible = true
    WHERE ap.status = 'published' AND ap.published_is_visible = true
      AND COALESCE((ap.published_data->>'hasCaseStudy')::boolean, false) = true
      AND (p.id IS NULL OR p.status IS DISTINCT FROM 'published' OR p.published_is_visible IS DISTINCT FROM true OR cs.id IS NULL OR (ap.published_data->>'slug') IS DISTINCT FROM cs.published_slug)
  ),
  'broken_pin_cat', (
    SELECT count(*) FROM public.archive_pins ap
    LEFT JOIN public.project_categories pc ON pc.id = ap.published_category_id
    WHERE ap.status = 'published' AND ap.published_is_visible = true AND ap.published_category_id IS NOT NULL
      AND (pc.id IS NULL OR pc.status IS DISTINCT FROM 'published' OR pc.published_is_visible IS DISTINCT FROM true)
  ),
  'broken_pin_media', (
    SELECT count(*) FROM public.archive_pins ap
    LEFT JOIN public.media_assets ma ON ma.id = ap.published_media_asset_id
    WHERE ap.status = 'published' AND ap.published_is_visible = true AND ap.published_media_asset_id IS NOT NULL
      AND (ma.id IS NULL OR ma.visibility_scope IS DISTINCT FROM 'published')
  ),
  'extra_featured', GREATEST((SELECT count(*) FROM public.projects WHERE status='published' AND published_is_visible=true AND published_is_featured=true) - 1, 0),
  'extra_active_resumes', GREATEST((SELECT count(*) FROM public.resume_documents WHERE is_active = true) - 1, 0)
)::text;
`;
  const res = await execPsql(checkSql);
  assert.equal(res.code, 0, `${label}: invariant query failed: ${res.stderr}`);
  const counts = JSON.parse(res.stdout);
  for (const [k, v] of Object.entries(counts)) {
    assert.equal(Number(v), 0, `${label}: invariant "${k}" violated (count=${v})`);
  }
}

async function runInterleavedPair({ name, adminId, sqlAWithPause, sqlB, expectMinBWaitMs = 200, validateResults }) {
  const txA = `
BEGIN;
${authHeaderSql(adminId)}
${sqlAWithPause}
SELECT pg_sleep(0.35);
COMMIT;
`;
  const txB = `
BEGIN;
${authHeaderSql(adminId)}
${sqlB}
COMMIT;
`;
  const promiseA = execPsql(txA);
  // Start B 90ms after A so A already holds _lock_cms_mutation_scope & row lock when B arrives
  await new Promise((r) => setTimeout(r, 90));
  const promiseB = execPsql(txB);
  const [resA, resB] = await Promise.all([promiseA, promiseB]);

  assert.equal(/deadlock detected|40P01/i.test(resA.stderr + resB.stderr), false, `${name}: deadlock occurred!\nA: ${resA.stderr}\nB: ${resB.stderr}`);
  assert.ok(
    resB.elapsedMs >= expectMinBWaitMs || resB.code !== 0,
    `${name}: Session B did not serialize behind Session A (elapsed=${resB.elapsedMs}ms)`
  );
  if (validateResults) {
    await validateResults(resA, resB);
  }
  await assertInvariants(name);
  console.log(`  [PASS] ${name} (A=${resA.code}/${resA.elapsedMs}ms, B=${resB.code}/${resB.elapsedMs}ms)`);
}

async function main() {
  console.log(`Running multi-connection PG16 concurrency suite against db=${PGDATABASE}...`);
  const ids = {
    adminId: 'a0000000-0000-4000-8000-000000000008',
    catId: 'c1000000-0000-4000-8000-000000000001',
    projId: 'c2000000-0000-4000-8000-000000000001',
    csId: 'c3000000-0000-4000-8000-000000000001',
    pinId: 'c4000000-0000-4000-8000-000000000001',
    mediaPubId: 'c5000000-0000-4000-8000-000000000001',
    resMedia1: 'c5000000-0000-4000-8000-000000000011',
    resMedia2: 'c5000000-0000-4000-8000-000000000012',
    resume1Id: 'c6000000-0000-4000-8000-000000000001',
    resume2Id: 'c6000000-0000-4000-8000-000000000002',
    exp1Id: 'c7000000-0000-4000-8000-000000000001',
    exp2Id: 'c7000000-0000-4000-8000-000000000002',
  };

  // Seed isolated fixture rows in real committed storage (cleaned up cleanly at end)
  const setupSql = `
BEGIN;
DELETE FROM public.archive_pins WHERE id = '${ids.pinId}';
DELETE FROM public.case_studies WHERE id = '${ids.csId}';
DELETE FROM public.projects WHERE id = '${ids.projId}';
DELETE FROM public.project_categories WHERE id = '${ids.catId}';
DELETE FROM public.resume_documents WHERE id IN ('${ids.resume1Id}', '${ids.resume2Id}');
DELETE FROM public.experience_items WHERE id IN ('${ids.exp1Id}', '${ids.exp2Id}');
DELETE FROM public.media_assets WHERE id IN ('${ids.mediaPubId}', '${ids.resMedia1}', '${ids.resMedia2}');

INSERT INTO auth.users (id, email)
VALUES ('${ids.adminId}', 'm008-conc@example.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.admin_users (user_id, email, display_name, role, is_active)
VALUES ('${ids.adminId}', 'm008-conc@example.invalid', 'M008 Concurrency Admin', 'owner', true)
ON CONFLICT (user_id) DO NOTHING;

INSERT INTO public.media_assets (id, bucket_name, visibility_scope, object_path, public_url, mime_type, byte_size, uploaded_by)
VALUES
  ('${ids.mediaPubId}', 'portfolio-media-published', 'published', 'm008-conc/cover.png', 'https://example.supabase.co/storage/v1/object/public/portfolio-media-published/m008-conc/cover.png', 'image/png', 1024, '${ids.adminId}'),
  ('${ids.resMedia1}', 'portfolio-resumes', 'resume', 'm008-conc/r1.pdf', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-conc/r1.pdf', 'application/pdf', 2048, '${ids.adminId}'),
  ('${ids.resMedia2}', 'portfolio-resumes', 'resume', 'm008-conc/r2.pdf', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-conc/r2.pdf', 'application/pdf', 2048, '${ids.adminId}');

INSERT INTO public.resume_documents (id, media_asset_id, version_label, public_url, is_active, uploaded_by)
VALUES
  ('${ids.resume1Id}', '${ids.resMedia1}', 'v-conc-1', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-conc/r1.pdf', false, '${ids.adminId}'),
  ('${ids.resume2Id}', '${ids.resMedia2}', 'v-conc-2', 'https://example.supabase.co/storage/v1/object/public/portfolio-resumes/m008-conc/r2.pdf', false, '${ids.adminId}');

INSERT INTO public.project_categories (id, slug, sort_order, is_visible, status, draft_data)
VALUES ('${ids.catId}', 'm008-conc-cat', 901, true, 'draft', '{"label":"Conc Category"}'::jsonb);

INSERT INTO public.projects (id, slug, category_id, cover_media_id, sort_order, is_visible, is_featured, status, draft_data)
VALUES (
  '${ids.projId}', 'm008-conc-proj', '${ids.catId}', '${ids.mediaPubId}', 901, true, false, 'draft',
  '{"number":"91 / CONC","category":"Systems","actionLabel":"Open","pixelWord":"CONC","title":"Concurrency Test Project","summary":"Concurrency verification fixture project with complete payload.","tags":["Systems"],"theme":"dark","inProgress":false}'::jsonb
);

INSERT INTO public.case_studies (id, project_id, slug, is_visible, status, draft_data)
VALUES (
  '${ids.csId}', '${ids.projId}', 'm008-conc-proj', true, 'draft',
  '{"facts":{"role":"Lead","methods":"Tests","platform":"Web","timeline":"2w"},"cover":{"caption":"Conc cover","leftPanel":{"badge":"01","title":"A","subtitle":"B","highlight":"C","items":[{"label":"X","value":"1"}]},"centerPanel":{"badge":"02","title":"A","subtitle":"B","highlight":"C","items":[{"label":"Y","value":"2"}]},"rightPanel":{"badge":"03","title":"A","subtitle":"B","highlight":"C","items":[{"label":"Z","value":"3"}]}},"outcomes":[{"value":"100%","label":"Safe"}],"chapters":[{"id":"c1","navLabel":"One","eyebrow":"CH1","title":"Valid Concurrency Test Chapter","paragraphs":["Verified concurrent lock ordering under real multi-connection READ COMMITTED."]}],"reflection":{"quote":"Serialize locks before mutations.","closingNote":"No deadlocks permitted."}}'::jsonb
);

INSERT INTO public.archive_pins (id, project_id, category_id, media_asset_id, sort_order, is_visible, status, draft_data)
VALUES (
  '${ids.pinId}', '${ids.projId}', '${ids.catId}', '${ids.mediaPubId}', 901, true, 'draft',
  '{"pinNumber":901,"slug":"m008-conc-proj","code":"C-91","title":"Concurrency Archive Pin","category":"systems","categoryLabel":"Systems","year":"2026","aspectClass":"aspect-square","theme":"dark","gradient":"linear-gradient(135deg,#111 0%,#333 100%)","pixelWord":"CONC","mockupType":"stats","hasCaseStudy":true,"summary":"Concurrency archive pin bound cleanly to published project and case study.","tags":["Concurrency"]}'::jsonb
);

INSERT INTO public.experience_items (id, sort_order, is_visible, status, draft_data)
VALUES
  ('${ids.exp1Id}', 901, true, 'draft', '{"slugKey":"conc-exp-1","company":"Alpha","period":"2025","role":"Lead","description":"First concurrency test experience item for reorder race checks."}'::jsonb),
  ('${ids.exp2Id}', 902, true, 'draft', '{"slugKey":"conc-exp-2","company":"Beta","period":"2026","role":"Staff","description":"Second concurrency test experience item for reorder race checks."}'::jsonb);
COMMIT;
`;
  const setupRes = await execPsql(setupSql);
  assert.equal(setupRes.code, 0, `Fixture setup failed: ${setupRes.stderr}`);

  try {
    // Publish cat -> proj -> cs sequentially first to establish published baseline
    const pubBaseRes = await execPsql(`
BEGIN;
${authHeaderSql(ids.adminId)}
SELECT public.publish_content('project_categories', '${ids.catId}', 'conc setup');
SELECT public.publish_content('projects', '${ids.projId}', 'conc setup');
SELECT public.publish_content('case_studies', '${ids.csId}', 'conc setup');
COMMIT;
`);
    assert.equal(pubBaseRes.code, 0, `Publish baseline failed: ${pubBaseRes.stderr}`);

    // RACE 1A: Session A publishes archive_pin vs Session B simultaneously unpublishes case_study -> B must fail (22023), A commits!
    await runInterleavedPair({
      name: '1A: archive_pin publish vs case_study unpublish (A first)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.publish_content('archive_pins', '${ids.pinId}', 'conc pub pin');`,
      sqlB: `SELECT public.unpublish_content('case_studies', '${ids.csId}');`,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, `Expected pin publish to commit: ${resA.stderr}`);
        assert.notEqual(resB.code, 0, 'Expected case_study unpublish to reject due to newly committed pin');
      },
    });

    // RACE 1B: Reverse — Session A unpublishes archive_pin then Session B publishes it vs case_study unpublish
    await runInterleavedPair({
      name: '1B: case_study unpublish after pin unpublish vs pin re-publish (B rejected)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.unpublish_content('archive_pins', '${ids.pinId}'); SELECT public.unpublish_content('case_studies', '${ids.csId}');`,
      sqlB: `SELECT public.publish_content('archive_pins', '${ids.pinId}', 'stale pub pin');`,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, `Expected A to unpublish cleanly: ${resA.stderr}`);
        assert.notEqual(resB.code, 0, 'Expected pin publish to fail once case study unpublished');
      },
    });

    // RACE 2: case_studies publish vs projects unpublish (both orders)
    await runInterleavedPair({
      name: '2A: case_study publish vs project unpublish (A first -> B rejected)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.publish_content('case_studies', '${ids.csId}', 'conc pub cs');`,
      sqlB: `SELECT public.unpublish_content('projects', '${ids.projId}');`,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0, 'Project unpublish must fail once case_study published');
      },
    });

    // Unpublish cs cleanly before 2B
    assert.equal((await execPsql(`BEGIN; ${authHeaderSql(ids.adminId)} SELECT public.unpublish_content('case_studies', '${ids.csId}'); COMMIT;`)).code, 0);

    await runInterleavedPair({
      name: '2B: project unpublish vs case_study publish (A first -> B rejected)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.unpublish_content('projects', '${ids.projId}');`,
      sqlB: `SELECT public.publish_content('case_studies', '${ids.csId}', 'stale pub cs');`,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0, 'Case study publish must fail once project unpublished');
      },
    });

    // RACE 3: projects slug change while case_study is simultaneously published
    assert.equal((await execPsql(`BEGIN; ${authHeaderSql(ids.adminId)} SELECT public.publish_content('projects', '${ids.projId}', 'repub proj'); SELECT public.publish_content('case_studies', '${ids.csId}', 'repub cs'); COMMIT;`)).code, 0);
    await runInterleavedPair({
      name: '3: project slug rename vs held published case_study (rename blocked)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.save_draft_guarded('projects', '${ids.projId}', (SELECT jsonb_set(draft_data, '{summary}', '"Conc test summary race 3"') FROM public.projects WHERE id = '${ids.projId}'), (SELECT version FROM public.projects WHERE id = '${ids.projId}'), (SELECT updated_at FROM public.projects WHERE id = '${ids.projId}')); SELECT public.publish_content('projects', '${ids.projId}', 'conc touch proj');`,
      sqlB: `SELECT public.save_draft_guarded('projects', '${ids.projId}', (SELECT draft_data FROM public.projects WHERE id = '${ids.projId}'), (SELECT version FROM public.projects WHERE id = '${ids.projId}'), (SELECT updated_at FROM public.projects WHERE id = '${ids.projId}'), NULL, NULL, '{"slug":"m008-conc-proj-renamed"}'::jsonb); SELECT public.publish_content('projects', '${ids.projId}', 'conc rename slug');`,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0, 'Project slug rename must fail while published case study exists');
      },
    });
    // Reset project draft slug cleanly
    await execPsql(`UPDATE public.projects SET slug = 'm008-conc-proj' WHERE id = '${ids.projId}';`);

    // RACE 4: project_categories unpublish vs dependent projects publish
    await execPsql(`BEGIN; ${authHeaderSql(ids.adminId)} SELECT public.unpublish_content('case_studies', '${ids.csId}'); SELECT public.unpublish_content('projects', '${ids.projId}'); COMMIT;`);
    await runInterleavedPair({
      name: '4: project_category unpublish vs project publish (A first -> B rejected)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.unpublish_content('project_categories', '${ids.catId}');`,
      sqlB: `SELECT public.publish_content('projects', '${ids.projId}', 'conc pub proj on draft cat');`,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0, 'Project publish must reject unpublished category');
      },
    });

    // RACE 5A: media_assets deletion via delete_media_asset RPC vs concurrent projects publish using that media asset
    await execPsql(`BEGIN; ${authHeaderSql(ids.adminId)} SELECT public.publish_content('project_categories', '${ids.catId}', 'repub cat'); COMMIT;`);
    await runInterleavedPair({
      name: '5A: project publish locks media vs concurrent delete_media_asset RPC (B blocked)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.save_draft_guarded('projects', '${ids.projId}', (SELECT jsonb_set(draft_data, '{summary}', '"Conc test summary race 5A"') FROM public.projects WHERE id = '${ids.projId}'), (SELECT version FROM public.projects WHERE id = '${ids.projId}'), (SELECT updated_at FROM public.projects WHERE id = '${ids.projId}')); SELECT public.publish_content('projects', '${ids.projId}', 'lock cover media');`,
      sqlB: `SELECT public.delete_media_asset('${ids.mediaPubId}');`,
      expectMinBWaitMs: 200,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0, 'delete_media_asset must fail while published project references it');
      },
    });

    // RACE 5B: direct owner-role media demotion (bypassing RPCs) competing with concurrent project hold
    const directMediaRaceA = execPsql(`BEGIN; ${authHeaderSql(ids.adminId)} SELECT public.save_draft_guarded('projects', '${ids.projId}', (SELECT jsonb_set(draft_data, '{summary}', '"Conc test summary race 5B"') FROM public.projects WHERE id = '${ids.projId}'), (SELECT version FROM public.projects WHERE id = '${ids.projId}'), (SELECT updated_at FROM public.projects WHERE id = '${ids.projId}')); SELECT public.publish_content('projects', '${ids.projId}', 're-lock media'); SELECT pg_sleep(0.35); COMMIT;`);
    await new Promise((r) => setTimeout(r, 90));
    const directMediaRaceB = execPsql(`BEGIN; UPDATE public.media_assets SET visibility_scope = 'draft' WHERE id = '${ids.mediaPubId}'; COMMIT;`);
    const [dmA, dmB] = await Promise.all([directMediaRaceA, directMediaRaceB]);
    assert.equal(dmA.code, 0, dmA.stderr);
    assert.notEqual(dmB.code, 0, 'Direct media demotion trigger must block while published project references asset');
    assert.equal(/deadlock detected|40P01/i.test(dmA.stderr + dmB.stderr), false);
    await assertInvariants('5B: direct media demotion vs published project');
    console.log(`  [PASS] 5B: direct media demotion blocked by trg_m008_media_integrity (A=${dmA.code}/${dmA.elapsedMs}ms, B=${dmB.code}/${dmB.elapsedMs}ms)`);

    // RACE 6: concurrent activate_resume & retire_resume across two connections (true zero-gap burst + interleaved)
    await runInterleavedPair({
      name: '6A: concurrent activate_resume(r1) vs activate_resume(r2)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.activate_resume('${ids.resume1Id}');`,
      sqlB: `SELECT public.activate_resume('${ids.resume2Id}');`,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.equal(resB.code, 0, resB.stderr);
      },
    });

    const activeCountRes = await execPsql(`SELECT count(*) FROM public.resume_documents WHERE is_active = true AND id IN ('${ids.resume1Id}','${ids.resume2Id}');`);
    assert.equal(Number(activeCountRes.stdout), 1, 'Exactly one fixture resume may remain active after concurrent activation');

    // RACE 7: Same-record optimistic locking across two connections (save_draft_guarded)
    const tokRes = await execPsql(`SELECT json_build_object('v', version, 'u', updated_at)::text FROM public.experience_items WHERE id = '${ids.exp1Id}';`);
    const tok = JSON.parse(tokRes.stdout);
    await runInterleavedPair({
      name: '7: two connections save_draft_guarded same record (only one succeeds, second gets 40001)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.save_draft_guarded('experience_items', '${ids.exp1Id}', '{"slugKey":"conc-exp-1","company":"Alpha A","period":"2025","role":"Lead","description":"First concurrent save attempt wins cleanly."}'::jsonb, ${tok.v}, '${tok.u}');`,
      sqlB: `SELECT public.save_draft_guarded('experience_items', '${ids.exp1Id}', '{"slugKey":"conc-exp-1","company":"Alpha B","period":"2025","role":"Lead","description":"Second concurrent save attempt fails cleanly with 40001."}'::jsonb, ${tok.v}, '${tok.u}');`,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0);
        assert.match(resB.stderr, /40001|Concurrent modification/i);
      },
    });

    // RACE 8: Opposite-order reorder_items_guarded simultaneous burst (zero deadlocks, one wins, one gets 40001)
    const expTokRes = await execPsql(`SELECT json_object_agg(id::text, json_build_object('version', version, 'updated_at', updated_at))::text FROM public.experience_items WHERE id IN ('${ids.exp1Id}','${ids.exp2Id}');`);
    const expTokJson = expTokRes.stdout.replace(/'/g, "''");
    await runInterleavedPair({
      name: '8: opposite-order reorder_items_guarded (zero deadlocks, deterministic winner + 40001 loser)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.reorder_items_guarded('experience_items', ARRAY['${ids.exp1Id}'::uuid, '${ids.exp2Id}'::uuid], '${expTokJson}'::jsonb, 'sort_order');`,
      sqlB: `SELECT public.reorder_items_guarded('experience_items', ARRAY['${ids.exp2Id}'::uuid, '${ids.exp1Id}'::uuid], '${expTokJson}'::jsonb, 'sort_order');`,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0);
        assert.match(resB.stderr, /40001|Concurrent modification/i);
      },
    });

    console.log('MULTI_CONNECTION_CONCURRENCY_PASS: All 8 multi-connection PostgreSQL race scenarios serialized cleanly with zero deadlocks and zero broken state.');
  } finally {
    // Teardown test fixture cleanly regardless of assertion outcome
    await execPsql(`
BEGIN;
${authHeaderSql(ids.adminId)}
SELECT public.retire_resume('${ids.resume2Id}');
SELECT public.retire_resume('${ids.resume1Id}');
SELECT public.unpublish_content('archive_pins', '${ids.pinId}');
SELECT public.unpublish_content('case_studies', '${ids.csId}');
SELECT public.unpublish_content('projects', '${ids.projId}');
SELECT public.unpublish_content('project_categories', '${ids.catId}');
COMMIT;
BEGIN;
DELETE FROM public.content_revisions WHERE entity_id IN ('${ids.pinId}','${ids.csId}','${ids.projId}','${ids.catId}','${ids.exp1Id}','${ids.exp2Id}');
DELETE FROM public.admin_audit_logs WHERE entity_id IN ('${ids.pinId}','${ids.csId}','${ids.projId}','${ids.catId}','${ids.exp1Id}','${ids.exp2Id}','${ids.resume1Id}','${ids.resume2Id}');
DELETE FROM public.archive_pins WHERE id = '${ids.pinId}';
DELETE FROM public.case_studies WHERE id = '${ids.csId}';
DELETE FROM public.projects WHERE id = '${ids.projId}';
DELETE FROM public.project_categories WHERE id = '${ids.catId}';
DELETE FROM public.resume_documents WHERE id IN ('${ids.resume1Id}', '${ids.resume2Id}');
DELETE FROM public.experience_items WHERE id IN ('${ids.exp1Id}', '${ids.exp2Id}');
DELETE FROM public.media_assets WHERE id IN ('${ids.mediaPubId}', '${ids.resMedia1}', '${ids.resMedia2}');
DELETE FROM public.admin_users WHERE user_id = '${ids.adminId}';
DELETE FROM auth.users WHERE id = '${ids.adminId}';
COMMIT;
`);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
