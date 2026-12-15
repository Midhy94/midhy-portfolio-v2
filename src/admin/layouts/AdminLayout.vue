<template>
  <div class="admin-shell adm-app" :data-admin-theme="adminTheme">
    <!-- Desktop Collapsible Navigation Sidebar -->
    <aside
      class="adm-sidebar"
      :class="{ 'is-collapsed': isCollapsed }"
      aria-label="Admin workspace navigation"
    >
      <div class="adm-sidebar__head">
        <RouterLink to="/admin/dashboard" class="adm-sidebar__brand" aria-label="Midhun. Admin Dashboard">
          <AdminBrandLogo :variant="isCollapsed ? 'icon' : 'wordmark'" />
        </RouterLink>

        <button
          type="button"
          class="adm-collapse-btn"
          :aria-label="isCollapsed ? 'Expand navigation sidebar' : 'Collapse navigation sidebar'"
          :aria-expanded="!isCollapsed"
          @click="toggleSidebar"
        >
          <PanelLeftOpen v-if="isCollapsed" :size="15" aria-hidden="true" />
          <PanelLeftClose v-else :size="15" aria-hidden="true" />
        </button>
      </div>

      <nav class="adm-nav" aria-label="CMS modules">
        <div v-for="group in navGroups" :key="group.label" class="adm-nav-group">
          <p v-if="!isCollapsed" class="adm-nav-group__label">{{ group.label }}</p>

          <ul class="adm-nav-list">
            <li v-for="item in group.items" :key="item.id">
              <RouterLink
                v-if="item.activeRoute"
                :to="item.activeRoute"
                class="adm-nav-item"
                :class="{ 'is-active': route.path === item.activeRoute }"
                :title="isCollapsed ? item.label : undefined"
              >
                <component :is="item.icon" :size="16" class="adm-nav-item__icon" aria-hidden="true" />
                <span v-if="!isCollapsed" class="adm-nav-item__text">{{ item.label }}</span>
              </RouterLink>

              <span
                v-else
                class="adm-nav-item adm-nav-item--planned"
                aria-disabled="true"
                :title="`${item.label} (${item.phase} scheduled)`"
              >
                <component :is="item.icon" :size="16" class="adm-nav-item__icon" aria-hidden="true" />
                <span v-if="!isCollapsed" class="adm-nav-item__text">{{ item.label }}</span>
                <span v-if="!isCollapsed" class="adm-nav-item__phase font-mono">{{ item.phase }}</span>
              </span>
            </li>
          </ul>
        </div>
      </nav>

      <div class="adm-sidebar__foot">
        <div v-if="!isCollapsed" class="adm-session-foot">
          <span class="adm-session-foot__dot" aria-hidden="true" />
          <div class="adm-session-foot__meta">
            <p class="adm-session-foot__name">{{ adminUser?.displayName || 'Authorized Owner' }}</p>
            <p class="adm-session-foot__role font-mono">AAL2 · Verified</p>
          </div>
        </div>
        <span v-else class="adm-session-foot__dot" title="AAL2 Verified" aria-label="AAL2 Verified" />
      </div>
    </aside>

    <!-- Mobile Navigation Drawer -->
    <AdmSheet
      :open="mobileNavOpen"
      title="Navigation"
      description="Portfolio Studio Modules"
      side="left"
      @update:open="mobileNavOpen = $event"
    >
      <div class="adm-mobile-drawer-brand">
        <AdminBrandLogo variant="wordmark" />
        <AdmBadge tone="brand" mono>Studio</AdmBadge>
      </div>

      <div v-for="group in navGroups" :key="group.label" class="adm-nav-group">
        <p class="adm-nav-group__label">{{ group.label }}</p>
        <ul class="adm-nav-list">
          <li v-for="item in group.items" :key="item.id">
            <RouterLink
              v-if="item.activeRoute"
              :to="item.activeRoute"
              class="adm-nav-item"
              :class="{ 'is-active': route.path === item.activeRoute }"
              @click="mobileNavOpen = false"
            >
              <component :is="item.icon" :size="16" class="adm-nav-item__icon" aria-hidden="true" />
              <span class="adm-nav-item__text">{{ item.label }}</span>
            </RouterLink>

            <span v-else class="adm-nav-item adm-nav-item--planned" aria-disabled="true">
              <component :is="item.icon" :size="16" class="adm-nav-item__icon" aria-hidden="true" />
              <span class="adm-nav-item__text">{{ item.label }}</span>
              <span class="adm-nav-item__phase font-mono">{{ item.phase }}</span>
            </span>
          </li>
        </ul>
      </div>
    </AdmSheet>

    <!-- Main Workspace Column -->
    <div class="adm-workspace-col">
      <header class="adm-topbar" role="banner">
        <div class="adm-topbar__left">
          <button
            type="button"
            class="adm-mobile-menu-btn"
            aria-label="Open navigation menu"
            @click="mobileNavOpen = true"
          >
            <Menu :size="16" aria-hidden="true" />
          </button>

          <AdminBrandLogo variant="wordmark" class="adm-topbar__mobile-logo" />

          <div class="adm-breadcrumb">
            <span class="adm-breadcrumb__root">Studio</span>
            <span class="adm-breadcrumb__sep" aria-hidden="true">/</span>
            <span class="adm-breadcrumb__leaf">{{ resolvedPageTitle }}</span>
          </div>
        </div>

        <div class="adm-topbar__actions">
          <button
            type="button"
            class="adm-icon-btn"
            :aria-label="adminTheme === 'dark' ? 'Switch to light theme' : 'Switch to dark theme'"
            :aria-pressed="adminTheme === 'dark'"
            @click="toggleAdminTheme"
          >
            <Sun v-if="adminTheme === 'dark'" :size="15" aria-hidden="true" />
            <Moon v-else :size="15" aria-hidden="true" />
          </button>

          <RouterLink to="/" class="adm-outline-link">
            <ArrowUpRight :size="14" aria-hidden="true" />
            <span>View portfolio</span>
          </RouterLink>

          <AdmButton
            variant="secondary"
            size="sm"
            class="adm-signout-btn"
            :loading="isBusy"
            @click="handleSignOut"
          >
            <LogOut :size="14" aria-hidden="true" />
            <span>Sign out</span>
          </AdmButton>
        </div>
      </header>

      <main class="adm-main-canvas" role="main">
        <div class="adm-main-container">
          <slot />
        </div>
      </main>
    </div>

    <!-- Global Imperative Confirmation Dialog -->
    <AdmDialog
      :open="Boolean(pendingConfirm)"
      :title="pendingConfirm?.title || ''"
      :description="pendingConfirm?.description"
      :max-width="pendingConfirm?.diffs?.length ? '560px' : '460px'"
      @update:open="(next) => { if (!next) resolveConfirm(false); }"
      @open-auto-focus="handleConfirmAutoFocus"
    >
      <div
        v-if="pendingConfirm?.metaRows?.length || pendingConfirm?.diffs?.length || pendingConfirm?.warningNote"
        class="adm-confirm-body"
      >
        <dl v-if="pendingConfirm?.metaRows?.length" class="adm-confirm-meta">
          <div v-for="row in pendingConfirm.metaRows" :key="row.label" class="adm-confirm-meta__row">
            <dt>{{ row.label }}</dt>
            <dd :class="{ 'font-mono': row.mono }" :title="row.title || row.value">{{ row.value }}</dd>
          </div>
        </dl>

        <div v-if="pendingConfirm?.diffs?.length" class="adm-confirm-diffs" aria-label="Changes summary">
          <p class="adm-confirm-diffs__title font-mono">
            FIELD DIFFERENCES ({{ pendingConfirm.diffs.length }})
          </p>
          <ul class="adm-confirm-diffs__list">
            <li v-for="entry in pendingConfirm.diffs.slice(0, 6)" :key="entry.path" class="adm-confirm-diffs__item">
              <span class="adm-confirm-diffs__path font-mono">{{ entry.path }}</span>
              <span class="adm-confirm-diffs__vals">
                <span class="adm-confirm-diffs__before">{{ entry.before }}</span>
                <span aria-hidden="true">-></span>
                <span class="adm-confirm-diffs__after">{{ entry.after }}</span>
              </span>
            </li>
          </ul>
          <p v-if="pendingConfirm.diffs.length > 6" class="adm-confirm-diffs__more">
            +{{ pendingConfirm.diffs.length - 6 }} additional field changes (review in Diff &amp; Preview).
          </p>
        </div>

        <p v-if="pendingConfirm?.warningNote" class="adm-confirm-warning">
          {{ pendingConfirm.warningNote }}
        </p>
      </div>

      <template #footer>
        <button
          ref="confirmCancelBtnRef"
          type="button"
          class="adm-confirm-cancel-btn"
          @click="resolveConfirm(false)"
        >
          {{ pendingConfirm?.cancelLabel || 'Cancel' }}
        </button>
        <AdmButton
          :variant="pendingConfirm?.tone === 'danger' ? 'danger' : 'primary'"
          size="sm"
          @click="resolveConfirm(true)"
        >
          {{ pendingConfirm?.confirmLabel || 'Confirm action' }}
        </AdmButton>
      </template>
    </AdmDialog>

    <!-- Global Accessible Toast Notifications -->
    <AdmToastRegion />
  </div>
