#!/usr/bin/env node
/**
 * ============================================================================
 * MIDHY PORTFOLIO V2 — CONTROLLED DEFERRED SECURITY VALIDATION PLAN
 * ============================================================================
 * Covers the two Storage API checks deferred during Milestone A (`2 SKIPPED`):
 *   1. Referenced published media deletion protection (using DISPOSABLE PNG)
 *   2. Active resume PDF deletion protection (using DISPOSABLE PDF / non-destructive checks)
 *   3. Post-Milestone-B base-table vs published-view access control verification
 *
 * CRITICAL SAFETY GUARANTEE:
 *   - NEVER runs HTTP DELETE against real portfolio images or `Midhun_M_Resume.pdf`.
 *   - Uses strictly isolated disposable fixtures under `sec_api_test/disposable_<runId>/...`.
 *   - Guarantees cleanup in `finally` blocks even when assertions fail.
 *   - Requires explicit operator opt-in (`--execute` + live AAL2 bearer token in memory)
 *     and prints its dry-run verification plan by default.
 * ============================================================================
 */

import fs from 'node:fs';
import path from 'node:path';
import readline from 'node:readline';
import { fileURLToPath } from 'node:url';

const TINY_PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  'base64'
);

const TINY_PDF = Buffer.from('%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF\n', 'utf8');

function loadPublicEnv(cwd = process.cwd()) {
  const env = {};
  const envPath = path.join(cwd, '.env.local');
  if (!fs.existsSync(envPath)) return env;
  for (const rawLine of fs.readFileSync(envPath, 'utf8').split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#') || !line.includes('=')) continue;
    const eq = line.indexOf('=');
    const k = line.slice(0, eq).trim();
    let v = line.slice(eq + 1).trim();
    if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) {
      v = v.slice(1, -1);
    }
    if (k === 'VITE_SUPABASE_URL' || k === 'VITE_SUPABASE_PUBLISHABLE_KEY') env[k] = v;
  }
  return env;
}

async function readHiddenToken(prompt) {
  if (!process.stdin.isTTY) {
    throw new Error('Interactive TTY required for masked AAL2 token input.');
  }
  return await new Promise((resolve, reject) => {
    const rl = readline.createInterface({ input: process.stdin, output: process.stdout, terminal: true });
    const orig = rl._writeToOutput;
    rl._writeToOutput = function (str) {
      if (str.includes(prompt) || str === '\n' || str === '\r' || str === '\r\n') {
        orig.call(this, str);
      } else {
        orig.call(this, '*');
      }
    };
    rl.question(prompt, (val) => {
      rl.close();
      process.stdout.write('\n');
      const cleaned = (val || '').trim();
      if (!cleaned) reject(new Error('Empty AAL2 JWT provided.'));
      else resolve(cleaned);
    });
  });
}

export function buildDeferredTestPlan() {
  return {
    scope: 'Milestone B Deferred Storage & Access-Control Plan (Non-Destructive)',
    safetyRules: [
      'Uses exclusively disposable fixtures under sec_api_test/disposable_<runId>/',
      'NEVER sends DELETE against real portfolio assets or active Midhun_M_Resume.pdf',
      'RPC protection checks alone are NOT counted as sufficient proof — performs live Storage API DELETE denials + post-denial object survival GET checks',
      'Must execute DEFERRED-02 BEFORE activating real portfolio resume while zero active resumes exist',
      'Releases fixture references safely before deterministic Storage cleanup in finally blocks',
    ],
    checks: [
      {
        id: 'DEFERRED-01',
        name: 'Referenced Published Media Deletion Protection',
        method:
          'Upload disposable 1x1 PNG -> insert disposable media_assets + draft projects row -> publish via rpc/publish_content (genuinely published media reference) -> attempt Storage API DELETE (assert 400/403/404 denial) -> verify protected PNG remains intact via GET (200, exact bytes) -> release via rpc/archive_content + rpc/delete_content + rpc/delete_media_asset -> verify unlinked Storage DELETE succeeds cleanly.',
      },
      {
        id: 'DEFERRED-02',
        name: 'Active Resume PDF Deletion Protection (Pre-Real-Resume Activation)',
        method:
          'Verify v_published_active_resume is empty -> upload disposable 1-page PDF to portfolio-resumes -> insert disposable media_assets + resume_documents (draft-only columns) -> activate via rpc/activate_resume (no direct protected column bypass) -> attempt Storage API DELETE (assert 400/403/404 denial) -> verify protected PDF remains intact via GET (200, exact bytes) -> retire via rpc/retire_resume -> delete disposable PDF cleanly.',
      },
      {
        id: 'AAL1-RESUME-UPLOAD',
        name: 'AAL1 Pre-MFA Upload Denial on Public Resume Bucket',
        method:
          'Attempt POST upload to portfolio-resumes using TEST_AAL1_JWT -> assert HTTP 400/401/403 denial and confirm object was not persisted (mandatory in live run).',
      },
      {
        id: 'UNAUTHORIZED-AUTH-STORAGE',
        name: 'Unauthorized Non-Admin Authenticated Storage & Workflow Denial (Mandatory)',
        method:
          'Attempt unauthorized upload to all 4 buckets, private draft reads on portfolio-media-drafts/portfolio-resumes-drafts, private REST selects (admin_audit_logs, content_revisions), and rpc/publish_content using TEST_NON_ADMIN_JWT -> assert all denied/empty; fails if TEST_NON_ADMIN_JWT is omitted in live execution.',
      },
      {
        id: 'EXTRA-AC-01',
        name: 'Anonymous Access Control Baseline Verification (Read-Only Table, Column-Scope & View Boundaries)',
        method:
          'Strictly read-only GET checks: verify anon receives HTTP 401/403 (PostgreSQL 42501) on restricted tables (admin_users[user_id,*], admin_audit_logs, content_revisions) and draft/restricted columns (projects[draft_data,slug,has_unpublished_changes,updated_by,*], site_settings[draft_data,*]); verify permitted published-only columns return 200 with zero draft/retired rows; verify approved v_published_* views return 200. Anonymous mutation denial is proven by migration 002 REVOKE ALL, PostgreSQL 16 rls_negative_security_tests.sql Suite 1, and Stage 1 Storage API HTTP 400 denials.',
      },
    ],
  };
}

