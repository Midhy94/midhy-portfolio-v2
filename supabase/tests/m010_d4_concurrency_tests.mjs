#!/usr/bin/env node
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';

const PSQL_BIN = process.env.PSQL_BIN || '/opt/homebrew/opt/postgresql@16/bin/psql';
const PGDATABASE = process.env.PGDATABASE || 'd4_m010_verify';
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

async function runRace(label, setupSql, txASql, txBSql, verifySql, assertFn) {
  const prep = await execPsql(setupSql);
  assert.equal(prep.code, 0, `${label} setup failed: ${prep.stderr}`);

  const [resA, resB] = await Promise.all([execPsql(txASql), execPsql(txBSql)]);
  const ver = await execPsql(verifySql);
  assert.equal(ver.code, 0, `${label} verify failed: ${ver.stderr}`);

  assertFn(resA, resB, ver.stdout);
  console.log(`  [PASS] ${label} (A=${resA.code}/${resA.elapsedMs}ms, B=${resB.code}/${resB.elapsedMs}ms)`);
}

async function main() {
  console.log(`Running Migration 010 multi-connection PG16 concurrency suite against db=${PGDATABASE}...`);

  const adminId = 'a0000000-0000-4000-8000-000000000001';
  const featRaw = await execPsql(`SELECT id, version, updated_at::text FROM public.projects WHERE published_is_featured = true AND status = 'published' LIMIT 1;`);
  assert.equal(featRaw.code, 0, featRaw.stderr);
  const [fId, fVer, fUpd] = featRaw.stdout.split('|');

  const rowsRaw = await execPsql(`
    SELECT p.id, p.version, p.updated_at::text, cs.id AS cs_id, cs.version AS cs_ver, cs.updated_at::text AS cs_upd
    FROM public.projects p
    JOIN public.case_studies cs ON cs.project_id = p.id
    WHERE p.status = 'published' AND p.is_featured = false
    ORDER BY p.sort_order ASC
    LIMIT 2;
  `);
  assert.equal(rowsRaw.code, 0, `Seed lookup failed: ${rowsRaw.stderr}`);
  const rows = rowsRaw.stdout.split('\n').map((l) => l.split('|'));
  assert.equal(rows.length, 2, 'Expected at least 2 seeded non-featured published projects with case studies');

  const [p1Id, p1Ver, p1Upd, cs1Id, cs1Ver, cs1Upd] = rows[0];
  const [p2Id, p2Ver, p2Upd] = rows[1];

  // Race 1: Concurrent save_draft_guarded on same project with identical token -> one wins, one gets 40001
  await runRace(
    '1: concurrent save_draft_guarded on projects (40001 conflict)',
    'SELECT 1;',
    `BEGIN; ${authHeaderSql(adminId)} SELECT public.save_draft_guarded('projects', '${p1Id}', (SELECT jsonb_set(draft_data, '{title}', '"Race A Title"'::jsonb) FROM public.projects WHERE id = '${p1Id}'), ${p1Ver}, '${p1Upd}'::timestamptz), pg_sleep(0.15); COMMIT;`,
    `BEGIN; SELECT pg_sleep(0.05); ${authHeaderSql(adminId)} SELECT public.save_draft_guarded('projects', '${p1Id}', (SELECT jsonb_set(draft_data, '{title}', '"Race B Title"'::jsonb) FROM public.projects WHERE id = '${p1Id}'), ${p1Ver}, '${p1Upd}'::timestamptz); COMMIT;`,
    `SELECT count(*) FROM public.projects WHERE id = '${p1Id}';`,
    (resA, resB) => {
      assert.equal(resA.code, 0, resA.stderr);
      assert.notEqual(resB.code, 0);
      assert.match(resB.stderr, /Concurrent modification detected/);
    }
  );

  // Refresh p1 token
  const p1Fresh = (await execPsql(`SELECT version || '|' || updated_at::text FROM public.projects WHERE id = '${p1Id}';`)).stdout.split('|');

  // Race 2 (Matrix H): Two concurrent assign_featured_project_draft_guarded operations targeting p1 and p2
  await runRace(
    '2 (Matrix H): concurrent assign_featured_project_draft_guarded on p1 & p2 (A wins, B gets 40001)',
    'SELECT 1;',
    `BEGIN; ${authHeaderSql(adminId)} SELECT public.assign_featured_project_draft_guarded('${p1Id}'::uuid, ${p1Fresh[0]}, '${p1Fresh[1]}'::timestamptz, '${fId}'::uuid, ${fVer}, '${fUpd}'::timestamptz), pg_sleep(0.15); COMMIT;`,
    `BEGIN; SELECT pg_sleep(0.05); ${authHeaderSql(adminId)} SELECT public.assign_featured_project_draft_guarded('${p2Id}'::uuid, ${p2Ver}, '${p2Upd}'::timestamptz, '${fId}'::uuid, ${fVer}, '${fUpd}'::timestamptz); COMMIT;`,
    `SELECT (SELECT count(*) FROM public.projects WHERE is_featured = true AND status <> 'archived') || '|' || (SELECT count(*) FROM public.projects WHERE published_is_featured = true AND status = 'published');`,
    (resA, resB, verOut) => {
      assert.equal(resA.code, 0, resA.stderr);
      assert.notEqual(resB.code, 0);
      assert.match(resB.stderr, /Current draft featured holder changed|Concurrent modification/);
      assert.equal(verOut, '1|1', `Expected 1|1 featured invariant, got ${verOut}`);
    }
  );

  // Race 3: Concurrent save_draft_guarded on case_studies + publish_content_guarded -> second gets 40001
  await runRace(
    '3: concurrent save_draft_guarded vs publish_content_guarded on case_studies',
    'SELECT 1;',
    `BEGIN; ${authHeaderSql(adminId)} SELECT public.save_draft_guarded('case_studies', '${cs1Id}', (SELECT jsonb_set(draft_data, '{facts,role}', '"Race Role"'::jsonb) FROM public.case_studies WHERE id = '${cs1Id}'), ${cs1Ver}, '${cs1Upd}'::timestamptz), pg_sleep(0.15); COMMIT;`,
    `BEGIN; SELECT pg_sleep(0.05); ${authHeaderSql(adminId)} SELECT public.publish_content_guarded('case_studies', '${cs1Id}', ${cs1Ver}, '${cs1Upd}'::timestamptz, 'race'); COMMIT;`,
    `SELECT version FROM public.case_studies WHERE id = '${cs1Id}';`,
    (resA, resB) => {
      assert.equal(resA.code, 0, resA.stderr);
      assert.notEqual(resB.code, 0);
      assert.match(resB.stderr, /Concurrent modification detected/);
    }
  );

  // Race 4: Concurrent home_sort_order reorder_items_guarded vs save_draft_guarded on p2
  const p1R4 = (await execPsql(`SELECT version || '|' || updated_at::text FROM public.projects WHERE id = '${p1Id}';`)).stdout.split('|');
  const p2R4 = (await execPsql(`SELECT version || '|' || updated_at::text FROM public.projects WHERE id = '${p2Id}';`)).stdout.split('|');
  const verMapJson = JSON.stringify({
    [p1Id]: { version: Number(p1R4[0]), updated_at: p1R4[1] },
    [p2Id]: { version: Number(p2R4[0]), updated_at: p2R4[1] },
  });

  await runRace(
    '4: concurrent reorder_items_guarded(home_sort_order) vs save_draft_guarded(projects)',
    'SELECT 1;',
    `BEGIN; ${authHeaderSql(adminId)} SELECT public.reorder_items_guarded('projects', ARRAY['${p2Id}'::uuid, '${p1Id}'::uuid], '${verMapJson}'::jsonb, 'home_sort_order'), pg_sleep(0.15); COMMIT;`,
    `BEGIN; SELECT pg_sleep(0.05); ${authHeaderSql(adminId)} SELECT public.save_draft_guarded('projects', '${p2Id}', (SELECT jsonb_set(draft_data, '{title}', '"Concurrent Edit"'::jsonb) FROM public.projects WHERE id = '${p2Id}'), ${p2R4[0]}, '${p2R4[1]}'::timestamptz); COMMIT;`,
    `SELECT count(*) FROM public.projects WHERE id IN ('${p1Id}', '${p2Id}');`,
    (resA, resB) => {
      assert.equal(resA.code, 0, resA.stderr);
      assert.notEqual(resB.code, 0);
      assert.match(resB.stderr, /Concurrent modification detected/);
    }
  );

  console.log('M010_D4_CONCURRENCY_PASS: All 4 Phase D.4 multi-connection race scenarios passed.');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
