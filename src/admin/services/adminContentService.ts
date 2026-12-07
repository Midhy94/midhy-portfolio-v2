import type { SupabaseClient } from '@supabase/supabase-js';
import type { z } from 'zod';
import { getAdminSupabaseClient } from '@/lib/supabaseClient';
import {
  CREDENTIAL_KINDS,
  PERSONAL_SECTION_DATA_SCHEMAS,
  achievementCredentialDataSchema,
  capabilityGroupDataSchema,
  certificationCredentialDataSchema,
  educationCredentialDataSchema,
  experienceItemDataSchema,
  impactMetricDataSchema,
  languageCredentialDataSchema,
  seoMetadataDataSchema,
  siteSettingsDataSchema,
  socialLinkDataSchema,
  toolCategoryDataSchema,
  type PersonalSectionKey,
} from '@/schemas/portfolioSchemas';
import {
  assertAdminMutationsEnabled,
  AdminMutationGateError,
} from '@/admin/config/releaseGate';

export type D3ContentTable =
  | 'site_settings'
  | 'personal_sections'
  | 'experience_items'
  | 'capability_groups'
  | 'tool_categories'
  | 'impact_metrics'
  | 'credential_items'
  | 'seo_metadata'
  | 'social_links';

export type CredentialKind = (typeof CREDENTIAL_KINDS)[number];
export type CmsRecordStatus = 'draft' | 'published' | 'archived';

export interface CmsRecord<TData = Record<string, unknown>> {
  id: string;
  table: D3ContentTable;
  status: CmsRecordStatus;
  isVisible: boolean;
  publishedIsVisible: boolean | null;
  version: number;
  hasUnpublishedChanges: boolean;
  createdAt: string | null;
  updatedAt: string | null;
  publishedAt: string | null;
  sortOrder: number | null;
  publishedSortOrder: number | null;
  sectionKey: PersonalSectionKey | null;
  routeKey: string | null;
  kind: CredentialKind | null;
  publishedKind: CredentialKind | null;
  draftData: TData;
  publishedData: TData | null;
}

export interface PublishedMediaOption {
  id: string;
  bucketName: string;
  objectPath: string;
  publicUrl: string;
  mimeType: string;
  altText: string;
  folder: string;
}

export interface RevisionHistoryEntry {
  id: string;
  versionNumber: number;
  changeNote: string;
  createdAt: string;
  snapshotJson: Record<string, unknown>;
}

export interface DiffEntry {
  path: string;
  status: 'added' | 'removed' | 'changed';
  before: string;
  after: string;
}

export interface ValidationResult {
  valid: boolean;
  fieldErrors: Record<string, string>;
  issueList: string[];
}

export type CmsErrorCategory =
  | 'release_gate'
  | 'conflict'
  | 'auth'
  | 'validation'
  | 'network'
  | 'unknown';

export class CmsServiceError extends Error {
  readonly category: CmsErrorCategory;
  readonly code?: string;
  readonly recoverable: boolean;

  constructor(category: CmsErrorCategory, message: string, code?: string, recoverable = true) {
    super(message);
    this.name = 'CmsServiceError';
    this.category = category;
    this.code = code;
    this.recoverable = recoverable;
  }
}

export interface CmsWriteOptions {
  client?: SupabaseClient | null;
  envOverride?: Record<string, unknown>;
}

export const SEO_ROUTE_KEYS = ['/', '/about', '/work', '/work/archive', '/work/:slug', '/404'] as const;

const DRAFT_BUCKET_TOKENS = ['portfolio-media-drafts', 'portfolio-resumes-drafts'] as const;

export function hasDraftBucketReference(value: unknown): boolean {
  try {
    const serialized = typeof value === 'string' ? value : JSON.stringify(value);
    if (!serialized) return false;
    return DRAFT_BUCKET_TOKENS.some((token) => serialized.includes(token));
  } catch {
    return false;
  }
}