</template>

<script setup lang="ts">
import { computed, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import {
  Archive,
  ArrowUpRight,
  Award,
  BookOpen,
  FileText,
  FolderKanban,
  Globe,
  Image,
  LayoutDashboard,
  LogOut,
  Menu,
  Moon,
  PanelLeftClose,
  PanelLeftOpen,
  Settings,
  SlidersHorizontal,
  Star,
  Sun,
  Tags,
  UserSquare2,
} from 'lucide-vue-next';
import AdminBrandLogo from '@/admin/components/AdminBrandLogo.vue';
import AdmBadge from '@/admin/components/ui/AdmBadge.vue';
import AdmButton from '@/admin/components/ui/AdmButton.vue';
import AdmDialog from '@/admin/components/ui/AdmDialog.vue';
import AdmSheet from '@/admin/components/ui/AdmSheet.vue';
import AdmToastRegion from '@/admin/components/ui/AdmToastRegion.vue';
import { useAdminAuth } from '@/admin/composables/useAdminAuth';
import { useAdminTheme } from '@/admin/composables/useAdminTheme';
import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';

const props = defineProps<{
  pageTitle?: string;
}>();

const route = useRoute();
const router = useRouter();
const { adminTheme, toggleAdminTheme } = useAdminTheme();
const { isBusy, adminUser, signOut } = useAdminAuth();
const { pendingConfirm, resolveConfirm } = useConfirmDialog();

const SIDEBAR_STORAGE_KEY = 'midhy-admin-sidebar';
const readInitialCollapsed = () => {
  if (typeof window === 'undefined') return false;
  try {
    return window.localStorage.getItem(SIDEBAR_STORAGE_KEY) === 'collapsed';
  } catch {
    return false;
  }
};

const isCollapsed = ref(readInitialCollapsed());
const mobileNavOpen = ref(false);
const confirmCancelBtnRef = ref<HTMLButtonElement | null>(null);

const handleConfirmAutoFocus = (event: Event) => {
  if (confirmCancelBtnRef.value) {
    event.preventDefault();
    confirmCancelBtnRef.value.focus();
  }
};

const toggleSidebar = () => {
  isCollapsed.value = !isCollapsed.value;
  if (typeof window !== 'undefined') {
    try {
      window.localStorage.setItem(SIDEBAR_STORAGE_KEY, isCollapsed.value ? 'collapsed' : 'expanded');
    } catch {
      // ignore storage errors
    }
  }
};

const handleSignOut = async () => {
  await signOut();
  await router.replace('/admin/login');
};

const navGroups: Array<{
  label: string;
  items: Array<{
    id: string;
    label: string;
    icon: typeof LayoutDashboard;
    activeRoute?: string;
    phase?: string;
  }>;
}> = [
  {
    label: 'Overview',
    items: [
      { id: 'dashboard', label: 'Dashboard', activeRoute: '/admin/dashboard', icon: LayoutDashboard },
    ],
  },
  {
    label: 'Content',
    items: [
      { id: 'personal', label: 'Personal Sections', activeRoute: '/admin/personal', icon: UserSquare2 },
      { id: 'experience', label: 'Career Timeline', activeRoute: '/admin/experience', icon: Award },
      { id: 'credentials', label: 'Credentials', activeRoute: '/admin/credentials', icon: Award },
      { id: 'skills', label: 'Skills & Tools', activeRoute: '/admin/skills', icon: SlidersHorizontal },
    ],
  },
  {
    label: 'Work',
    items: [
      { id: 'categories', label: 'Categories', activeRoute: '/admin/categories', icon: Tags },
      { id: 'projects', label: 'Projects', activeRoute: '/admin/projects', icon: FolderKanban },
      { id: 'featured', label: 'Featured & Homepage', activeRoute: '/admin/featured', icon: Star },
      { id: 'archive', label: 'Archive Pins', phase: 'D.4', icon: Archive },
      { id: 'case-studies', label: 'Case Studies', phase: 'D.4', activeRoute: '/admin/case-studies', icon: BookOpen },
    ],
  },
  {
    label: 'Assets & System',
    items: [
      { id: 'media', label: 'Media Library', phase: 'D.5', icon: Image },
      { id: 'resume', label: 'Résumé PDF', phase: 'D.5', icon: FileText },
      { id: 'seo', label: 'SEO & Metadata', activeRoute: '/admin/seo', icon: Globe },
      { id: 'settings', label: 'Settings', activeRoute: '/admin/settings', icon: Settings },
    ],
  },
];

const resolvedPageTitle = computed(() => {
  if (props.pageTitle) return props.pageTitle;
  const matched = navGroups.flatMap((g) => g.items).find((i) => i.activeRoute === route.path);
  return matched?.label ?? 'Dashboard';
});
</script>

<style scoped lang="scss">
@use '@/admin/styles/admin-tokens';

.adm-app {
  display: flex;
  min-height: 100vh;
}

.adm-sidebar {
  position: sticky;
  top: 0;
  height: 100vh;
  width: 240px;
  flex-shrink: 0;
  display: flex;
  flex-direction: column;
  background-color: var(--adm-surface);
  border-right: 1px solid var(--adm-border);
  transition: width 160ms ease;

  &.is-collapsed {
    width: 64px;
  }
}

.adm-sidebar__head {
  height: 52px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-2);
  padding: 0 var(--adm-space-3) 0 var(--adm-space-4);
  border-bottom: 1px solid var(--adm-border);
}

