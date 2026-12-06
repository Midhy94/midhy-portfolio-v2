/**
 * Application-level hosted mutation release gate for Phase D.3+.
 *
 * Distinction:
 * - Database/server enforcement lives in PostgreSQL triggers, column GRANTs, RLS policies,
 *   and workflow RPCs (`007_d0_core_publishing_safeguards.sql` + `008_publication_schema_integrity.sql`).
 * - This release gate prevents client CMS UI mutations on hosted deployments until Migration `008`
 *   has been approved, applied in Supabase SQL Editor, verified via `041` + `024`, and
 *   `VITE_ENABLE_ADMIN_MUTATIONS=true` is intentionally turned on.
 */

export const REQUIRED_HOSTED_MIGRATION_FILE = '008_publication_schema_integrity.sql' as const;

export interface AdminMutationGateState {
  enabled: boolean;
  flagValue: string;
  requiredMigration: typeof REQUIRED_HOSTED_MIGRATION_FILE;
  bannerTitle: string;
  bannerMessage: string;
}

export class AdminMutationGateError extends Error {
  readonly code = 'RELEASE_GATE_LOCKED';
  readonly requiredMigration = REQUIRED_HOSTED_MIGRATION_FILE;

  constructor(
    message = 'Write actions are locked until Stage 5 Migration 008 is applied, verified, and VITE_ENABLE_ADMIN_MUTATIONS=true is enabled.'
  ) {
    super(message);
    this.name = 'AdminMutationGateError';
  }
}

function readGateFlag(envOverride?: Record<string, unknown>): string {
  if (envOverride && Object.prototype.hasOwnProperty.call(envOverride, 'VITE_ENABLE_ADMIN_MUTATIONS')) {
    return String(envOverride.VITE_ENABLE_ADMIN_MUTATIONS ?? '').trim().toLowerCase();
  }

  const metaEnv = (import.meta as unknown as { env?: Record<string, unknown> }).env;
  if (metaEnv && Object.prototype.hasOwnProperty.call(metaEnv, 'VITE_ENABLE_ADMIN_MUTATIONS')) {
    return String(metaEnv.VITE_ENABLE_ADMIN_MUTATIONS ?? '').trim().toLowerCase();
  }

  return '';
}

export function isAdminMutationsEnabled(envOverride?: Record<string, unknown>): boolean {
  return readGateFlag(envOverride) === 'true';
}

export function getAdminMutationGateState(envOverride?: Record<string, unknown>): AdminMutationGateState {
  const flagValue = readGateFlag(envOverride);
  const enabled = flagValue === 'true';

  if (enabled) {
    return {
      enabled: true,
      flagValue: 'true',
      requiredMigration: REQUIRED_HOSTED_MIGRATION_FILE,
      bannerTitle: 'CMS Write Workflows Unlocked',
      bannerMessage:
        'Client release gate is open (VITE_ENABLE_ADMIN_MUTATIONS=true). All draft saves and publications remain validated by Zod + PostgreSQL AAL2 safeguards.',
    };
  }

  return {
    enabled: false,
    flagValue: flagValue || 'false',
    requiredMigration: REQUIRED_HOSTED_MIGRATION_FILE,
    bannerTitle: 'Read-Only Safe Mode (Release Gate Active)',
    bannerMessage:
      'Editing previews and validation work locally, while hosted draft saves, publishing, reordering, and archiving stay locked until Migration 008 passes SQL verification and VITE_ENABLE_ADMIN_MUTATIONS=true is enabled.',
  };
}

export function assertAdminMutationsEnabled(envOverride?: Record<string, unknown>): void {
  if (!isAdminMutationsEnabled(envOverride)) {
    throw new AdminMutationGateError();
  }
}
