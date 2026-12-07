import type { SupabaseClient } from '@supabase/supabase-js';
import { getAdminSupabaseClient } from '@/lib/supabaseClient';
import { extractEntityLabel, formatShortRecordId } from '@/admin/utils/recordIdentity';

export interface ContentModuleSummary {
  key: string;
  label: string;
  group: 'Content' | 'Work' | 'Assets & System';
  phase: 'Core' | 'D.3' | 'D.4' | 'D.5';
  totalCount: number;
  publishedCount: number;
  draftCount: number;
  pendingChangesCount: number;
  archivedCount: number;
  latestUpdatedAt: string | null;
}

export interface AuditLogSummaryItem {
  id: string;
  action: string;
  entityType: string;
  entityId: string | null;
  shortEntityId: string | null;
  recordName: string | null;
  createdAt: string;
}

export interface RevisionSummaryItem {
  id: string;
  entityType: string;
  entityId: string;
  shortEntityId: string;
  recordName: string | null;
  snapshotName: string | null;
  versionNumber: number;
  changeNote: string;
  createdAt: string;
}

export interface AdminDashboardOverview {
  fetchedAt: string;
  totals: {
    entities: number;
    published: number;
    pendingDrafts: number;
    mediaAssets: number;
    resumeVersions: number;
  };
  activeResumeLabel: string | null;
  modules: ContentModuleSummary[];
  recentAuditLogs: AuditLogSummaryItem[];
  recentRevisions: RevisionSummaryItem[];
}

interface StatusRow {
  status?: string | null;
  has_unpublished_changes?: boolean | null;
  updated_at?: string | null;
  published_at?: string | null;
}

interface ModuleSpec {
  table: string;
  label: string;
  group: ContentModuleSummary['group'];
  phase: ContentModuleSummary['phase'];
}

export const DASHBOARD_CONTENT_MODULES: readonly ModuleSpec[] = [
  { table: 'site_settings', label: 'Site Settings', group: 'Assets & System', phase: 'Core' },
  { table: 'personal_sections', label: 'Personal Sections', group: 'Content', phase: 'Core' },
  { table: 'projects', label: 'Projects', group: 'Work', phase: 'D.4' },
  { table: 'case_studies', label: 'Case Studies', group: 'Work', phase: 'D.4' },
  { table: 'archive_pins', label: 'Archive Pins', group: 'Work', phase: 'D.4' },
  { table: 'project_categories', label: 'Project Categories', group: 'Work', phase: 'D.4' },
  { table: 'experience_items', label: 'Experience Items', group: 'Content', phase: 'D.3' },
  { table: 'capability_groups', label: 'Capability Groups', group: 'Content', phase: 'D.3' },
  { table: 'tool_categories', label: 'Tool Categories', group: 'Content', phase: 'D.3' },
  { table: 'credential_items', label: 'Credential Items', group: 'Content', phase: 'D.3' },
  { table: 'impact_metrics', label: 'Impact Metrics', group: 'Content', phase: 'D.3' },
  { table: 'social_links', label: 'Social Links', group: 'Assets & System', phase: 'D.3' },
  { table: 'seo_metadata', label: 'SEO Metadata', group: 'Assets & System', phase: 'D.3' },
] as const;

const RESOLVABLE_CONTENT_TABLES = new Set(DASHBOARD_CONTENT_MODULES.map((m) => m.table));

function selectColumnsForAttribution(table: string): string {
  switch (table) {
    case 'personal_sections':
      return 'id, section_key, published_section_key, published_data, draft_data';
    case 'seo_metadata':
      return 'id, route_key, published_route_key, published_data, draft_data';
    case 'credential_items':
      return 'id, kind, published_kind, published_data, draft_data';
    case 'projects':
    case 'project_categories':
    case 'case_studies':
      return 'id, slug, published_slug, published_data, draft_data';
    default:
      return 'id, published_data, draft_data';
  }
}