function createRestAndStorageHelpers(baseUrl, publishableKey, fetchImpl) {
  const cleanUrl = baseUrl.replace(/\/+$/, '');
  const rest = async (method, pathAndQuery, { token = publishableKey, body, prefer } = {}) => {
    const headers = {
      apikey: publishableKey,
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    };
    if (prefer) headers.Prefer = prefer;
    const res = await fetchImpl(`${cleanUrl}/rest/v1/${pathAndQuery}`, {
      method,
      headers,
      body: body !== undefined ? JSON.stringify(body) : undefined,
    });
    const text = await res.text();
    let json = text;
    try {
      json = JSON.parse(text);
    } catch {
      // keep raw
    }
    return { status: res.status, ok: res.ok, body: json };
  };

  const storage = async (method, urlPath, { token = publishableKey, body, contentType } = {}) => {
    const headers = {
      apikey: publishableKey,
      Authorization: `Bearer ${token}`,
    };
    if (contentType) headers['Content-Type'] = contentType;
    const res = await fetchImpl(`${cleanUrl}/storage/v1/${urlPath}`, { method, headers, body });
    const arrayBuf = await res.arrayBuffer();
    const buf = Buffer.from(arrayBuf);
    return { status: res.status, ok: res.ok, bytes: buf, text: buf.toString('utf8') };
  };

  return { cleanUrl, rest, storage };
}

function isPermissionDenied42501(res) {
  const pgCode = res?.body && typeof res.body === 'object' ? res.body.code : undefined;
  return !res.ok && [401, 403].includes(res.status) && (!pgCode || pgCode === '42501');
}

async function runAnonAccessBoundaryChecks(rest) {
  const checks = [];

  // Restricted tables: never rely on HTTP 400 / nonexistent column 42703
  for (const [idSuffix, query] of [
    ['admin_users_pk', 'admin_users?select=user_id&limit=1'],
    ['admin_users_all', 'admin_users?select=*&limit=1'],
    ['admin_audit_logs', 'admin_audit_logs?select=id&limit=1'],
    ['content_revisions', 'content_revisions?select=id&limit=1'],
  ]) {
    const r = await rest('GET', query);
    const pgCode = r?.body && typeof r.body === 'object' ? r.body.code || '' : '';
    checks.push({
      id: `EXTRA-AC-${idSuffix}`,
      status: isPermissionDenied42501(r) ? 'PASS' : 'FAIL',
      detail: `anon GET /rest/v1/${query} -> HTTP ${r.status}${pgCode ? ` (code=${pgCode})` : ''}`,
    });
  }

  // Restricted draft/internal columns on column-scoped anon tables + star selects
  for (const [idSuffix, query] of [
    ['projects_draft_data', 'projects?select=draft_data&limit=1'],
    ['projects_draft_slug', 'projects?select=slug&limit=1'],
    ['projects_dirty_flag', 'projects?select=has_unpublished_changes&limit=1'],
    ['projects_updated_by', 'projects?select=updated_by&limit=1'],
    ['projects_star', 'projects?select=*&limit=1'],
    ['site_settings_draft_data', 'site_settings?select=draft_data&limit=1'],
    ['site_settings_star', 'site_settings?select=*&limit=1'],
  ]) {
    const r = await rest('GET', query);
    const pgCode = r?.body && typeof r.body === 'object' ? r.body.code || '' : '';
    checks.push({
      id: `EXTRA-AC-${idSuffix}`,
      status: isPermissionDenied42501(r) ? 'PASS' : 'FAIL',
      detail: `anon GET /rest/v1/${query} -> HTTP ${r.status}${pgCode ? ` (code=${pgCode})` : ''}`,
    });
  }

  // Permitted published-only column queries required for security_invoker views (must expose 0 draft/retired rows)
  const pubProj = await rest('GET', 'projects?select=id,status&limit=20');
  const pubProjOnly =
    pubProj.ok &&
    Array.isArray(pubProj.body) &&
    pubProj.body.every((row) => row.status === 'published');
  checks.push({
    id: 'EXTRA-AC-projects_published_cols_only',
    status: pubProjOnly ? 'PASS' : 'FAIL',
    detail: `anon GET /rest/v1/projects?select=id,status -> HTTP ${pubProj.status}, rows=${Array.isArray(pubProj.body) ? pubProj.body.length : 'err'}`,
  });

  const pubSite = await rest('GET', 'site_settings?select=id,status&limit=5');
  const pubSiteOnly =
    pubSite.ok &&
    Array.isArray(pubSite.body) &&
    pubSite.body.every((row) => row.status === 'published');
  checks.push({
    id: 'EXTRA-AC-site_settings_published_cols_only',
    status: pubSiteOnly ? 'PASS' : 'FAIL',
    detail: `anon GET /rest/v1/site_settings?select=id,status -> HTTP ${pubSite.status}, rows=${Array.isArray(pubSite.body) ? pubSite.body.length : 'err'}`,
  });

  const pubRes = await rest('GET', 'resume_documents?select=id,version_label,is_active&limit=20');
  const pubResActiveOnly =
    pubRes.ok &&
    Array.isArray(pubRes.body) &&
    pubRes.body.every((row) => row.is_active === true);
  checks.push({
    id: 'EXTRA-AC-resume_documents_active_only',
    status: pubResActiveOnly ? 'PASS' : 'FAIL',
    detail: `anon GET /rest/v1/resume_documents?select=id,version_label,is_active -> HTTP ${pubRes.status}, activeRows=${Array.isArray(pubRes.body) ? pubRes.body.length : 'err'}`,
  });

  // Approved security_invoker published views must return HTTP 200 (read-only)
  for (const viewName of [
    'v_published_site_settings',
    'v_published_projects',
    'v_published_personal_sections',
    'v_published_case_studies',
    'v_published_active_resume',
  ]) {
    const r = await rest('GET', `${viewName}?select=*&limit=1`);
    checks.push({
      id: `EXTRA-AC-${viewName}`,
      status: r.ok ? 'PASS' : 'FAIL',
      detail: `anon GET /rest/v1/${viewName} -> HTTP ${r.status}`,
    });
  }

  return checks;
}

