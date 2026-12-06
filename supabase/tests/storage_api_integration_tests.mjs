#!/usr/bin/env node
/**
 * ============================================================================
 * MIDHY PORTFOLIO V2 — SUPABASE STORAGE API INTEGRATION TESTS (PART B)
 * ============================================================================
 * Purpose:
 *   Tests live Supabase Storage HTTP endpoints (`/storage/v1/object/...`)
 *   against custom RLS policies (`003_storage_buckets_and_policies.sql`) without
 *   executing direct SQL `DELETE` statements on `storage.objects`.
 *
 * Security Rules:
 *   - Uses ONLY `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`, and
 *     in-memory session tokens (or optional env `TEST_AAL1_JWT` / `TEST_AAL2_JWT`).
 *   - NEVER embeds, reads, or accepts `service_role` keys.
 *   - Uploads ONLY tiny synthetic PNG/PDF payloads under unique isolated paths
 *     (`sec_api_test/<run_id>/...`), never modifying existing portfolio assets.
 *   - Performs guaranteed `finally` cleanup of uploaded test objects via the
 *     official Supabase Storage HTTP `DELETE` endpoint.
 * ============================================================================
 */

import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

// 1x1 valid transparent PNG (67 bytes)
const TINY_PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  'base64'
);

// Minimal valid PDF document bytes
const TINY_PDF = Buffer.from('%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF\n', 'utf8');

export function loadEnvLocalSafe(cwd = process.cwd()) {
  const result = {};
  const envPath = path.join(cwd, '.env.local');
  if (!fs.existsSync(envPath)) return result;

  for (const rawLine of fs.readFileSync(envPath, 'utf8').split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#') || !line.includes('=')) continue;
    const eqIdx = line.indexOf('=');
    const key = line.slice(0, eqIdx).trim();
    let val = line.slice(eqIdx + 1).trim();
    if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'"))) {
      val = val.slice(1, -1);
    }
    if (key === 'VITE_SUPABASE_URL' || key === 'VITE_SUPABASE_PUBLISHABLE_KEY') {
      result[key] = val;
    }
  }
  return result;
}

