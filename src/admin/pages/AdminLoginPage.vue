<template>
  <AdminAuthShell>
    <div class="adm-login-head">
      <div class="adm-lock-pill">
        <ShieldCheck :size="14" aria-hidden="true" />
        <span>Administrator Sign-In</span>
      </div>
      <h1 class="adm-heading">Sign in to Portfolio Studio</h1>
      <p class="adm-subheading">
        Authorized owner authentication with mandatory TOTP verification.
      </p>
    </div>

    <div
      v-if="displayError"
      id="admin-login-error"
      class="adm-alert-error"
      role="alert"
      aria-live="assertive"
    >
      <AlertCircle :size="16" aria-hidden="true" />
      <span>{{ displayError }}</span>
    </div>

    <form class="adm-form" novalidate @submit.prevent="handleSubmit">
      <div class="adm-field">
        <Label for="admin-email" class="adm-label">Email address</Label>
        <input
          id="admin-email"
          v-model="emailInput"
          type="email"
          name="email"
          autocomplete="username"
          autocapitalize="none"
          spellcheck="false"
          required
          class="adm-input"
          :disabled="isBusy"
          :aria-invalid="Boolean(fieldErrors.email)"
          :aria-describedby="fieldErrors.email ? 'admin-email-error' : undefined"
          placeholder="owner@domain.com"
          @input="onFieldChange('email')"
        />
        <p v-if="fieldErrors.email" id="admin-email-error" class="adm-field-error">
          {{ fieldErrors.email }}
        </p>
      </div>

      <div class="adm-field">
        <Label for="admin-password" class="adm-label">Password</Label>
        <div class="adm-password-wrap">
          <input
            id="admin-password"
            v-model="passwordInput"
            :type="showPassword ? 'text' : 'password'"
            name="password"
            autocomplete="current-password"
            required
            class="adm-input adm-input--password"
            :disabled="isBusy"
            :aria-invalid="Boolean(fieldErrors.password)"
            :aria-describedby="fieldErrors.password ? 'admin-password-error' : undefined"
            placeholder="Enter password"
            @input="onFieldChange('password')"
          />
          <button
            type="button"
            class="adm-visibility-btn"
            :aria-label="showPassword ? 'Hide password' : 'Show password'"
            :aria-pressed="showPassword"
            :disabled="isBusy"
            @click="showPassword = !showPassword"
          >
            <EyeOff v-if="showPassword" :size="16" aria-hidden="true" />
            <Eye v-else :size="16" aria-hidden="true" />
          </button>
        </div>
        <p v-if="fieldErrors.password" id="admin-password-error" class="adm-field-error">
          {{ fieldErrors.password }}
        </p>
      </div>

      <button
        type="submit"
        class="adm-submit-btn"
        :disabled="isBusy"
        :aria-busy="isBusy"
      >
        <Loader2 v-if="isBusy" :size="16" class="adm-spin" aria-hidden="true" />
        <span>{{ isBusy ? 'Verifying credentials…' : 'Continue to verification' }}</span>
      </button>
    </form>

    <div class="adm-login-foot">
      <p class="adm-foot-note">
        Single-owner console. Public registration and self-service account recovery are disabled.
      </p>
    </div>
  </AdminAuthShell>
</template>

<script setup lang="ts">
import { computed, reactive, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { Label } from 'reka-ui';
import { AlertCircle, Eye, EyeOff, Loader2, ShieldCheck } from 'lucide-vue-next';
import AdminAuthShell from '@/admin/components/AdminAuthShell.vue';
import { useAdminAuth } from '@/admin/composables/useAdminAuth';
import { ADMIN_DEFAULT_DESTINATION, sanitizeAdminRedirect } from '@/admin/router/adminRoutes';

const route = useRoute();
const router = useRouter();
const { isBusy, safeError, signInWithPassword, clearError } = useAdminAuth();

const emailInput = ref('');
const passwordInput = ref('');
const showPassword = ref(false);
const localError = ref<string | null>(null);
const fieldErrors = reactive<{ email: string | null; password: string | null }>({
  email: null,
  password: null,
});

const displayError = computed(() => localError.value || safeError.value);

const onFieldChange = (field: 'email' | 'password') => {
  fieldErrors[field] = null;
  localError.value = null;
  clearError();
};

const handleSubmit = async () => {
  localError.value = null;
  fieldErrors.email = null;
  fieldErrors.password = null;

  const trimmedEmail = emailInput.value.trim();
  if (!trimmedEmail || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(trimmedEmail)) {
    fieldErrors.email = 'Enter a valid email address.';
  }
  if (!passwordInput.value) {
    fieldErrors.password = 'Enter your password.';
  }

  if (fieldErrors.email || fieldErrors.password) {
    return;
  }

  const nextStatus = await signInWithPassword(trimmedEmail, passwordInput.value);
  // Clear plaintext password input immediately from reactive memory on response
  passwordInput.value = '';
  showPassword.value = false;

  const rawRedirect = Array.isArray(route.query.redirect) ? route.query.redirect[0] : route.query.redirect;
  const target = sanitizeAdminRedirect(rawRedirect) || ADMIN_DEFAULT_DESTINATION;

  if (nextStatus === 'authenticated_aal2') {
    await router.replace(target);
    return;
  }

  if (nextStatus === 'mfa_required' || nextStatus === 'mfa_missing_factor') {
    await router.replace({
      path: '/admin/mfa',
      ...(target !== ADMIN_DEFAULT_DESTINATION ? { query: { redirect: target } } : {}),
    });
  }
};
</script>

<style scoped lang="scss">
.adm-login-head {
  margin-bottom: var(--adm-space-6);
}

.adm-lock-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 3px 8px;
  border-radius: var(--adm-radius-full);
  background-color: var(--adm-accent-subtle);
  color: var(--adm-accent);
  font-size: 0.75rem;
  font-weight: 600;
  margin-bottom: var(--adm-space-3);
}