.adm-sidebar.is-collapsed .adm-sidebar__head {
  padding: 0 var(--adm-space-2);
  justify-content: center;
}

.adm-sidebar__brand {
  display: inline-flex;
  align-items: center;
  min-width: 0;
  text-decoration: none;
}

.adm-collapse-btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 26px;
  height: 26px;
  border: 1px solid transparent;
  border-radius: var(--adm-radius-md);
  background: transparent;
  color: var(--adm-text-subtle);
  cursor: pointer;
  flex-shrink: 0;

  &:hover {
    background-color: var(--adm-surface-subtle);
    color: var(--adm-text);
  }
}

.adm-sidebar.is-collapsed .adm-collapse-btn {
  position: absolute;
  right: -13px;
  top: 13px;
  background-color: var(--adm-surface);
  border-color: var(--adm-border);
  z-index: 10;
}

.adm-nav {
  flex: 1;
  overflow-y: auto;
  padding: var(--adm-space-4) var(--adm-space-3);
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-5);
}

.adm-nav-group {
  display: flex;
  flex-direction: column;
  gap: 4px;
}

.adm-nav-group__label {
  margin: 0 0 2px var(--adm-space-2);
  font-size: 0.6875rem;
  font-weight: 600;
  letter-spacing: 0.06em;
  text-transform: uppercase;
  color: var(--adm-text-subtle);
}

