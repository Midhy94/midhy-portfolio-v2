import { nextTick } from 'vue';
import { createRouter, createWebHistory, type RouteLocationNormalized } from 'vue-router';
import { useCurtainsWipe } from '@/composables/useCurtainsWipe';
import { usePortfolioData } from '@/composables/usePortfolioData';
import { attachRouteSeoSync } from '@/utils/seoManager';

function isAdminLocation(route: Pick<RouteLocationNormalized, 'path' | 'meta'>): boolean {
  return route.meta?.layout === 'admin' || route.path === '/admin' || route.path.startsWith('/admin/');
}

const router = createRouter({
  history: createWebHistory(import.meta.env.BASE_URL),
  routes: [
    // Personal Portal Pages
    {
      path: '/',
      name: 'personal-home',
      component: () => import('@/pages/PersonalPage.vue'),
      meta: { title: 'Midhun M. — Senior UI/UX & Product Designer' }
    },
    {
      path: '/about',
      name: 'personal-about',
      component: () => import('@/pages/AboutCareerPage.vue'),
      meta: { title: 'About & Career — Midhun M.' }
    },

    // Works Portal Pages
    {
      path: '/work',
      name: 'works-selected',
      component: () => import('@/pages/WorksPage.vue'),
      meta: { title: 'Selected Works — Midhun M.' }
    },
    {
      path: '/work/archive',
      name: 'works-archive',
      component: () => import('@/pages/WorkArchivePage.vue'),
      meta: { title: 'All Projects Archive — Midhun M.' }
    },
    {
      path: '/work/:slug',
      name: 'works-case-study',
      component: () => import('@/pages/CaseStudyPage.vue'),
      meta: { title: 'Case Study — Midhun M.' }
    },

    // Isolated Admin Studio Routes (strictly lazy-loaded; zero public bundle impact)
    {
      path: '/admin',
      name: 'admin-root',
      redirect: '/admin/dashboard',
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Admin — Midhun M.'
      }
    },
    {
      path: '/admin/login',
      name: 'admin-login',
      component: () => import('@/admin/pages/AdminLoginPage.vue'),
      meta: {
        layout: 'admin',
        adminAuthRoute: 'login',
        title: 'Admin Sign In — Midhun M.'
      }
    },
    {
      path: '/admin/mfa',
      name: 'admin-mfa',
      component: () => import('@/admin/pages/AdminMfaPage.vue'),
      meta: {
        layout: 'admin',
        adminAuthRoute: 'mfa',
        title: 'Two-Factor Verification — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/dashboard',
      name: 'admin-dashboard',
      component: () => import('@/admin/pages/AdminDashboardPage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Dashboard — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/personal',
      name: 'admin-personal',
      component: () => import('@/admin/pages/AdminPersonalPage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Personal Sections — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/experience',
      name: 'admin-experience',
      component: () => import('@/admin/pages/AdminExperiencePage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Career & Experience — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/credentials',
      name: 'admin-credentials',
      component: () => import('@/admin/pages/AdminCredentialsPage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Credentials — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/categories',
      name: 'admin-categories',
      component: () => import('@/admin/pages/AdminCategoriesPage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Project Categories — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/projects',
      name: 'admin-projects',
      component: () => import('@/admin/pages/AdminProjectsPage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Projects — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/case-studies',
      name: 'admin-case-studies',
      component: () => import('@/admin/pages/AdminCaseStudiesPage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Case Studies — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/featured',
      name: 'admin-featured',
      component: () => import('@/admin/pages/AdminFeaturedPage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Featured & Homepage — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/skills',
      name: 'admin-skills',
      component: () => import('@/admin/pages/AdminSkillsPage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Skills & Tools — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/seo',
      name: 'admin-seo',
      component: () => import('@/admin/pages/AdminSeoPage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'SEO & Metadata — Admin — Midhun M.'
      }
    },
    {
      path: '/admin/settings',
      name: 'admin-settings',
      component: () => import('@/admin/pages/AdminSettingsPage.vue'),
      meta: {
        layout: 'admin',
        requiresAdminAuth: true,
        title: 'Site Settings — Admin — Midhun M.'
      }
    },

    // 404 Catch-all
    {
      path: '/:pathMatch(.*)*',
      name: 'not-found',
      component: () => import('@/pages/NotFoundPage.vue'),
      meta: { title: 'Page Not Found — Midhun M.' }
    }
  ],
  scrollBehavior(to, from, savedPosition) {
    if (savedPosition) {
      return savedPosition;
    }
    if (isAdminLocation(to)) {
      return { top: 0, behavior: 'auto' };
    }
    if (to.hash) {
      return { el: to.hash, behavior: 'smooth' };
    }
    return { top: 0, behavior: 'smooth' };
  }
});

const { snapshot } = usePortfolioData();
const configuredSiteOrigin =
  (import.meta.env as Record<string, string | undefined> | undefined)?.VITE_PUBLIC_SITE_URL ?? null;

attachRouteSeoSync(router, snapshot, { publicSiteOrigin: configuredSiteOrigin });

router.beforeEach(async (to, from) => {
  // Enforce fail-closed Admin Studio authentication + AAL2 MFA only when targeting `/admin*`
  if (isAdminLocation(to)) {
    const { createAdminRouteGuard } = await import('@/admin/router/adminRoutes');
    const guardResult = await createAdminRouteGuard()(to);
    return guardResult;
  }

  // If first load (no from.name), initial PageLoader handles introduction
  if (!from.name) return true;

  // Never trigger public Profile <-> Work curtains when leaving admin routes
  if (isAdminLocation(from)) return true;

  const fromIsWork = from.path.startsWith('/work');
  const toIsWork = to.path.startsWith('/work');

  // Trigger full-screen curtains wipe ONLY when switching between Profile and Projects
  if (fromIsWork !== toIsWork) {
    const { cover } = useCurtainsWipe();
    // Navigating to Projects: wipe right. Navigating to Profile: wipe left.
    const dir = toIsWork ? 'right' : 'left';
    await cover(dir);
  }

  return true;
});

router.afterEach(async (to, from) => {
  if (!from.name) return;
  if (isAdminLocation(to) || isAdminLocation(from)) return;

  const fromIsWork = from.path.startsWith('/work');
  const toIsWork = to.path.startsWith('/work');

  if (fromIsWork !== toIsWork) {
    const { reveal } = useCurtainsWipe();
    window.scrollTo({ top: 0, behavior: 'instant' });
    await nextTick();
    await reveal();
  }
});

export default router;
