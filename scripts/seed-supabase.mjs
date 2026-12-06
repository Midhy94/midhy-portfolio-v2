#!/usr/bin/env node
/**
 * ============================================================================
 * MIDHY PORTFOLIO V2 — IDEMPOTENT SUPABASE CONTENT MIGRATION & DRY-RUN CLI
 * ============================================================================
 * Usage:
 *   node scripts/seed-supabase.mjs --dry-run
 *   node scripts/seed-supabase.mjs --dry-run --check-remote
 *   node scripts/seed-supabase.mjs --preflight (read-only privileged inspection; 0 writes)
 *   node scripts/seed-supabase.mjs --execute   (ONLY when explicitly approved!)
 *
 * Security Rules:
 *   - NEVER reads privileged keys from CLI flags or `.env*` files.
 *   - NEVER logs, echoes, prints, or persists `service_role` keys to disk.
 *   - In `--execute` mode, accepts the privileged key ONLY via masked TTY prompt
 *     or ephemeral in-memory `process.env.SUPABASE_SERVICE_ROLE_KEY`, clears it
 *     immediately after client creation, and uses `upsert: false` on immutable
 *     published Storage objects.
 * ============================================================================
 */

import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';
import { loadCompiledSrcModule } from './lib/loadPortfolioCatalog.mjs';

const ROOT_DIR = process.cwd();
const DEFAULT_SEED_HTTP_TIMEOUT_MS = 15000;

function parseArgs(argv) {
  const args = argv.slice(2);
  let dryRunFlag = false;
  let preflightFlag = false;
  let executeFlag = false;
  let checkRemote = false;
  let reportFile = '';

  for (let i = 0; i < args.length; i++) {
    const token = args[i];
    if (/key=|token=|secret=|service_role/i.test(token)) {
      throw new Error(
        'Refusing CLI execution: NEVER pass secrets or service_role keys as command-line arguments.'
      );
    }
    if (token === '--dry-run') dryRunFlag = true;
    else if (token === '--preflight') preflightFlag = true;
    else if (token === '--execute') executeFlag = true;
    else if (token === '--check-remote') checkRemote = true;
    else if (token === '--report-file') {
      const next = args[i + 1];
      if (!next || next.startsWith('--')) {
        throw new Error('--report-file requires a destination file path.');
      }
      reportFile = path.resolve(next);
      i += 1;
    }
  }

  const preflight = preflightFlag;
  const execute = executeFlag && !dryRunFlag && !preflight;
  const dryRun = !execute && !preflight;
  return { dryRun, preflight, execute, checkRemote, reportFile };
}

function createBoundedFetch(timeoutMs = DEFAULT_SEED_HTTP_TIMEOUT_MS, baseFetch = fetch) {
  return async (input, init = {}) => {
    const controller = new AbortController();
    const external = init.signal;
    if (external?.aborted) controller.abort(external.reason);
    const onExternal = () => controller.abort(external?.reason);
    external?.addEventListener('abort', onExternal, { once: true });

    const timer = setTimeout(() => {
      controller.abort(new Error(`Seed request timed out after ${timeoutMs}ms`));
    }, timeoutMs);

    try {
      return await baseFetch(input, { ...init, signal: controller.signal });
    } finally {
      clearTimeout(timer);
      external?.removeEventListener('abort', onExternal);
    }
  };
}

function loadPublicEnv(cwd = ROOT_DIR) {
  const env = {};
  for (const filename of ['.env.local', '.env']) {
    const filePath = path.join(cwd, filename);
    if (!fs.existsSync(filePath)) continue;
    for (const rawLine of fs.readFileSync(filePath, 'utf8').split(/\r?\n/)) {
      const line = rawLine.trim();
      if (!line || line.startsWith('#') || !line.includes('=')) continue;
      const idx = line.indexOf('=');
      const key = line.slice(0, idx).trim();
      let val = line.slice(idx + 1).trim();
      if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'"))) {
        val = val.slice(1, -1);
      }
      if ((key === 'VITE_SUPABASE_URL' || key === 'VITE_SUPABASE_PUBLISHABLE_KEY') && !(key in env)) {
        env[key] = val;
      }
    }
  }
  return env;
}

/**
 * Interactive hidden/masked terminal prompt for privileged seeding credentials.
 * Characters are never echoed to stdout and never persisted to disk.
 */
async function readSecretMasked(promptText) {
  if (!process.stdin.isTTY) {
    throw new Error('Interactive TTY required for masked credential entry.');
  }

  return await new Promise((resolve, reject) => {
    const rl = readline.createInterface({
      input: process.stdin,
      output: process.stdout,
      terminal: true,
    });
    const origWrite = rl._writeToOutput;
    rl._writeToOutput = function maskedWrite(str) {
      if (str.includes(promptText)) {
        origWrite.call(this, promptText);
      } else if (str === '\r' || str === '\n' || str === '\r\n') {
        origWrite.call(this, str);
      } else {
        origWrite.call(this, '*');
      }
    };

    rl.question(promptText, (answer) => {
      rl.close();
      process.stdout.write('\n');
      const cleaned = (answer || '').trim();
      if (!cleaned) {
        reject(new Error('Empty credential provided. Aborting without changes.'));
        return;
      }
      resolve(cleaned);
    });
  });
}

function assertNoDraftBucketReferences(label, value, conflicts) {
  const serialized = typeof value === 'string' ? value : JSON.stringify(value ?? '');
  if (serialized.includes('portfolio-media-drafts') || serialized.includes('portfolio-resumes-drafts')) {
    conflicts.push(`${label} references prohibited private draft storage bucket.`);
  }
}