.adm-heading {
  margin: 0 0 var(--adm-space-1) 0;
  font-size: 1.25rem;
  font-weight: 600;
  letter-spacing: -0.02em;
  color: var(--adm-text);
}

.adm-subheading {
  margin: 0;
  font-size: 0.875rem;
  color: var(--adm-text-muted);
}

.adm-alert-error {
  display: flex;
  align-items: flex-start;
  gap: var(--adm-space-2);
  padding: var(--adm-space-3);
  margin-bottom: var(--adm-space-4);
  border-radius: var(--adm-radius-md);
  background-color: var(--adm-danger-bg);
  border: 1px solid var(--adm-danger-border);
  color: var(--adm-danger-text);
  font-size: 0.8125rem;
  line-height: 1.45;
}

.adm-form {
  display: flex;
  flex-direction: column;
  gap: var(--adm-space-4);
}

.adm-field {
  display: flex;
  flex-direction: column;
  gap: 6px;
}

.adm-label {
  font-size: 0.8125rem;
  font-weight: 500;
  color: var(--adm-text);
}

.adm-input {
  width: 100%;
  height: 38px;
  padding: 0 var(--adm-space-3);
  border-radius: var(--adm-radius-md);
  border: 1px solid var(--adm-border-strong);
  background-color: var(--adm-surface);
  color: var(--adm-text);
  font-size: 0.875rem;
  transition: border-color 140ms ease, box-shadow 140ms ease;

  &::placeholder {
    color: var(--adm-text-subtle);
  }

  &:hover:not(:disabled) {
    border-color: var(--adm-text-muted);
  }

  &:focus {
    outline: none;
    border-color: var(--adm-accent);
    box-shadow: 0 0 0 3px var(--adm-accent-subtle);
  }

  &[aria-invalid='true'] {
    border-color: var(--adm-danger-text);
  }

  &:disabled {
    opacity: 0.65;
    cursor: not-allowed;
  }
}

.adm-password-wrap {
  position: relative;
  display: flex;
  align-items: center;
}

.adm-input--password {
  padding-right: 40px;
}

.adm-visibility-btn {
  position: absolute;
  right: 4px;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 30px;
  height: 30px;
  border-radius: var(--adm-radius-sm);
  color: var(--adm-text-muted);
  background: transparent;

  &:hover:not(:disabled) {
    color: var(--adm-text);
    background-color: var(--adm-surface-subtle);
  }
}

.adm-field-error {
  margin: 0;
  font-size: 0.75rem;
  color: var(--adm-danger-text);
}

.adm-submit-btn {
  margin-top: var(--adm-space-2);
  height: 40px;
  width: 100%;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: var(--adm-space-2);
  padding: 0 var(--adm-space-4);
  border-radius: var(--adm-radius-md);
  background-color: var(--adm-btn-primary);
  color: var(--adm-btn-primary-fg);
  font-size: 0.875rem;
  font-weight: 600;
  transition: background-color 140ms ease, opacity 140ms ease;

  &:hover:not(:disabled) {
    background-color: var(--adm-btn-primary-hover);
  }

  &:disabled {
    opacity: 0.6;
    cursor: not-allowed;
  }
}

.adm-login-foot {
  margin-top: var(--adm-space-6);
  padding-top: var(--adm-space-4);
  border-top: 1px solid var(--adm-border);
}

.adm-foot-note {
  margin: 0;
  font-size: 0.75rem;
  color: var(--adm-text-subtle);
  line-height: 1.5;
}

.adm-spin {
  animation: admSpin 800ms linear infinite;
}

@keyframes admSpin {
  to {
    transform: rotate(360deg);
  }
}
</style>
