import { studyErrors } from '@/admin/utils/caseStudyEditor';
import type { SupabaseClient } from '@supabase/supabase-js';
import type { z } from 'zod';
import { getAdminSupabaseClient } from '@/lib/supabaseClient';
import {
  CREDENTIAL_KINDS,
  PERSONAL_SECTION_DATA_SCHEMAS,
  achievementCredentialDataSchema,
  archivePinDataSchema,
  capabilityGroupDataSchema,
  caseStudyDataSchema,
  certificationCredentialDataSchema,
  educationCredentialDataSchema,
  experienceItemDataSchema,
  impactMetricDataSchema,
  languageCredentialDataSchema,
  projectCategoryDataSchema,
  projectDataSchema,
  seoMetadataDataSchema,
  siteSettingsDataSchema,
  slugSchema,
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

export type D4ContentTable =
  | 'project_categories'
  | 'projects'
  | 'case_studies'
  | 'archive_pins';

export type CmsTableName = D3ContentTable | D4ContentTable;

export function isD4ContentTable(table: CmsTableName): table is D4ContentTable {
  return (
    table === 'project_categories' ||
    table === 'projects' ||
    table === 'case_studies' ||
    table === 'archive_pins'
  );
}

export type CredentialKind = (typeof CREDENTIAL_KINDS)[number];
export type CmsRecordStatus = 'draft' | 'published' | 'archived';

export interface CmsRecord<TData = Record<string, unknown>> {
  id: string;
  table: CmsTableName;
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
  slug?: string | null;
  publishedSlug?: string | null;
  categoryId?: string | null;
  publishedCategoryId?: string | null;
  projectId?: string | null;
  publishedProjectId?: string | null;
  coverMediaId?: string | null;
  publishedCoverMediaId?: string | null;
  mediaAssetId?: string | null;
  publishedMediaAssetId?: string | null;
  isFeatured?: boolean;
  publishedIsFeatured?: boolean | null;
  isHomeSelected?: boolean;
  publishedIsHomeSelected?: boolean | null;
  homeSortOrder?: number | null;
  publishedHomeSortOrder?: number | null;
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
  table: CmsTableName,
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
    case 'project_categories':
      return projectCategoryDataSchema;
    case 'projects':
      return projectDataSchema;
    case 'case_studies':
      return caseStudyDataSchema;
    case 'archive_pins':
      return archivePinDataSchema;
  }
}

