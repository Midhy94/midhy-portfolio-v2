<template>
  <AdminLayout page-title="Dashboard">
    <div class="adm-dash">
      <!-- Page Header -->
      <div class="adm-dash__head">
        <div>
          <p class="adm-dash__eyebrow font-mono">WORKSPACE OVERVIEW</p>
          <h1 class="adm-dash__title">
            Welcome back, {{ adminUser?.displayName || 'Midhun M.' }}
          </h1>
          <p class="adm-dash__subtitle">
            Read-only CMS inventory, active assurance boundary, and recent repository activity.
          </p>
        </div>

        <div class="adm-dash__head-actions">
          <AdmButton
            variant="secondary"
            size="sm"
            :loading="isLoading"
            @click="loadOverview(true)"
          >
            <RefreshCw :size="14" aria-hidden="true" />
            <span>Refresh</span>
          </AdmButton>
        </div>
      </div>

      <!-- KPI Metric Strip -->
      <section class="adm-kpi-grid" aria-label="CMS inventory metrics">
        <article class="adm-kpi-card">
          <div class="adm-kpi-card__top">
            <span class="adm-kpi-card__label">Content Records</span>
            <Database :size="14" class="adm-kpi-card__icon" aria-hidden="true" />
          </div>
          <p class="adm-kpi-card__value font-mono">
            {{ isLoading ? '—' : (overview?.totals.entities ?? 0) }}
          </p>
          <p class="adm-kpi-card__meta">Across 13 CMS content tables</p>
        </article>

        <article class="adm-kpi-card">
          <div class="adm-kpi-card__top">
            <span class="adm-kpi-card__label">Published Live</span>
            <Globe :size="14" class="adm-kpi-card__icon" aria-hidden="true" />
          </div>
          <p class="adm-kpi-card__value font-mono">
            {{ isLoading ? '—' : (overview?.totals.published ?? 0) }}
          </p>
          <p class="adm-kpi-card__meta">Exposed via v_published_* views</p>
        </article>

        <article class="adm-kpi-card">
          <div class="adm-kpi-card__top">
            <span class="adm-kpi-card__label">Drafts &amp; Pending</span>
            <FileEdit :size="14" class="adm-kpi-card__icon" aria-hidden="true" />
          </div>
          <p class="adm-kpi-card__value font-mono">
            {{ isLoading ? '—' : (overview?.totals.pendingDrafts ?? 0) }}
          </p>
          <p class="adm-kpi-card__meta">Unpublished or modified rows</p>
        </article>

        <article class="adm-kpi-card">
          <div class="adm-kpi-card__top">
            <span class="adm-kpi-card__label">Assets &amp; Active CV</span>
            <ShieldCheck :size="14" class="adm-kpi-card__icon adm-kpi-card__icon--brand" aria-hidden="true" />
          </div>
          <p class="adm-kpi-card__value font-mono">
            {{ isLoading ? '—' : (overview?.totals.mediaAssets ?? 0) }}
          </p>
          <p class="adm-kpi-card__meta">
            {{ overview?.activeResumeLabel ? `Résumé ${overview.activeResumeLabel}` : 'No active résumé' }}
          </p>
        </article>
      </section>

      <!-- Main Content Grid: Inventory Table + Security / Audit Rail -->
      <div class="adm-dash__grid">
        <!-- Left Zone: Module Inventory Table -->
        <section class="adm-dash__primary" aria-labelledby="adm-inventory-heading">
          <div class="adm-section-head">
            <div>
              <h2 id="adm-inventory-heading" class="adm-section-title">CMS Modules Inventory</h2>
              <p class="adm-section-desc">
                Live publication coverage across all 15 portfolio tables. Personal CMS modules (Phase D.3) are active; Work &amp; Assets open in Phases D.4–D.5.
              </p>
            </div>
          </div>

          <AdmTable
            :columns="inventoryColumns"
            :loading="isLoading"
            :error="loadError"
            :empty="!isLoading && !loadError && filteredModules.length === 0"
            empty-title="No matching modules"
            empty-description="Try clearing the search query or switching the group filter."
            :skeleton-rows="6"
          >
            <template #toolbar>
              <div class="adm-toolbar-search">
                <Search :size="14" class="adm-toolbar-search__icon" aria-hidden="true" />
                <input
                  v-model="searchQuery"
                  type="search"
                  class="adm-toolbar-search__input"
                  placeholder="Filter modules..."
                  aria-label="Filter CMS modules"
                />
              </div>

              <div class="adm-toolbar-filters">
                <AdmSelect
                  v-model="groupFilter"
                  :options="groupFilterOptions"
                  aria-label="Filter by module group"
                />
              </div>
            </template>

            <template #error-action>
              <AdmButton variant="secondary" size="sm" @click="loadOverview(true)">
                Retry
              </AdmButton>
            </template>

            <template #empty-action>
              <AdmButton
                variant="secondary"
                size="sm"
                @click="() => { searchQuery = ''; groupFilter = 'all'; }"
              >
                Reset filters
              </AdmButton>
            </template>

            <tr v-for="mod in filteredModules" :key="mod.key">
              <td>
                <div class="adm-cell-main">
                  <RouterLink
                    v-if="moduleRoute(mod.key)"
                    :to="moduleRoute(mod.key)!"
                    class="adm-cell-title adm-cell-link"
                  >
                    {{ mod.label }}
                  </RouterLink>
                  <span v-else class="adm-cell-title">{{ mod.label }}</span>
                  <span class="adm-cell-sub font-mono">{{ mod.key }}</span>
                </div>
              </td>
              <td>
                <span class="adm-group-text">{{ mod.group }}</span>
              </td>
              <td class="font-mono">{{ mod.totalCount }}</td>
              <td>
                <AdmBadge tone="published" mono>{{ mod.publishedCount }}</AdmBadge>
              </td>
              <td>
                <AdmBadge
                  v-if="mod.draftCount + mod.pendingChangesCount > 0"
                  tone="draft"
                  mono
                >
                  {{ mod.draftCount + mod.pendingChangesCount }}
                </AdmBadge>
                <span v-else class="adm-muted-num font-mono">0</span>
              </td>
              <td>
                <AdmBadge :tone="mod.phase === 'Core' ? 'brand' : 'neutral'" mono>
                  {{ mod.phase }}
                </AdmBadge>
              </td>
            </tr>
          </AdmTable>
        </section>

        <!-- Right Rail: Security Status + Recent Activity -->
        <aside class="adm-dash__rail" aria-label="Security and activity overview">
          <!-- Session & MFA Posture Card -->
          <section class="adm-rail-card" aria-labelledby="adm-security-heading">
            <div class="adm-rail-card__head">
              <h2 id="adm-security-heading" class="adm-rail-card__title">Security Boundary</h2>
              <AdmBadge tone="published" dot>AAL2 Verified</AdmBadge>
            </div>

            <dl class="adm-kv-list">
              <div class="adm-kv-row">
                <dt>Administrator</dt>
                <dd>{{ adminUser?.displayName || 'Owner' }}</dd>
              </div>
              <div class="adm-kv-row">
                <dt>Account</dt>
                <dd class="font-mono">{{ adminUser?.email || session?.email || 'Verified' }}</dd>
              </div>
              <div class="adm-kv-row">
                <dt>MFA Factor</dt>
                <dd class="font-mono">{{ verifiedTotpFactors[0]?.friendlyName || 'TOTP Active' }}</dd>
              </div>
              <div class="adm-kv-row">
                <dt>Core Guard</dt>
                <dd>
                  <AdmBadge tone="published" mono>D.0 Active (007)</AdmBadge>
                </dd>
              </div>
              <div class="adm-kv-row">
                <dt>Write Gate</dt>
                <dd>
                  <AdmBadge :tone="mutationGate.enabled ? 'published' : 'warning'" mono>
                    {{ mutationGate.enabled ? '008 Unlocked' : '008 Gated (Read-Only)' }}
                  </AdmBadge>
                </dd>
              </div>
            </dl>

            <p class="adm-rail-note">
              <template v-if="mutationGate.enabled">
                Phase D.3 CMS write gate is open cleanly alongside PostgreSQL <code>007</code> &amp; <code>008</code> publishing safeguards.
              </template>
              <template v-else>
                Hosted mutations remain locked (read-only safe mode) until Stage 5 Migration <code>008</code> is verified in SQL Editor and <code>VITE_ENABLE_ADMIN_MUTATIONS=true</code> is enabled.
              </template>
            </p>

            <div class="adm-rail-actions">
              <AdmButton variant="secondary" size="sm" @click="confirmSignOut">
                <LogOut :size="14" aria-hidden="true" />
                <span>Sign out session</span>
              </AdmButton>
            </div>
          </section>

          <!-- Recent Audit Logs -->
          <section class="adm-rail-card" aria-labelledby="adm-audit-heading">
            <div class="adm-rail-card__head">
              <h2 id="adm-audit-heading" class="adm-rail-card__title">Recent Audit Events</h2>
              <span class="adm-rail-count font-mono">{{ overview?.recentAuditLogs.length ?? 0 }}</span>
            </div>

            <div v-if="isLoading" class="adm-activity-skeleton">
              <div v-for="n in 4" :key="n" class="adm-skeleton-line" />
            </div>

            <p v-else-if="loadError" class="adm-rail-empty">Unavailable while overview failed.</p>

            <p v-else-if="!overview?.recentAuditLogs.length" class="adm-rail-empty">
              No recent audit events recorded yet.
            </p>

            <ul v-else class="adm-activity-list">
              <li v-for="ev in overview.recentAuditLogs" :key="ev.id" class="adm-activity-item">
                <div class="adm-activity-item__top">
                  <AdmBadge :tone="auditTone(ev.action)" mono>{{ ev.action }}</AdmBadge>
                  <time
                    class="adm-activity-time font-mono"
                    :datetime="ev.createdAt"
                    :title="formatExactTimestamp(ev.createdAt)"
                  >
                    {{ formatRelativeTime(ev.createdAt) }}
                  </time>
                </div>
                <p v-if="ev.recordName" class="adm-activity-record">{{ ev.recordName }}</p>
                <p class="adm-activity-entity font-mono" :title="ev.entityId || ev.entityType">
                  <span>{{ ev.entityType }}</span>
                  <span v-if="ev.shortEntityId"> · {{ ev.shortEntityId }}</span>
                </p>
              </li>
            </ul>
          </section>

          <!-- Recent Revisions -->
          <section class="adm-rail-card" aria-labelledby="adm-revisions-heading">
            <div class="adm-rail-card__head">
              <h2 id="adm-revisions-heading" class="adm-rail-card__title">Recent Snapshots</h2>
              <span class="adm-rail-count font-mono">{{ overview?.recentRevisions.length ?? 0 }}</span>
            </div>

            <div v-if="isLoading" class="adm-activity-skeleton">
              <div v-for="n in 3" :key="n" class="adm-skeleton-line" />
            </div>

            <p v-else-if="!overview?.recentRevisions.length" class="adm-rail-empty">
              No snapshots available.
            </p>

            <ul v-else class="adm-activity-list">
              <li v-for="rev in overview.recentRevisions" :key="rev.id" class="adm-activity-item">
                <div class="adm-activity-item__top">
                  <span class="adm-activity-record">
                    {{ rev.recordName || rev.snapshotName || rev.entityType }}
                  </span>
                  <AdmBadge tone="neutral" mono>v{{ rev.versionNumber }}</AdmBadge>
                </div>
                <div class="adm-activity-item__sub">
                  <span class="adm-activity-entity font-mono" :title="rev.entityId">
                    {{ rev.entityType }} · {{ rev.shortEntityId }}
                  </span>
                  <time
                    class="adm-activity-time font-mono"
                    :datetime="rev.createdAt"
                    :title="formatExactTimestamp(rev.createdAt)"
                  >
                    {{ formatRelativeTime(rev.createdAt) }}
                  </time>
                </div>
                <p
                  v-if="rev.snapshotName && (!rev.recordName || rev.snapshotName !== rev.recordName)"
                  class="adm-activity-note"
                >
                  Snapshot label: {{ rev.snapshotName }}{{ !rev.recordName ? ' (unresolved record)' : '' }}
                </p>
                <p v-if="rev.changeNote" class="adm-activity-note">{{ rev.changeNote }}</p>
              </li>
            </ul>
          </section>
        </aside>
      </div>
    </div>
  </AdminLayout>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import {
  Database,
  FileEdit,
  Globe,
  LogOut,
  RefreshCw,
  Search,
  ShieldCheck,
} from 'lucide-vue-next';
import AdminLayout from '@/admin/layouts/AdminLayout.vue';
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmSelect from '@/admin/components/ui/AdmSelect.vue';
import AdmTable, { type AdmTableColumn } from '@/admin/components/ui/AdmTable.vue';
import { useAdminAuth } from '@/admin/composables/useAdminAuth';
import { useAdminToast } from '@/admin/composables/useAdminToast';
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
import { getAdminMutationGateState } from '@/admin/config/releaseGate';
import {
  fetchAdminDashboardOverview,
  type AdminDashboardOverview,
} from '@/admin/services/adminDashboardService';