async function resolveEntityLabelsBatch(
  client: SupabaseClient,
  refs: Array<{ entityType: string; entityId: string | null | undefined }>
): Promise<Map<string, string>> {
  const labelMap = new Map<string, string>();
  const idsByTable = new Map<string, Set<string>>();

  for (const ref of refs) {
    const id = ref.entityId ? String(ref.entityId).trim() : '';
    if (!id || !RESOLVABLE_CONTENT_TABLES.has(ref.entityType)) continue;
    let set = idsByTable.get(ref.entityType);
    if (!set) {
      set = new Set<string>();
      idsByTable.set(ref.entityType, set);
    }
    set.add(id);
  }

  if (idsByTable.size === 0) return labelMap;

  await Promise.all(
    Array.from(idsByTable.entries()).map(async ([table, idSet]) => {
      try {
        const ids = Array.from(idSet);
        const query = client.from(table).select(selectColumnsForAttribution(table)) as unknown as {
          in?: (col: string, vals: string[]) => Promise<{ data?: Array<Record<string, unknown>> | null; error?: unknown }>;
        };
        if (typeof query?.in !== 'function') return;

        const { data, error } = await query.in('id', ids);
        if (error || !Array.isArray(data)) return;

        for (const row of data) {
          const rowId = String(row.id ?? '');
          if (!rowId) continue;
          const payload = (row.draft_data ?? row.published_data) as Record<string, unknown> | null;
          const label = extractEntityLabel(table, payload, {
            sectionKey: (row.section_key ?? row.published_section_key) as string | null,
            routeKey: (row.route_key ?? row.published_route_key) as string | null,
            slug: (row.slug ?? row.published_slug) as string | null,
            kind: (row.kind ?? row.published_kind) as string | null,
          });
          if (label) {
            labelMap.set(`${table}:${rowId}`, label);
          }
        }
      } catch {
        // Non-fatal: unresolved/deleted IDs cleanly render entity type + shortened UUID
      }
    })
  );

  return labelMap;
}

function pickLatestIso(dates: Array<string | null | undefined>): string | null {
  let latestMs = -1;
  let latestIso: string | null = null;
  for (const raw of dates) {
    if (!raw) continue;
    const ms = Date.parse(raw);
    if (!Number.isNaN(ms) && ms > latestMs) {
      latestMs = ms;
      latestIso = raw;
    }
  }
  return latestIso;
}

/**
 * Fetches a read-only operational snapshot across authenticated AAL2 RLS tables.
 * Never mutates data and never leaks credential/session internals.
 */