function isStorageMissingObjectResponse(res) {
  if (res.ok || ![400, 404].includes(res.status)) return false;
  if (res.status === 404 && (!res.text || res.text === 'Not Found')) return true;
  try {
    const body = JSON.parse(res.text);
    return Boolean(
      body &&
        typeof body === 'object' &&
        (body.code === 'NoSuchKey' || body.error === 'not_found' || String(body.statusCode) === '404')
    );
  } catch {
    return false;
  }
}

export async function verifyPublicPostCleanupReadOnly({
  baseUrl,
  publishableKey,
  targetRunIds = ['disposable_1796500830184_b86eab', 'disposable_1796500836184_a963df'],
  fetchImpl = fetch,
}) {
  const { rest, storage } = createRestAndStorageHelpers(baseUrl, publishableKey, fetchImpl);
  return await inspectPublicPostCleanupWithHelpers({ rest, storage, targetRunIds });
}

async function inspectPublicPostCleanupWithHelpers({ rest, storage, targetRunIds = [] }) {
  const postCleanActiveResume = await rest('GET', 'v_published_active_resume?select=*&limit=5');
  const postCleanProjects = await rest('GET', 'v_published_projects?select=id,slug&limit=50');
  const noPublicDisposableProj =
    postCleanProjects.ok &&
    Array.isArray(postCleanProjects.body) &&
    !postCleanProjects.body.some((row) => String(row.slug || '').startsWith('disposable-'));
  const noPublicActiveResume =
    postCleanActiveResume.ok &&
    Array.isArray(postCleanActiveResume.body) &&
    postCleanActiveResume.body.length === 0;

  const cb = Date.now();
  const cdnChecks = [];
  for (const rid of targetRunIds) {
    if (!rid) continue;
    const mediaRes = await storage('GET', `object/public/portfolio-media-published/sec_api_test/${rid}/protected-cover.png?cb=${cb}`);
    const pdfRes = await storage('GET', `object/public/portfolio-resumes/sec_api_test/${rid}/active-resume.pdf?cb=${cb}`);
    cdnChecks.push({
      rid,
      mediaStatus: mediaRes.status,
      mediaMissingConfirmed: isStorageMissingObjectResponse(mediaRes),
      pdfStatus: pdfRes.status,
      pdfMissingConfirmed: isStorageMissingObjectResponse(pdfRes),
    });
  }

  const allCdnGone =
    cdnChecks.length > 0 && cdnChecks.every((c) => c.mediaMissingConfirmed && c.pdfMissingConfirmed);

  return {
    noPublicActiveResume,
    publicActiveResumeCount: Array.isArray(postCleanActiveResume.body) ? postCleanActiveResume.body.length : 'err',
    noPublicDisposableProj,
    publicProjectsStatus: postCleanProjects.status,
    allCdnGone,
    cdnChecks,
  };
}