function validateConstraints(catalog, schemas, rootDir = ROOT_DIR) {
  const validationErrors = [];
  const conflicts = [];
  const missingAssets = [];
  const mediaInventory = [];
  const mediaById = new Map();

  // 1. Validate local binary media + PDF files on disk
  const seenObjectPaths = new Set();
  for (const asset of catalog.LOCAL_MEDIA_INVENTORY) {
    assertNoDraftBucketReferences(`media_assets.${asset.objectPath}`, asset.objectPath, conflicts);
    const absPath = path.resolve(rootDir, asset.sourceRelativePath);
    if (!fs.existsSync(absPath)) {
      missingAssets.push(asset.sourceRelativePath);
      continue;
    }

    const buf = fs.readFileSync(absPath);
    const sha256 = crypto.createHash('sha256').update(buf).digest('hex');
    const maxBytes = asset.mimeType === 'application/pdf' ? 10485760 : 5242880;
    if (buf.byteLength === 0 || buf.byteLength > maxBytes) {
      validationErrors.push(
        `Media asset "${asset.sourceRelativePath}" size ${buf.byteLength} violates max ${maxBytes} bytes.`
      );
    }
    if (!/^[a-z0-9/_-]+$/.test(asset.folder)) {
      validationErrors.push(`Media asset folder "${asset.folder}" violates folder regex.`);
    }
    if (seenObjectPaths.has(asset.objectPath)) {
      conflicts.push(`Duplicate storage objectPath "${asset.objectPath}".`);
    }
    seenObjectPaths.add(asset.objectPath);

    const invEntry = {
      id: asset.id,
      sourceRelativePath: asset.sourceRelativePath,
      bucketName: asset.bucketName,
      visibilityScope: asset.visibilityScope,
      objectPath: asset.objectPath,
      mimeType: asset.mimeType,
      byteSize: buf.byteLength,
      sha256,
      referencedBy: asset.referencedBy,
    };
    mediaInventory.push(invEntry);
    mediaById.set(asset.id, invEntry);
  }

  // Validate resume target matches activate_resume RPC invariants
  const resumeMedia = mediaById.get(catalog.STATIC_RESUME_DOCUMENT.mediaAssetId);
  if (
    !resumeMedia ||
    resumeMedia.bucketName !== 'portfolio-resumes' ||
    resumeMedia.visibilityScope !== 'resume' ||
    resumeMedia.mimeType !== 'application/pdf'
  ) {
    conflicts.push('STATIC_RESUME_DOCUMENT.mediaAssetId must point to a PDF in portfolio-resumes (visibility_scope=resume).');
  }
  assertNoDraftBucketReferences('resume_documents', catalog.STATIC_RESUME_DOCUMENT, conflicts);

  // 2. Validate structured payloads using the exact Zod schemas from src/ + publish_content draft-URL parity
  const check = (label, schema, value) => {
    assertNoDraftBucketReferences(label, value, conflicts);
    const res = schema.safeParse(value);
    if (!res.success) {
      const issue = res.error.issues[0];
      validationErrors.push(`${label} (${issue?.path?.join('.') || 'root'}): ${issue?.message || 'invalid'}`);
    }
  };

  check('site_settings', schemas.siteSettingsDataSchema, catalog.STATIC_SITE_SETTINGS);

  catalog.STATIC_SOCIAL_LINKS.forEach((row) =>
    check(`social_links.${row.data.label}`, schemas.socialLinkDataSchema, row.data)
  );

  const seenRoutes = new Set();
  catalog.STATIC_SEO_METADATA.forEach((row) => {
    if (seenRoutes.has(row.routeKey)) {
      conflicts.push(`Duplicate seo_metadata.route_key "${row.routeKey}".`);
    }
    seenRoutes.add(row.routeKey);
    check(`seo_metadata[${row.routeKey}]`, schemas.seoMetadataDataSchema, row.data);
  });

  const seenSectionKeys = new Set();
  catalog.STATIC_PERSONAL_SECTIONS.forEach((row) => {
    if (seenSectionKeys.has(row.sectionKey)) {
      conflicts.push(`Duplicate personal_sections.section_key "${row.sectionKey}".`);
    }
    seenSectionKeys.add(row.sectionKey);
    check(
      `personal_sections.${row.sectionKey}`,
      schemas.PERSONAL_SECTION_DATA_SCHEMAS[row.sectionKey],
      row.data
    );
  });

  catalog.STATIC_IMPACT_METRICS.forEach((row, i) =>
    check(`impact_metrics[${i}]`, schemas.impactMetricDataSchema, row.data)
  );
  catalog.STATIC_EXPERIENCE_ITEMS.forEach((row) =>
    check(`experience_items.${row.data.slugKey}`, schemas.experienceItemDataSchema, row.data)
  );
  catalog.STATIC_CAPABILITY_GROUPS.forEach((row) =>
    check(`capability_groups.${row.data.category}`, schemas.capabilityGroupDataSchema, row.data)
  );
  catalog.STATIC_TOOL_CATEGORIES.forEach((row) =>
    check(`tool_categories.${row.data.title}`, schemas.toolCategoryDataSchema, row.data)
  );

  catalog.STATIC_CREDENTIAL_ITEMS.forEach((row, i) => {
    if (row.kind === 'achievement') {
      check(`credential_items[${i}]`, schemas.achievementCredentialDataSchema, row.data);
    } else if (row.kind === 'education') {
      check(`credential_items[${i}]`, schemas.educationCredentialDataSchema, row.data);
    } else if (row.kind === 'certification') {
      check(`credential_items[${i}]`, schemas.certificationCredentialDataSchema, row.data);
    } else {
      check(`credential_items[${i}]`, schemas.languageCredentialDataSchema, row.data);
    }
  });

  const seenCategorySlugs = new Set();
  catalog.STATIC_PROJECT_CATEGORIES.forEach((cat) => {
    if (seenCategorySlugs.has(cat.slug)) {
      conflicts.push(`Duplicate project_categories.slug "${cat.slug}".`);
    }
    seenCategorySlugs.add(cat.slug);
    check(`project_categories.${cat.slug}`, schemas.projectCategoryDataSchema, { label: cat.label });
  });

  const seenProjectSlugs = new Set();
  const projectSlugsSet = new Set();
  let featuredCount = 0;
  catalog.STATIC_PROJECTS.forEach((proj) => {
    if (seenProjectSlugs.has(proj.slug)) {
      conflicts.push(`Duplicate projects.slug "${proj.slug}".`);
    }
    seenProjectSlugs.add(proj.slug);
    projectSlugsSet.add(proj.slug);
    if (proj.isFeatured) featuredCount += 1;

    check(`projects.${proj.slug}`, schemas.projectDataSchema, proj.data);
    if (!schemas.slugSchema.safeParse(proj.slug).success) {
      validationErrors.push(`projects.${proj.slug} violates slug regex`);
    }
    if (proj.coverMediaId) {
      const coverAsset = mediaById.get(proj.coverMediaId);
      if (!coverAsset || coverAsset.visibilityScope !== 'published') {
        conflicts.push(`projects.${proj.slug}.coverMediaId must reference a visibility_scope='published' media asset.`);
      }
    }
  });

  if (featuredCount !== 1) {
    conflicts.push(`Expected exactly 1 featured project (unique partial index constraint), got ${featuredCount}.`);
  }

  const seenCaseStudySlugs = new Set();
  const caseStudySlugsSet = new Set();
  catalog.STATIC_CASE_STUDIES.forEach((cs) => {
    if (seenCaseStudySlugs.has(cs.slug)) {
      conflicts.push(`Duplicate case_studies.slug "${cs.slug}".`);
    }
    seenCaseStudySlugs.add(cs.slug);
    caseStudySlugsSet.add(cs.slug);
    if (!projectSlugsSet.has(cs.slug)) {
      conflicts.push(`Orphaned case_studies.${cs.slug} has no matching project.`);
    }
    check(`case_studies.${cs.slug}`, schemas.caseStudyDataSchema, cs.data);
  });

  const seenPinNumbers = new Set();
  catalog.STATIC_ARCHIVE_PINS.forEach((pin) => {
    if (seenPinNumbers.has(pin.sortOrder)) {
      conflicts.push(`Duplicate archive_pins sort_order ${pin.sortOrder}.`);
    }
    seenPinNumbers.add(pin.sortOrder);
    check(`archive_pins.${pin.data.code}`, schemas.archivePinDataSchema, pin.data);
    if (pin.data.hasCaseStudy && pin.data.slug && !caseStudySlugsSet.has(pin.data.slug)) {
      conflicts.push(`archive_pins.${pin.data.code} points to missing case study slug "${pin.data.slug}".`);
    }
    if (pin.mediaAssetId) {
      const pinAsset = mediaById.get(pin.mediaAssetId);
      if (!pinAsset || pinAsset.visibilityScope !== 'published') {
        conflicts.push(`archive_pins.${pin.data.code}.mediaAssetId must reference a visibility_scope='published' media asset.`);
      }
    }
  });

  return { validationErrors, conflicts, missingAssets, mediaInventory };
}

function buildDestinationSummary(catalog, mediaInventory) {
  const credentialCounts = {
    achievement: catalog.STATIC_CREDENTIAL_ITEMS.filter((c) => c.kind === 'achievement').length,
    education: catalog.STATIC_CREDENTIAL_ITEMS.filter((c) => c.kind === 'education').length,
    certification: catalog.STATIC_CREDENTIAL_ITEMS.filter((c) => c.kind === 'certification').length,
    language: catalog.STATIC_CREDENTIAL_ITEMS.filter((c) => c.kind === 'language').length,
  };

  return [
    {
      source: 'siteSettings + SiteHeader + MobileMenu + NotFound + Palettes',
      destinationTable: 'public.site_settings',
      publishedView: 'public.v_published_site_settings',
      sourceCount: 1,
    },
    {
      source: 'FOOTER_CONTENT.socials + SiteHeader social links',
      destinationTable: 'public.social_links',
      publishedView: 'public.v_published_social_links',
      sourceCount: catalog.STATIC_SOCIAL_LINKS.length,
    },
    {
      source: 'index.html + router/index.ts routes',
      destinationTable: 'public.seo_metadata',
      publishedView: 'public.v_published_seo_metadata',
      sourceCount: catalog.STATIC_SEO_METADATA.length,
    },
    {
      source: 'PERSONAL_CONTENT sections + PersonalPhilosophy images + page heroes/bridges',
      destinationTable: 'public.personal_sections',
      publishedView: 'public.v_published_personal_sections',
      sourceCount: catalog.STATIC_PERSONAL_SECTIONS.length,
    },
    {
      source: 'PERSONAL_CONTENT.metrics',
      destinationTable: 'public.impact_metrics',
      publishedView: 'public.v_published_impact_metrics',
      sourceCount: catalog.STATIC_IMPACT_METRICS.length,
    },
    {
      source: 'PERSONAL_CONTENT.career.milestones',
      destinationTable: 'public.experience_items',
      publishedView: 'public.v_published_experience_items',
      sourceCount: catalog.STATIC_EXPERIENCE_ITEMS.length,
    },
    {
      source: 'PERSONAL_CONTENT.capabilities.groups',
      destinationTable: 'public.capability_groups',
      publishedView: 'public.v_published_capability_groups',
      sourceCount: catalog.STATIC_CAPABILITY_GROUPS.length,
    },
    {
      source: 'PERSONAL_CONTENT.capabilities.toolColumns',
      destinationTable: 'public.tool_categories',
      publishedView: 'public.v_published_tool_categories',
      sourceCount: catalog.STATIC_TOOL_CATEGORIES.length,
    },
    {
      source: `PERSONAL_CONTENT.credentials (${credentialCounts.achievement} ach, ${credentialCounts.education} edu, ${credentialCounts.certification} cert, ${credentialCounts.language} lang)`,
      destinationTable: 'public.credential_items',
      publishedView: 'public.v_published_credential_items',
      sourceCount: catalog.STATIC_CREDENTIAL_ITEMS.length,
    },
    {
      source: 'WorkArchivePage.vue categories (excl. All pseudo-tab)',
      destinationTable: 'public.project_categories',
      publishedView: 'public.v_published_project_categories',
      sourceCount: catalog.STATIC_PROJECT_CATEGORIES.length,
    },
    {
      source: 'WORKS_CONTENT (featured + projects) merged with PersonalSelectedWorks.vue showcase',
      destinationTable: 'public.projects',
      publishedView: 'public.v_published_projects',
      sourceCount: catalog.STATIC_PROJECTS.length,
    },
    {
      source: 'src/data/caseStudies.ts (CASE_STUDIES_BY_SLUG)',
      destinationTable: 'public.case_studies',
      publishedView: 'public.v_published_case_studies',
      sourceCount: catalog.STATIC_CASE_STUDIES.length,
    },
    {
      source: 'WorkArchivePage.vue (allPins)',
      destinationTable: 'public.archive_pins',
      publishedView: 'public.v_published_archive_pins',
      sourceCount: catalog.STATIC_ARCHIVE_PINS.length,
    },
    {
      source: 'public/images/* (5) + public/Midhun_M_Resume.pdf (1)',
      destinationTable: 'public.media_assets + Storage buckets',
      publishedView: 'CDN public URLs',
      sourceCount: mediaInventory.length,
    },
    {
      source: 'public/Midhun_M_Resume.pdf (v1.0.0 active)',
      destinationTable: 'public.resume_documents',
      publishedView: 'public.v_published_active_resume',
      sourceCount: 1,
    },
  ];
}

