#!/usr/bin/env node
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';

const PSQL_BIN = process.env.PSQL_BIN || '/opt/homebrew/opt/postgresql@16/bin/psql';
const PGDATABASE = process.env.PGDATABASE || 'd4_m011_verify';
const PGUSER = process.env.PGUSER || process.env.USER || 'midhy';
const PGHOST = process.env.PGHOST || 'localhost';
const PGPORT = process.env.PGPORT || '5432';

assert.ok(PGHOST === 'localhost' || PGHOST === '127.0.0.1' || PGHOST.startsWith('/'), 'Use a local PostgreSQL connection');
assert.match(PGDATABASE, /(?:test|verify|disposable)/, 'Use a disposable database');

function openPsql(sql, applicationName, hold = false) {
  const child = spawn(
    PSQL_BIN,
    ['-h', PGHOST, '-p', PGPORT, '-U', PGUSER, '-d', PGDATABASE, '-X', '-q', '-t', '-A',
      '-v', 'ON_ERROR_STOP=1', '-v', 'VERBOSITY=verbose'],
    { stdio: ['pipe', 'pipe', 'pipe'], env: { ...process.env, PGAPPNAME: applicationName } }
  );
  let stdout = '';
  let stderr = '';
  child.stdout.on('data', (chunk) => { stdout += chunk; });
  child.stderr.on('data', (chunk) => { stderr += chunk; });
  child.stdin.on('error', () => {}); // An early psql exit is reported through done.
  const done = new Promise((resolve, reject) => {
    child.on('error', reject);
    child.on('close', (code) => resolve({ code: code ?? 1, stdout: stdout.trim(), stderr: stderr.trim() }));
  });
  if (hold) child.stdin.write(sql);
  else child.stdin.end(sql);
  return { child, done };
}

function execPsql(sql) {
  return openPsql(sql, 'm011-observer').done;
}

async function waitFor(query, description) {
  const deadline = Date.now() + 5000;
  while (Date.now() < deadline) {
    const result = await execPsql(query);
    assert.equal(result.code, 0, result.stderr);
    if (result.stdout === 't') return;
    await new Promise((resolve) => setTimeout(resolve, 30));
  }
  assert.fail(description);
}

const snapshot = `SELECT 'STATE:' || jsonb_build_object(
  'projects', (SELECT jsonb_agg(to_jsonb(p) ORDER BY id) FROM public.projects p),
  'revisions', (SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM public.content_revisions r),
  'audits', (SELECT jsonb_agg(to_jsonb(a) ORDER BY id) FROM public.admin_audit_logs a)
)::text;`;

let scenario = 0;
async function overlap(firstSql, secondSql, losingCode = '40001') {
  const number = ++scenario;
  const firstName = `m011-first-${process.pid}`;
  const secondName = `m011-second-${process.pid}`;
  const first = openPsql(firstSql.replace(/COMMIT;\s*$/i, `RESET ROLE; ${snapshot}\n`), firstName, true);
  let second;
  try {
    await waitFor(`SELECT EXISTS (SELECT 1 FROM pg_stat_activity
      WHERE application_name = '${firstName}' AND state = 'idle in transaction')`,
      `Scenario ${number}: leading mutation did not reach its commit barrier`);
    second = openPsql(secondSql, secondName);
    await waitFor(`SELECT EXISTS (SELECT 1 FROM pg_stat_activity waiting
      JOIN pg_stat_activity leader ON leader.pid = ANY(pg_blocking_pids(waiting.pid))
      WHERE waiting.application_name = '${secondName}' AND leader.application_name = '${firstName}')`,
      `Scenario ${number}: no overlapping lock wait observed`);
    first.child.stdin.end('COMMIT;\n');
    const [a, b] = await Promise.all([first.done, second.done]);
    assert.equal(a.code, 0, a.stderr);
    if (losingCode) assert.match(b.stderr, new RegExp(`\\b${losingCode}\\b`));
    else assert.equal(b.code, 0, b.stderr);
    assert.doesNotMatch(b.stderr, /40P01/);
    if (losingCode) {
      const committed = await execPsql(snapshot);
      assert.equal(committed.code, 0, committed.stderr);
      assert.equal(committed.stdout, a.stdout.split('\n').find((line) => line.startsWith('STATE:')),
        `Scenario ${number}: stale follower changed project rows, revisions or audit logs`);
    }
    const verification = await execPsql(`
      SELECT NOT EXISTS (
        SELECT published_home_sort_order FROM public.projects
        WHERE status = 'published' AND published_is_home_selected
        GROUP BY published_home_sort_order HAVING count(*) > 1
      ) AND NOT EXISTS (
        SELECT 1 FROM public.projects p
        WHERE p.version > 1 AND NOT EXISTS (
          SELECT 1 FROM public.content_revisions r
          WHERE r.entity_type = 'projects' AND r.entity_id = p.id::text AND r.version_number = p.version
        )
      );
    `);
    assert.equal(verification.stdout, 't', verification.stderr || 'Inconsistent publication bookkeeping');
    console.log(`[PASS] Scenario ${number}: observed lock wait, follower ${losingCode ?? 'committed'}`);
    return [a, b];
  } finally {
    first.child.stdin.end();
    second?.child.kill();
    await Promise.allSettled([first.done, second?.done]);
  }
}