async function verifyStorageCleanupViaApiAndCdn({ storage, rest, aal2Jwt, targetRunIds = [], checkGlobalPrefix = false }) {
  const bucketCounts = {};
  let totalRemaining = 0;
  let listError = null;
  const listPrefix = checkGlobalPrefix || targetRunIds.length > 1 ? 'sec_api_test' : `sec_api_test/${targetRunIds[0] || ''}`;

  for (const bucket of [
    'portfolio-media-published',
    'portfolio-resumes',
    'portfolio-media-drafts',
    'portfolio-resumes-drafts',
  ]) {
    const res = await storage('POST', `object/list/${bucket}`, {
      token: aal2Jwt,
      contentType: 'application/json',
      body: JSON.stringify({ prefix: listPrefix, limit: 100, offset: 0 }),
    });
    if (!res.ok) {
      listError = `${bucket}:${res.status}`;
      bucketCounts[bucket] = -1;
      continue;
    }
    let parsed = [];
    try {
      parsed = JSON.parse(res.text);
    } catch {
      parsed = [];
    }
    const items = Array.isArray(parsed) ? parsed : [];
    bucketCounts[bucket] = items.length;
    totalRemaining += items.length;
  }

  const pubCheck = await inspectPublicPostCleanupWithHelpers({ rest, storage, targetRunIds });

  const ok =
    listError === null &&
    totalRemaining === 0 &&
    pubCheck.noPublicActiveResume &&
    pubCheck.noPublicDisposableProj &&
    pubCheck.allCdnGone;

  return {
    id: 'POST-CLEANUP-VERIFICATION',
    status: ok ? 'PASS' : 'FAIL',
    detail: `storageList(${listPrefix})=${totalRemaining} (${JSON.stringify(bucketCounts)}), publicActiveResumes=${pubCheck.publicActiveResumeCount}, noDisposablePublicProjects=${String(pubCheck.noPublicDisposableProj)} (HTTP ${pubCheck.publicProjectsStatus}), cacheBustedCdn=${JSON.stringify(pubCheck.cdnChecks.map((c) => ({ run: c.rid.slice(-6), media: c.mediaStatus, mediaNoSuchKey: c.mediaMissingConfirmed, pdf: c.pdfStatus, pdfNoSuchKey: c.pdfMissingConfirmed })))}${listError ? `, listError=${listError}` : ''}`,
  };
}

export async function runTargetedStage2Verification({
  baseUrl,
  publishableKey,
  aal2Jwt,
  targetRunIds = ['disposable_1796500830184_b86eab', 'disposable_1796500836184_a963df'],
  tempNonAdminUserId = '175f3dd3-271e-477a-8076-3da3e3feb4f1',
  fetchImpl = fetch,
}) {
  const { rest, storage } = createRestAndStorageHelpers(baseUrl, publishableKey, fetchImpl);
  const results = [];
  results.push(...(await runAnonAccessBoundaryChecks(rest)));

  // Read-only AAL2 reconciliation of BOTH retained retired test resume rows & media links + allowlist exclusion
  const resRows = await rest(
    'GET',
    'resume_documents?id=in.(12914d5a-9518-4d34-b76c-c41b55bb8e5b,1cfa9ac5-e815-4772-964e-1346c81cefe0)&select=id,media_asset_id,version_label,is_active,retired_at',
    { token: aal2Jwt }
  );
  const mediaRows = await rest(
    'GET',
    'media_assets?id=in.(1bf81f32-e2af-400f-b16c-811d80ca7a98,d823955b-f7ec-40f4-93d2-b91246d63755)&select=id,bucket_name,visibility_scope,object_path',
    { token: aal2Jwt }
  );
  const activeResRows = await rest('GET', 'resume_documents?is_active=eq.true&select=id', { token: aal2Jwt });
  const adminRows = await rest('GET', 'admin_users?select=user_id,role,is_active', { token: aal2Jwt });

  const expectedLinks = new Map([
    [
      '12914d5a-9518-4d34-b76c-c41b55bb8e5b',
      {
        version: 'disposable-b86eab',
        mediaId: '1bf81f32-e2af-400f-b16c-811d80ca7a98',
        path: 'sec_api_test/disposable_1796500830184_b86eab/active-resume.pdf',
      },
    ],
    [
      '1cfa9ac5-e815-4772-964e-1346c81cefe0',
      {
        version: 'disposable-a963df',
        mediaId: 'd823955b-f7ec-40f4-93d2-b91246d63755',
        path: 'sec_api_test/disposable_1796500836184_a963df/active-resume.pdf',
      },
    ],
  ]);

  const mediaMap = new Map(
    (Array.isArray(mediaRows.body) ? mediaRows.body : []).map((m) => [m.id, m])
  );
  const resList = Array.isArray(resRows.body) ? resRows.body : [];
  const allRetiredLinked =
    resRows.ok &&
    mediaRows.ok &&
    activeResRows.ok &&
    Array.isArray(activeResRows.body) &&
    activeResRows.body.length === 0 &&
    resList.length === 2 &&
    resList.every((r) => {
      const exp = expectedLinks.get(r.id);
      const m = mediaMap.get(r.media_asset_id);
      return (
        exp &&
        r.is_active === false &&
        r.retired_at !== null &&
        r.version_label === exp.version &&
        r.media_asset_id === exp.mediaId &&
        m &&
        m.object_path === exp.path &&
        m.bucket_name === 'portfolio-resumes'
      );
    });

  results.push({
    id: 'RETAINED-RESUME-RELATIONSHIPS',
    status: allRetiredLinked ? 'PASS' : 'FAIL',
    detail: `retiredResumesMatched=${resList.length}/2 (all is_active=false), activeResumes=${Array.isArray(activeResRows.body) ? activeResRows.body.length : 'err'}, linkedMediaMatched=${mediaMap.size}/2`,
  });

  const adminList = Array.isArray(adminRows.body) ? adminRows.body : [];
  const tempExcluded =
    adminRows.ok &&
    adminList.length === 1 &&
    adminList[0].is_active === true &&
    adminList[0].user_id !== tempNonAdminUserId;

  results.push({
    id: 'NON-ADMIN-ALLOWLIST-CHECK',
    status: tempExcluded ? 'PASS' : 'FAIL',
    detail: `activeOwnersVisible=${adminList.length}, tempNonAdminExcludedFromAllowlist=${String(tempExcluded)} (uid=${tempNonAdminUserId})`,
  });

  results.push(
    await verifyStorageCleanupViaApiAndCdn({
      storage,
      rest,
      aal2Jwt,
      targetRunIds: Array.isArray(targetRunIds) ? targetRunIds : [targetRunIds].filter(Boolean),
      checkGlobalPrefix: true,
    })
  );
  return {
    mode: 'STAGE2_TARGETED_RETEST_READ_ONLY (0 mutations, 0 fixtures created)',
    runId: Array.isArray(targetRunIds) ? targetRunIds.join(',') : String(targetRunIds),
    results,
  };
}