export async function fetchAdminDashboardOverview(
  injectedClient?: SupabaseClient | null
): Promise<AdminDashboardOverview> {
  const client = injectedClient !== undefined ? injectedClient : getAdminSupabaseClient();
  if (!client) {
    throw new Error('Admin Supabase client is unavailable or unconfigured.');
  }

  const contentQueries = DASHBOARD_CONTENT_MODULES.map(async (spec): Promise<ContentModuleSummary> => {
    const { data, error } = await client
      .from(spec.table)
      .select('status, has_unpublished_changes, updated_at, published_at');

    if (error) {
      throw new Error(`Unable to read ${spec.label} status (${error.code || 'RLS error'}).`);
    }

    const rows = (data ?? []) as StatusRow[];
    let publishedCount = 0;
    let draftCount = 0;
    let archivedCount = 0;
    let pendingChangesCount = 0;

    for (const row of rows) {
      if (row.status === 'published') publishedCount += 1;
      else if (row.status === 'archived') archivedCount += 1;
      else draftCount += 1;

      if (row.has_unpublished_changes) {
        pendingChangesCount += 1;
      }
    }

    return {
      key: spec.table,
      label: spec.label,
      group: spec.group,
      phase: spec.phase,
      totalCount: rows.length,
      publishedCount,
      draftCount,
      pendingChangesCount,
      archivedCount,
      latestUpdatedAt: pickLatestIso(rows.flatMap((r) => [r.updated_at, r.published_at])),
    };
  });

  const mediaQuery = client
    .from('media_assets')
    .select('id, visibility_scope, created_at');

  const resumeQuery = client
    .from('resume_documents')
    .select('id, version_label, is_active, created_at');

  const auditQuery = client
    .from('admin_audit_logs')
    .select('id, action, entity_type, entity_id, created_at')
    .order('created_at', { ascending: false })
    .limit(8);

  const revisionsQuery = client
    .from('content_revisions')
    .select('id, entity_type, entity_id, version_number, change_note, snapshot_json, metadata_snapshot, created_at')
    .order('created_at', { ascending: false })
    .limit(6);

  const [contentSummaries, mediaRes, resumeRes, auditRes, revisionsRes] = await Promise.all([
    Promise.all(contentQueries),
    mediaQuery,
    resumeQuery,
    auditQuery,
    revisionsQuery,
  ]);

  if (mediaRes.error) {
    throw new Error(`Unable to read media library (${mediaRes.error.code || 'RLS error'}).`);
  }
  if (resumeRes.error) {
    throw new Error(`Unable to read résumé inventory (${resumeRes.error.code || 'RLS error'}).`);
  }
  if (auditRes.error) {
    throw new Error(`Unable to read audit activity (${auditRes.error.code || 'RLS error'}).`);
  }
  if (revisionsRes.error) {
    throw new Error(`Unable to read revision history (${revisionsRes.error.code || 'RLS error'}).`);
  }

  const mediaRows = (mediaRes.data ?? []) as Array<{
    id: string;
    visibility_scope?: string;
    created_at?: string;
  }>;
  const resumeRows = (resumeRes.data ?? []) as Array<{
    id: string;
    version_label?: string;
    is_active?: boolean;
    created_at?: string;
  }>;

  const activeResume = resumeRows.find((r) => r.is_active === true) ?? null;
  const draftMediaCount = mediaRows.filter(
    (m) => m.visibility_scope === 'draft' || m.visibility_scope === 'resume_draft'
  ).length;

  const assetModules: ContentModuleSummary[] = [
    {
      key: 'media_assets',
      label: 'Media Assets',
      group: 'Assets & System',
      phase: 'D.5',
      totalCount: mediaRows.length,
      publishedCount: mediaRows.length - draftMediaCount,
      draftCount: draftMediaCount,
      pendingChangesCount: 0,
      archivedCount: 0,
      latestUpdatedAt: pickLatestIso(mediaRows.map((m) => m.created_at)),
    },
    {
      key: 'resume_documents',
      label: 'Résumé Versions',
      group: 'Assets & System',
      phase: 'D.5',
      totalCount: resumeRows.length,
      publishedCount: activeResume ? 1 : 0,
      draftCount: 0,
      pendingChangesCount: 0,
      archivedCount: Math.max(0, resumeRows.length - (activeResume ? 1 : 0)),
      latestUpdatedAt: pickLatestIso(resumeRows.map((r) => r.created_at)),
    },
  ];

  const allModules = [...contentSummaries, ...assetModules];
  const entityTotals = contentSummaries.reduce(
    (acc, mod) => {
      acc.entities += mod.totalCount;
      acc.published += mod.publishedCount;
      acc.pendingDrafts += mod.draftCount + mod.pendingChangesCount;
      return acc;
    },
    { entities: 0, published: 0, pendingDrafts: 0 }
  );

  const rawAuditRows = (auditRes.data ?? []) as Array<{
    id: string;
    action: string;
    entity_type: string;
    entity_id?: string | null;
    created_at: string;
  }>;

  const rawRevisionRows = (revisionsRes.data ?? []) as Array<{
    id: string;
    entity_type: string;
    entity_id: string;
    version_number: number;
    change_note?: string | null;
    snapshot_json?: Record<string, unknown> | null;
    metadata_snapshot?: Record<string, unknown> | null;
    created_at: string;
  }>;

  const labelMap = await resolveEntityLabelsBatch(client, [
    ...rawAuditRows.map((r) => ({ entityType: r.entity_type, entityId: r.entity_id })),
    ...rawRevisionRows.map((r) => ({ entityType: r.entity_type, entityId: r.entity_id })),
  ]);

  const recentAuditLogs: AuditLogSummaryItem[] = rawAuditRows.map((row) => {
    const eid = row.entity_id ? String(row.entity_id) : null;
    return {
      id: row.id,
      action: row.action,
      entityType: row.entity_type,
      entityId: eid,
      shortEntityId: eid ? formatShortRecordId(eid) : null,
      recordName: eid ? (labelMap.get(`${row.entity_type}:${eid}`) ?? null) : null,
      createdAt: row.created_at,
    };
  });

  const recentRevisions: RevisionSummaryItem[] = rawRevisionRows.map((row) => {
    const eid = String(row.entity_id);
    const metaSnap = (row.metadata_snapshot ?? {}) as Record<string, unknown>;
    const snapshotName = extractEntityLabel(row.entity_type, row.snapshot_json ?? null, {
      sectionKey: typeof metaSnap.section_key === 'string' ? metaSnap.section_key : null,
      routeKey: typeof metaSnap.route_key === 'string' ? metaSnap.route_key : null,
      slug: typeof metaSnap.slug === 'string' ? metaSnap.slug : null,
      kind: typeof metaSnap.kind === 'string' ? metaSnap.kind : null,
    });
    return {
      id: row.id,
      entityType: row.entity_type,
      entityId: eid,
      shortEntityId: formatShortRecordId(eid),
      recordName: labelMap.get(`${row.entity_type}:${eid}`) ?? null,
      snapshotName,
      versionNumber: row.version_number,
      changeNote: row.change_note ?? '',
      createdAt: row.created_at,
    };
  });

  return {
    fetchedAt: new Date().toISOString(),
    totals: {
      entities: entityTotals.entities,
      published: entityTotals.published,
      pendingDrafts: entityTotals.pendingDrafts,
      mediaAssets: mediaRows.length,
      resumeVersions: resumeRows.length,
    },
    activeResumeLabel: activeResume?.version_label ?? null,
    modules: allModules,
    recentAuditLogs,
    recentRevisions,
  };
}