export function resolveValidationSchema(
  table: D3ContentTable,
  meta?: { sectionKey?: PersonalSectionKey | null; kind?: CredentialKind | null }
): z.ZodTypeAny {
  switch (table) {
    case 'site_settings':
      return siteSettingsDataSchema;
    case 'personal_sections': {
      const key = meta?.sectionKey;
      if (!key || !(key in PERSONAL_SECTION_DATA_SCHEMAS)) {
        throw new CmsServiceError('validation', 'Unknown personal section key.');
      }
      return PERSONAL_SECTION_DATA_SCHEMAS[key];
    }
    case 'experience_items':
      return experienceItemDataSchema;
    case 'capability_groups':
      return capabilityGroupDataSchema;
    case 'tool_categories':
      return toolCategoryDataSchema;
    case 'impact_metrics':
      return impactMetricDataSchema;
    case 'credential_items': {
      switch (meta?.kind) {
        case 'achievement':
          return achievementCredentialDataSchema;
        case 'education':
          return educationCredentialDataSchema;
        case 'certification':
          return certificationCredentialDataSchema;
        case 'language':
          return languageCredentialDataSchema;
        default:
          throw new CmsServiceError('validation', 'Select a valid credential kind before validating.');
      }
    }
    case 'seo_metadata':
      return seoMetadataDataSchema;
    case 'social_links':
      return socialLinkDataSchema;
  }
}

export function validateCmsPayload(
  table: D3ContentTable,
  draftData: unknown,
  meta?: { sectionKey?: PersonalSectionKey | null; kind?: CredentialKind | null; routeKey?: string | null }
): ValidationResult {
  const fieldErrors: Record<string, string> = {};
  const issueList: string[] = [];

  if (table === 'seo_metadata' && meta?.routeKey !== undefined) {
    if (!meta.routeKey || !/^\/[a-z0-9/:_-]*$/i.test(meta.routeKey)) {
      fieldErrors.routeKey = 'Route key must start with / and match an application route.';
      issueList.push(`routeKey: ${fieldErrors.routeKey}`);
    }
  }

  if (hasDraftBucketReference(draftData)) {
    fieldErrors._root = 'Private draft storage bucket URLs cannot be referenced in portfolio content.';
    issueList.push(fieldErrors._root);
  }

  const schema = resolveValidationSchema(table, meta);
  const parsed = schema.safeParse(draftData);
  if (!parsed.success) {
    for (const issue of parsed.error.issues) {
      const pathKey = issue.path.length ? issue.path.map(String).join('.') : '_root';
      if (!fieldErrors[pathKey]) {
        fieldErrors[pathKey] = issue.message;
      }
      issueList.push(`${pathKey === '_root' ? 'Payload' : pathKey}: ${issue.message}`);
    }
  }

  return {
    valid: issueList.length === 0,
    fieldErrors,
    issueList,
  };
}

function getClientOrThrow(injected?: SupabaseClient | null): SupabaseClient {
  const client = injected !== undefined ? injected : getAdminSupabaseClient();
  if (!client) {
    throw new CmsServiceError(
      'network',
      'Supabase client is not configured cleanly in this environment.',
      'NO_CLIENT',
      true
    );
  }
  return client;
}