const router = useRouter();
const {
  status,
  session,
  adminUser,
  verifiedTotpFactors,
  signOut,
} = useAdminAuth();
const { pushToast } = useAdminToast();
const { confirm } = useConfirmDialog();
const mutationGate = computed(() => getAdminMutationGateState());

function moduleRoute(key: string): string | null {
  switch (key) {
    case 'site_settings':
    case 'social_links':
      return '/admin/settings';
    case 'personal_sections':
      return '/admin/personal';
    case 'experience_items':
      return '/admin/experience';
    case 'credential_items':
      return '/admin/credentials';
    case 'capability_groups':
    case 'tool_categories':
    case 'impact_metrics':
      return '/admin/skills';
    case 'seo_metadata':
      return '/admin/seo';
    default:
      return null;
  }
}

const isLoading = ref(true);
const loadError = ref<string | null>(null);
const overview = ref<AdminDashboardOverview | null>(null);
const searchQuery = ref('');
const groupFilter = ref('all');

const inventoryColumns: AdmTableColumn[] = [
  { key: 'label', label: 'Module' },
  { key: 'group', label: 'Section' },
  { key: 'total', label: 'Records' },
  { key: 'published', label: 'Live' },
  { key: 'drafts', label: 'Pending' },
  { key: 'phase', label: 'Target' },
];

