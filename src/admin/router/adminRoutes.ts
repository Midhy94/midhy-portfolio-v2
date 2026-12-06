import type { NavigationGuardReturn, RouteLocationNormalized } from 'vue-router';
import { useAdminAuth, type AdminAuthStatus } from '@/admin/composables/useAdminAuth';

export const ADMIN_DEFAULT_DESTINATION = '/admin/dashboard';

/**
 * Prevents open redirects: permits ONLY validated internal `/admin/...` paths,
 * blocking external URLs, protocol-relative `//`, backslash tricks, and auth loops.
 */
export function sanitizeAdminRedirect(rawTarget: unknown): string | null {
  if (typeof rawTarget !== 'string') return null;
  const trimmed = rawTarget.trim();
  if (!trimmed.startsWith('/admin')) return null;
  if (trimmed.startsWith('//') || /^\/admin[\\]/i.test(trimmed)) return null;
  if (/[\r\n]/.test(trimmed)) return null;
  if (trimmed === '/admin' || trimmed === '/admin/login' || trimmed === '/admin/mfa') {
    return ADMIN_DEFAULT_DESTINATION;
  }
  return trimmed;
}

export interface AdminGuardController {
  ensureInitialized: () => Promise<AdminAuthStatus>;
}

/**
 * Route guard factory for protected & auth admin routes.
 * Fail-closed: protected routes NEVER render before allowlist + AAL2 verification passes.
 */
export function createAdminRouteGuard(
  controller: AdminGuardController = { ensureInitialized: () => useAdminAuth().ensureInitialized() }
) {
  return async (
    to: Pick<RouteLocationNormalized, 'path' | 'fullPath' | 'meta' | 'query'>
  ): Promise<NavigationGuardReturn> => {
    if (to.meta?.layout !== 'admin') {
      return true;
    }

    const authStatus = await controller.ensureInitialized();
    const rawQueryRedirect = Array.isArray(to.query?.redirect) ? to.query.redirect[0] : to.query?.redirect;
    const validatedQueryRedirect = sanitizeAdminRedirect(rawQueryRedirect);
    const requestedProtectedPath = sanitizeAdminRedirect(to.fullPath);

    // 1. `/admin/login`
    if (to.meta?.adminAuthRoute === 'login') {
      if (authStatus === 'authenticated_aal2') {
        return validatedQueryRedirect || ADMIN_DEFAULT_DESTINATION;
      }
      if (authStatus === 'mfa_required' || authStatus === 'mfa_missing_factor') {
        return {
          path: '/admin/mfa',
          ...(validatedQueryRedirect && validatedQueryRedirect !== ADMIN_DEFAULT_DESTINATION
            ? { query: { redirect: validatedQueryRedirect } }
            : {}),
        };
      }
      return true;
    }

    // 2. `/admin/mfa`
    if (to.meta?.adminAuthRoute === 'mfa') {
      if (authStatus === 'authenticated_aal2') {
        return validatedQueryRedirect || ADMIN_DEFAULT_DESTINATION;
      }
      if (authStatus === 'mfa_required' || authStatus === 'mfa_missing_factor') {
        return true;
      }
      return {
        path: '/admin/login',
        ...(validatedQueryRedirect && validatedQueryRedirect !== ADMIN_DEFAULT_DESTINATION
          ? { query: { redirect: validatedQueryRedirect } }
          : {}),
      };
    }

    // 3. `/admin` or any protected `/admin/*` route requiring active allowlist + AAL2 MFA
    if (authStatus === 'authenticated_aal2') {
      if (to.path === '/admin') {
        return ADMIN_DEFAULT_DESTINATION;
      }
      return true;
    }

    if (authStatus === 'mfa_required' || authStatus === 'mfa_missing_factor') {
      return {
        path: '/admin/mfa',
        ...(requestedProtectedPath && requestedProtectedPath !== ADMIN_DEFAULT_DESTINATION
          ? { query: { redirect: requestedProtectedPath } }
          : {}),
      };
    }

    return {
      path: '/admin/login',
      ...(requestedProtectedPath && requestedProtectedPath !== ADMIN_DEFAULT_DESTINATION
        ? { query: { redirect: requestedProtectedPath } }
        : {}),
    };
  };
}