export function classifyCmsError(err: unknown): CmsServiceError {
  if (err instanceof CmsServiceError) return err;
  if (err instanceof AdminMutationGateError) {
    return new CmsServiceError('release_gate', err.message, err.code, false);
  }

  const obj = typeof err === 'object' && err !== null ? (err as Record<string, unknown>) : {};
  const code = typeof obj.code === 'string' ? obj.code : undefined;
  const details = typeof obj.details === 'string' ? obj.details : '';
  const rawMessage =
    err instanceof Error
      ? err.message
      : typeof obj.message === 'string'
        ? obj.message
        : 'Unexpected database error.';
  const lower = rawMessage.toLowerCase();
  const lowerDetails = details.toLowerCase();

  if (
    code === 'NO_OP_PUBLISH' ||
    lower.includes('no_op_publish') ||
    lowerDetails.includes('no_op_publish') ||
    lower.includes('no unpublished content or metadata changes to publish')
  ) {
    return new CmsServiceError(
      'validation',
      'No unpublished changes to publish.',
      'NO_OP_PUBLISH',
      true
    );
  }

  if (code === '40001' || lower.includes('conflict') || lower.includes('modified by another') || lower.includes('stale')) {
    return new CmsServiceError(
      'conflict',
      'This record was updated in another session since you opened it. Reload the latest version to compare before overwriting.',
      code ?? '40001',
      true
    );
  }

  if (
    code === '42501' ||
    code === 'PGRST301' ||
    lower.includes('mfa') ||
    lower.includes('aal2') ||
    lower.includes('jwt') ||
    lower.includes('not authorized') ||
    lower.includes('permission denied')
  ) {
    return new CmsServiceError(
      'auth',
      'Your verified AAL2 admin session expired or lacks permission. Please sign in again.',
      code ?? '42501',
      false
    );
  }

  if (
    code === '22023' ||
    code === '23505' ||
    code === '23503' ||
    code === '23514' ||
    lower.includes('validation') ||
    lower.includes('invalid') ||
    lower.includes('cannot publish')
  ) {
    return new CmsServiceError('validation', rawMessage, code ?? '22023', true);
  }

  if (lower.includes('fetch') || lower.includes('network') || lower.includes('timed out') || lower.includes('abort')) {
    return new CmsServiceError(
      'network',
      'Network interruption while reaching Supabase. No partial changes were committed; retry safely.',
      code ?? 'NETWORK',
      true
    );
  }

  return new CmsServiceError('unknown', rawMessage, code, true);
}

import {
  extractEntityLabel,
  formatShortRecordId,
  stableSerialize,
} from '@/admin/utils/recordIdentity';

export { extractEntityLabel, formatShortRecordId, stableSerialize };

export function getCmsRecordDisplayName<TData = Record<string, unknown>>(
  table: D3ContentTable,
  record: CmsRecord<TData> | null | undefined
): string {
  if (!record) return 'No record selected';
  const payload = (record.draftData ?? record.publishedData) as Record<string, unknown> | null;
  return (
    extractEntityLabel(table, payload, {
      sectionKey: record.sectionKey,
      routeKey: record.routeKey,
      kind: record.kind,
    }) ?? `${table} (${formatShortRecordId(record.id)})`
  );
}

/**
 * Checks whether publishing `record` would produce a real live state or payload change.
 * Allows legitimate first publications, republications after unpublish/archive,
 * and content/visibility/ordering/kind metadata changes, while blocking true no-op publishes.
 */
export function hasPublishableChanges<TData = Record<string, unknown>>(
  record: CmsRecord<TData> | null | undefined,
  override?: {
    draftData?: TData;
    isVisible?: boolean;
    sortOrder?: number | null;
    kind?: CredentialKind | null;
  }
): boolean {
  if (!record) return false;
  if (record.status !== 'published' || record.publishedData === null) {
    return true;
  }

  const draftData = override?.draftData ?? record.draftData;
  const draftVisible = override?.isVisible ?? record.isVisible;
  const draftSortOrder = override?.sortOrder !== undefined ? override.sortOrder : record.sortOrder;
  const draftKind = override?.kind !== undefined ? override.kind : record.kind;

  if (stableSerialize(draftData) !== stableSerialize(record.publishedData)) {
    return true;
  }
  if (record.publishedIsVisible !== null && draftVisible !== record.publishedIsVisible) {
    return true;
  }
  if (
    draftSortOrder !== null &&
    record.publishedSortOrder !== null &&
    draftSortOrder !== record.publishedSortOrder
  ) {
    return true;
  }
  if (draftKind !== null && record.publishedKind !== null && draftKind !== record.publishedKind) {
    return true;
  }

  return false;
}

function cloneJsonPayload<T>(value: T): T {
  if (value === null || value === undefined || typeof value !== 'object') {
    return value;
  }
  return JSON.parse(JSON.stringify(value)) as T;
}