const groupFilterOptions = [
  { value: 'all', label: 'All groups' },
  { value: 'Content', label: 'Content' },
  { value: 'Work', label: 'Work' },
  { value: 'Assets & System', label: 'Assets & System' },
];

const filteredModules = computed(() => {
  const list = overview.value?.modules ?? [];
  const q = searchQuery.value.trim().toLowerCase();

  return list.filter((mod) => {
    if (groupFilter.value !== 'all' && mod.group !== groupFilter.value) {
      return false;
    }
    if (!q) return true;
    return mod.label.toLowerCase().includes(q) || mod.key.toLowerCase().includes(q);
  });
});

// Fail closed immediately if session drops, expires, or signs out in another tab
watch(status, (nextStatus) => {
  if (nextStatus !== 'authenticated_aal2') {
    void router.replace('/admin/login');
  }
});

const loadOverview = async (notifyOnSuccess = false) => {
  isLoading.value = true;
  loadError.value = null;

  try {
    overview.value = await fetchAdminDashboardOverview();
    if (notifyOnSuccess) {
      pushToast({
        title: 'Overview refreshed',
        description: `Synced ${overview.value.totals.entities} CMS records.`,
        tone: 'success',
      });
    }
  } catch (err) {
    loadError.value =
      err instanceof Error ? err.message : 'Unable to load dashboard overview.';
    if (notifyOnSuccess) {
      pushToast({
        title: 'Refresh failed',
        description: loadError.value,
        tone: 'danger',
      });
    }
  } finally {
    isLoading.value = false;
  }
};