async function computeRemoteDiffCounts(mapping, supabaseEnv) {
  if (!supabaseEnv.VITE_SUPABASE_URL || !supabaseEnv.VITE_SUPABASE_PUBLISHABLE_KEY) {
    return mapping.map((row) => ({
      ...row,
      existingPublishedCount: 0,
      proposedInserts: row.sourceCount,
      proposedUpdates: 0,
      diffMode: 'offline_assumption',
    }));
  }

  const client = createClient(supabaseEnv.VITE_SUPABASE_URL, supabaseEnv.VITE_SUPABASE_PUBLISHABLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });

  const viewByTable = {
    'public.site_settings': 'v_published_site_settings',
    'public.social_links': 'v_published_social_links',
    'public.seo_metadata': 'v_published_seo_metadata',
    'public.personal_sections': 'v_published_personal_sections',
    'public.impact_metrics': 'v_published_impact_metrics',
    'public.experience_items': 'v_published_experience_items',
    'public.capability_groups': 'v_published_capability_groups',
    'public.tool_categories': 'v_published_tool_categories',
    'public.credential_items': 'v_published_credential_items',
    'public.project_categories': 'v_published_project_categories',
    'public.projects': 'v_published_projects',
    'public.case_studies': 'v_published_case_studies',
    'public.archive_pins': 'v_published_archive_pins',
    'public.resume_documents': 'v_published_active_resume',
  };

  const results = [];
  for (const row of mapping) {
    const viewName = viewByTable[row.destinationTable];
    if (!viewName) {
      results.push({
        ...row,
        existingPublishedCount: null,
        proposedInserts: row.sourceCount,
        proposedUpdates: 0,
        diffMode: 'storage_asset_plan',
      });
      continue;
    }
    try {
      const { count, error } = await client.from(viewName).select('*', { count: 'exact', head: true });
      if (error) throw error;
      const countVal = typeof count === 'number' ? count : 0;
      const updates = Math.min(row.sourceCount, countVal);
      const inserts = Math.max(0, row.sourceCount - countVal);
      results.push({
        ...row,
        existingPublishedCount: countVal,
        proposedInserts: inserts,
        proposedUpdates: updates,
        diffMode: 'remote_published_view_check',
      });
    } catch {
      results.push({
        ...row,
        existingPublishedCount: null,
        proposedInserts: row.sourceCount,
        proposedUpdates: 0,
        diffMode: 'remote_unreachable_fallback',
      });
    }
  }
  return results;
}

/**
 * Resolves static `/images/...` references inside JSON payloads to their canonical
 * immutable Storage CDN URLs when performing a live seed.
 */
function resolveMediaUrl(rawUrl, urlByLocalPath) {
  if (rawUrl === '/images/designer-portrait.png') {
    return urlByLocalPath.get('public/images/designer-portrait.png') ?? rawUrl;
  }
  if (rawUrl === '/images/designer-portrait-legacy.png') {
    return urlByLocalPath.get('public/images/designer-portrait-legacy.png') ?? rawUrl;
  }
  if (rawUrl === '/images/designer-portrait-solid-dark.png') {
    return urlByLocalPath.get('public/images/designer-portrait-solid-dark.png') ?? rawUrl;
  }
  if (rawUrl === '/Midhun_M_Resume.pdf') {
    return urlByLocalPath.get('public/Midhun_M_Resume.pdf') ?? rawUrl;
  }
  return rawUrl;
}

function canonicalizeJson(value) {
  if (Array.isArray(value)) {
    return value.map(canonicalizeJson);
  }
  if (value && typeof value === 'object') {
    const out = {};
    for (const key of Object.keys(value).sort()) {
      out[key] = canonicalizeJson(value[key]);
    }
    return out;
  }
  return value;
}

export function stableJsonEqual(a, b) {
  return JSON.stringify(canonicalizeJson(a)) === JSON.stringify(canonicalizeJson(b));
}

async function withTransientRetry(label, fn, { retries = 2, baseDelayMs = 300 } = {}) {
  let lastError;
  for (let attempt = 0; attempt <= retries; attempt++) {
    try {
      return await fn();
    } catch (err) {
      lastError = err;
      const msg = err instanceof Error ? err.message : String(err);
      const isTransient = /fetch failed|ECONNRESET|ETIMEDOUT|EAI_AGAIN|429|502|503|504/i.test(msg);
      if (!isTransient || attempt === retries) {
        throw err;
      }
      await new Promise((r) => setTimeout(r, baseDelayMs * (attempt + 1)));
    }
  }
  throw lastError;
}

function isUniqueViolationError(err) {
  if (!err) return false;
  const code = String(err.code || '');
  const msg = String(err.message || '');
  return code === '23505' || /duplicate key|already exists|409/i.test(msg);
}

export function isUnmodifiedSeedRow(existing, expectedId, expectedData, enforceExactId = true) {
  if (!existing) return false;
  const idMatches = enforceExactId ? String(existing.id) === String(expectedId) : true;
  return (
    idMatches &&
    existing.updated_by === null &&
    existing.status === 'published' &&
    existing.has_unpublished_changes !== true &&
    (existing.version ?? 1) === 1 &&
    stableJsonEqual(existing.published_data, expectedData) &&
    stableJsonEqual(existing.draft_data, expectedData)
  );
}

/**
 * Ensures initial content_revisions (v1) AND admin_audit_logs ('publish') exist
 * ONLY for verified unmodified seed rows (never fabricates history for admin rows).
 */
export async function ensureSeedRevisionAndAudit({
  adminClient,
  table,
  entityId,
  versionNumber,
  snapshotJson,
  metadataSnapshot,
  changeNote,
}) {
  const { data: existingRev, error: revLookupErr } = await withTransientRetry(`rev-lookup:${table}`, () =>
    adminClient
      .from('content_revisions')
      .select('id')
      .eq('entity_type', table)
      .eq('entity_id', String(entityId))
      .eq('version_number', versionNumber)
      .maybeSingle()
  );

  if (revLookupErr) {
    throw new Error(`Revision lookup failed on ${table} (${entityId}): ${revLookupErr.message}`);
  }

  let recoveredRevision = false;
  if (!existingRev) {
    const { error: revErr } = await adminClient.from('content_revisions').insert({
      entity_type: table,
      entity_id: String(entityId),
      version_number: versionNumber,
      snapshot_json: snapshotJson,
      metadata_snapshot: metadataSnapshot,
      change_note: changeNote,
    });
    if (revErr && !isUniqueViolationError(revErr)) {
      throw new Error(`Revision insert failed on ${table} (${entityId}): ${revErr.message}`);
    }
    recoveredRevision = true;
  }

  const { data: existingAudit, error: auditLookupErr } = await withTransientRetry(`audit-lookup:${table}`, () =>
    adminClient
      .from('admin_audit_logs')
      .select('id')
      .eq('entity_type', table)
      .eq('entity_id', String(entityId))
      .eq('action', 'publish')
      .maybeSingle()
  );

  if (auditLookupErr) {
    throw new Error(`Audit lookup failed on ${table} (${entityId}): ${auditLookupErr.message}`);
  }

  let recoveredAudit = false;
  if (!existingAudit) {
    const { error: auditErr } = await adminClient.from('admin_audit_logs').insert({
      action: 'publish',
      entity_type: table,
      entity_id: String(entityId),
      metadata: { source: 'milestone_b_seed', version: versionNumber, note: changeNote },
    });
    if (auditErr && !isUniqueViolationError(auditErr)) {
      throw new Error(`Audit insert failed on ${table} (${entityId}): ${auditErr.message}`);
    }
    recoveredAudit = true;
  }

  return { recoveredRevision, recoveredAudit };
}