.adm-nav-list {
  list-style: none;
  margin: 0;
  padding: 0;
  display: flex;
  flex-direction: column;
  gap: 2px;
}

.adm-nav-item {
  display: flex;
  align-items: center;
  gap: var(--adm-space-2);
  padding: 7px 10px;
  border-radius: var(--adm-radius-md);
  font-size: 0.8125rem;
  font-weight: 500;
  color: var(--adm-text-muted);
  text-decoration: none;
  transition: background-color 120ms ease, color 120ms ease;

  &.is-active {
    background-color: var(--adm-surface-subtle);
    color: var(--adm-text);
    font-weight: 600;
    box-shadow: inset 2px 0 0 var(--adm-brand);
  }

  &:not(.adm-nav-item--planned):hover {
    background-color: var(--adm-surface-subtle);
    color: var(--adm-text);
  }
}

.adm-nav-item--planned {
  opacity: 0.56;
  cursor: default;
}

.adm-nav-item__icon {
  flex-shrink: 0;
}

.adm-nav-item__text {
  flex: 1;
  min-width: 0;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.adm-nav-item__phase {
  font-size: 0.625rem;
  padding: 1px 5px;
  border-radius: var(--adm-radius-sm);
  border: 1px solid var(--adm-border);
  color: var(--adm-text-subtle);
}

.adm-sidebar.is-collapsed .adm-nav-item {
  justify-content: center;
  padding: 8px;
}

.adm-sidebar__foot {
  padding: var(--adm-space-3) var(--adm-space-4);
  border-top: 1px solid var(--adm-border);
  display: flex;
  align-items: center;
  justify-content: center;
}

.adm-session-foot {
  width: 100%;
  display: flex;
  align-items: center;
  gap: var(--adm-space-2);
}

.adm-session-foot__dot {
  width: 8px;
  height: 8px;
  border-radius: 9999px;
  background-color: var(--adm-success-text);
  flex-shrink: 0;
}

.adm-session-foot__meta {
  min-width: 0;
}

.adm-session-foot__name {
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--adm-text);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.adm-session-foot__role {
  margin: 0;
  font-size: 0.6875rem;
  color: var(--adm-text-subtle);
}

.adm-workspace-col {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
}

.adm-topbar {
  position: sticky;
  top: 0;
  z-index: 30;
  height: 52px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-3);
  padding: 0 var(--adm-space-6);
  background-color: var(--adm-surface);
  border-bottom: 1px solid var(--adm-border);
}

