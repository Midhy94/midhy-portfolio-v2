<template>
  <div class="admin-shell adm-auth-layout" :data-admin-theme="adminTheme">
    <header class="adm-auth-topbar">
      <RouterLink to="/admin/login" class="adm-brand" aria-label="Midhun. Studio">
        <AdminBrandLogo variant="responsive" />
        <span class="adm-brand-badge">Studio</span>
      </RouterLink>

      <div class="adm-topbar-actions">
        <button
          type="button"
          class="adm-icon-btn"
          :aria-label="adminTheme === 'dark' ? 'Switch to light theme' : 'Switch to dark theme'"
          :aria-pressed="adminTheme === 'dark'"
          @click="toggleAdminTheme"
        >
          <Sun v-if="adminTheme === 'dark'" :size="16" aria-hidden="true" />
          <Moon v-else :size="16" aria-hidden="true" />
        </button>

        <RouterLink to="/" class="adm-ghost-link">
          <ArrowLeft :size="14" aria-hidden="true" />
          <span class="adm-back-label--long">Return to portfolio</span>
          <span class="adm-back-label--short">Portfolio</span>
        </RouterLink>
      </div>
    </header>

    <main class="adm-auth-main" role="main">
      <div class="adm-auth-card">
        <slot />
      </div>
    </main>
  </div>
</template>

<script setup lang="ts">
import { ArrowLeft, Moon, Sun } from 'lucide-vue-next';
import AdminBrandLogo from '@/admin/components/AdminBrandLogo.vue';
import { useAdminTheme } from '@/admin/composables/useAdminTheme';

const { adminTheme, toggleAdminTheme } = useAdminTheme();
</script>

<style scoped lang="scss">
@use '@/admin/styles/admin-tokens';

.adm-auth-layout {
  display: flex;
  flex-direction: column;
  min-height: 100vh;
}

.adm-auth-topbar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-4);
  padding: var(--adm-space-4) var(--adm-space-6);
  border-bottom: 1px solid var(--adm-border);
  background-color: var(--adm-surface);
}

.adm-brand {
  display: inline-flex;
  align-items: center;
  gap: var(--adm-space-3);
  color: var(--adm-text);

  .adm-brand-badge {
    font-family: var(--adm-font-mono);
    font-size: 0.6875rem;
    font-weight: 500;
    padding: 2px 6px;
    border-radius: var(--adm-radius-sm);
    background-color: var(--adm-surface-subtle);
    border: 1px solid var(--adm-border);
    color: var(--adm-text-muted);
    white-space: nowrap;
  }
}

.adm-topbar-actions {
  display: inline-flex;
  align-items: center;
  gap: var(--adm-space-2);
  flex-shrink: 0;
}

.adm-icon-btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
  width: 34px;
  height: 34px;
  border: 1px solid var(--adm-border);
  background-color: var(--adm-surface);
  color: var(--adm-text-muted);
  border-radius: var(--adm-radius-md);
  transition: border-color 140ms ease, color 140ms ease, background-color 140ms ease;

  &:hover {
    color: var(--adm-text);
    background-color: var(--adm-surface-subtle);
  }

  .adm-back-label--short {
    display: none;
  }
}

.adm-ghost-link {
  display: inline-flex;
  align-items: center;
  gap: var(--adm-space-1);
  padding: 6px 10px;
  font-size: 0.8125rem;
  font-weight: 500;
  white-space: nowrap;
  color: var(--adm-text-muted);
  border-radius: var(--adm-radius-md);
  border: 1px solid transparent;
  transition: color 140ms ease, background-color 140ms ease;

  &:hover {
    color: var(--adm-text);
    background-color: var(--adm-surface-subtle);
  }

  .adm-back-label--short {
    display: none;
  }
}

.adm-auth-main {
  flex: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: var(--adm-space-8) var(--adm-space-4);
}

.adm-auth-card {
  width: 100%;
  max-width: 400px;
  background-color: var(--adm-surface);
  border: 1px solid var(--adm-border);
  border-radius: var(--adm-radius-lg);
  padding: var(--adm-space-8);
  box-shadow: var(--adm-shadow-md);
}

@media (max-width: 520px) {
  .adm-auth-topbar {
    gap: var(--adm-space-2);
    padding: var(--adm-space-3) var(--adm-space-4);
  }

  .adm-brand {
    font-size: 0.875rem;

    .adm-brand-badge {
      display: none;
    }
  }

  .adm-ghost-link {
    padding: 6px;
    font-size: 0.75rem;
  }

  .adm-auth-card {
    padding: var(--adm-space-6);
  }
}

@media (max-width: 360px) {
  .adm-ghost-link {
    .adm-back-label--long {
      display: none;
    }

    .adm-back-label--short {
      display: inline;
    }
  }
}
</style>
