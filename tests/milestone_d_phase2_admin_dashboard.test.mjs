import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { ref } from 'vue';
import { loadCompiledSrcModule } from '../scripts/lib/loadPortfolioCatalog.mjs';

const ROOT_DIR = process.cwd();

function createMockDashboardClient(tables = {}, errorTable = null) {
  return {
    from(table) {
      const builder = {
        select() {
          return builder;
        },
        order() {
          return builder;
        },
        limit() {
          return builder;
        },
        then(resolve, reject) {
          if (errorTable && table === errorTable) {
            return Promise.resolve({ data: null, error: { code: '42501', message: 'Denied' } }).then(resolve, reject);
          }
          return Promise.resolve({ data: tables[table] ?? [], error: null }).then(resolve, reject);
        },
      };
      return builder;
    },
  };
}

test('Phase D.2: fetchAdminDashboardOverview aggregates live/draft/pending counts, active resume, audit logs, and revisions', async () => {
  const dashMod = await loadCompiledSrcModule('src/admin/services/adminDashboardService.ts', ROOT_DIR);

  const client = createMockDashboardClient({
    site_settings: [{ status: 'published', has_unpublished_changes: false, updated_at: '2026-12-06T10:00:00Z' }],
    personal_sections: [
      { status: 'published', has_unpublished_changes: false, updated_at: '2026-12-06T09:00:00Z' },
      { status: 'published', has_unpublished_changes: true, updated_at: '2026-12-06T11:00:00Z' },
    ],
    projects: [
      { status: 'published', has_unpublished_changes: false, updated_at: '2026-12-05T10:00:00Z' },
      { status: 'draft', has_unpublished_changes: true, updated_at: '2026-12-06T12:00:00Z' },
      { status: 'archived', has_unpublished_changes: false, updated_at: '2026-12-04T10:00:00Z' },
    ],
    media_assets: [
      { id: 'm1', visibility_scope: 'published', created_at: '2026-12-06T08:00:00Z' },
      { id: 'm2', visibility_scope: 'draft', created_at: '2026-12-06T09:00:00Z' },
    ],
    resume_documents: [
      { id: 'r1', version_label: 'v1.0.0', is_active: true, created_at: '2026-12-06T08:30:00Z' },
      { id: 'r2', version_label: 'v0.9.0', is_active: false, created_at: '2026-12-01T08:30:00Z' },
    ],
    admin_audit_logs: [
      { id: 'a1', action: 'login', entity_type: 'admin_session', entity_id: 'u1', created_at: '2026-12-06T12:30:00Z' },
    ],
    content_revisions: [
      { id: 'rev1', entity_type: 'projects', entity_id: 'p1', version_number: 2, change_note: 'Copy polish', created_at: '2026-12-06T12:00:00Z' },
    ],
  });

  const result = await dashMod.fetchAdminDashboardOverview(client);
  assert.equal(result.totals.entities, 6);
  assert.equal(result.totals.published, 4);
  // 1 unpublished pending change on personal_sections + (1 draft + 1 pending) on projects
  assert.equal(result.totals.pendingDrafts, 3);
  assert.equal(result.totals.mediaAssets, 2);
  assert.equal(result.totals.resumeVersions, 2);
  assert.equal(result.activeResumeLabel, 'v1.0.0');
  assert.equal(result.recentAuditLogs.length, 1);
  assert.equal(result.recentRevisions.length, 1);
  assert.equal(result.modules.length, 15);
});

test('Phase D.2: fetchAdminDashboardOverview handles empty DB and fails closed on missing client or RLS denial', async () => {
  const dashMod = await loadCompiledSrcModule('src/admin/services/adminDashboardService.ts', ROOT_DIR);

  const emptyResult = await dashMod.fetchAdminDashboardOverview(createMockDashboardClient());
  assert.equal(emptyResult.totals.entities, 0);
  assert.equal(emptyResult.activeResumeLabel, null);
  assert.deepEqual(emptyResult.recentAuditLogs, []);

  await assert.rejects(
    () => dashMod.fetchAdminDashboardOverview(null),
    /unavailable or unconfigured/
  );

  await assert.rejects(
    () => dashMod.fetchAdminDashboardOverview(createMockDashboardClient({}, 'admin_audit_logs')),
    /42501/
  );
});