const confirmSignOut = async () => {
  const confirmed = await confirm({
    title: 'Sign out of Portfolio Studio?',
    description: 'Your authenticated AAL2 admin session will be cleared on this browser.',
    confirmLabel: 'Sign out',
    cancelLabel: 'Stay signed in',
    tone: 'danger',
  });
  if (!confirmed) return;

  await signOut();
  await router.replace('/admin/login');
};

const auditTone = (action: string): 'published' | 'draft' | 'danger' | 'brand' | 'neutral' => {
  if (action === 'publish' || action === 'login' || action === 'resume_activate') return 'published';
  if (action === 'delete' || action === 'unpublish') return 'danger';
  if (action === 'restore_revision' || action === 'update_draft') return 'draft';
  if (action === 'media_upload' || action === 'media_promote') return 'brand';
  return 'neutral';
};

const formatRelativeTime = (iso: string): string => {
  const ms = Date.parse(iso);
  if (Number.isNaN(ms)) return '—';
  const diffSec = Math.max(0, Math.floor((Date.now() - ms) / 1000));
  if (diffSec < 60) return 'Just now';
  if (diffSec < 3600) return `${Math.floor(diffSec / 60)}m ago`;
  if (diffSec < 86400) return `${Math.floor(diffSec / 3600)}h ago`;
  return new Date(ms).toLocaleDateString('en-US', { month: 'short', day: 'numeric' });
};