export async function runDisposableDeferredSuite({
  baseUrl,
  publishableKey,
  aal2Jwt,
  aal1Jwt = '',
  nonAdminJwt = '',
  fetchImpl = fetch,
}) {
  const runId = `disposable_${Date.now()}_${Math.random().toString(16).slice(2, 8)}`;
  const mediaPath = `sec_api_test/${runId}/protected-cover.png`;
  const resumePath = `sec_api_test/${runId}/active-resume.pdf`;
  const draftMediaPath = `sec_api_test/${runId}/existing-draft-media.png`;
  const draftResumePath = `sec_api_test/${runId}/existing-draft-resume.pdf`;
  const aal1DeniedPath = `sec_api_test/${runId}/aal1-denied.pdf`;
  const unauthPath = `sec_api_test/${runId}/unauth-denied.pdf`;
  const results = [];
  const retainedRecords = {
    deletedProjectId: null,
    deletedMediaAssetId: null,
    retiredResumeDocId: null,
    retiredResumeVersionLabel: null,
    retiredResumeMediaAssetId: null,
    retiredResumeObjectPath: null,
    storageObjectsCleaned: [],
  };

  const { cleanUrl, rest, storage } = createRestAndStorageHelpers(baseUrl, publishableKey, fetchImpl);

  // EXTRA-AC-01: Anonymous access check (restricted tables, draft columns, mutations vs security_invoker views)
  results.push(...(await runAnonAccessBoundaryChecks(rest)));

  // DEFERRED-01: Disposable genuinely PUBLISHED media protection via publish_content + workflow cleanup
  let mediaAssetId = null;
  let tempProjectId = null;
  let finalProjectId = null;
  let finalMediaAssetId = null;
  let projectPublished = false;
  try {
    const up = await storage('POST', `object/portfolio-media-published/${mediaPath}`, {
      token: aal2Jwt,
      body: TINY_PNG,
      contentType: 'image/png',
    });
    if (!up.ok) throw new Error(`Disposable image upload failed: ${up.status}`);

    const insMedia = await rest('POST', 'media_assets', {
      token: aal2Jwt,
      prefer: 'return=representation',
      body: {
        bucket_name: 'portfolio-media-published',
        visibility_scope: 'published',
        object_path: mediaPath,
        public_url: `${cleanUrl}/storage/v1/object/public/portfolio-media-published/${mediaPath}`,
        mime_type: 'image/png',
        byte_size: TINY_PNG.byteLength,
        alt_text: 'Disposable protection test fixture',
        folder: 'sec_api_test',
      },
    });
    mediaAssetId = Array.isArray(insMedia.body) ? insMedia.body[0]?.id : null;
    finalMediaAssetId = mediaAssetId;
    retainedRecords.deletedMediaAssetId = mediaAssetId;
    if (!mediaAssetId) throw new Error(`Failed to insert disposable media_assets row (${insMedia.status})`);

    const insProj = await rest('POST', 'projects', {
      token: aal2Jwt,
      prefer: 'return=representation',
      body: {
        slug: `disposable-prot-${runId.slice(-6)}`.replace(/[^a-z0-9-]/g, '-'),
        is_visible: true,
        cover_media_id: mediaAssetId,
        draft_data: {
          number: '99 / TEST',
          category: 'Security Test',
          actionLabel: 'TEST',
          pixelWord: 'TEST',
          title: 'Disposable Protection Fixture',
          summary: 'Disposable test fixture cleaned immediately.',
          tags: ['Security'],
          theme: 'dark',
          inProgress: false,
        },
      },
    });
    tempProjectId = Array.isArray(insProj.body) ? insProj.body[0]?.id : null;
    finalProjectId = tempProjectId;
    retainedRecords.deletedProjectId = tempProjectId;
    if (!tempProjectId) throw new Error(`Failed to insert disposable project row (${insProj.status})`);

    const pubProj = await rest('POST', 'rpc/publish_content', {
      token: aal2Jwt,
      body: {
        p_table: 'projects',
        p_id: tempProjectId,
        p_note: 'DEFERRED-01 published media protection fixture',
      },
    });
    if (!pubProj.ok) throw new Error(`Failed to publish disposable project (${pubProj.status})`);
    projectPublished = true;

    const delDenied = await storage('DELETE', `object/portfolio-media-published/${mediaPath}`, {
      token: aal2Jwt,
    });
    const stillIntact = await storage('GET', `object/public/portfolio-media-published/${mediaPath}`);
    const intactMatch = stillIntact.ok && stillIntact.bytes.equals(TINY_PNG);

    results.push({
      id: 'DEFERRED-01',
      status: projectPublished && !delDenied.ok && [400, 403, 404].includes(delDenied.status) && intactMatch ? 'PASS' : 'FAIL',
      detail: `published=true, deleteAttempt=${delDenied.status}, objectIntact=${String(intactMatch)}`,
    });
  } finally {
    if (tempProjectId) {
      await rest('POST', 'rpc/archive_content', {
        token: aal2Jwt,
        body: { p_table: 'projects', p_id: tempProjectId, p_note: 'DEFERRED-01 fixture cleanup' },
      }).catch(() => {});
      await rest('POST', 'rpc/delete_content', {
        token: aal2Jwt,
        body: { p_table: 'projects', p_id: tempProjectId },
      }).catch(() => {});
      tempProjectId = null;
    }
    if (mediaAssetId) {
      await rest('POST', 'rpc/delete_media_asset', {
        token: aal2Jwt,
        body: { p_media_id: mediaAssetId },
      }).catch(() => {});
      mediaAssetId = null;
    }
    const cleanMedia = await storage('DELETE', `object/portfolio-media-published/${mediaPath}`, { token: aal2Jwt }).catch(
      () => ({ ok: false, status: 0 })
    );
    retainedRecords.storageObjectsCleaned.push({
      bucket: 'portfolio-media-published',
      objectPath: mediaPath,
      deletedHttpStatus: cleanMedia.status,
    });
    results.push({
      id: 'DEFERRED-01-CLEANUP',
      status: cleanMedia.ok ? 'PASS' : 'FAIL',
      detail: `archived+deleted project (${finalProjectId ?? 'none'}), deleted media_assets (${finalMediaAssetId ?? 'none'}) & deleted disposable PNG (${mediaPath}) -> HTTP ${cleanMedia.status}`,
    });
  }

  // DEFERRED-02: Actual active resume deletion protection via activate_resume / retire_resume RPCs
  const liveResumeRes = await rest('GET', 'v_published_active_resume?select=*&limit=1');
  const existingActive = Array.isArray(liveResumeRes.body) && liveResumeRes.body.length > 0;
  if (existingActive) {
    results.push({
      id: 'DEFERRED-02',
      status: 'SKIP',
      detail:
        'Live active resume already present; skipping disposable active-resume fixture to avoid disturbing live CV (RPC checks alone do not substitute). Run before activating real resume.',
    });
  } else {
    let tempResumeMediaId = null;
    let tempResumeDocId = null;
    let finalResumeMediaId = null;
    let finalResumeDocId = null;
    try {
      const upPdf = await storage('POST', `object/portfolio-resumes/${resumePath}`, {
        token: aal2Jwt,
        body: TINY_PDF,
        contentType: 'application/pdf',
      });
      if (!upPdf.ok) throw new Error(`Disposable resume upload failed: ${upPdf.status}`);

      const insResMedia = await rest('POST', 'media_assets', {
        token: aal2Jwt,
        prefer: 'return=representation',
        body: {
          bucket_name: 'portfolio-resumes',
          visibility_scope: 'resume',
          object_path: resumePath,
          public_url: `${cleanUrl}/storage/v1/object/public/portfolio-resumes/${resumePath}`,
          mime_type: 'application/pdf',
          byte_size: TINY_PDF.byteLength,
          alt_text: 'Disposable resume fixture',
          folder: 'sec_api_test',
        },
      });
      tempResumeMediaId = Array.isArray(insResMedia.body) ? insResMedia.body[0]?.id : null;
      finalResumeMediaId = tempResumeMediaId;
      retainedRecords.retiredResumeMediaAssetId = tempResumeMediaId;
      retainedRecords.retiredResumeObjectPath = resumePath;
      if (!tempResumeMediaId) throw new Error(`Failed to insert disposable resume media_assets (${insResMedia.status})`);

      const insResDoc = await rest('POST', 'resume_documents', {
        token: aal2Jwt,
        prefer: 'return=representation',
        body: {
          media_asset_id: tempResumeMediaId,
          version_label: `disposable-${runId.slice(-6)}`,
          notes: 'DEFERRED-02 disposable active resume fixture',
        },
      });
      tempResumeDocId = Array.isArray(insResDoc.body) ? insResDoc.body[0]?.id : null;
      finalResumeDocId = tempResumeDocId;
      retainedRecords.retiredResumeDocId = tempResumeDocId;
      retainedRecords.retiredResumeVersionLabel = `disposable-${runId.slice(-6)}`;
      if (!tempResumeDocId) throw new Error(`Failed to insert disposable resume_documents (${insResDoc.status})`);

      const actRes = await rest('POST', 'rpc/activate_resume', {
        token: aal2Jwt,
        body: { p_resume_id: tempResumeDocId },
      });
      if (!actRes.ok) throw new Error(`rpc/activate_resume failed (${actRes.status})`);

      const delPdfDenied = await storage('DELETE', `object/portfolio-resumes/${resumePath}`, { token: aal2Jwt });
      const pdfIntact = await storage('GET', `object/public/portfolio-resumes/${resumePath}`);
      const pdfMatch = pdfIntact.ok && pdfIntact.bytes.equals(TINY_PDF);

      results.push({
        id: 'DEFERRED-02',
        status: !delPdfDenied.ok && [400, 403, 404].includes(delPdfDenied.status) && pdfMatch ? 'PASS' : 'FAIL',
        detail: `activatedViaRpc=true, deleteAttempt=${delPdfDenied.status}, objectIntact=${String(pdfMatch)}`,
      });
    } finally {
      if (tempResumeDocId) {
        await rest('POST', 'rpc/retire_resume', {
          token: aal2Jwt,
          body: { p_resume_id: tempResumeDocId },
        }).catch(() => {});
        tempResumeDocId = null;
      }
      const cleanPdf = await storage('DELETE', `object/portfolio-resumes/${resumePath}`, { token: aal2Jwt }).catch(
        () => ({ ok: false, status: 0 })
      );
      retainedRecords.storageObjectsCleaned.push({
        bucket: 'portfolio-resumes',
        objectPath: resumePath,
        deletedHttpStatus: cleanPdf.status,
      });
      results.push({
        id: 'DEFERRED-02-CLEANUP',
        status: cleanPdf.ok ? 'PASS' : 'FAIL',
        detail: `retired resume_documents (${finalResumeDocId ?? 'none'}; media_asset=${finalResumeMediaId ?? 'none'}) via rpc/retire_resume & deleted disposable PDF (${resumePath}) -> HTTP ${cleanPdf.status}`,
      });
    }
  }

  // AAL1-RESUME-UPLOAD: AAL1 pre-MFA upload denial to public portfolio-resumes bucket (Mandatory)
  if (!aal1Jwt) {
    results.push({
      id: 'AAL1-RESUME-UPLOAD',
      status: 'FAIL',
      detail: 'MISSING_MANDATORY_TEST_AAL1_JWT: supply an AAL1 session JWT alongside AAL2 JWT so AAL1 resume upload denial is actually verified.',
    });
  } else {
    const aal1Up = await storage('POST', `object/portfolio-resumes/${aal1DeniedPath}`, {
      token: aal1Jwt,
      body: TINY_PDF,
      contentType: 'application/pdf',
    });
    if (aal1Up.ok) {
      await storage('DELETE', `object/portfolio-resumes/${aal1DeniedPath}`, { token: aal2Jwt }).catch(() => {});
    }
    results.push({
      id: 'AAL1-RESUME-UPLOAD',
      status: !aal1Up.ok && [400, 401, 403].includes(aal1Up.status) ? 'PASS' : 'FAIL',
      detail: `AAL1 upload to portfolio-resumes -> HTTP ${aal1Up.status}`,
    });
  }

  // UNAUTHORIZED-AUTH-STORAGE: Non-admin authenticated user denied Storage writes, private draft reads & admin REST/RPC (Mandatory)
  if (!nonAdminJwt) {
    results.push({
      id: 'UNAUTHORIZED-AUTH-STORAGE',
      status: 'FAIL',
      detail:
        'MISSING_MANDATORY_TEST_NON_ADMIN_JWT: supply a non-allowlisted authenticated JWT (role=authenticated, absent from admin_users) to execute mandatory non-admin check.',
    });
  } else {
    let draftMediaUploaded = false;
    let draftResumeUploaded = false;
    try {
      // Seed genuinely existing disposable private draft objects with AAL2 first so
      // non-admin GET denials prove RLS blocking rather than missing-object 404s.
      const upDraftMedia = await storage('POST', `object/portfolio-media-drafts/${draftMediaPath}`, {
        token: aal2Jwt,
        body: TINY_PNG,
        contentType: 'image/png',
      });
      draftMediaUploaded = upDraftMedia.ok;
      const aal2VerifyDraftMedia = draftMediaUploaded
        ? await storage('GET', `object/authenticated/portfolio-media-drafts/${draftMediaPath}`, { token: aal2Jwt })
        : { ok: false, status: 0, bytes: Buffer.alloc(0) };

      const upDraftResume = await storage('POST', `object/portfolio-resumes-drafts/${draftResumePath}`, {
        token: aal2Jwt,
        body: TINY_PDF,
        contentType: 'application/pdf',
      });
      draftResumeUploaded = upDraftResume.ok;
      const aal2VerifyDraftResume = draftResumeUploaded
        ? await storage('GET', `object/authenticated/portfolio-resumes-drafts/${draftResumePath}`, { token: aal2Jwt })
        : { ok: false, status: 0, bytes: Buffer.alloc(0) };

      const draftFixturesExistForAdmin =
        draftMediaUploaded &&
        draftResumeUploaded &&
        aal2VerifyDraftMedia.ok &&
        aal2VerifyDraftMedia.bytes.equals(TINY_PNG) &&
        aal2VerifyDraftResume.ok &&
        aal2VerifyDraftResume.bytes.equals(TINY_PDF);

      const unauthUpResume = await storage('POST', `object/portfolio-resumes/${unauthPath}`, {
        token: nonAdminJwt,
        body: TINY_PDF,
        contentType: 'application/pdf',
      });
      const unauthUpPubMedia = await storage('POST', `object/portfolio-media-published/${unauthPath}.png`, {
        token: nonAdminJwt,
        body: TINY_PNG,
        contentType: 'image/png',
      });
      const unauthUpDraftMedia = await storage('POST', `object/portfolio-media-drafts/${unauthPath}.png`, {
        token: nonAdminJwt,
        body: TINY_PNG,
        contentType: 'image/png',
      });
      const unauthUpDraftResume = await storage('POST', `object/portfolio-resumes-drafts/${unauthPath}`, {
        token: nonAdminJwt,
        body: TINY_PDF,
        contentType: 'application/pdf',
      });
      const unauthReadDraftMedia = await storage('GET', `object/authenticated/portfolio-media-drafts/${draftMediaPath}`, {
        token: nonAdminJwt,
      });
      const unauthReadDraftResume = await storage('GET', `object/authenticated/portfolio-resumes-drafts/${draftResumePath}`, {
        token: nonAdminJwt,
      });
      const unauthRpcPublish = await rest('POST', 'rpc/publish_content', {
        token: nonAdminJwt,
        body: { p_table: 'site_settings', p_id: '1', p_note: 'unauthorized probe' },
      });
      if (unauthUpResume.ok) {
        await storage('DELETE', `object/portfolio-resumes/${unauthPath}`, { token: aal2Jwt }).catch(() => {});
      }
      if (unauthUpPubMedia.ok) {
        await storage('DELETE', `object/portfolio-media-published/${unauthPath}.png`, { token: aal2Jwt }).catch(() => {});
      }
      if (unauthUpDraftMedia.ok) {
        await storage('DELETE', `object/portfolio-media-drafts/${unauthPath}.png`, { token: aal2Jwt }).catch(() => {});
      }
      if (unauthUpDraftResume.ok) {
        await storage('DELETE', `object/portfolio-resumes-drafts/${unauthPath}`, { token: aal2Jwt }).catch(() => {});
      }
      const allDenied =
        draftFixturesExistForAdmin &&
        !unauthUpResume.ok &&
        !unauthUpPubMedia.ok &&
        !unauthUpDraftMedia.ok &&
        !unauthUpDraftResume.ok &&
        !unauthReadDraftMedia.ok &&
        !unauthReadDraftResume.ok &&
        !unauthRpcPublish.ok &&
        [
          unauthUpResume.status,
          unauthUpPubMedia.status,
          unauthUpDraftMedia.status,
          unauthUpDraftResume.status,
          unauthReadDraftMedia.status,
          unauthReadDraftResume.status,
          unauthRpcPublish.status,
        ].every((s) => [400, 401, 403, 404].includes(s));
      results.push({
        id: 'UNAUTHORIZED-AUTH-STORAGE',
        status: allDenied ? 'PASS' : 'FAIL',
        detail: `existingDraftsVerifiedByAdmin=${String(draftFixturesExistForAdmin)}, resumeUp=${unauthUpResume.status}, pubUp=${unauthUpPubMedia.status}, draftMediaUp=${unauthUpDraftMedia.status}, draftResUp=${unauthUpDraftResume.status}, existingDraftMediaGet=${unauthReadDraftMedia.status}, existingDraftResGet=${unauthReadDraftResume.status}, rpcPublish=${unauthRpcPublish.status}`,
      });
    } finally {
      const cleanDraftMedia = draftMediaUploaded
        ? await storage('DELETE', `object/portfolio-media-drafts/${draftMediaPath}`, { token: aal2Jwt }).catch(
            () => ({ ok: false, status: 0 })
          )
        : { ok: true, status: 204 };
      const cleanDraftResume = draftResumeUploaded
        ? await storage('DELETE', `object/portfolio-resumes-drafts/${draftResumePath}`, { token: aal2Jwt }).catch(
            () => ({ ok: false, status: 0 })
          )
        : { ok: true, status: 204 };
      retainedRecords.storageObjectsCleaned.push(
        { bucket: 'portfolio-media-drafts', objectPath: draftMediaPath, deletedHttpStatus: cleanDraftMedia.status },
        { bucket: 'portfolio-resumes-drafts', objectPath: draftResumePath, deletedHttpStatus: cleanDraftResume.status }
      );
      results.push({
        id: 'DRAFT-FIXTURES-CLEANUP',
        status: cleanDraftMedia.ok && cleanDraftResume.ok ? 'PASS' : 'FAIL',
        detail: `deleted existing private draft PNG (${draftMediaPath}) -> HTTP ${cleanDraftMedia.status}; deleted PDF (${draftResumePath}) -> HTTP ${cleanDraftResume.status}`,
      });
    }
  }

  // POST-CLEANUP PUBLIC EXPOSURE & STORAGE ABSENCE VERIFICATION
  results.push(
    await verifyStorageCleanupViaApiAndCdn({
      storage,
      rest,
      aal2Jwt,
      targetRunIds: [runId],
    })
  );

  return { runId, results, retainedRecords };
}