test('Phase D.2: useConfirmDialog, useAdminToast, and unsaved beforeunload guards behave cleanly', async () => {
  const confirmMod = await loadCompiledSrcModule('src/admin/composables/useConfirmDialog.ts', ROOT_DIR);
  const toastMod = await loadCompiledSrcModule('src/admin/composables/useAdminToast.ts', ROOT_DIR);
  const unsavedMod = await loadCompiledSrcModule('src/admin/composables/useUnsavedChanges.ts', ROOT_DIR);

  // Confirm dialog
  confirmMod.useConfirmDialog().resetConfirmDialog();
  const dlg = confirmMod.useConfirmDialog();
  const p1 = dlg.confirm({ title: 'Sign out?', description: 'Confirm action', tone: 'danger' });
  assert.equal(dlg.pendingConfirm.value?.title, 'Sign out?');
  dlg.resolveConfirm(true);
  assert.equal(await p1, true);
  assert.equal(dlg.pendingConfirm.value, null);

  // Toast queue + dismiss
  const toast = toastMod.useAdminToast();
  toast.clearToasts();
  const tid = toast.pushToast({ title: 'Synced', tone: 'success', durationMs: 0 });
  assert.equal(toast.toasts.value.length, 1);
  toast.dismissToast(tid);
  assert.equal(toast.toasts.value.length, 0);

  // Unsaved digest & beforeunload guard
  assert.equal(unsavedMod.computeDraftDigest({ a: 1 }), '{"a":1}');
  const dirty = ref(false);
  const unloadHandler = unsavedMod.createUnsavedBeforeUnloadHandler(dirty);
  let prevented = false;
  const mockEvent = { preventDefault: () => { prevented = true; }, returnValue: undefined };
  assert.equal(unloadHandler(mockEvent), undefined);
  assert.equal(prevented, false);

  dirty.value = true;
  assert.equal(unloadHandler(mockEvent), '');
  assert.equal(prevented, true);
});

test('Phase D.2: UI kit primitives, AdminLayout, and Dashboard are XSS-safe, Reka-backed, and free of D.3 writers', () => {
  const files = [
    'src/admin/layouts/AdminLayout.vue',
    'src/admin/pages/AdminDashboardPage.vue',
    'src/admin/services/adminDashboardService.ts',
    'src/admin/components/ui/AdmButton.vue',
    'src/admin/components/ui/AdmBadge.vue',
    'src/admin/components/ui/AdmInput.vue',
    'src/admin/components/ui/AdmTextarea.vue',
    'src/admin/components/ui/AdmSelect.vue',
    'src/admin/components/ui/AdmSwitch.vue',
    'src/admin/components/ui/AdmTable.vue',
    'src/admin/components/ui/AdmDialog.vue',
    'src/admin/components/ui/AdmSheet.vue',
    'src/admin/components/ui/AdmToastRegion.vue',
    'src/admin/components/ui/AdmEditorShell.vue',
  ];

  for (const rel of files) {
    const content = fs.readFileSync(path.join(ROOT_DIR, rel), 'utf8');
    assert.ok(!content.includes('v-html'), `${rel} must never use v-html`);
    assert.ok(!content.includes('innerHTML'), `${rel} must never use innerHTML`);
    assert.ok(!content.includes('sb_secret'), `${rel} must never contain secret keys`);
  }

  const dashService = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/services/adminDashboardService.ts'), 'utf8');
  assert.ok(!dashService.includes('.insert(') && !dashService.includes('.update(') && !dashService.includes('.delete('), 'Phase D.2 dashboard service must stay strictly read-only');

  const layoutSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/layouts/AdminLayout.vue'), 'utf8');
  assert.ok(layoutSrc.includes('AdminBrandLogo'));
  assert.ok(layoutSrc.includes("isCollapsed ? 'icon' : 'wordmark'"));

  const tokensSrc = fs.readFileSync(path.join(ROOT_DIR, 'src/admin/styles/_admin-tokens.scss'), 'utf8');
  assert.ok(tokensSrc.includes('--adm-brand: #b84a27;'));
});