const formatExactTimestamp = (iso: string): string => {
  const ms = Date.parse(iso);
  if (Number.isNaN(ms)) return iso;
  return `${new Date(ms).toLocaleString()} (${iso})`;
};

onMounted(() => {
  void loadOverview(false);
});
</script>

<style scoped lang="scss">
.adm-dash {
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-6);
}

.adm-dash__head {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
  justify-content: space-between;
  gap: var(--adm-space-4);
}

.adm-dash__eyebrow {
  margin: 0 0 4px 0;
  font-size: 0.6875rem;
  font-weight: 600;
  letter-spacing: 0.08em;
  color: var(--adm-brand-text);
}

.adm-dash__title {
  margin: 0 0 4px 0;
  font-size: 1.375rem;
  font-weight: 600;
  letter-spacing: -0.02em;
  color: var(--adm-text);
}

.adm-dash__subtitle {
  margin: 0;
  font-size: 0.875rem;
  color: var(--adm-text-muted);
}

.adm-dash__head-actions {
  display: inline-flex;
  align-items: center;
  gap: var(--adm-space-2);
}

.adm-kpi-grid {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: var(--adm-space-4);
}

.adm-kpi-card {
  background-color: var(--adm-surface);
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-lg);
  padding: var(--adm-space-4) var(--adm-space-5);
}

.adm-kpi-card__top {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-bottom: var(--adm-space-2);
}

.adm-kpi-card__label {
  font-size: 0.75rem;
  font-weight: 500;
  color: var(--adm-text-muted);
}

.adm-kpi-card__icon {
  color: var(--adm-text-subtle);
}

.adm-kpi-card__icon--brand {
  color: var(--adm-brand-text);
}

.adm-kpi-card__value {
  margin: 0 0 4px 0;
  font-size: 1.625rem;
  font-weight: 600;
  line-height: 1.15;
  color: var(--adm-text);
}

.adm-kpi-card__meta {
  margin: 0;
  font-size: 0.75rem;
  color: var(--adm-text-subtle);
}

.adm-dash__grid {
  display: grid;
  grid-template-columns: minmax(0, 1fr) 320px;
  gap: var(--adm-space-6);
  align-items: start;
}

.adm-dash__primary {
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-3);
  min-width: 0;
}

.adm-section-head {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: var(--adm-space-3);
}

.adm-section-title {
  margin: 0;
  font-size: 0.9375rem;
  font-weight: 600;
  color: var(--adm-text);
}

.adm-section-desc {
  margin: 2px 0 0 0;
  font-size: 0.8125rem;
  color: var(--adm-text-muted);
}

.adm-toolbar-search {
  position: relative;
  display: flex;
  align-items: center;
  flex: 1;
  min-width: 180px;
}