async function ensureMediaUploadAudit({ adminClient, entityId, bucketName, objectPath, sha256 }) {
  const { data: existingAudit, error: lookupErr } = await withTransientRetry(`media-audit:${objectPath}`, () =>
    adminClient
      .from('admin_audit_logs')
      .select('id')
      .eq('entity_type', 'media_assets')
      .eq('entity_id', String(entityId))
      .eq('action', 'media_upload')
      .maybeSingle()
  );
  if (lookupErr) {
    throw new Error(`Media audit lookup failed (${objectPath}): ${lookupErr.message}`);
  }
  if (!existingAudit) {
    const { error: insErr } = await adminClient.from('admin_audit_logs').insert({
      action: 'media_upload',
      entity_type: 'media_assets',
      entity_id: String(entityId),
      metadata: { source: 'milestone_b_seed', bucket: bucketName, path: objectPath, sha256 },
    });
    if (insErr && !isUniqueViolationError(insErr)) {
      throw new Error(`Audit insert failed for media ${objectPath}: ${insErr.message}`);
    }
    return true;
  }
  return false;
}

/**
 * Non-destructive idempotent seeder per entity row:
 * - Handles concurrent execution / ambiguous timeout inserts cleanly (catches 23505, re-reads row).
 * - If already present (whether admin-edited, draft, unpublished, archived, or updated_by != null):
 *   NEVER overwrites state and NEVER fabricates revision/audit entries.
 * - If verified unmodified seed row (`isUnmodifiedSeedRow`): checks and idempotently recovers
 *   any interrupted missing `v1` revision or `publish` audit entry.
 */
export async function seedPublishedEntitySafe({
  adminClient,
  table,
  id,
  matchColumn = 'id',
  matchValue = id,
  enforceExactId = true,
  fields,
  metadataSnapshot,
  changeNote,
}) {
  const lookupExisting = async () => {
    const { data, error } = await withTransientRetry(`lookup:${table}`, () =>
      adminClient
        .from(table)
        .select('id, version, published_data, draft_data, status, has_unpublished_changes, updated_by')
        .eq(matchColumn, matchValue)
        .maybeSingle()
    );
    if (error) {
      throw new Error(`Lookup failed on ${table} (${matchValue}): ${error.message}`);
    }
    return data;
  };

  let existing = await lookupExisting();

  if (!existing) {
    // Enforce publish_content invariants prior to direct privileged INSERT
    if ('updated_by' in fields || 'uploaded_by' in fields) {
      throw new Error(`Invariant violation on ${table} (${id}): seed insert must omit admin provenance columns.`);
    }
    if (!stableJsonEqual(fields.draft_data, fields.published_data)) {
      throw new Error(`Invariant violation on ${table} (${id}): draft_data and published_data must match identically.`);
    }
    const rawPayloads = JSON.stringify({ draft: fields.draft_data, published: fields.published_data });
    if (rawPayloads.includes('portfolio-media-drafts') || rawPayloads.includes('portfolio-resumes-drafts')) {
      throw new Error(`Invariant violation on ${table} (${id}): cannot seed private draft storage references.`);
    }

    const row = {
      id,
      ...fields,
      status: 'published',
      is_visible: true,
      published_is_visible: true,
      has_unpublished_changes: false,
      version: 1,
      published_at: new Date().toISOString(),
    };
    const { error: insErr } = await adminClient.from(table).insert(row);
    if (!insErr) {
      await ensureSeedRevisionAndAudit({
        adminClient,
        table,
        entityId: id,
        versionNumber: 1,
        snapshotJson: fields.published_data,
        metadataSnapshot,
        changeNote,
      });
      return { outcome: 'inserted', id };
    }

    if (!isUniqueViolationError(insErr)) {
      throw new Error(`Insert failed on ${table} (${id}): ${insErr.message}`);
    }

    // Concurrent runner or ambiguous timeout committed earlier: re-read atomically
    existing = await lookupExisting();
    if (!existing) {
      throw new Error(`Unique conflict on ${table} (${matchValue}) without resolvable row: ${insErr.message}`);
    }
  }

  // Admin provenance check: NEVER overwrite and NEVER fabricate initial revisions/audit on admin rows
  if (!isUnmodifiedSeedRow(existing, id, fields.published_data, enforceExactId)) {
    return { outcome: 'preservedExisting', id: existing.id };
  }

  const recovery = await ensureSeedRevisionAndAudit({
    adminClient,
    table,
    entityId: existing.id,
    versionNumber: 1,
    snapshotJson: existing.published_data,
    metadataSnapshot,
    changeNote: `${changeNote} (recovered missing initial history)`,
  });

  if (recovery.recoveredRevision || recovery.recoveredAudit) {
    return { outcome: 'recoveredHistory', id: existing.id };
  }
  return { outcome: 'unchanged', id: existing.id };
}

/**
 * Ensures storage binary exists without overwriting in-place AND fails fast if an
 * existing object at the immutable path has a different SHA-256 checksum.
 * Handles concurrent upload 409/timeout races by downloading and verifying SHA-256.
 */
export async function ensureImmutableStorageAsset({
  adminClient,
  asset,
  bytes,
  localSha256,
}) {
  const verifyRemoteMatchesLocal = async () => {
    const { data: blob, error: dlErr } = await withTransientRetry(`verify:${asset.objectPath}`, () =>
      adminClient.storage.from(asset.bucketName).download(asset.objectPath)
    );
    if (dlErr || !blob) {
      throw new Error(
        `Storage conflict check failed for existing ${asset.bucketName}/${asset.objectPath}: ${dlErr?.message || 'empty download'}`
      );
    }
    const remoteBuf = Buffer.from(await blob.arrayBuffer());
    const remoteSha = crypto.createHash('sha256').update(remoteBuf).digest('hex');
    if (remoteSha !== localSha256) {
      throw new Error(
        `STORAGE_CONTENT_CONFLICT on ${asset.bucketName}/${asset.objectPath}: existing remote SHA-256 (${remoteSha.slice(0, 12)}) differs from local (${localSha256.slice(0, 12)}). Refusing to overwrite immutable path.`
      );
    }
  };

  const dir = path.posix.dirname(asset.objectPath);
  const filename = path.posix.basename(asset.objectPath);

  const { data: listed, error: listErr } = await withTransientRetry(`list:${asset.objectPath}`, () =>
    adminClient.storage.from(asset.bucketName).list(dir === '.' ? '' : dir, { search: filename })
  );
  if (listErr) throw new Error(`Storage list failed for ${asset.objectPath}: ${listErr.message}`);

  const alreadyExists = Array.isArray(listed) && listed.some((item) => item.name === filename);
  let uploaded = false;

  if (!alreadyExists) {
    const { error: upErr } = await withTransientRetry(`upload:${asset.objectPath}`, () =>
      adminClient.storage
        .from(asset.bucketName)
        .upload(asset.objectPath, bytes, { contentType: asset.mimeType, upsert: false })
    );
    if (!upErr) {
      uploaded = true;
    } else if (/already exists|duplicate|409|timed out/i.test(String(upErr.message || upErr.statusCode || ''))) {
      await verifyRemoteMatchesLocal();
    } else {
      throw new Error(`Storage upload failed for ${asset.objectPath}: ${upErr.message}`);
    }
  } else {
    await verifyRemoteMatchesLocal();
  }

  const { data: pubUrlData } = adminClient.storage.from(asset.bucketName).getPublicUrl(asset.objectPath);
  const publicUrl = pubUrlData.publicUrl;

  const lookupMeta = async () => {
    const { data, error } = await withTransientRetry(`meta-lookup:${asset.objectPath}`, () =>
      adminClient
        .from('media_assets')
        .select('id, bucket_name, mime_type, byte_size, public_url, uploaded_by')
        .eq('object_path', asset.objectPath)
        .maybeSingle()
    );
    if (error) throw new Error(`media_assets lookup failed (${asset.objectPath}): ${error.message}`);
    return data;
  };

  let existingMeta = await lookupMeta();
  let resolvedMediaId = asset.id;

  if (!existingMeta) {
    const { error: metaInsErr } = await adminClient.from('media_assets').insert({
      id: asset.id,
      bucket_name: asset.bucketName,
      visibility_scope: asset.visibilityScope,
      object_path: asset.objectPath,
      public_url: publicUrl,
      mime_type: asset.mimeType,
      byte_size: bytes.byteLength,
      alt_text: asset.altText,
      folder: asset.folder,
    });
    if (metaInsErr) {
      if (!isUniqueViolationError(metaInsErr)) {
        throw new Error(`media_assets insert failed (${asset.objectPath}): ${metaInsErr.message}`);
      }
      existingMeta = await lookupMeta();
      if (!existingMeta) {
        throw new Error(`media_assets race lookup failed (${asset.objectPath}): ${metaInsErr.message}`);
      }
      resolvedMediaId = existingMeta.id;
    }
  } else {
    resolvedMediaId = existingMeta.id;
  }

  // Recover missing media_upload audit entry ONLY when row belongs to unmodified seed provenance
  const isSeedMedia = !existingMeta || (existingMeta.id === asset.id && existingMeta.uploaded_by === null);
  let recoveredAudit = false;
  if (isSeedMedia) {
    recoveredAudit = await ensureMediaUploadAudit({
      adminClient,
      entityId: resolvedMediaId,
      bucketName: asset.bucketName,
      objectPath: asset.objectPath,
      sha256: localSha256,
    });
  }

  return { uploaded, recoveredAudit: !uploaded && recoveredAudit, resolvedMediaId, publicUrl };
}