function normalizeRow<TData = Record<string, unknown>>(
  table: D3ContentTable,
  row: Record<string, unknown>
): CmsRecord<TData> {
  const statusRaw = String(row.status ?? 'draft');
  const status: CmsRecordStatus =
    statusRaw === 'published' || statusRaw === 'archived' ? statusRaw : 'draft';

  const draftData =
    row.draft_data && typeof row.draft_data === 'object'
      ? cloneJsonPayload(row.draft_data as TData)
      : ({} as TData);
  const publishedData =
    row.published_data && typeof row.published_data === 'object'
      ? cloneJsonPayload(row.published_data as TData)
      : null;

  return {
    id: String(row.id),
    table,
    status,
    isVisible: typeof row.is_visible === 'boolean' ? row.is_visible : true,
    publishedIsVisible:
      typeof row.published_is_visible === 'boolean' ? row.published_is_visible : null,
    version: typeof row.version === 'number' ? row.version : 1,
    hasUnpublishedChanges: Boolean(row.has_unpublished_changes),
    createdAt: typeof row.created_at === 'string' ? row.created_at : null,
    updatedAt: typeof row.updated_at === 'string' ? row.updated_at : null,
    publishedAt: typeof row.published_at === 'string' ? row.published_at : null,
    sortOrder: typeof row.sort_order === 'number' ? row.sort_order : null,
    publishedSortOrder:
      typeof row.published_sort_order === 'number' ? row.published_sort_order : null,
    sectionKey: typeof row.section_key === 'string' ? (row.section_key as PersonalSectionKey) : null,
    routeKey: typeof row.route_key === 'string' ? row.route_key : null,
    kind: typeof row.kind === 'string' ? (row.kind as CredentialKind) : null,
    publishedKind:
      typeof row.published_kind === 'string' ? (row.published_kind as CredentialKind) : null,
    draftData,
    publishedData,
  };
}

function flattenForDiff(
  value: unknown,
  prefix = '',
  out: Record<string, string> = {}
): Record<string, string> {
  if (Array.isArray(value)) {
    if (value.length === 0) {
      out[prefix || '(root)'] = '[]';
      return out;
    }
    value.forEach((item, idx) => {
      const nextKey = `${prefix}[${idx}]`;
      if (item !== null && typeof item === 'object') {
        flattenForDiff(item, nextKey, out);
      } else {
        out[nextKey] = String(item);
      }
    });
    return out;
  }

  if (value !== null && typeof value === 'object') {
    const entries = Object.entries(value as Record<string, unknown>);
    if (entries.length === 0 && prefix) {
      out[prefix] = '{}';
      return out;
    }
    for (const [k, v] of entries) {
      const nextKey = prefix ? `${prefix}.${k}` : k;
      if (v !== null && typeof v === 'object') {
        flattenForDiff(v, nextKey, out);
      } else {
        out[nextKey] = v === undefined ? '—' : String(v);
      }
    }
    return out;
  }

  out[prefix || '(value)'] = value === undefined ? '—' : String(value);
  return out;
}

export function computeRecordDiff(
  publishedPayload: Record<string, unknown> | null,
  draftPayload: Record<string, unknown>,
  meta?: {
    publishedVisible?: boolean | null;
    draftVisible?: boolean;
    publishedSortOrder?: number | null;
    draftSortOrder?: number | null;
    publishedKind?: string | null;
    draftKind?: string | null;
  }
): DiffEntry[] {
  const beforeFlat = publishedPayload ? flattenForDiff(publishedPayload) : {};
  const afterFlat = flattenForDiff(draftPayload);

  if (meta) {
    if (meta.publishedVisible !== undefined || meta.draftVisible !== undefined) {
      beforeFlat['_meta.visible'] =
        meta.publishedVisible === null || meta.publishedVisible === undefined
          ? '—'
          : String(meta.publishedVisible);
      afterFlat['_meta.visible'] =
        meta.draftVisible === undefined ? '—' : String(meta.draftVisible);
    }
    if (meta.publishedSortOrder !== undefined || meta.draftSortOrder !== undefined) {
      beforeFlat['_meta.sortOrder'] =
        meta.publishedSortOrder === null || meta.publishedSortOrder === undefined
          ? '—'
          : String(meta.publishedSortOrder);
      afterFlat['_meta.sortOrder'] =
        meta.draftSortOrder === null || meta.draftSortOrder === undefined
          ? '—'
          : String(meta.draftSortOrder);
    }
    if (meta.publishedKind || meta.draftKind) {
      beforeFlat['_meta.kind'] = meta.publishedKind ?? '—';
      afterFlat['_meta.kind'] = meta.draftKind ?? '—';
    }
  }

  const allKeys = Array.from(new Set([...Object.keys(beforeFlat), ...Object.keys(afterFlat)]));
  const diffs: DiffEntry[] = [];

  for (const path of allKeys) {
    const hasBefore = Object.prototype.hasOwnProperty.call(beforeFlat, path);
    const hasAfter = Object.prototype.hasOwnProperty.call(afterFlat, path);

    if (!hasBefore && hasAfter) {
      diffs.push({ path, status: 'added', before: '—', after: afterFlat[path] });
    } else if (hasBefore && !hasAfter) {
      diffs.push({ path, status: 'removed', before: beforeFlat[path], after: '—' });
    } else if (beforeFlat[path] !== afterFlat[path]) {
      diffs.push({ path, status: 'changed', before: beforeFlat[path], after: afterFlat[path] });
    }
  }

  return diffs;
}