.adm-topbar__left {
  display: inline-flex;
  align-items: center;
  gap: var(--adm-space-3);
  min-width: 0;
}

.adm-mobile-menu-btn,
.adm-topbar__mobile-logo {
  display: none;
}

.adm-mobile-menu-btn {
  align-items: center;
  justify-content: center;
  width: 32px;
  height: 32px;
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-md);
  background-color: var(--adm-surface);
  color: var(--adm-text);
  cursor: pointer;
}

.adm-breadcrumb {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.8125rem;
}

.adm-breadcrumb__root {
  color: var(--adm-text-subtle);
}

.adm-breadcrumb__sep {
  color: var(--adm-border-strong);
}

.adm-breadcrumb__leaf {
  font-weight: 600;
  color: var(--adm-text);
}

.adm-topbar__actions {
  display: inline-flex;
  align-items: center;
  gap: var(--adm-space-2);
  flex-shrink: 0;
}

.adm-icon-btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 32px;
  height: 32px;
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-md);
  background-color: var(--adm-surface);
  color: var(--adm-text-muted);
  cursor: pointer;

  &:hover {
    background-color: var(--adm-surface-subtle);
    color: var(--adm-text);
  }
}

.adm-outline-link {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  height: 32px;
  padding: 0 var(--adm-space-3);
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-md);
  background-color: var(--adm-surface);
  color: var(--adm-text);
  font-size: 0.8125rem;
  font-weight: 500;
  text-decoration: none;

  &:hover {
    background-color: var(--adm-surface-subtle);
  }
}

.adm-main-canvas {
  flex: 1;
  padding: var(--adm-space-6);
}

.adm-main-container {
  width: 100%;
  max-width: 1120px;
  margin: 0 auto;
}

.adm-mobile-drawer-brand {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding-bottom: var(--adm-space-4);
  margin-bottom: var(--adm-space-4);
  border-bottom: 1px solid var(--adm-border);
}

@media (max-width: 960px) {
  .adm-sidebar {
    display: none;
  }

  .adm-mobile-menu-btn,
  .adm-topbar__mobile-logo {
    display: inline-flex;
  }

  .adm-breadcrumb {
    display: none;
  }

  .adm-topbar {
    padding: 0 var(--adm-space-4);
  }

  .adm-main-canvas {
    padding: var(--adm-space-4);
  }
}

@media (max-width: 480px) {
  .adm-outline-link span {
    display: none;
  }

  .adm-signout-btn span {
    display: none;
  }
}
</style>