function acquireLocalSeedLock(supabaseUrl) {
  const hash = crypto.createHash('sha256').update(supabaseUrl).digest('hex').slice(0, 12);
  const lockPath = path.join(os.tmpdir(), `midhy-portfolio-seed-${hash}.lock`);
  try {
    const fd = fs.openSync(lockPath, 'wx');
    fs.writeFileSync(fd, `${process.pid}\n`, { encoding: 'utf8' });
    fs.closeSync(fd);
  } catch (err) {
    if (err && typeof err === 'object' && 'code' in err && err.code === 'EEXIST') {
      throw new Error(
        `Concurrent seed execution blocked: local lockfile exists at ${lockPath}. Verify no other seed process is running.`
      );
    }
    throw err;
  }
  return () => {
    try {
      fs.unlinkSync(lockPath);
    } catch {
      // ignore cleanup error
    }
  };
}

function createPrivilegedSeedClient(supabaseUrl, serviceRoleKey) {
  return createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    global: {
      fetch: createBoundedFetch(DEFAULT_SEED_HTTP_TIMEOUT_MS),
      headers: { 'X-Client-Info': 'midhy-portfolio-seed-cli/1.0' },
    },
  });
}

async function promptTransientServiceRoleKey() {
  if (process.env.SUPABASE_SERVICE_ROLE_KEY) {
    const k = process.env.SUPABASE_SERVICE_ROLE_KEY.trim();
    delete process.env.SUPABASE_SERVICE_ROLE_KEY;
    if (k.length >= 20) return k;
  }
  const key = await readSecretMasked(
    'Enter transient SUPABASE_SERVICE_ROLE_KEY (hidden, never saved): '
  );
  if (!key || key.length < 20) {
    throw new Error('Invalid or missing SUPABASE_SERVICE_ROLE_KEY.');
  }
  return key;
}

/**
 * Privileged READ-ONLY preflight inspection (0 writes performed):
 * Inspects hidden drafts, archived records, admin-edited records, existing media
 * SHA-256 integrity, uniqueness constraints, and missing initial history gaps.
 */