.adm-toolbar-search__icon {
  position: absolute;
  left: 10px;
  color: var(--adm-text-subtle);
  pointer-events: none;
}

.adm-toolbar-search__input {
  width: 100%;
  height: 34px;
  padding: 0 10px 0 30px;
  border-radius: var(--adm-radius-md);
  border: 1px solid var(--adm-border-strong);
  background-color: var(--adm-surface);
  color: var(--adm-text);
  font-size: 0.8125rem;

  &::placeholder {
    color: var(--adm-text-subtle);
  }
}

.adm-toolbar-filters {
  display: inline-flex;
  align-items: center;
  gap: var(--adm-space-2);
}

.adm-cell-main {
  display: flex;
  flex-direction: column;
  gap: 2px;
}

.adm-cell-title {
  font-weight: 500;
  color: var(--adm-text);
}

.adm-cell-link {
  text-decoration: none;
  color: var(--adm-accent);

  &:hover {
    text-decoration: underline;
  }
}

.adm-cell-sub {
  font-size: 0.6875rem;
  color: var(--adm-text-subtle);
}

.adm-group-text {
  font-size: 0.75rem;
  color: var(--adm-text-muted);
}

.adm-muted-num {
  font-size: 0.75rem;
  color: var(--adm-text-subtle);
}

.adm-dash__rail {
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-4);
}

.adm-rail-card {
  background-color: var(--adm-surface);
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-lg);
  padding: var(--adm-space-4);
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-3);
}

.adm-rail-card__head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-2);
}

.adm-rail-card__title {
  margin: 0;
  font-size: 0.875rem;
  font-weight: 600;
  color: var(--adm-text);
}

.adm-rail-count {
  font-size: 0.75rem;
  color: var(--adm-text-subtle);
}

.adm-kv-list {
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-2);
}

.adm-kv-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-2);
  font-size: 0.8125rem;

  dt {
    color: var(--adm-text-muted);
  }

  dd {
    margin: 0;
    color: var(--adm-text);
    font-weight: 500;
    text-align: right;
    overflow: hidden;
    text-overflow: ellipsis;
  }
}

.adm-rail-note {
  margin: 0;
  padding-top: var(--adm-space-2);
  border-top: 1px solid var(--adm-border);
  font-size: 0.75rem;
  line-height: 1.45;
  color: var(--adm-text-subtle);
}

.adm-rail-actions {
  display: flex;
  justify-content: flex-end;
}

.adm-rail-empty {
  margin: 0;
  font-size: 0.8125rem;
  color: var(--adm-text-subtle);
}

.adm-activity-skeleton {
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-2);
}

.adm-skeleton-line {
  height: 28px;
  border-radius: var(--adm-radius-sm);
  background-color: var(--adm-surface-subtle);
}

.adm-activity-list {
  list-style: none;
  margin: 0;
  padding: 0;
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-2);
}

.adm-activity-item {
  padding-bottom: var(--adm-space-2);
  border-bottom: 1px solid var(--adm-border);

  &:last-child {
    padding-bottom: 0;
    border-bottom: none;
  }
}

.adm-activity-item__top {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-2);
  margin-bottom: 3px;
}

.adm-activity-item__sub {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-2);
}

.adm-activity-record {
  margin: 0 0 2px;
  font-size: 0.78rem;
  font-weight: 600;
  color: var(--adm-text);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.adm-activity-time {
  font-size: 0.6875rem;
  color: var(--adm-text-subtle);
  flex-shrink: 0;
}

.adm-activity-entity {
  margin: 0;
  font-size: 0.7rem;
  color: var(--adm-text-muted);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.adm-activity-note {
  margin: 2px 0 0 0;
  font-size: 0.75rem;
  color: var(--adm-text-muted);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

@media (max-width: 1080px) {
  .adm-kpi-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }

  .adm-dash__grid {
    grid-template-columns: 1fr;
  }
}

@media (max-width: 560px) {
  .adm-kpi-grid {
    grid-template-columns: 1fr;
  }
}
</style>