const ADMIN_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const P1 = '10000000-0000-4000-8000-000000000001';
const P2 = '10000000-0000-4000-8000-000000000002';
const P3 = '10000000-0000-4000-8000-000000000003';
const P4 = '10000000-0000-4000-8000-000000000004';

function authSql() {
  return `
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '${ADMIN_ID}', true);
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claims', '{"sub":"${ADMIN_ID}","role":"authenticated","aal":"aal2"}', true);
`;
}

async function resetFixtures({ draftDiff = false, p3UnrelatedDraft = false } = {}) {
  const p2Home = draftDiff ? true : true;
  const p1OrderDraft = draftDiff ? 2 : 1;
  const p2OrderDraft = draftDiff ? 1 : 2;
  const p3Dirty = p3UnrelatedDraft ? 'true' : 'false';
  const p3DraftData = p3UnrelatedDraft
    ? '{"title":"P3 Edited","number":"03","actionLabel":"Go","pixelWord":"P3","summary":"Summary three.","tags":["UX"],"theme":"dark","inProgress":false}'
    : '{"title":"P3","number":"03","actionLabel":"Go","pixelWord":"P3","summary":"Summary three.","tags":["UX"],"theme":"dark","inProgress":false}';

  const res = await execPsql(`
    INSERT INTO auth.users (id, email) VALUES ('${ADMIN_ID}', 'admin-m011@example.com') ON CONFLICT (id) DO NOTHING;
    INSERT INTO public.admin_users (user_id, email, display_name, role, is_active) VALUES ('${ADMIN_ID}', 'admin-m011@example.com', 'M011 Admin', 'owner', true) ON CONFLICT (user_id) DO UPDATE SET is_active = true;
    DO $$
    DECLARE r RECORD;
    BEGIN
      PERFORM set_config('request.jwt.claim.sub', '${ADMIN_ID}', true);
      PERFORM set_config('request.jwt.claims', '{"sub":"${ADMIN_ID}","role":"authenticated","aal":"aal2"}', true);
      PERFORM public.unpublish_content('archive_pins', id::text) FROM public.archive_pins WHERE status = 'published';
      PERFORM public.unpublish_content('case_studies', id::text) FROM public.case_studies WHERE status = 'published';
      FOR r IN SELECT id FROM public.projects WHERE status = 'published' LOOP
        PERFORM public.unpublish_content('projects', r.id::text);
      END LOOP;
    END $$;
    DELETE FROM public.archive_pins;
    DELETE FROM public.case_studies;
    DELETE FROM public.projects;
    INSERT INTO public.projects (id, slug, published_slug, is_featured, published_is_featured, is_home_selected, published_is_home_selected, home_sort_order, published_home_sort_order, sort_order, published_sort_order, is_visible, published_is_visible, status, has_unpublished_changes, version, draft_data, published_data, published_at)
    VALUES
      ('${P1}', 'p1', 'p1', true, true, true, true, ${p1OrderDraft}, 1, 10, 10, true, true, 'published', ${draftDiff}, 1, '{"title":"P1","number":"01","actionLabel":"Go","pixelWord":"P1","summary":"Summary one.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, '{"title":"P1","number":"01","actionLabel":"Go","pixelWord":"P1","summary":"Summary one.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, now()),
      ('${P2}', 'p2', 'p2', false, false, ${p2Home}, true, ${p2OrderDraft}, 2, 20, 20, true, true, 'published', ${draftDiff}, 1, '{"title":"P2","number":"02","actionLabel":"Go","pixelWord":"P2","summary":"Summary two.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, '{"title":"P2","number":"02","actionLabel":"Go","pixelWord":"P2","summary":"Summary two.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, now()),
      ('${P3}', 'p3', 'p3', false, false, false, false, 0, 0, 30, 30, true, true, 'published', ${p3Dirty}, 1, '${p3DraftData}'::jsonb, '{"title":"P3","number":"03","actionLabel":"Go","pixelWord":"P3","summary":"Summary three.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, now()),
      ('${P4}', 'p4', 'p4', false, false, false, false, 0, 0, 40, 40, true, true, 'published', false, 1, '{"title":"P4","number":"04","actionLabel":"Go","pixelWord":"P4","summary":"Summary four.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, '{"title":"P4","number":"04","actionLabel":"Go","pixelWord":"P4","summary":"Summary four.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, now());
    SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at)) FROM public.projects;
  `);
  assert.equal(res.code, 0, res.stderr);
  return JSON.parse(res.stdout);
}

