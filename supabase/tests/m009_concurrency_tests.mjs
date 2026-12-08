#!/usr/bin/env node
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';

const PSQL_BIN = process.env.PSQL_BIN || '/opt/homebrew/opt/postgresql@16/bin/psql';
const PGDATABASE = process.env.PGDATABASE || 'd3_m009_verify';
const PGUSER = process.env.PGUSER || process.env.USER || 'midhy';
const PGHOST = process.env.PGHOST || 'localhost';
const PGPORT = process.env.PGPORT || '5432';

function execPsql(sql) {
  return new Promise((resolve) => {
    const startedAt = Date.now();
    const child = spawn(
      PSQL_BIN,
      ['-h', PGHOST, '-p', PGPORT, '-U', PGUSER, '-d', PGDATABASE, '-X', '-q', '-t', '-A', '-v', 'ON_ERROR_STOP=1'],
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

async function runRacePair({ name, adminId, sqlAWithPause, sqlB, expectMinBWaitMs = 200, validateResults }) {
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
  await new Promise((r) => setTimeout(r, 90));
  const promiseB = execPsql(txB);
  const [resA, resB] = await Promise.all([promiseA, promiseB]);

  assert.equal(
    /deadlock detected|40P01/i.test(resA.stderr + resB.stderr),
    false,
    `${name}: deadlock detected\nA: ${resA.stderr}\nB: ${resB.stderr}`
  );
  assert.ok(
    resB.elapsedMs >= expectMinBWaitMs || resB.code !== 0,
    `${name}: Session B did not serialize behind Session A`
  );
  await validateResults(resA, resB);
  console.log(`  [PASS] ${name} (A=${resA.code}/${resA.elapsedMs}ms, B=${resB.code}/${resB.elapsedMs}ms)`);
}

async function main() {
  console.log(`Running Migration 009 multi-connection PG16 concurrency suite against db=${PGDATABASE}...`);

  const ids = {
    adminId: 'a0000000-0000-4000-8000-000000000009',
    expId: 'd9000000-0000-4000-8000-000000000001',
    catId: 'd9000000-0000-4000-8000-000000000002',
    projId: 'd9000000-0000-4000-8000-000000000003',
    csId: 'd9000000-0000-4000-8000-000000000004',
  };

  const setupRes = await execPsql(`
BEGIN;
DELETE FROM public.case_studies WHERE id = '${ids.csId}';
DELETE FROM public.projects WHERE id = '${ids.projId}';
DELETE FROM public.project_categories WHERE id = '${ids.catId}';
DELETE FROM public.experience_items WHERE id = '${ids.expId}';

INSERT INTO auth.users (id, email)
VALUES ('${ids.adminId}', 'm009-conc@example.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.admin_users (user_id, email, display_name, role, is_active)
VALUES ('${ids.adminId}', 'm009-conc@example.invalid', 'M009 Concurrency Admin', 'owner', true)
ON CONFLICT (user_id) DO NOTHING;

INSERT INTO public.experience_items (id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, version, published_at, draft_data, published_data, updated_by)
VALUES (
  '${ids.expId}', 95, 95, true, true, 'published', false, 1, now(),
  '{"slugKey":"m009-conc-exp","company":"M009 Concurrency","role":"Engineer","period":"2026","description":"Initial baseline experience description for concurrency."}'::jsonb,
  '{"slugKey":"m009-conc-exp","company":"M009 Concurrency","role":"Engineer","period":"2026","description":"Initial baseline experience description for concurrency."}'::jsonb,
  '${ids.adminId}'
);

INSERT INTO public.project_categories (id, slug, published_slug, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, version, published_at, draft_data, published_data, updated_by)
VALUES ('${ids.catId}', 'm009-conc-cat', 'm009-conc-cat', 95, 95, true, true, 'published', false, 1, now(), '{"label":"M009 Conc Cat"}'::jsonb, '{"label":"M009 Conc Cat"}'::jsonb, '${ids.adminId}');

INSERT INTO public.projects (id, slug, published_slug, category_id, published_category_id, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, version, published_at, draft_data, published_data, updated_by)
VALUES (
  '${ids.projId}', 'm009-conc-proj', 'm009-conc-proj', '${ids.catId}', '${ids.catId}', 95, 95, true, true, 'published', false, 1, now(),
  '{"number":"95","category":"M009 Conc Cat","actionLabel":"View","pixelWord":"CONC","title":"M009 Conc Proj","summary":"Project summary for M009 cross-record concurrency.","tags":["Concurrency"],"theme":"dark","inProgress":false}'::jsonb,
  '{"number":"95","category":"M009 Conc Cat","actionLabel":"View","pixelWord":"CONC","title":"M009 Conc Proj","summary":"Project summary for M009 cross-record concurrency.","tags":["Concurrency"],"theme":"dark","inProgress":false}'::jsonb,
  '${ids.adminId}'
);

INSERT INTO public.case_studies (id, project_id, slug, published_slug, is_visible, published_is_visible, status, has_unpublished_changes, version, published_at, draft_data, published_data, updated_by)
VALUES (
  '${ids.csId}', '${ids.projId}', 'm009-conc-proj', 'm009-conc-proj', true, true, 'published', false, 1, now(),
  (SELECT published_data FROM public.case_studies ORDER BY id LIMIT 1),
  (SELECT published_data FROM public.case_studies ORDER BY id LIMIT 1),
  '${ids.adminId}'
);
COMMIT;
`);
  assert.equal(setupRes.code, 0, `Setup SQL failed: ${setupRes.stderr}`);

  try {
    // 1. Two simultaneous legacy publish_content calls on same draft change -> A wins (v2), B rejects NO_OP_PUBLISH (22023)
    await execPsql(`BEGIN; ${authHeaderSql(ids.adminId)} UPDATE public.experience_items SET draft_data = jsonb_set(draft_data, '{description}', '"Edit 1 for legacy race"') WHERE id = '${ids.expId}'; COMMIT;`);
    await runRacePair({
      name: '1: two simultaneous legacy publish_content (second rejected NO_OP_PUBLISH, only v2 created)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.publish_content('experience_items', '${ids.expId}', 'Legacy race A');`,
      sqlB: `SELECT public.publish_content('experience_items', '${ids.expId}', 'Legacy race B');`,
      validateResults: async (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0);
        assert.match(resB.stderr, /NO_OP_PUBLISH/);
        const st = JSON.parse((await execPsql(`SELECT json_build_object('v', version, 'revs', (SELECT count(*) FROM public.content_revisions WHERE entity_id = '${ids.expId}'))::text FROM public.experience_items WHERE id = '${ids.expId}';`)).stdout);
        assert.equal(st.v, 2);
        assert.equal(st.revs, 1);
      },
    });

    // 2. Two simultaneous publish_content_guarded calls with identical tokens -> A wins (v3), B rejects 40001 conflict
    await execPsql(`BEGIN; ${authHeaderSql(ids.adminId)} UPDATE public.experience_items SET draft_data = jsonb_set(draft_data, '{description}', '"Edit 2 for guarded race"') WHERE id = '${ids.expId}'; COMMIT;`);
    const tok2 = JSON.parse((await execPsql(`SELECT json_build_object('v', version, 'u', updated_at)::text FROM public.experience_items WHERE id = '${ids.expId}';`)).stdout);
    await runRacePair({
      name: '2: two simultaneous publish_content_guarded same token (B gets 40001)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.publish_content_guarded('experience_items', '${ids.expId}', ${tok2.v}, '${tok2.u}', 'Guarded race A');`,
      sqlB: `SELECT public.publish_content_guarded('experience_items', '${ids.expId}', ${tok2.v}, '${tok2.u}', 'Guarded race B');`,
      validateResults: async (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0);
        assert.match(resB.stderr, /CONFLICT_STALE_RECORD|Concurrent/i);
        const st = JSON.parse((await execPsql(`SELECT version FROM public.experience_items WHERE id = '${ids.expId}';`)).stdout);
        assert.equal(st, 3);
      },
    });

    // 3. Concurrent publish_content_guarded + legacy publish_content -> guarded wins (v4), legacy rejects NO_OP_PUBLISH
    await execPsql(`BEGIN; ${authHeaderSql(ids.adminId)} UPDATE public.experience_items SET draft_data = jsonb_set(draft_data, '{description}', '"Edit 3 for mixed guarded+legacy race"') WHERE id = '${ids.expId}'; COMMIT;`);
    const tok3 = JSON.parse((await execPsql(`SELECT json_build_object('v', version, 'u', updated_at)::text FROM public.experience_items WHERE id = '${ids.expId}';`)).stdout);
    await runRacePair({
      name: '3: concurrent publish_content_guarded + legacy publish_content (legacy blocked by NO_OP_PUBLISH)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.publish_content_guarded('experience_items', '${ids.expId}', ${tok3.v}, '${tok3.u}', 'Mixed A');`,
      sqlB: `SELECT public.publish_content('experience_items', '${ids.expId}', 'Mixed legacy B');`,
      validateResults: async (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0);
        assert.match(resB.stderr, /NO_OP_PUBLISH/);
      },
    });

    // 4. Competing save_draft_guarded with old token vs publish -> publish wins, stale draft save gets 40001
    await execPsql(`BEGIN; ${authHeaderSql(ids.adminId)} UPDATE public.experience_items SET draft_data = jsonb_set(draft_data, '{description}', '"Edit 4 save vs publish"') WHERE id = '${ids.expId}'; COMMIT;`);
    const tok4 = JSON.parse((await execPsql(`SELECT json_build_object('v', version, 'u', updated_at)::text FROM public.experience_items WHERE id = '${ids.expId}';`)).stdout);
    await runRacePair({
      name: '4: publish_content vs competing save_draft_guarded (B blocked 40001)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.publish_content('experience_items', '${ids.expId}', 'Publish before draft overwrite');`,
      sqlB: `SELECT public.save_draft_guarded('experience_items', '${ids.expId}', '{"company":"M009 Concurrency","role":"Engineer","period":"2026","description":"Competing overwrite"}'::jsonb, ${tok4.v}, '${tok4.u}', 95, true, '{}'::jsonb);`,
      validateResults: async (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0);
        assert.match(resB.stderr, /CONFLICT_STALE_RECORD|Concurrent/i);
      },
    });

    // 5. Concurrent metadata-only update + publish vs second publish on same record -> single bump, second gets NO_OP_PUBLISH
    await execPsql(`BEGIN; ${authHeaderSql(ids.adminId)} UPDATE public.experience_items SET sort_order = 96 WHERE id = '${ids.expId}'; COMMIT;`);
    await runRacePair({
      name: '5: metadata-only publish vs competing publish (single bump, second NO_OP_PUBLISH)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.publish_content('experience_items', '${ids.expId}', 'Metadata sort 96');`,
      sqlB: `SELECT public.publish_content('experience_items', '${ids.expId}', 'Duplicate metadata publish');`,
      validateResults: async (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0);
        assert.match(resB.stderr, /NO_OP_PUBLISH/);
        const v = Number((await execPsql(`SELECT version FROM public.experience_items WHERE id = '${ids.expId}';`)).stdout);
        assert.equal(v, 6);
      },
    });

    // 6. Cross-record dependency unpublish(projects) blocked while case_study publishes concurrently
    await runRacePair({
      name: '6: case_study metadata publish vs projects unpublish (B blocked by cross-record invariant)',
      adminId: ids.adminId,
      sqlAWithPause: `SELECT public.save_draft_guarded('case_studies', '${ids.csId}', (SELECT jsonb_set(draft_data, '{cover,headline}', '"Updated Headline"') FROM public.case_studies WHERE id = '${ids.csId}'), (SELECT version FROM public.case_studies WHERE id = '${ids.csId}'), (SELECT updated_at FROM public.case_studies WHERE id = '${ids.csId}')); SELECT public.publish_content('case_studies', '${ids.csId}', 'CS cover tweak');`,
      sqlB: `SELECT public.unpublish_content('projects', '${ids.projId}');`,
      validateResults: (resA, resB) => {
        assert.equal(resA.code, 0, resA.stderr);
        assert.notEqual(resB.code, 0);
      },
    });

    console.log('M009_MULTI_CONNECTION_CONCURRENCY_PASS: All 6 M009 race scenarios passed with zero deadlocks or duplicate revisions.');
  } finally {
    const cleanRes = await execPsql(`
BEGIN;
${authHeaderSql(ids.adminId)}
SELECT public.unpublish_content('case_studies', '${ids.csId}');
SELECT public.unpublish_content('projects', '${ids.projId}');
SELECT public.unpublish_content('project_categories', '${ids.catId}');
SELECT public.unpublish_content('experience_items', '${ids.expId}');
RESET ROLE;
DELETE FROM public.case_studies WHERE id = '${ids.csId}';
DELETE FROM public.projects WHERE id = '${ids.projId}';
DELETE FROM public.project_categories WHERE id = '${ids.catId}';
DELETE FROM public.experience_items WHERE id = '${ids.expId}';
DELETE FROM public.content_revisions WHERE entity_id IN ('${ids.expId}', '${ids.projId}', '${ids.csId}', '${ids.catId}');
DELETE FROM public.admin_audit_logs WHERE entity_id IN ('${ids.expId}', '${ids.projId}', '${ids.csId}', '${ids.catId}');
COMMIT;
`);
    assert.equal(cleanRes.code, 0, `Concurrency fixture cleanup failed: ${cleanRes.stderr}`);
  }
}

await main();