export async function fetchCmsRecords<TData = Record<string, unknown>>(
  table: D3ContentTable,
  injectedClient?: SupabaseClient | null
): Promise<CmsRecord<TData>[]> {
  try {
    const client = getClientOrThrow(injectedClient);
    let query = client.from(table).select('*');

    if (table === 'site_settings') {
      query = query.order('id', { ascending: true });
    } else if (table === 'seo_metadata') {
      query = query.order('route_key', { ascending: true });
    } else {
      query = query.order('sort_order', { ascending: true }).order('created_at', { ascending: true });
    }

    const { data, error } = await query;
    if (error) throw error;
    return ((data ?? []) as Record<string, unknown>[]).map((row) => normalizeRow<TData>(table, row));
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function fetchCmsRecordById<TData = Record<string, unknown>>(
  table: D3ContentTable,
  id: string | number,
  injectedClient?: SupabaseClient | null
): Promise<CmsRecord<TData>> {
  try {
    const client = getClientOrThrow(injectedClient);
    const lookupId = table === 'site_settings' ? Number(id) : String(id);
    const { data, error } = await client.from(table).select('*').eq('id', lookupId).single();
    if (error) throw error;
    if (!data) {
      throw new CmsServiceError('validation', 'Requested record could not be found.');
    }
    const normalized = normalizeRow<TData>(table, data as Record<string, unknown>);
    if (normalized.id !== String(id)) {
      throw new CmsServiceError(
        'unknown',
        `Target verification mismatch on ${table}: expected record ${String(id)}, received ${normalized.id}.`,
        'TARGET_MISMATCH',
        true
      );
    }
    return normalized;
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function fetchPublishedMediaOptions(
  injectedClient?: SupabaseClient | null
): Promise<PublishedMediaOption[]> {
  try {
    const client = getClientOrThrow(injectedClient);
    const { data, error } = await client
      .from('media_assets')
      .select('id, bucket_name, object_path, public_url, mime_type, alt_text, folder')
      .eq('visibility_scope', 'published')
      .eq('bucket_name', 'portfolio-media-published')
      .order('created_at', { ascending: false });

    if (error) throw error;

    return ((data ?? []) as Record<string, unknown>[])
      .filter((r) => typeof r.public_url === 'string' && r.public_url.startsWith('https://'))
      .map((r) => ({
        id: String(r.id),
        bucketName: String(r.bucket_name),
        objectPath: String(r.object_path),
        publicUrl: String(r.public_url),
        mimeType: String(r.mime_type ?? ''),
        altText: String(r.alt_text ?? ''),
        folder: String(r.folder ?? 'general'),
      }));
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function fetchEntityRevisions(
  entityType: D3ContentTable,
  entityId: string | number,
  limit = 12,
  injectedClient?: SupabaseClient | null
): Promise<RevisionHistoryEntry[]> {
  try {
    const client = getClientOrThrow(injectedClient);
    const { data, error } = await client
      .from('content_revisions')
      .select('id, version_number, change_note, created_at, snapshot_json')
      .eq('entity_type', entityType)
      .eq('entity_id', String(entityId))
      .order('version_number', { ascending: false })
      .limit(limit);

    if (error) throw error;

    return ((data ?? []) as Record<string, unknown>[]).map((r) => ({
      id: String(r.id),
      versionNumber: Number(r.version_number ?? 1),
      changeNote: String(r.change_note ?? ''),
      createdAt: String(r.created_at ?? ''),
      snapshotJson:
        r.snapshot_json && typeof r.snapshot_json === 'object'
          ? (r.snapshot_json as Record<string, unknown>)
          : {},
    }));
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function createCmsDraft<TData extends Record<string, unknown>>(
  table: D3ContentTable,
  input: {
    draftData: TData;
    isVisible?: boolean;
    sortOrder?: number;
    kind?: CredentialKind;
    routeKey?: string;
  },
  options: CmsWriteOptions = {}
): Promise<CmsRecord<TData>> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const validation = validateCmsPayload(table, input.draftData, {
      kind: input.kind ?? null,
      routeKey: input.routeKey ?? null,
    });
    if (!validation.valid) {
      throw new CmsServiceError('validation', validation.issueList[0] ?? 'Validation failed.');
    }

    const client = getClientOrThrow(options.client);
    const payload: Record<string, unknown> = {
      is_visible: input.isVisible ?? true,
      draft_data: cloneJsonPayload(input.draftData),
    };
    if (input.sortOrder !== undefined) payload.sort_order = input.sortOrder;
    if (input.kind !== undefined) payload.kind = input.kind;
    if (input.routeKey !== undefined) payload.route_key = input.routeKey;

    const { data, error } = await client.from(table).insert(payload).select('*').single();
    if (error) throw error;
    return normalizeRow<TData>(table, data as Record<string, unknown>);
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function saveCmsDraft<TData extends Record<string, unknown>>(
  table: D3ContentTable,
  record: CmsRecord<TData>,
  input: {
    draftData: TData;
    isVisible?: boolean;
    sortOrder?: number | null;
    extra?: Record<string, unknown>;
  },
  options: CmsWriteOptions = {}
): Promise<CmsRecord<TData>> {
  try {
    assertAdminMutationsEnabled(options.envOverride);

    const validation = validateCmsPayload(table, input.draftData, {
      sectionKey: record.sectionKey,
      kind:
        input.extra?.kind && typeof input.extra.kind === 'string'
          ? (input.extra.kind as CredentialKind)
          : record.kind,
      routeKey:
        input.extra?.route_key && typeof input.extra.route_key === 'string'
          ? input.extra.route_key
          : record.routeKey,
    });
    if (!validation.valid) {
      throw new CmsServiceError('validation', validation.issueList[0] ?? 'Validation failed.');
    }

    const client = getClientOrThrow(options.client);
    const { error } = await client.rpc('save_draft_guarded', {
      p_table: table,
      p_id: String(record.id),
      p_draft_data: cloneJsonPayload(input.draftData),
      p_expected_version: record.version,
      p_expected_updated_at: record.updatedAt,
      p_sort_order: input.sortOrder ?? null,
      p_is_visible: input.isVisible ?? null,
      p_extra: input.extra ?? {},
    });

    if (error) throw error;
    return await fetchCmsRecordById<TData>(table, record.id, client);
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function publishCmsRecord<TData = Record<string, unknown>>(
  table: D3ContentTable,
  record: CmsRecord<TData>,
  note = '',
  options: CmsWriteOptions = {}
): Promise<CmsRecord<TData>> {
  try {
    assertAdminMutationsEnabled(options.envOverride);

    if (!hasPublishableChanges(record)) {
      throw new CmsServiceError(
        'validation',
        'No unpublished content or metadata changes to publish.',
        'NO_OP_PUBLISH',
        true
      );
    }

    const validation = validateCmsPayload(table, record.draftData, {
      sectionKey: record.sectionKey,
      kind: record.kind,
      routeKey: record.routeKey,
    });
    if (!validation.valid) {
      throw new CmsServiceError(
        'validation',
        `Fix validation issues before publishing: ${validation.issueList[0]}`
      );
    }

    const client = getClientOrThrow(options.client);
    const { error } = await client.rpc('publish_content_guarded', {
      p_table: table,
      p_id: String(record.id),
      p_expected_version: record.version,
      p_expected_updated_at: record.updatedAt,
      p_note: note.trim(),
    });
    if (error) throw error;
    return await fetchCmsRecordById<TData>(table, record.id, client);
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function discardCmsDraft<TData = Record<string, unknown>>(
  table: D3ContentTable,
  record: CmsRecord<TData>,
  options: CmsWriteOptions = {}
): Promise<CmsRecord<TData>> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const client = getClientOrThrow(options.client);
    const { error } = await client.rpc('discard_draft_guarded', {
      p_table: table,
      p_id: String(record.id),
      p_expected_version: record.version,
      p_expected_updated_at: record.updatedAt,
    });
    if (error) throw error;
    return await fetchCmsRecordById<TData>(table, record.id, client);
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function unpublishCmsRecord<TData = Record<string, unknown>>(
  table: D3ContentTable,
  record: CmsRecord<TData>,
  options: CmsWriteOptions = {}
): Promise<CmsRecord<TData>> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const client = getClientOrThrow(options.client);
    const { error } = await client.rpc('unpublish_content_guarded', {
      p_table: table,
      p_id: String(record.id),
      p_expected_version: record.version,
      p_expected_updated_at: record.updatedAt,
    });
    if (error) throw error;
    return await fetchCmsRecordById<TData>(table, record.id, client);
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function archiveCmsRecord<TData = Record<string, unknown>>(
  table: D3ContentTable,
  record: CmsRecord<TData>,
  note = '',
  options: CmsWriteOptions = {}
): Promise<CmsRecord<TData>> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const client = getClientOrThrow(options.client);
    const { error } = await client.rpc('archive_content_guarded', {
      p_table: table,
      p_id: String(record.id),
      p_expected_version: record.version,
      p_expected_updated_at: record.updatedAt,
      p_note: note.trim(),
    });
    if (error) throw error;
    return await fetchCmsRecordById<TData>(table, record.id, client);
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function deleteCmsRecord<TData = Record<string, unknown>>(
  table: D3ContentTable,
  record: CmsRecord<TData>,
  options: CmsWriteOptions = {}
): Promise<void> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const client = getClientOrThrow(options.client);
    const { error } = await client.rpc('delete_content_guarded', {
      p_table: table,
      p_id: String(record.id),
      p_expected_version: record.version,
      p_expected_updated_at: record.updatedAt,
    });
    if (error) throw error;
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function restoreCmsRevision<TData = Record<string, unknown>>(
  table: D3ContentTable,
  revisionId: string,
  record: Pick<CmsRecord<TData>, 'id' | 'version' | 'updatedAt'>,
  options: CmsWriteOptions = {}
): Promise<CmsRecord<TData>> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const client = getClientOrThrow(options.client);
    const { error } = await client.rpc('restore_revision_guarded', {
      p_revision_id: revisionId,
      p_expected_version: record.version,
      p_expected_updated_at: record.updatedAt,
    });
    if (error) throw error;
    return await fetchCmsRecordById<TData>(table, record.id, client);
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function reorderCmsRecords<TData = Record<string, unknown>>(
  table: Exclude<D3ContentTable, 'site_settings' | 'seo_metadata'>,
  orderedRecords: Array<Pick<CmsRecord<TData>, 'id' | 'version' | 'updatedAt'>>,
  options: CmsWriteOptions = {}
): Promise<void> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const client = getClientOrThrow(options.client);
    const orderedIds = orderedRecords.map((rec) => String(rec.id));
    const expectedVersions = Object.fromEntries(
      orderedRecords.map((rec) => [
        String(rec.id),
        { version: rec.version, updated_at: rec.updatedAt },
      ])
    );
    const { error } = await client.rpc('reorder_items_guarded', {
      p_table: table,
      p_ids: orderedIds,
      p_expected_versions: expectedVersions,
      p_column: 'sort_order',
    });
    if (error) throw error;
  } catch (err) {
    throw classifyCmsError(err);
  }
}