const isDirectRun =
  process.argv[1] && path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url));

if (isDirectRun) {
  const execute = process.argv.includes('--execute');
  if (!execute) {
    console.log(JSON.stringify(buildDeferredTestPlan(), null, 2));
  } else {
    const env = loadPublicEnv();
    if (!env.VITE_SUPABASE_URL || !env.VITE_SUPABASE_PUBLISHABLE_KEY) {
      console.error('Missing VITE_SUPABASE_URL or VITE_SUPABASE_PUBLISHABLE_KEY in .env.local');
      process.exit(1);
    }
    const aal2Jwt = process.env.TEST_AAL2_JWT || (await readHiddenToken('Enter transient AAL2 JWT: '));
    const aal1Jwt = process.env.TEST_AAL1_JWT || (await readHiddenToken('Enter transient AAL1 JWT: '));
    const nonAdminJwt =
      process.env.TEST_NON_ADMIN_JWT || (await readHiddenToken('Enter transient non-admin authenticated JWT: '));
    delete process.env.TEST_AAL2_JWT;
    delete process.env.TEST_AAL1_JWT;
    delete process.env.TEST_NON_ADMIN_JWT;
    const report = await runDisposableDeferredSuite({
      baseUrl: env.VITE_SUPABASE_URL,
      publishableKey: env.VITE_SUPABASE_PUBLISHABLE_KEY,
      aal2Jwt,
      aal1Jwt,
      nonAdminJwt,
    });
    console.log(JSON.stringify(report, null, 2));
    if (report.results.some((r) => r.status === 'FAIL')) process.exit(1);
  }
}