export function validateCmsPayload(
  table: CmsTableName,
  draftData: unknown,
  meta?: {
    sectionKey?: PersonalSectionKey | null;
    kind?: CredentialKind | null;
    routeKey?: string | null;
    slug?: string | null;
    projectId?: string | null;
  }
): ValidationResult {
  const fieldErrors: Record<string, string> = {};
  const issueList: string[] = [];

  if (table === 'seo_metadata' && meta?.routeKey !== undefined) {
    if (!meta.routeKey || !/^\/[a-z0-9/:_-]*$/i.test(meta.routeKey)) {
      fieldErrors.routeKey = 'Route key must start with / and match an application route.';
      issueList.push(`routeKey: ${fieldErrors.routeKey}`);
    }
  }

  if (
    (table === 'project_categories' || table === 'projects' || table === 'case_studies') &&
    meta?.slug !== undefined
  ) {
    const maxLen = table === 'project_categories' ? 40 : 100;
    const minLen = table === 'project_categories' ? 1 : 2;
    const slugVal = (meta.slug ?? '').trim();
    const slugOk =
      slugVal.length >= minLen &&
      slugVal.length <= maxLen &&
      (table === 'project_categories' ? /^[a-z0-9-]+$/.test(slugVal) : slugSchema.safeParse(slugVal).success);
    if (!slugOk) {
      fieldErrors.slug = `Slug must be ${minLen}–${maxLen} lowercase alphanumeric/hyphen characters.`;
      issueList.push(`slug: ${fieldErrors.slug}`);
    }
  }

  if (table === 'case_studies' && meta?.projectId !== undefined) {
    if (!meta.projectId || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(meta.projectId)) {
      fieldErrors.projectId = 'Case study must be linked to a valid project UUID.';
      issueList.push(`projectId: ${fieldErrors.projectId}`);
    }
  }

  if (hasDraftBucketReference(draftData)) {
    fieldErrors._root = 'Private draft storage bucket URLs cannot be referenced in portfolio content.';
    issueList.push(fieldErrors._root);
  }

  const schema = resolveValidationSchema(table, meta);
  const parsed = schema.safeParse(draftData);
  if (table === 'case_studies' && parsed.success) {
    for (const [path, message] of Object.entries(studyErrors(draftData as z.infer<typeof caseStudyDataSchema>))) {
      fieldErrors[path] = message;
      issueList.push(`${path}: ${message}`);
    }
  }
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
    code === 'NO_OP_FEATURED' ||
    lower.includes('no_op_featured') ||
    lowerDetails.includes('no_op_featured')
  ) {
    return new CmsServiceError(
      'validation',
      'This project is already marked as the featured project.',
      'NO_OP_FEATURED',
      true
    );
  }
  if (
    code === 'NO_OP_HOMEPAGE_PUBLICATION' ||
    lower.includes('no_op_homepage_publication') ||
    lowerDetails.includes('no_op_homepage_publication')
  ) {
    return new CmsServiceError(
      'validation',
      'Homepage arrangement is already identical to the live published arrangement.',
      'NO_OP_HOMEPAGE_PUBLICATION',
      true
    );
  }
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
      'The request outcome is unknown. Reload the current records before trying again.',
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
  table: CmsTableName,
  record: CmsRecord<TData> | null | undefined
): string {
  if (!record) return 'No record selected';
  const payload = (record.draftData ?? record.publishedData) as Record<string, unknown> | null;
  return (
    extractEntityLabel(table, payload, {
      slug: record.slug,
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
    slug?: string | null;
    categoryId?: string | null;
    projectId?: string | null;
    coverMediaId?: string | null;
    mediaAssetId?: string | null;
    isFeatured?: boolean;
    isHomeSelected?: boolean;
    homeSortOrder?: number | null;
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

  const draftSlug = override?.slug !== undefined ? override.slug : record.slug;
  if (draftSlug !== undefined && record.publishedSlug !== undefined && draftSlug !== record.publishedSlug) {
    return true;
  }
  const draftCat = override?.categoryId !== undefined ? override.categoryId : record.categoryId;
  if (draftCat !== undefined && record.publishedCategoryId !== undefined && draftCat !== record.publishedCategoryId) {
    return true;
  }
  const draftProj = override?.projectId !== undefined ? override.projectId : record.projectId;
  // Case studies have a single immutable parent, not separate draft/live links.
  if (record.table !== 'case_studies' && draftProj !== undefined && record.publishedProjectId !== undefined && draftProj !== record.publishedProjectId) {
    return true;
  }
  const draftCover = override?.coverMediaId !== undefined ? override.coverMediaId : record.coverMediaId;
  if (draftCover !== undefined && record.publishedCoverMediaId !== undefined && draftCover !== record.publishedCoverMediaId) {
    return true;
  }
  const draftMedia = override?.mediaAssetId !== undefined ? override.mediaAssetId : record.mediaAssetId;
  if (draftMedia !== undefined && record.publishedMediaAssetId !== undefined && draftMedia !== record.publishedMediaAssetId) {
    return true;
  }
  const draftFeatured = override?.isFeatured !== undefined ? override.isFeatured : record.isFeatured;
  if (draftFeatured !== undefined && record.publishedIsFeatured !== undefined && record.publishedIsFeatured !== null && draftFeatured !== record.publishedIsFeatured) {
    return true;
  }
  const draftHome = override?.isHomeSelected !== undefined ? override.isHomeSelected : record.isHomeSelected;
  if (draftHome !== undefined && record.publishedIsHomeSelected !== undefined && record.publishedIsHomeSelected !== null && draftHome !== record.publishedIsHomeSelected) {
    return true;
  }
  const draftHomeSort = override?.homeSortOrder !== undefined ? override.homeSortOrder : record.homeSortOrder;
  if (draftHomeSort !== undefined && record.publishedHomeSortOrder !== undefined && record.publishedHomeSortOrder !== null && draftHomeSort !== record.publishedHomeSortOrder) {
    return true;
  }

  return false;
}

export function hasHomepageMetadataChanges<TData = Record<string, unknown>>(
  record: CmsRecord<TData>
): boolean {
  if (record.publishedData === null) return Boolean(record.isHomeSelected);
  const homeChanged =
    record.isHomeSelected !== undefined &&
    record.publishedIsHomeSelected !== undefined &&
    record.publishedIsHomeSelected !== null &&
    record.isHomeSelected !== record.publishedIsHomeSelected;
  const orderChanged =
    record.homeSortOrder !== undefined &&
    record.publishedHomeSortOrder !== undefined &&
    record.publishedHomeSortOrder !== null &&
    record.homeSortOrder !== record.publishedHomeSortOrder;
  return homeChanged || orderChanged;
}

export function hasUnrelatedNonHomepageChanges<TData = Record<string, unknown>>(
  record: CmsRecord<TData>
): boolean {
  if (record.publishedData === null) return true;
  if (stableSerialize(record.draftData) !== stableSerialize(record.publishedData)) return true;
  if (record.publishedIsVisible !== null && record.isVisible !== record.publishedIsVisible) return true;
  if (record.publishedSortOrder !== null && record.sortOrder !== record.publishedSortOrder) return true;
  if (record.slug !== undefined && record.publishedSlug !== undefined && record.slug !== record.publishedSlug) {
    return true;
  }
  if (
    record.categoryId !== undefined &&
    record.publishedCategoryId !== undefined &&
    record.categoryId !== record.publishedCategoryId
  ) {
    return true;
  }
  if (
    record.coverMediaId !== undefined &&
    record.publishedCoverMediaId !== undefined &&
    record.coverMediaId !== record.publishedCoverMediaId
  ) {
    return true;
  }
  if (
    record.isFeatured !== undefined &&
    record.publishedIsFeatured !== undefined &&
    record.publishedIsFeatured !== null &&
    record.isFeatured !== record.publishedIsFeatured
  ) {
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
  table: CmsTableName,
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

  const base: CmsRecord<TData> = {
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

  if (isD4ContentTable(table)) {
    if ('slug' in row || table !== 'archive_pins') {
      base.slug = typeof row.slug === 'string' ? row.slug : null;
      base.publishedSlug = typeof row.published_slug === 'string' ? row.published_slug : null;
    }
    if (table === 'projects' || table === 'archive_pins') {
      base.categoryId = typeof row.category_id === 'string' ? row.category_id : null;
      base.publishedCategoryId =
        typeof row.published_category_id === 'string' ? row.published_category_id : null;
    }
    if (table === 'case_studies' || table === 'archive_pins') {
      base.projectId = typeof row.project_id === 'string' ? row.project_id : null;
      base.publishedProjectId =
        typeof row.published_project_id === 'string' ? row.published_project_id : null;
    }
    if (table === 'projects') {
      base.coverMediaId = typeof row.cover_media_id === 'string' ? row.cover_media_id : null;
      base.publishedCoverMediaId =
        typeof row.published_cover_media_id === 'string' ? row.published_cover_media_id : null;
      base.isFeatured = Boolean(row.is_featured);
      base.publishedIsFeatured =
        typeof row.published_is_featured === 'boolean' ? row.published_is_featured : null;
      base.isHomeSelected = Boolean(row.is_home_selected);
      base.publishedIsHomeSelected =
        typeof row.published_is_home_selected === 'boolean' ? row.published_is_home_selected : null;
      base.homeSortOrder = typeof row.home_sort_order === 'number' ? row.home_sort_order : null;
      base.publishedHomeSortOrder =
        typeof row.published_home_sort_order === 'number' ? row.published_home_sort_order : null;
    }
    if (table === 'archive_pins') {
      base.mediaAssetId = typeof row.media_asset_id === 'string' ? row.media_asset_id : null;
      base.publishedMediaAssetId =
        typeof row.published_media_asset_id === 'string' ? row.published_media_asset_id : null;
    }
  }

  return base;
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
    publishedSlug?: string | null;
    draftSlug?: string | null;
    publishedCategoryId?: string | null;
    draftCategoryId?: string | null;
    publishedCoverMediaId?: string | null;
    draftCoverMediaId?: string | null;
    publishedHomeSelected?: boolean | null;
    draftHomeSelected?: boolean | null;
    publishedHomeSortOrder?: number | null;
    draftHomeSortOrder?: number | null;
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
    if (meta.publishedSlug !== undefined || meta.draftSlug !== undefined) {
      beforeFlat['_meta.slug'] = meta.publishedSlug ?? '—';
      afterFlat['_meta.slug'] = meta.draftSlug ?? '—';
    }
    if (meta.publishedCategoryId !== undefined || meta.draftCategoryId !== undefined) {
      beforeFlat['_meta.categoryId'] = meta.publishedCategoryId ?? '—';
      afterFlat['_meta.categoryId'] = meta.draftCategoryId ?? '—';
    }
    if (meta.publishedCoverMediaId !== undefined || meta.draftCoverMediaId !== undefined) {
      beforeFlat['_meta.coverMediaId'] = meta.publishedCoverMediaId ?? '—';
      afterFlat['_meta.coverMediaId'] = meta.draftCoverMediaId ?? '—';
    }
    if (meta.publishedHomeSelected !== undefined || meta.draftHomeSelected !== undefined) {
      beforeFlat['_meta.homeSelected'] =
        meta.publishedHomeSelected === null || meta.publishedHomeSelected === undefined
          ? '—'
          : String(meta.publishedHomeSelected);
      afterFlat['_meta.homeSelected'] =
        meta.draftHomeSelected === null || meta.draftHomeSelected === undefined
          ? '—'
          : String(meta.draftHomeSelected);
    }
    if (meta.publishedHomeSortOrder !== undefined || meta.draftHomeSortOrder !== undefined) {
      beforeFlat['_meta.homeSortOrder'] =
        meta.publishedHomeSortOrder === null || meta.publishedHomeSortOrder === undefined
          ? '—'
          : String(meta.publishedHomeSortOrder);
      afterFlat['_meta.homeSortOrder'] =
        meta.draftHomeSortOrder === null || meta.draftHomeSortOrder === undefined
          ? '—'
          : String(meta.draftHomeSortOrder);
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

const uuidPattern = /^[a-f\d]{8}-(?:[a-f\d]{4}-){3}[a-f\d]{12}$/i;

export async function fetchCmsRecords<TData = Record<string, unknown>>(
  table: CmsTableName,
  injectedClient?: SupabaseClient | null,
  requireComplete = false,
): Promise<CmsRecord<TData>[]> {
  try {
    const client = getClientOrThrow(injectedClient);
    let query = client.from(table).select('*', requireComplete ? { count: 'exact' } : {});

    if (table === 'site_settings') {
      query = query.order('id', { ascending: true });
    } else if (table === 'seo_metadata') {
      query = query.order('route_key', { ascending: true });
    } else if (table === 'case_studies') {
      query = query.order('created_at', { ascending: true });
    } else {
      query = query.order('sort_order', { ascending: true }).order('created_at', { ascending: true });
    }

    const { data, error, count } = await query;
    if (error) throw error;
    if (requireComplete && (!Array.isArray(data) || count !== data.length ||
      data.some(row => !uuidPattern.test(row.id) || (table === 'case_studies' && !uuidPattern.test(row.project_id)))))
      throw new Error('Incomplete inventory. Reload to verify creation.');
    return ((data ?? []) as Record<string, unknown>[]).map((row) => normalizeRow<TData>(table, row));
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function fetchCmsRecordById<TData = Record<string, unknown>>(
  table: CmsTableName,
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
  entityType: CmsTableName,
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
  table: CmsTableName,
  input: {
    draftData: TData;
    isVisible?: boolean;
    sortOrder?: number;
    kind?: CredentialKind;
    routeKey?: string;
    slug?: string;
    categoryId?: string | null;
    projectId?: string | null;
    coverMediaId?: string | null;
    mediaAssetId?: string | null;
    isHomeSelected?: boolean;
    homeSortOrder?: number;
  },
  options: CmsWriteOptions = {}
): Promise<CmsRecord<TData>> {
  let uncertain = false;
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const validation = validateCmsPayload(table, input.draftData, {
      kind: input.kind ?? null,
      routeKey: input.routeKey ?? null,
      slug: input.slug,
      projectId: input.projectId,
    });
    if (!validation.valid) {
      throw new CmsServiceError('validation', validation.issueList[0] ?? 'Validation failed.');
    }

    const client = getClientOrThrow(options.client);

    if (isD4ContentTable(table)) {
      const extra: Record<string, unknown> = {
        is_visible: input.isVisible ?? true,
        ...(input.sortOrder !== undefined ? { sort_order: input.sortOrder } : {}),
        ...(input.slug !== undefined ? { slug: input.slug } : {}),
        ...(input.categoryId !== undefined ? { category_id: input.categoryId } : {}),
        ...(input.projectId !== undefined ? { project_id: input.projectId } : {}),
        ...(input.coverMediaId !== undefined ? { cover_media_id: input.coverMediaId } : {}),
        ...(input.mediaAssetId !== undefined ? { media_asset_id: input.mediaAssetId } : {}),
        ...(input.isHomeSelected !== undefined ? { is_home_selected: input.isHomeSelected } : {}),
        ...(input.homeSortOrder !== undefined ? { home_sort_order: input.homeSortOrder } : {}),
      };
      uncertain = table === 'case_studies';
      const { data: createdMeta, error } = await client.rpc('create_content_draft_guarded', {
        p_table: table,
        p_draft_data: cloneJsonPayload(input.draftData),
        p_extra: extra,
      });
      if (error) {
        // Only explicit server rejections prove a rollback. Read-back failures never do.
        if (['22023', '23505', '23503', '23514', '42501', '40001', 'PGRST301'].includes(error.code))
          uncertain = false;
        throw error;
      }
      const createdId =
        createdMeta && typeof createdMeta === 'object' && 'id' in createdMeta
          ? String((createdMeta as { id: string }).id)
          : '';
      if (uncertain && (!uuidPattern.test(createdId) || typeof createdMeta.id !== 'string' ||
        ('table' in createdMeta && createdMeta.table !== table) ||
        ('status' in createdMeta && createdMeta.status !== 'draft'))) {
        throw new Error('Unexpected draft creation metadata.');
      }
      if (!createdId) {
        throw new CmsServiceError('unknown', `Draft creation on ${table} did not return a record ID.`);
      }
      return await fetchCmsRecordById<TData>(table, createdId, client);
    }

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
    if (uncertain)
      throw new CmsServiceError('unknown', 'Reload to verify draft creation.', 'CREATE_UNCERTAIN');
    throw classifyCmsError(err);
  }
}

export async function saveCmsDraft<TData extends Record<string, unknown>>(
  table: CmsTableName,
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

    if (table === 'projects' && input.extra && 'is_featured' in input.extra) {
      throw new CmsServiceError(
        'validation',
        'Featured project assignment must use assignFeaturedProjectDraft() so it remains atomic.'
      );
    }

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
      slug:
        input.extra?.slug && typeof input.extra.slug === 'string'
          ? input.extra.slug
          : record.slug ?? undefined,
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

export interface HomepageArrangementItem {
  id: string;
  homeSortOrder: number;
}

function serializeHomepageArrangement(items: HomepageArrangementItem[]) {
  if (!Array.isArray(items)) {
    throw new CmsServiceError('validation', 'A complete homepage arrangement is required.');
  }
  return items.map(({ id, homeSortOrder }) => ({ id, home_sort_order: homeSortOrder }));
}

export async function saveHomepageArrangementDraft(
  items: HomepageArrangementItem[],
  expectedCurrentDraft: HomepageArrangementItem[],
  expectedVersions: Record<string, { version: number; updated_at: string | null }>,
  options: CmsWriteOptions = {}
): Promise<{ changed_count: number; draft_ids: string[] }> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const client = getClientOrThrow(options.client);
    const { data, error } = await client.rpc('save_homepage_arrangement_draft_guarded', {
      p_items: serializeHomepageArrangement(items),
      p_expected_current_draft: serializeHomepageArrangement(expectedCurrentDraft),
      p_expected_versions: expectedVersions,
    });
    if (error) throw error;
    return (data ?? { changed_count: 0, draft_ids: [] }) as { changed_count: number; draft_ids: string[] };
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function publishHomepageArrangement(
  items: HomepageArrangementItem[],
  expectedSavedDraft: HomepageArrangementItem[],
  expectedPublished: HomepageArrangementItem[],
  expectedVersions: Record<string, { version: number; updated_at: string | null }>,
  note = '',
  options: CmsWriteOptions = {}
): Promise<{ changed_count: number; published_ids: string[] }> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const client = getClientOrThrow(options.client);
    const { data, error } = await client.rpc('publish_homepage_arrangement_guarded', {
      p_items: serializeHomepageArrangement(items),
      p_expected_saved_draft: serializeHomepageArrangement(expectedSavedDraft),
      p_expected_published: serializeHomepageArrangement(expectedPublished),
      p_expected_versions: expectedVersions,
      p_note: note.trim(),
    });
    if (error) throw error;
    return (data ?? { changed_count: 0, published_ids: [] }) as { changed_count: number; published_ids: string[] };
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function assignFeaturedProjectDraft<TData = Record<string, unknown>>(
  targetProject: CmsRecord<TData>,
  expectedCurrentDraftFeatured: Pick<CmsRecord<TData>, 'id' | 'version' | 'updatedAt'> | null,
  options: CmsWriteOptions = {}
): Promise<CmsRecord<TData>> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    if (targetProject.table !== 'projects') {
      throw new CmsServiceError('validation', 'Featured assignment is only valid for projects.');
    }
    if (targetProject.status === 'archived') {
      throw new CmsServiceError('validation', 'Archived projects cannot be marked as featured.');
    }

    const client = getClientOrThrow(options.client);
    const { error } = await client.rpc('assign_featured_project_draft_guarded', {
      p_target_project_id: String(targetProject.id),
      p_target_expected_version: targetProject.version,
      p_target_expected_updated_at: targetProject.updatedAt,
      p_expected_current_draft_featured_id: expectedCurrentDraftFeatured
        ? String(expectedCurrentDraftFeatured.id)
        : null,
      p_expected_current_draft_featured_version: expectedCurrentDraftFeatured
        ? expectedCurrentDraftFeatured.version
        : null,
      p_expected_current_draft_featured_updated_at: expectedCurrentDraftFeatured
        ? expectedCurrentDraftFeatured.updatedAt
        : null,
    });
    if (error) throw error;
    return await fetchCmsRecordById<TData>('projects', targetProject.id, client);
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function publishFeaturedProject<TData = Record<string, unknown>>(
  newFeaturedProject: CmsRecord<TData>,
  expectedPublishedFeatured: Pick<CmsRecord<TData>, 'id' | 'version' | 'updatedAt'> | null,
  note = '',
  options: CmsWriteOptions = {}
): Promise<CmsRecord<TData>> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    if (newFeaturedProject.table !== 'projects') {
      throw new CmsServiceError('validation', 'Featured publication is only valid for projects.');
    }
    if (!newFeaturedProject.isFeatured) {
      throw new CmsServiceError(
        'validation',
        'Assign this project as draft featured before publishing the featured change.'
      );
    }

    const client = getClientOrThrow(options.client);
    const { error } = await client.rpc('publish_featured_project_guarded', {
      p_new_featured_id: String(newFeaturedProject.id),
      p_new_expected_version: newFeaturedProject.version,
      p_new_expected_updated_at: newFeaturedProject.updatedAt,
      p_expected_published_featured_id: expectedPublishedFeatured
        ? String(expectedPublishedFeatured.id)
        : null,
      p_expected_published_featured_version: expectedPublishedFeatured
        ? expectedPublishedFeatured.version
        : null,
      p_expected_published_featured_updated_at: expectedPublishedFeatured
        ? expectedPublishedFeatured.updatedAt
        : null,
      p_note: note.trim(),
    });
    if (error) throw error;
    return await fetchCmsRecordById<TData>('projects', newFeaturedProject.id, client);
  } catch (err) {
    throw classifyCmsError(err);
  }
}

export async function publishCmsRecord<TData = Record<string, unknown>>(
  table: CmsTableName,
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
      slug: record.slug ?? undefined,
      projectId: record.projectId ?? undefined,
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
  table: CmsTableName,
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
  table: CmsTableName,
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
  table: CmsTableName,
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
  table: CmsTableName,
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
  table: CmsTableName,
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
  table: Exclude<CmsTableName, 'site_settings' | 'seo_metadata' | 'case_studies'>,
  orderedRecords: Array<Pick<CmsRecord<TData>, 'id' | 'version' | 'updatedAt'>>,
  options: CmsWriteOptions & { column?: 'sort_order' | 'home_sort_order' } = {}
): Promise<void> {
  try {
    assertAdminMutationsEnabled(options.envOverride);
    const column = options.column ?? 'sort_order';
    if (column === 'home_sort_order' && table !== 'projects') {
      throw new CmsServiceError('validation', 'home_sort_order reordering is only valid for projects.');
    }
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
      p_column: column,
    });
    if (error) throw error;
  } catch (err) {
    throw classifyCmsError(err);
  }
}