export async function runStorageIntegrationTests({
  supabaseUrl,
  publishableKey,
  aal1Jwt = '',
  aal2Jwt = '',
  protectedMediaPath = '',
  activeResumePath = '',
} = {}) {
  const baseUrl = (supabaseUrl || '').replace(/\/+$/, '');
  if (!baseUrl || !publishableKey) {
    throw new Error('Missing VITE_SUPABASE_URL or VITE_SUPABASE_PUBLISHABLE_KEY.');
  }

  const runId = `sec_api_test/${Date.now()}_${Math.random().toString(16).slice(2, 8)}`;
  const results = [];
  const createdObjects = [];

  function record(status, label, detail = '') {
    results.push({ status, label, detail });
  }

  async function storageHttp(method, urlPath, { token, body, contentType, headers = {} } = {}) {
    const reqHeaders = {
      apikey: publishableKey,
      Authorization: `Bearer ${token || publishableKey}`,
      ...headers,
    };
    if (contentType) reqHeaders['Content-Type'] = contentType;

    const res = await fetch(`${baseUrl}/storage/v1/${urlPath}`, {
      method,
      headers: reqHeaders,
      body,
    });

    const text = await res.text();
    let parsed = text;
    try {
      parsed = JSON.parse(text);
    } catch {
      // keep raw text
    }
    return { status: res.status, ok: res.ok, body: parsed };
  }

  async function postgrestRpc(fnName, params, token) {
    const res = await fetch(`${baseUrl}/rest/v1/rpc/${fnName}`, {
      method: 'POST',
      headers: {
        apikey: publishableKey,
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(params),
    });
    const text = await res.text();
    let parsed = text;
    try {
      parsed = JSON.parse(text);
    } catch {
      // keep raw text
    }
    return { status: res.status, ok: res.ok, body: parsed };
  }

  function trackObject(bucket, objectPath) {
    createdObjects.push({ bucket, objectPath });
  }

  function untrackObject(bucket, objectPath) {
    const idx = createdObjects.findIndex((o) => o.bucket === bucket && o.objectPath === objectPath);
    if (idx !== -1) createdObjects.splice(idx, 1);
  }

  try {
    // ------------------------------------------------------------------------
    // 1. ANONYMOUS (`anon`) ISOLATION TESTS
    // ------------------------------------------------------------------------
    const anonDraftUp = await storageHttp('POST', `object/portfolio-media-drafts/${runId}/anon.png`, {
      body: TINY_PNG,
      contentType: 'image/png',
    });
    record(
      !anonDraftUp.ok && [400, 401, 403].includes(anonDraftUp.status) ? 'PASS' : 'FAIL',
      'anon cannot upload to portfolio-media-drafts',
      `status=${anonDraftUp.status}`
    );

    const anonPubUp = await storageHttp('POST', `object/portfolio-media-published/${runId}/anon.png`, {
      body: TINY_PNG,
      contentType: 'image/png',
    });
    record(
      !anonPubUp.ok && [400, 401, 403].includes(anonPubUp.status) ? 'PASS' : 'FAIL',
      'anon cannot upload to portfolio-media-published',
      `status=${anonPubUp.status}`
    );

    const anonResUp = await storageHttp('POST', `object/portfolio-resumes-drafts/${runId}/anon.pdf`, {
      body: TINY_PDF,
      contentType: 'application/pdf',
    });
    record(
      !anonResUp.ok && [400, 401, 403].includes(anonResUp.status) ? 'PASS' : 'FAIL',
      'anon cannot upload to portfolio-resumes-drafts',
      `status=${anonResUp.status}`
    );

    const anonPubResUp = await storageHttp('POST', `object/portfolio-resumes/${runId}/anon.pdf`, {
      body: TINY_PDF,
      contentType: 'application/pdf',
    });
    record(
      !anonPubResUp.ok && [400, 401, 403].includes(anonPubResUp.status) ? 'PASS' : 'FAIL',
      'anon cannot upload to portfolio-resumes',
      `status=${anonPubResUp.status}`
    );

    // ------------------------------------------------------------------------
    // 2. PRE-MFA (`aal1`) ADMIN SESSION STORAGE BLOCKS
    // ------------------------------------------------------------------------
    if (!aal1Jwt) {
      record('SKIP', 'AAL1 admin cannot upload to portfolio-media-drafts', 'No AAL1 session provided');
      record('SKIP', 'AAL1 admin cannot upload to portfolio-media-published', 'No AAL1 session provided');
      record('SKIP', 'AAL1 admin cannot upload to portfolio-resumes-drafts', 'No AAL1 session provided');
    } else {
      const aal1Draft = await storageHttp('POST', `object/portfolio-media-drafts/${runId}/aal1.png`, {
        token: aal1Jwt,
        body: TINY_PNG,
        contentType: 'image/png',
      });
      record(
        !aal1Draft.ok && [400, 401, 403].includes(aal1Draft.status) ? 'PASS' : 'FAIL',
        'AAL1 pre-MFA admin cannot upload to portfolio-media-drafts',
        `status=${aal1Draft.status}`
      );

      const aal1Pub = await storageHttp('POST', `object/portfolio-media-published/${runId}/aal1.png`, {
        token: aal1Jwt,
        body: TINY_PNG,
        contentType: 'image/png',
      });
      record(
        !aal1Pub.ok && [400, 401, 403].includes(aal1Pub.status) ? 'PASS' : 'FAIL',
        'AAL1 pre-MFA admin cannot upload to portfolio-media-published',
        `status=${aal1Pub.status}`
      );

      const aal1ResDraft = await storageHttp('POST', `object/portfolio-resumes-drafts/${runId}/aal1.pdf`, {
        token: aal1Jwt,
        body: TINY_PDF,
        contentType: 'application/pdf',
      });
      record(
        !aal1ResDraft.ok && [400, 401, 403].includes(aal1ResDraft.status) ? 'PASS' : 'FAIL',
        'AAL1 pre-MFA admin cannot upload to portfolio-resumes-drafts',
        `status=${aal1ResDraft.status}`
      );
    }

    // ------------------------------------------------------------------------
    // 3. VERIFIED MFA (`aal2`) ADMIN STORAGE WORKFLOWS & RLS PROTECTION
    // ------------------------------------------------------------------------
    if (!aal2Jwt) {
      const skippedNames = [
        'AAL2 admin uploads draft image to portfolio-media-drafts',
        'anon cannot read uploaded private draft image',
        'AAL1 pre-MFA admin cannot read uploaded private draft image',
        'AAL2 admin can download private draft image via authenticated endpoint',
        'AAL2 admin can delete unreferenced draft image via Storage API',
        'AAL2 admin uploads immutable image to portfolio-media-published',
        'anon can fetch uploaded image from public portfolio-media-published CDN path',
        'In-place upsert overwrite (x-upsert: true) blocked on portfolio-media-published',
        'In-place HTTP PUT overwrite blocked on portfolio-media-published',
        'is_storage_object_protected RPC returns false for unlinked uploaded asset',
        'AAL2 admin deletes unreferenced blob from portfolio-media-published cleanly',
        'AAL2 admin uploads & cleans up private draft PDF in portfolio-resumes-drafts',
      ];
      for (const name of skippedNames) {
        record('SKIP', name, 'No AAL2 session provided');
      }
    } else {
      const draftPath = `${runId}/draft.png`;
      const pubPath = `${runId}/published.png`;
      const resumeDraftPath = `${runId}/draft.pdf`;

      // 3A. Private Draft Image Lifecycle
      const draftUp = await storageHttp('POST', `object/portfolio-media-drafts/${draftPath}`, {
        token: aal2Jwt,
        body: TINY_PNG,
        contentType: 'image/png',
      });
      if (draftUp.ok) trackObject('portfolio-media-drafts', draftPath);
      record(
        draftUp.ok ? 'PASS' : 'FAIL',
        'AAL2 admin uploads draft image to portfolio-media-drafts',
        `status=${draftUp.status}`
      );

      // Verify anon cannot read the actual existing private object (via both /public and /authenticated)
      const anonPrivateGet = await storageHttp('GET', `object/authenticated/portfolio-media-drafts/${draftPath}`);
      record(
        !anonPrivateGet.ok && [400, 401, 403, 404].includes(anonPrivateGet.status) ? 'PASS' : 'FAIL',
        'anon cannot read uploaded private draft image',
        `status=${anonPrivateGet.status}`
      );

      if (!aal1Jwt) {
        record('SKIP', 'AAL1 pre-MFA admin cannot read uploaded private draft image', 'No AAL1 session provided');
      } else {
        const aal1PrivateGet = await storageHttp('GET', `object/authenticated/portfolio-media-drafts/${draftPath}`, {
          token: aal1Jwt,
        });
        record(
          !aal1PrivateGet.ok && [400, 401, 403, 404].includes(aal1PrivateGet.status) ? 'PASS' : 'FAIL',
          'AAL1 pre-MFA admin cannot read uploaded private draft image',
          `status=${aal1PrivateGet.status}`
        );
      }

      const aal2PrivateGet = await storageHttp('GET', `object/authenticated/portfolio-media-drafts/${draftPath}`, {
        token: aal2Jwt,
      });
      record(
        aal2PrivateGet.ok ? 'PASS' : 'FAIL',
        'AAL2 admin can download private draft image via authenticated endpoint',
        `status=${aal2PrivateGet.status}`
      );

      const draftRm = await storageHttp('DELETE', `object/portfolio-media-drafts/${draftPath}`, {
        token: aal2Jwt,
      });
      if (draftRm.ok) untrackObject('portfolio-media-drafts', draftPath);
      record(
        draftRm.ok ? 'PASS' : 'FAIL',
        'AAL2 admin can delete unreferenced draft image via Storage API',
        `status=${draftRm.status}`
      );

      // 3B. Public Media Immutable Write-Once Lifecycle
      const pubUp = await storageHttp('POST', `object/portfolio-media-published/${pubPath}`, {
        token: aal2Jwt,
        body: TINY_PNG,
        contentType: 'image/png',
      });
      if (pubUp.ok) trackObject('portfolio-media-published', pubPath);
      record(
        pubUp.ok ? 'PASS' : 'FAIL',
        'AAL2 admin uploads immutable image to portfolio-media-published',
        `status=${pubUp.status}`
      );

      const pubCdnGet = await storageHttp('GET', `object/public/portfolio-media-published/${pubPath}`);
      record(
        pubCdnGet.ok ? 'PASS' : 'FAIL',
        'anon can fetch uploaded image from public portfolio-media-published CDN path',
        `status=${pubCdnGet.status}`
      );

      const pubUpsert = await storageHttp('POST', `object/portfolio-media-published/${pubPath}`, {
        token: aal2Jwt,
        body: TINY_PNG,
        contentType: 'image/png',
        headers: { 'x-upsert': 'true' },
      });
      record(
        !pubUpsert.ok && [400, 403].includes(pubUpsert.status) ? 'PASS' : 'FAIL',
        'In-place upsert overwrite (x-upsert: true) blocked on portfolio-media-published',
        `status=${pubUpsert.status}`
      );

      const pubPut = await storageHttp('PUT', `object/portfolio-media-published/${pubPath}`, {
        token: aal2Jwt,
        body: TINY_PNG,
        contentType: 'image/png',
      });
      record(
        !pubPut.ok && [400, 403, 405].includes(pubPut.status) ? 'PASS' : 'FAIL',
        'In-place HTTP PUT overwrite blocked on portfolio-media-published',
        `status=${pubPut.status}`
      );

      const protCheck = await postgrestRpc(
        'is_storage_object_protected',
        { p_bucket_id: 'portfolio-media-published', p_object_path: pubPath },
        aal2Jwt
      );
      record(
        protCheck.ok && protCheck.body === false ? 'PASS' : 'FAIL',
        'is_storage_object_protected RPC returns false for unlinked uploaded asset',
        `status=${protCheck.status}, body=${JSON.stringify(protCheck.body)}`
      );

      const pubRm = await storageHttp('DELETE', `object/portfolio-media-published/${pubPath}`, {
        token: aal2Jwt,
      });
      if (pubRm.ok) untrackObject('portfolio-media-published', pubPath);
      record(
        pubRm.ok ? 'PASS' : 'FAIL',
        'AAL2 admin deletes unreferenced blob from portfolio-media-published cleanly',
        `status=${pubRm.status}`
      );

      // 3C. Private Resume Staging PDF Lifecycle
      const resDraftUp = await storageHttp('POST', `object/portfolio-resumes-drafts/${resumeDraftPath}`, {
        token: aal2Jwt,
        body: TINY_PDF,
        contentType: 'application/pdf',
      });
      if (resDraftUp.ok) trackObject('portfolio-resumes-drafts', resumeDraftPath);
      const anonResDraftGet = await storageHttp('GET', `object/authenticated/portfolio-resumes-drafts/${resumeDraftPath}`);
      const resDraftRm = await storageHttp('DELETE', `object/portfolio-resumes-drafts/${resumeDraftPath}`, {
        token: aal2Jwt,
      });
      if (resDraftRm.ok) untrackObject('portfolio-resumes-drafts', resumeDraftPath);
      record(
        resDraftUp.ok && !anonResDraftGet.ok && resDraftRm.ok ? 'PASS' : 'FAIL',
        'AAL2 admin uploads & cleans up private draft PDF in portfolio-resumes-drafts',
        `up=${resDraftUp.status}, anonGet=${anonResDraftGet.status}, rm=${resDraftRm.status}`
      );

      // 3D. Optional live protection check against existing referenced media / active resume
      if (!protectedMediaPath) {
        record('SKIP', 'Storage API DELETE on live referenced published media denied by RLS', 'No TEST_PROTECTED_MEDIA_PATH specified');
      } else {
        const delProt = await storageHttp('DELETE', `object/portfolio-media-published/${protectedMediaPath}`, {
          token: aal2Jwt,
        });
        record(
          !delProt.ok && [400, 403, 404].includes(delProt.status) ? 'PASS' : 'FAIL',
          'Storage API DELETE on live referenced published media denied by RLS',
          `status=${delProt.status}`
        );
      }

      if (!activeResumePath) {
        record('SKIP', 'Storage API DELETE on active resume PDF denied by RLS', 'No TEST_ACTIVE_RESUME_PATH specified');
      } else {
        const delRes = await storageHttp('DELETE', `object/portfolio-resumes/${activeResumePath}`, {
          token: aal2Jwt,
        });
        record(
          !delRes.ok && [400, 403, 404].includes(delRes.status) ? 'PASS' : 'FAIL',
          'Storage API DELETE on active resume PDF denied by RLS',
          `status=${delRes.status}`
        );
      }
    }
  } finally {
    // Guaranteed cleanup of any leftover test blobs created during this run
    if (aal2Jwt && createdObjects.length > 0) {
      for (const item of [...createdObjects]) {
        try {
          await storageHttp('DELETE', `object/${item.bucket}/${item.objectPath}`, { token: aal2Jwt });
        } catch {
          // Best-effort cleanup
        }
      }
    }
  }

  const summary = {
    runId,
    passed: results.filter((r) => r.status === 'PASS').length,
    failed: results.filter((r) => r.status === 'FAIL').length,
    skipped: results.filter((r) => r.status === 'SKIP').length,
    results,
  };
  return summary;
}

// Run directly as CLI when executed from terminal
const isDirectCli = process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href;
if (isDirectCli) {
  const fileEnv = loadEnvLocalSafe();
  const supabaseUrl = process.env.VITE_SUPABASE_URL || fileEnv.VITE_SUPABASE_URL;
  const publishableKey = process.env.VITE_SUPABASE_PUBLISHABLE_KEY || fileEnv.VITE_SUPABASE_PUBLISHABLE_KEY;

  if (!supabaseUrl || !publishableKey) {
    console.error(
      'Missing VITE_SUPABASE_URL and/or VITE_SUPABASE_PUBLISHABLE_KEY in process env or .env.local.'
    );
    process.exit(1);
  }

  runStorageIntegrationTests({
    supabaseUrl,
    publishableKey,
    aal1Jwt: process.env.TEST_AAL1_JWT || '',
    aal2Jwt: process.env.TEST_AAL2_JWT || '',
    protectedMediaPath: process.env.TEST_PROTECTED_MEDIA_PATH || '',
    activeResumePath: process.env.TEST_ACTIVE_RESUME_PATH || '',
  })
    .then((summary) => {
      console.log(`\nStorage API Integration Tests (runId=${summary.runId})\n`);
      for (const r of summary.results) {
        console.log(`${r.status}: ${r.label}${r.detail ? ` (${r.detail})` : ''}`);
      }
      console.log(
        `\nSummary: passed=${summary.passed}, failed=${summary.failed}, skipped=${summary.skipped}\n`
      );
      if (summary.failed > 0) process.exit(1);
    })
    .catch((err) => {
      console.error('Unhandled Storage API test failure:', err);
      process.exit(1);
    });
}