export async function runPrivilegedPreflight({ adminClient, catalog, rootDir = ROOT_DIR }) {
  const hiddenDraftsAndArchived = [];
  const adminPreservedRecords = [];
  const naturalKeyIdMismatches = [];
  const recoverableHistoryGaps = [];
  const storageFindings = [];
  const uniquenessRisks = [];
  const existingRecordsByTable = {};

  const inspectTable = async ({
    table,
    expectedRows,
    naturalColumn,
    selectFields,
    enforceExactId = true,
  }) => {
    const { data: allRows, error } = await withTransientRetry(`preflight:${table}`, () =>
      adminClient.from(table).select(selectFields)
    );
    if (error) throw new Error(`Preflight read failed on ${table}: ${error.message}`);
    const rows = Array.isArray(allRows) ? allRows : [];
    const publishedCount = rows.filter((r) => r.status === 'published' && r.published_is_visible === true).length;
    existingRecordsByTable[table] = {
      expectedSourceCount: expectedRows.length,
      existingTotalCount: rows.length,
      existingPublishedCount: publishedCount,
      existingDraftOrArchivedCount: rows.length - publishedCount,
    };

    for (const r of rows) {
      const label = naturalColumn ? r[naturalColumn] : r.id;
      if (r.status !== 'published' || r.published_is_visible !== true || r.has_unpublished_changes === true) {
        hiddenDraftsAndArchived.push({
          table,
          key: String(label),
          status: r.status,
          publishedVisible: Boolean(r.published_is_visible),
          hasUnpublishedChanges: Boolean(r.has_unpublished_changes),
          updatedByAdmin: r.updated_by !== null,
        });
      }
    }

    const byNatural = new Map(rows.map((r) => [String(naturalColumn ? r[naturalColumn] : r.id), r]));
    const byId = new Map(rows.map((r) => [String(r.id), r]));

    for (const exp of expectedRows) {
      const matchKey = String(exp.matchValue ?? exp.id);
      const existing = byNatural.get(matchKey) ?? byId.get(String(exp.id));
      if (!existing) continue;

      if (enforceExactId && String(existing.id) !== String(exp.id)) {
        naturalKeyIdMismatches.push({
          table,
          naturalKey: matchKey,
          expectedDeterministicId: exp.id,
          actualDatabaseId: existing.id,
          updatedByAdmin: existing.updated_by !== null,
        });
      }

      if (!isUnmodifiedSeedRow(existing, exp.id, exp.expectedData, enforceExactId)) {
        adminPreservedRecords.push({
          table,
          key: matchKey,
          status: existing.status,
          version: existing.version,
          updatedByAdmin: existing.updated_by !== null,
          reason: 'Will be preserved untouched (zero overwrite / zero fabricated history)',
        });
      } else {
        const { data: rev } = await adminClient
          .from('content_revisions')
          .select('id')
          .eq('entity_type', table)
          .eq('entity_id', String(existing.id))
          .eq('version_number', 1)
          .maybeSingle();
        const { data: aud } = await adminClient
          .from('admin_audit_logs')
          .select('id')
          .eq('entity_type', table)
          .eq('entity_id', String(existing.id))
          .eq('action', 'publish')
          .maybeSingle();
        if (!rev || !aud) {
          recoverableHistoryGaps.push({
            table,
            entityId: String(existing.id),
            missingRevisionV1: !rev,
            missingPublishAudit: !aud,
          });
        }
      }
    }

    return rows;
  };

  await inspectTable({
    table: 'site_settings',
    expectedRows: [{ id: 1, matchValue: 1, expectedData: catalog.STATIC_SITE_SETTINGS }],
    naturalColumn: null,
    selectFields: 'id, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });
  await inspectTable({
    table: 'social_links',
    expectedRows: catalog.STATIC_SOCIAL_LINKS.map((r) => ({ id: r.id, expectedData: r.data })),
    naturalColumn: null,
    selectFields: 'id, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });
  await inspectTable({
    table: 'seo_metadata',
    expectedRows: catalog.STATIC_SEO_METADATA.map((r) => ({ id: r.id, matchValue: r.routeKey, expectedData: r.data })),
    naturalColumn: 'route_key',
    selectFields: 'id, route_key, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });
  await inspectTable({
    table: 'personal_sections',
    expectedRows: catalog.STATIC_PERSONAL_SECTIONS.map((r) => ({
      id: r.id,
      matchValue: r.sectionKey,
      expectedData: r.data,
    })),
    naturalColumn: 'section_key',
    selectFields: 'id, section_key, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });
  await inspectTable({
    table: 'impact_metrics',
    expectedRows: catalog.STATIC_IMPACT_METRICS.map((r) => ({ id: r.id, expectedData: r.data })),
    naturalColumn: null,
    selectFields: 'id, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });
  await inspectTable({
    table: 'experience_items',
    expectedRows: catalog.STATIC_EXPERIENCE_ITEMS.map((r) => ({ id: r.id, expectedData: r.data })),
    naturalColumn: null,
    selectFields: 'id, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });
  await inspectTable({
    table: 'capability_groups',
    expectedRows: catalog.STATIC_CAPABILITY_GROUPS.map((r) => ({ id: r.id, expectedData: r.data })),
    naturalColumn: null,
    selectFields: 'id, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });
  await inspectTable({
    table: 'tool_categories',
    expectedRows: catalog.STATIC_TOOL_CATEGORIES.map((r) => ({ id: r.id, expectedData: r.data })),
    naturalColumn: null,
    selectFields: 'id, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });
  await inspectTable({
    table: 'credential_items',
    expectedRows: catalog.STATIC_CREDENTIAL_ITEMS.map((r) => ({ id: r.id, expectedData: r.data })),
    naturalColumn: null,
    selectFields: 'id, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });
  await inspectTable({
    table: 'project_categories',
    expectedRows: catalog.STATIC_PROJECT_CATEGORIES.map((c) => ({
      id: c.id,
      matchValue: c.slug,
      expectedData: { label: c.label },
    })),
    naturalColumn: 'slug',
    selectFields: 'id, slug, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });

  const projectRows = await inspectTable({
    table: 'projects',
    expectedRows: catalog.STATIC_PROJECTS.map((p) => ({ id: p.id, matchValue: p.slug, expectedData: p.data })),
    naturalColumn: 'slug',
    selectFields:
      'id, slug, is_featured, published_is_featured, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });

  const featuredExisting = projectRows.filter((p) => p.is_featured && p.status !== 'archived');
  const plannedFeatured = catalog.STATIC_PROJECTS.find((p) => p.isFeatured);
  if (featuredExisting.length > 0 && plannedFeatured && !featuredExisting.some((p) => p.slug === plannedFeatured.slug)) {
    uniquenessRisks.push({
      constraint: 'idx_projects_single_draft_featured / idx_projects_single_published_featured',
      detail: `Existing featured project "${featuredExisting[0].slug}" detected; seed will insert "${plannedFeatured.slug}" with is_featured=false to preserve admin selection cleanly.`,
      blocking: false,
    });
  }

  await inspectTable({
    table: 'case_studies',
    expectedRows: catalog.STATIC_CASE_STUDIES.map((cs) => ({ id: cs.id, matchValue: cs.slug, expectedData: cs.data })),
    naturalColumn: 'slug',
    selectFields: 'id, slug, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });
  await inspectTable({
    table: 'archive_pins',
    expectedRows: catalog.STATIC_ARCHIVE_PINS.map((pin) => ({ id: pin.id, expectedData: pin.data })),
    naturalColumn: null,
    selectFields: 'id, status, published_is_visible, has_unpublished_changes, version, updated_by, draft_data, published_data',
  });

  // Read-only resume uniqueness + provenance check
  const { data: resumeRows, error: resListErr } = await adminClient
    .from('resume_documents')
    .select('id, version_label, is_active, uploaded_by');
  if (resListErr) throw new Error(`Preflight read failed on resume_documents: ${resListErr.message}`);
  const activeResumes = (resumeRows ?? []).filter((r) => r.is_active);
  existingRecordsByTable.resume_documents = {
    expectedSourceCount: 1,
    existingTotalCount: (resumeRows ?? []).length,
    existingActiveCount: activeResumes.length,
  };
  if (activeResumes.length > 0) {
    uniquenessRisks.push({
      constraint: 'idx_resume_single_active',
      detail: `Existing active resume "${activeResumes[0].version_label}" (${activeResumes[0].id}) detected; seed will preserve it untouched.`,
      blocking: false,
    });
  }

  // Read-only Storage & media_assets conflict check
  const { data: mediaRows, error: mediaErr } = await adminClient
    .from('media_assets')
    .select('id, bucket_name, object_path, byte_size, uploaded_by');
  if (mediaErr) throw new Error(`Preflight read failed on media_assets: ${mediaErr.message}`);
  const mediaByPath = new Map((mediaRows ?? []).map((m) => [m.object_path, m]));
  existingRecordsByTable.media_assets = {
    expectedSourceCount: catalog.LOCAL_MEDIA_INVENTORY.length,
    existingTotalCount: (mediaRows ?? []).length,
  };

  for (const asset of catalog.LOCAL_MEDIA_INVENTORY) {
    const absPath = path.resolve(rootDir, asset.sourceRelativePath);
    const bytes = fs.readFileSync(absPath);
    const localSha = crypto.createHash('sha256').update(bytes).digest('hex');

    const dir = path.posix.dirname(asset.objectPath);
    const filename = path.posix.basename(asset.objectPath);
    const { data: listed, error: listErr } = await adminClient.storage
      .from(asset.bucketName)
      .list(dir === '.' ? '' : dir, { search: filename });
    if (listErr) throw new Error(`Preflight storage list failed (${asset.objectPath}): ${listErr.message}`);

    const remoteExists = Array.isArray(listed) && listed.some((item) => item.name === filename);
    const dbMeta = mediaByPath.get(asset.objectPath);

    if (dbMeta && String(dbMeta.id) !== String(asset.id)) {
      naturalKeyIdMismatches.push({
        table: 'media_assets',
        naturalKey: asset.objectPath,
        expectedDeterministicId: asset.id,
        actualDatabaseId: dbMeta.id,
        updatedByAdmin: dbMeta.uploaded_by !== null,
      });
    }

    if (remoteExists) {
      const { data: blob, error: dlErr } = await adminClient.storage.from(asset.bucketName).download(asset.objectPath);
      if (dlErr || !blob) {
        storageFindings.push({
          objectPath: asset.objectPath,
          status: 'READ_ERROR',
          blocking: true,
        });
      } else {
        const remoteBuf = Buffer.from(await blob.arrayBuffer());
        const remoteSha = crypto.createHash('sha256').update(remoteBuf).digest('hex');
        const matches = remoteSha === localSha;
        storageFindings.push({
          bucket: asset.bucketName,
          objectPath: asset.objectPath,
          status: matches ? 'EXISTS_SHA256_MATCH' : 'STORAGE_CONTENT_CONFLICT',
          blocking: !matches,
        });
      }
    } else {
      storageFindings.push({
        bucket: asset.bucketName,
        objectPath: asset.objectPath,
        status: 'READY_TO_UPLOAD',
        blocking: false,
      });
    }
  }

  // Read-only revision & audit history overview (exercises all 17 preflight SELECT grants; 0 PII/actor IDs)
  const { data: revisionRows, error: revListErr } = await withTransientRetry('preflight:content_revisions', () =>
    adminClient.from('content_revisions').select('id, entity_type, version_number, created_at')
  );
  if (revListErr) throw new Error(`Preflight read failed on content_revisions: ${revListErr.message}`);

  const { data: auditRows, error: audListErr } = await withTransientRetry('preflight:admin_audit_logs', () =>
    adminClient.from('admin_audit_logs').select('id, action, entity_type, created_at')
  );
  if (audListErr) throw new Error(`Preflight read failed on admin_audit_logs: ${audListErr.message}`);

  const revisions = Array.isArray(revisionRows) ? revisionRows : [];
  const audits = Array.isArray(auditRows) ? auditRows : [];
  const auditHistory = {
    contentRevisionsCount: revisions.length,
    adminAuditLogsCount: audits.length,
    revisionEntityTypes: [...new Set(revisions.map((r) => r.entity_type).filter(Boolean))],
    recentAuditActions: audits
      .slice()
      .sort((a, b) => String(b.created_at ?? '').localeCompare(String(a.created_at ?? '')))
      .slice(0, 10)
      .map((a) => ({
        action: a.action,
        entityType: a.entity_type,
        createdAt: a.created_at ?? null,
      })),
  };

  const blockingIssues = [
    ...storageFindings.filter((s) => s.blocking),
    ...uniquenessRisks.filter((u) => u.blocking),
  ];
  const expectedMigrationInventoryCount = Object.values(existingRecordsByTable).reduce(
    (sum, entry) => sum + entry.expectedSourceCount,
    0
  );

  return {
    mode: 'PRIVILEGED_PREFLIGHT_READ_ONLY (0 remote writes performed)',
    writesPerformed: 0,
    preflightStatus: blockingIssues.length === 0 ? 'SAFE_TO_SEED' : 'CONFLICTS_DETECTED',
    summary: {
      expectedMigrationInventoryCount,
      hiddenDraftsAndArchivedCount: hiddenDraftsAndArchived.length,
      adminPreservedRecordsCount: adminPreservedRecords.length,
      naturalKeyIdMismatchesCount: naturalKeyIdMismatches.length,
      recoverableHistoryGapsCount: recoverableHistoryGaps.length,
      existingContentRevisionsCount: revisions.length,
      existingAdminAuditLogsCount: audits.length,
      existingFeaturedProjectsCount: featuredExisting.length,
      existingActiveResumesCount: activeResumes.length,
      storageConflictsCount: storageFindings.filter((s) => s.status === 'STORAGE_CONTENT_CONFLICT').length,
      blockingIssuesCount: blockingIssues.length,
    },
    existingRecordsByTable,
    auditHistory,
    hiddenDraftsAndArchived,
    adminPreservedRecords,
    naturalKeyIdMismatches,
    recoverableHistoryGaps,
    uniquenessRisks,
    storageFindings,
  };
}

async function executeLiveSeed(catalog, supabaseUrl) {
  const releaseLock = acquireLocalSeedLock(supabaseUrl);
  let serviceRoleKey = await promptTransientServiceRoleKey();
  const adminClient = createPrivilegedSeedClient(supabaseUrl, serviceRoleKey);
  serviceRoleKey = '';

  try {
    // Run mandatory read-only preflight before any remote write
    const preflightReport = await runPrivilegedPreflight({ adminClient, catalog, rootDir: ROOT_DIR });
    if (preflightReport.preflightStatus !== 'SAFE_TO_SEED') {
      throw new Error(
        `Preflight aborted live seed due to ${preflightReport.summary.blockingIssuesCount} blocking conflict(s). Run --preflight to inspect.`
      );
    }

    const counts = {
      mediaUploaded: 0,
      mediaVerifiedExisting: 0,
      mediaAuditRecovered: 0,
      inserted: 0,
      recoveredHistory: 0,
      preservedExisting: 0,
      unchanged: 0,
    };
    const urlByLocalPath = new Map();
    const mediaIdByLocalPath = new Map();

    // 1. Upload immutable media assets (SHA-256 verified, never overwritten in-place!)
    for (const asset of catalog.LOCAL_MEDIA_INVENTORY) {
      const absPath = path.resolve(ROOT_DIR, asset.sourceRelativePath);
      const bytes = fs.readFileSync(absPath);
      const localSha256 = crypto.createHash('sha256').update(bytes).digest('hex');

      const assetRes = await ensureImmutableStorageAsset({
        adminClient,
        asset,
        bytes,
        localSha256,
      });
      if (assetRes.uploaded) counts.mediaUploaded += 1;
      else counts.mediaVerifiedExisting += 1;
      if (assetRes.recoveredAudit) counts.mediaAuditRecovered += 1;

      urlByLocalPath.set(asset.sourceRelativePath, assetRes.publicUrl);
      mediaIdByLocalPath.set(asset.sourceRelativePath, assetRes.resolvedMediaId);
    }

    // 2. Ensure active resume document row without violating idx_resume_single_active or fabricating admin history
    const resumeUrl = urlByLocalPath.get('public/Midhun_M_Resume.pdf');
    const resumeMediaId =
      mediaIdByLocalPath.get('public/Midhun_M_Resume.pdf') ?? catalog.STATIC_RESUME_DOCUMENT.mediaAssetId;

    const { data: existingResumeByIdOrLabel, error: resLookupErr } = await withTransientRetry('resume-lookup', () =>
      adminClient
        .from('resume_documents')
        .select('id, is_active, uploaded_by')
        .or(`id.eq.${catalog.STATIC_RESUME_DOCUMENT.id},version_label.eq.${catalog.STATIC_RESUME_DOCUMENT.versionLabel}`)
        .maybeSingle()
    );
    if (resLookupErr) throw new Error(`resume_documents lookup failed: ${resLookupErr.message}`);

    const { data: anyActiveResume, error: activeLookupErr } = await withTransientRetry('resume-active-lookup', () =>
      adminClient.from('resume_documents').select('id, version_label').eq('is_active', true).maybeSingle()
    );
    if (activeLookupErr) throw new Error(`Active resume check failed: ${activeLookupErr.message}`);

    const recoverResumeAuditIfSeeded = async (resumeId) => {
      const { data: aud } = await adminClient
        .from('admin_audit_logs')
        .select('id')
        .eq('entity_type', 'resume_documents')
        .eq('entity_id', String(resumeId))
        .eq('action', 'resume_activate')
        .maybeSingle();
      if (!aud) {
        const { error: resAuditErr } = await adminClient.from('admin_audit_logs').insert({
          action: 'resume_activate',
          entity_type: 'resume_documents',
          entity_id: String(resumeId),
          metadata: { source: 'milestone_b_seed', version_label: catalog.STATIC_RESUME_DOCUMENT.versionLabel },
        });
        if (resAuditErr && !isUniqueViolationError(resAuditErr)) {
          throw new Error(`Audit insert failed for resume: ${resAuditErr.message}`);
        }
        return true;
      }
      return false;
    };

    if (!existingResumeByIdOrLabel && !anyActiveResume) {
      if (
        !resumeUrl ||
        !resumeUrl.startsWith('https://') ||
        resumeUrl.includes('portfolio-resumes-drafts') ||
        resumeUrl.includes('portfolio-media-drafts')
      ) {
        throw new Error('Invariant violation: active resume public_url must reference public portfolio-resumes HTTPS URL.');
      }
      const { error: resErr } = await adminClient.from('resume_documents').insert({
        id: catalog.STATIC_RESUME_DOCUMENT.id,
        media_asset_id: resumeMediaId,
        version_label: catalog.STATIC_RESUME_DOCUMENT.versionLabel,
        public_url: resumeUrl,
        is_active: true,
        notes: catalog.STATIC_RESUME_DOCUMENT.notes,
      });
      if (resErr && !isUniqueViolationError(resErr)) {
        throw new Error(`resume_documents insert failed: ${resErr.message}`);
      }
      await recoverResumeAuditIfSeeded(catalog.STATIC_RESUME_DOCUMENT.id);
      if (!resErr) counts.inserted += 1;
      else counts.recoveredHistory += 1;
    } else if (
      existingResumeByIdOrLabel &&
      existingResumeByIdOrLabel.id === catalog.STATIC_RESUME_DOCUMENT.id &&
      existingResumeByIdOrLabel.uploaded_by === null &&
      existingResumeByIdOrLabel.is_active === true
    ) {
      const rec = await recoverResumeAuditIfSeeded(existingResumeByIdOrLabel.id);
      if (rec) counts.recoveredHistory += 1;
      else counts.unchanged += 1;
    } else {
      counts.preservedExisting += 1;
    }

    const recordOutcome = (res) => {
      counts[res.outcome] += 1;
      return res.id;
    };

    // 3. Site settings
    recordOutcome(
      await seedPublishedEntitySafe({
        adminClient,
        table: 'site_settings',
        id: 1,
        fields: {
          draft_data: catalog.STATIC_SITE_SETTINGS,
          published_data: catalog.STATIC_SITE_SETTINGS,
        },
        metadataSnapshot: { is_visible: true },
        changeNote: 'Milestone B initial seed',
      })
    );

    // 4. Social links & SEO
    for (const social of catalog.STATIC_SOCIAL_LINKS) {
      recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'social_links',
          id: social.id,
          fields: {
            sort_order: social.sortOrder,
            published_sort_order: social.sortOrder,
            draft_data: social.data,
            published_data: social.data,
          },
          metadataSnapshot: { sort_order: social.sortOrder, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
    }

    for (const seo of catalog.STATIC_SEO_METADATA) {
      recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'seo_metadata',
          id: seo.id,
          matchColumn: 'route_key',
          matchValue: seo.routeKey,
          fields: {
            route_key: seo.routeKey,
            published_route_key: seo.routeKey,
            draft_data: seo.data,
            published_data: seo.data,
          },
          metadataSnapshot: { route_key: seo.routeKey, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
    }

    // 5. Personal sections (with Storage CDN URL resolution on migrated local images/resume)
    for (const section of catalog.STATIC_PERSONAL_SECTIONS) {
      let payload = structuredClone(section.data);
      if (section.sectionKey === 'hero') {
        payload.portrait = resolveMediaUrl(payload.portrait, urlByLocalPath);
        payload.resumeUrl = resolveMediaUrl(payload.resumeUrl, urlByLocalPath);
      } else if (section.sectionKey === 'identity') {
        payload.frames = payload.frames.map((frame) => ({
          ...frame,
          image: resolveMediaUrl(frame.image, urlByLocalPath),
        }));
      }

      recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'personal_sections',
          id: section.id,
          matchColumn: 'section_key',
          matchValue: section.sectionKey,
          fields: {
            section_key: section.sectionKey,
            published_section_key: section.sectionKey,
            sort_order: section.sortOrder,
            published_sort_order: section.sortOrder,
            draft_data: payload,
            published_data: payload,
          },
          metadataSnapshot: { section_key: section.sectionKey, sort_order: section.sortOrder, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
    }

    // 6. Impact metrics, experience, capabilities, tools, credentials
    for (const row of catalog.STATIC_IMPACT_METRICS) {
      recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'impact_metrics',
          id: row.id,
          fields: {
            sort_order: row.sortOrder,
            published_sort_order: row.sortOrder,
            draft_data: row.data,
            published_data: row.data,
          },
          metadataSnapshot: { sort_order: row.sortOrder, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
    }

    for (const row of catalog.STATIC_EXPERIENCE_ITEMS) {
      recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'experience_items',
          id: row.id,
          fields: {
            sort_order: row.sortOrder,
            published_sort_order: row.sortOrder,
            draft_data: row.data,
            published_data: row.data,
          },
          metadataSnapshot: { sort_order: row.sortOrder, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
    }

    for (const row of catalog.STATIC_CAPABILITY_GROUPS) {
      recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'capability_groups',
          id: row.id,
          fields: {
            sort_order: row.sortOrder,
            published_sort_order: row.sortOrder,
            draft_data: row.data,
            published_data: row.data,
          },
          metadataSnapshot: { sort_order: row.sortOrder, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
    }

    for (const row of catalog.STATIC_TOOL_CATEGORIES) {
      recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'tool_categories',
          id: row.id,
          fields: {
            sort_order: row.sortOrder,
            published_sort_order: row.sortOrder,
            draft_data: row.data,
            published_data: row.data,
          },
          metadataSnapshot: { sort_order: row.sortOrder, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
    }

    for (const row of catalog.STATIC_CREDENTIAL_ITEMS) {
      recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'credential_items',
          id: row.id,
          fields: {
            kind: row.kind,
            published_kind: row.kind,
            sort_order: row.sortOrder,
            published_sort_order: row.sortOrder,
            draft_data: row.data,
            published_data: row.data,
          },
          metadataSnapshot: { kind: row.kind, sort_order: row.sortOrder, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
    }

    // 7. Project categories -> Projects -> Case studies -> Archive pins (FK order + resolved DB IDs)
    const resolvedCategoryIds = new Map();
    for (const cat of catalog.STATIC_PROJECT_CATEGORIES) {
      const actualCatId = recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'project_categories',
          id: cat.id,
          matchColumn: 'slug',
          matchValue: cat.slug,
          fields: {
            slug: cat.slug,
            published_slug: cat.slug,
            sort_order: cat.sortOrder,
            published_sort_order: cat.sortOrder,
            draft_data: { label: cat.label },
            published_data: { label: cat.label },
          },
          metadataSnapshot: { slug: cat.slug, sort_order: cat.sortOrder, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
      resolvedCategoryIds.set(cat.id, actualCatId);
    }

    const { data: existingFeaturedRow } = await adminClient
      .from('projects')
      .select('id, slug')
      .eq('is_featured', true)
      .neq('status', 'archived')
      .maybeSingle();

    const resolvedProjectIds = new Map();
    for (const proj of catalog.STATIC_PROJECTS) {
      const resolvedCategoryId = proj.categoryId
        ? resolvedCategoryIds.get(proj.categoryId) ?? proj.categoryId
        : null;

      // Respect partial unique featured index if an admin already set another featured project
      const safeIsFeatured =
        proj.isFeatured && (!existingFeaturedRow || existingFeaturedRow.slug === proj.slug);

      const actualProjectId = recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'projects',
          id: proj.id,
          matchColumn: 'slug',
          matchValue: proj.slug,
          fields: {
            slug: proj.slug,
            published_slug: proj.slug,
            category_id: resolvedCategoryId,
            published_category_id: resolvedCategoryId,
            is_featured: safeIsFeatured,
            published_is_featured: safeIsFeatured,
            is_home_selected: proj.isHomeSelected,
            published_is_home_selected: proj.isHomeSelected,
            home_sort_order: proj.homeSortOrder,
            published_home_sort_order: proj.homeSortOrder,
            sort_order: proj.sortOrder,
            published_sort_order: proj.sortOrder,
            cover_media_id: proj.coverMediaId,
            published_cover_media_id: proj.coverMediaId,
            draft_data: proj.data,
            published_data: proj.data,
          },
          metadataSnapshot: {
            slug: proj.slug,
            is_featured: safeIsFeatured,
            is_home_selected: proj.isHomeSelected,
            sort_order: proj.sortOrder,
            is_visible: true,
          },
          changeNote: 'Milestone B initial seed',
        })
      );
      resolvedProjectIds.set(proj.id, actualProjectId);
    }

    for (const cs of catalog.STATIC_CASE_STUDIES) {
      const resolvedProjectId = resolvedProjectIds.get(cs.projectId) ?? cs.projectId;
      recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'case_studies',
          id: cs.id,
          matchColumn: 'slug',
          matchValue: cs.slug,
          fields: {
            project_id: resolvedProjectId,
            slug: cs.slug,
            published_slug: cs.slug,
            draft_data: cs.data,
            published_data: cs.data,
          },
          metadataSnapshot: { slug: cs.slug, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
    }

    for (const pin of catalog.STATIC_ARCHIVE_PINS) {
      const resolvedProjectId = pin.projectId ? resolvedProjectIds.get(pin.projectId) ?? pin.projectId : null;
      const resolvedCatId = pin.categoryId ? resolvedCategoryIds.get(pin.categoryId) ?? pin.categoryId : null;
      recordOutcome(
        await seedPublishedEntitySafe({
          adminClient,
          table: 'archive_pins',
          id: pin.id,
          fields: {
            project_id: resolvedProjectId,
            published_project_id: resolvedProjectId,
            category_id: resolvedCatId,
            published_category_id: resolvedCatId,
            media_asset_id: pin.mediaAssetId,
            published_media_asset_id: pin.mediaAssetId,
            sort_order: pin.sortOrder,
            published_sort_order: pin.sortOrder,
            draft_data: pin.data,
            published_data: pin.data,
          },
          metadataSnapshot: { sort_order: pin.sortOrder, is_visible: true },
          changeNote: 'Milestone B initial seed',
        })
      );
    }

    return counts;
  } finally {
    releaseLock();
  }
}

export async function runSeedCli() {
  const { dryRun, preflight, execute, checkRemote, reportFile } = parseArgs(process.argv);
  const catalog = await loadCompiledSrcModule('src/data/staticContentCatalog.ts', ROOT_DIR);
  const schemas = await loadCompiledSrcModule('src/schemas/portfolioSchemas.ts', ROOT_DIR);

  const { validationErrors, conflicts, missingAssets, mediaInventory } = validateConstraints(
    catalog,
    schemas,
    ROOT_DIR
  );

  const baseMapping = buildDestinationSummary(catalog, mediaInventory);
  const publicEnv = loadPublicEnv(ROOT_DIR);

  if (dryRun) {
    const tableMapping = checkRemote
      ? await computeRemoteDiffCounts(baseMapping, publicEnv)
      : baseMapping.map((row) => ({
          ...row,
          existingPublishedCount: 0,
          proposedInserts: row.sourceCount,
          proposedUpdates: 0,
          diffMode: 'local_offline_dry_run',
        }));

    const totalSourceRecords = tableMapping.reduce((sum, r) => sum + r.sourceCount, 0);
    const totalProposedInserts = tableMapping.reduce((sum, r) => sum + r.proposedInserts, 0);
    const totalProposedUpdates = tableMapping.reduce((sum, r) => sum + r.proposedUpdates, 0);

    const report = {
      mode: 'DRY_RUN (no remote writes performed)',
      branchGuard: 'Milestone B local dry-run',
      totals: {
        sourceRecordsIncludingMediaAndResume: totalSourceRecords,
        proposedInserts: totalProposedInserts,
        proposedUpdates: totalProposedUpdates,
        missingAssets: missingAssets.length,
        validationErrors: validationErrors.length,
        conflicts: conflicts.length,
      },
      tableMapping,
      mediaInventory,
      missingAssets,
      validationErrors,
      conflicts,
    };

    console.log(JSON.stringify(report, null, 2));

    if (missingAssets.length > 0 || validationErrors.length > 0 || conflicts.length > 0) {
      process.exitCode = 1;
    }
    return;
  }

  if (preflight) {
    if (missingAssets.length > 0 || validationErrors.length > 0 || conflicts.length > 0) {
      console.error('Aborting preflight: local validation errors or missing assets detected.');
      console.log(JSON.stringify({ missingAssets, validationErrors, conflicts }, null, 2));
      process.exitCode = 1;
      return;
    }
    if (!publicEnv.VITE_SUPABASE_URL) {
      throw new Error('Missing VITE_SUPABASE_URL in .env.local.');
    }
    let transientKey = await promptTransientServiceRoleKey();
    const adminClient = createPrivilegedSeedClient(publicEnv.VITE_SUPABASE_URL, transientKey);
    transientKey = '';

    const report = await runPrivilegedPreflight({ adminClient, catalog, rootDir: ROOT_DIR });
    const serialized = JSON.stringify(report, null, 2);
    if (reportFile) {
      fs.mkdirSync(path.dirname(reportFile), { recursive: true });
      fs.writeFileSync(reportFile, `${serialized}\n`, { encoding: 'utf8', mode: 0o600 });
    }
    console.log(serialized);
    if (report.preflightStatus !== 'SAFE_TO_SEED') {
      process.exitCode = 1;
    }
    return;
  }

  if (execute) {
    if (missingAssets.length > 0 || validationErrors.length > 0 || conflicts.length > 0) {
      console.error('Aborting live seed: fix missingAssets, validationErrors, or conflicts first.');
      process.exitCode = 1;
      return;
    }
    if (!publicEnv.VITE_SUPABASE_URL) {
      throw new Error('Missing VITE_SUPABASE_URL in .env.local.');
    }
    const counts = await executeLiveSeed(catalog, publicEnv.VITE_SUPABASE_URL);
    console.log(JSON.stringify({ mode: 'LIVE_SEED_COMPLETE', counts }, null, 2));
  }
}

const isDirectRun =
  process.argv[1] && path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url));

if (isDirectRun) {
  runSeedCli().catch((err) => {
    console.error(`Seed CLI error: ${err instanceof Error ? err.message : String(err)}`);
    process.exit(1);
  });
}