async function run() {
  const pubInit = [{ id: P1, home_sort_order: 1 }, { id: P2, home_sort_order: 2 }];
  const draftSwapped = [{ id: P2, home_sort_order: 1 }, { id: P1, home_sort_order: 2 }];

  // 1. Two concurrent homepage publication attempts -> exactly 1 succeeds, 1 fails 40001
  {
    const tokens = await resetFixtures({ draftDiff: true });
    const tx = () => `
      BEGIN;
      ${authSql()}
      SELECT public.publish_homepage_arrangement_guarded(
        '${JSON.stringify(draftSwapped)}'::jsonb,
        '${JSON.stringify(draftSwapped)}'::jsonb,
        '${JSON.stringify(pubInit)}'::jsonb,
        '${JSON.stringify(tokens)}'::jsonb,
        'race-1'
      );
      COMMIT;
    `;
    const [a, b] = await overlap(tx(), tx());
    assert.equal([a.code === 0, b.code === 0].filter(Boolean).length, 1, 'Scenario 1: exactly one publish must succeed');
  }

  // 2. Homepage publication vs featured draft assignment -> exactly 1 succeeds
  {
    const tokens = await resetFixtures({ draftDiff: true });
    const [a, b] = await overlap(
      `BEGIN; ${authSql()} SELECT public.publish_homepage_arrangement_guarded('${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(pubInit)}'::jsonb, '${JSON.stringify(tokens)}'::jsonb, 'race-2'); COMMIT;`,
      `BEGIN; ${authSql()} SELECT public.assign_featured_project_draft_guarded('${P2}'::uuid, ${tokens[P2].version}, '${tokens[P2].updated_at}'::timestamptz, '${P1}'::uuid, ${tokens[P1].version}, '${tokens[P1].updated_at}'::timestamptz); COMMIT;`,
    );
    assert.equal([a.code === 0, b.code === 0].filter(Boolean).length, 1, 'Scenario 2: exactly one must succeed');
  }

  // 3. Homepage publication vs generic project save -> exactly 1 succeeds
  {
    const tokens = await resetFixtures({ draftDiff: true });
    const [a, b] = await overlap(
      `BEGIN; ${authSql()} SELECT public.publish_homepage_arrangement_guarded('${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(pubInit)}'::jsonb, '${JSON.stringify(tokens)}'::jsonb, 'race-3'); COMMIT;`,
      `BEGIN; ${authSql()} SELECT public.save_draft_guarded('projects', '${P1}', '{"title":"P1 Edited","number":"01","actionLabel":"Go","pixelWord":"P1","summary":"Summary one.","tags":["UX"],"theme":"dark","inProgress":false}'::jsonb, ${tokens[P1].version}, '${tokens[P1].updated_at}'::timestamptz, NULL); COMMIT;`,
    );
    assert.equal([a.code === 0, b.code === 0].filter(Boolean).length, 1, 'Scenario 3: exactly one must succeed');
  }

  // 4. Homepage publication vs project archival -> exactly 1 succeeds
  {
    const tokens = await resetFixtures({ draftDiff: true });
    const [a, b] = await overlap(
      `BEGIN; ${authSql()} SELECT public.publish_homepage_arrangement_guarded('${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(pubInit)}'::jsonb, '${JSON.stringify(tokens)}'::jsonb, 'race-4'); COMMIT;`,
      `BEGIN; ${authSql()} SELECT public.archive_content_guarded('projects', '${P2}', ${tokens[P2].version}, '${tokens[P2].updated_at}'::timestamptz); COMMIT;`,
    );
    assert.equal([a.code === 0, b.code === 0].filter(Boolean).length, 1, 'Scenario 4: exactly one must succeed');
  }

  // 5. Homepage draft arrangement save vs publication -> exactly 1 succeeds
  {
    const tokens = await resetFixtures({ draftDiff: true });
    const draftAddP4 = [...draftSwapped, { id: P4, home_sort_order: 3 }];
    const [a, b] = await overlap(
      `BEGIN; ${authSql()} SELECT public.publish_homepage_arrangement_guarded('${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(pubInit)}'::jsonb, '${JSON.stringify(tokens)}'::jsonb, 'race-5'); COMMIT;`,
      `BEGIN; ${authSql()} SELECT public.save_homepage_arrangement_draft_guarded('${JSON.stringify(draftAddP4)}'::jsonb, '${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(tokens)}'::jsonb); COMMIT;`,
    );
    assert.equal([a.code === 0, b.code === 0].filter(Boolean).length, 1, 'Scenario 5: exactly one must succeed');
  }

  // 6. Homepage publication vs generic project publication (on P3 with unrelated draft) -> P3 has no conflict unless P1/P2; test on P2 or P1 where P2 has homepage diff (blocked by M011) or P1/P3
  {
    const tokens = await resetFixtures({ draftDiff: true, p3UnrelatedDraft: true });
    const draftWithP3 = [{ id: P3, home_sort_order: 1 }, { id: P1, home_sort_order: 2 }, { id: P2, home_sort_order: 3 }];
    // Save draft with P3 first, then race publish_homepage_arrangement_guarded vs publish_content_guarded on P3
    const prep = await execPsql(`BEGIN; ${authSql()} SELECT public.save_homepage_arrangement_draft_guarded('${JSON.stringify(draftWithP3)}'::jsonb, '${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(tokens)}'::jsonb); COMMIT;`);
    assert.equal(prep.code, 0, prep.stderr);
    const t2Res = await execPsql(`SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at)) FROM public.projects;`);
    const t2 = JSON.parse(t2Res.stdout);
    const [a, b] = await overlap(
      `BEGIN; ${authSql()} SELECT public.publish_homepage_arrangement_guarded('${JSON.stringify(draftWithP3)}'::jsonb, '${JSON.stringify(draftWithP3)}'::jsonb, '${JSON.stringify(pubInit)}'::jsonb, '${JSON.stringify(t2)}'::jsonb, 'race-6'); COMMIT;`,
      `BEGIN; ${authSql()} SELECT public.publish_content_guarded('projects', '${P3}', ${t2[P3].version}, '${t2[P3].updated_at}'::timestamptz, 'race-6-pub'); COMMIT;`,
    );
    // publish_content_guarded on P3 is blocked by M011 bypass guard (22023) AND/OR serialized under lock; homepage publish succeeds
    assert.equal(a.code === 0 && b.code !== 0, true, 'Scenario 6: homepage publish succeeds and generic bypass fails');
  }

  // 7. Homepage publication vs project unpublication -> exactly 1 succeeds
  {
    const tokens = await resetFixtures({ draftDiff: true });
    const [a, b] = await overlap(
      `BEGIN; ${authSql()} SELECT public.publish_homepage_arrangement_guarded('${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(pubInit)}'::jsonb, '${JSON.stringify(tokens)}'::jsonb, 'race-7'); COMMIT;`,
      `BEGIN; ${authSql()} SELECT public.unpublish_content_guarded('projects', '${P2}', ${tokens[P2].version}, '${tokens[P2].updated_at}'::timestamptz); COMMIT;`,
    );
    assert.equal([a.code === 0, b.code === 0].filter(Boolean).length, 1, 'Scenario 7: exactly one must succeed');
  }

  // 8. Homepage publication vs project deletion (delete draft-only P4 or unpublish+delete) -> test on draft P4 while P4 is in draft arrangement
  {
    const tokens = await resetFixtures({ draftDiff: true });
    await execPsql(`BEGIN; ${authSql()} SELECT public.unpublish_content_guarded('projects', '${P4}', ${tokens[P4].version}, '${tokens[P4].updated_at}'::timestamptz); COMMIT;`);
    const t2Res = await execPsql(`SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at)) FROM public.projects;`);
    const t2 = JSON.parse(t2Res.stdout);
    const [a, b] = await overlap(
      `BEGIN; ${authSql()} SELECT public.publish_homepage_arrangement_guarded('${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(pubInit)}'::jsonb, '${JSON.stringify(t2)}'::jsonb, 'race-8'); COMMIT;`,
      `BEGIN; ${authSql()} SELECT public.delete_content_guarded('projects', '${P4}', ${t2[P4].version}, '${t2[P4].updated_at}'::timestamptz); COMMIT;`,
      null,
    );
    // P4 is outside P1/P2, both serialize cleanly under cms_work_media_graph_lock with 0 deadlocks!
    assert.equal(a.code === 0 && b.code === 0, true, 'Scenario 8: zero deadlocks and clean serialization');
  }

  // 9. Homepage publication vs actual featured publication -> exactly 1 succeeds
  {
    const tokens = await resetFixtures({ draftDiff: true });
    const prep = await execPsql(`BEGIN; ${authSql()} SELECT public.assign_featured_project_draft_guarded('${P2}'::uuid, ${tokens[P2].version}, '${tokens[P2].updated_at}'::timestamptz, '${P1}'::uuid, ${tokens[P1].version}, '${tokens[P1].updated_at}'::timestamptz); COMMIT;`);
    assert.equal(prep.code, 0, prep.stderr);
    const t2Res = await execPsql(`SELECT jsonb_object_agg(id::text, jsonb_build_object('version', version, 'updated_at', updated_at)) FROM public.projects;`);
    const t2 = JSON.parse(t2Res.stdout);
    const [a, b] = await overlap(
      `BEGIN; ${authSql()} SELECT public.publish_homepage_arrangement_guarded('${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(draftSwapped)}'::jsonb, '${JSON.stringify(pubInit)}'::jsonb, '${JSON.stringify(t2)}'::jsonb, 'race-9'); COMMIT;`,
      `BEGIN; ${authSql()} SELECT public.publish_featured_project_guarded('${P2}'::uuid, ${t2[P2].version}, '${t2[P2].updated_at}'::timestamptz, '${P1}'::uuid, ${t2[P1].version}, '${t2[P1].updated_at}'::timestamptz, 'race-9-feat'); COMMIT;`,
    );
    assert.equal([a.code === 0, b.code === 0].filter(Boolean).length, 1, 'Scenario 9: exactly one must succeed');
  }

  // 10. A draft addition outside the publisher's original affected set commits first.
  {
    const tokens = await resetFixtures({ draftDiff: true });
    const nextDraft = [...draftSwapped, { id: P4, home_sort_order: 3 }];
    const quote = (arrangement) => `'${JSON.stringify(arrangement)}'::jsonb`;
    await overlap(
      `BEGIN; ${authSql()} SELECT public.save_homepage_arrangement_draft_guarded(${quote(nextDraft)}, ${quote(draftSwapped)}, ${quote(tokens)}); COMMIT;`,
      `BEGIN; ${authSql()} SELECT public.publish_homepage_arrangement_guarded(${quote(draftSwapped)}, ${quote(draftSwapped)}, ${quote(pubInit)}, ${quote(tokens)}, 'race-10'); COMMIT;`,
    );
    const state = await execPsql(`SELECT is_home_selected AND NOT published_is_home_selected AND version = 1
      FROM public.projects WHERE id = '${P4}';`);
    assert.equal(state.stdout, 't', state.stderr);
  }

  console.log('M011_HOMEPAGE_CONCURRENCY_TESTS_PASS (9+1 race suites)');
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
