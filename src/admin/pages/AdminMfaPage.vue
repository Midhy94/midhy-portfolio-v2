<template>
  <AdminAuthShell>
    <div class="adm-mfa-head">
      <div class="adm-lock-pill">
        <KeyRound :size="14" aria-hidden="true" />
        <span>Step 2 of 2 · TOTP MFA</span>
      </div>
      <h1 class="adm-heading">Two-factor verification</h1>
      <p class="adm-subheading">
        Enter the six-digit code from your verified authenticator app to unlock AAL2 session access.
      </p>
    </div>

    <div
      v-if="status === 'mfa_missing_factor'"
      class="adm-alert-warn"
      role="alert"
    >
      <AlertTriangle :size="16" aria-hidden="true" />
      <div>
        <p class="adm-alert-title">Verified TOTP factor required</p>
        <p class="adm-alert-body">
          No verified authenticator factor is active for this owner account. Self-service factor reset or overwrite from the browser is disabled for security. Enroll or verify your factor through the approved owner setup workflow.
        </p>
      </div>
    </div>

    <template v-else>
      <div
        v-if="displayError"
        id="admin-mfa-error"
        class="adm-alert-error"
        role="alert"
        aria-live="assertive"
      >
        <AlertCircle :size="16" aria-hidden="true" />
        <span>{{ displayError }}</span>
      </div>

      <div v-if="primaryFactor" class="adm-factor-chip">
        <span class="adm-factor-label">Factor</span>
        <span class="adm-factor-name font-mono">
          {{ primaryFactor.friendlyName || 'Authenticator TOTP' }} · {{ primaryFactor.id.slice(0, 8) }}
        </span>
      </div>

      <form class="adm-form" novalidate @submit.prevent="handleVerify">
        <div class="adm-field">
          <Label for="admin-totp-code" class="adm-label">Six-digit verification code</Label>
          <input
            id="admin-totp-code"
            v-model="totpCode"
            type="text"
            inputmode="numeric"
            autocomplete="one-time-code"
            maxlength="6"
            pattern="[0-9]{6}"
            required
            class="adm-input adm-input--otp"
            :disabled="isBusy"
            :aria-invalid="Boolean(localError || safeError)"
            :aria-describedby="displayError ? 'admin-mfa-error' : undefined"
            placeholder="000000"
            @input="onCodeInput"
          />
        </div>

        <button
          type="submit"
          class="adm-submit-btn"
          :disabled="isBusy || totpCode.trim().length !== 6"
          :aria-busy="isBusy"
        >
          <Loader2 v-if="isBusy" :size="16" class="adm-spin" aria-hidden="true" />
          <span>{{ isBusy ? 'Verifying code…' : 'Verify and continue' }}</span>
        </button>
      </form>
    </template>

    <div class="adm-mfa-foot">
      <button type="button" class="adm-signout-link" :disabled="isBusy" @click="handleCancelSignOut">
        <LogOut :size="14" aria-hidden="true" />
        <span>Sign out and use another session</span>
      </button>
    </div>
  </AdminAuthShell>
</template>

<script setup lang="ts">
import { computed, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { Label } from 'reka-ui';
import { AlertCircle, AlertTriangle, KeyRound, Loader2, LogOut } from 'lucide-vue-next';
import AdminAuthShell from '@/admin/components/AdminAuthShell.vue';
import { useAdminAuth } from '@/admin/composables/useAdminAuth';
import { ADMIN_DEFAULT_DESTINATION, sanitizeAdminRedirect } from '@/admin/router/adminRoutes';

const route = useRoute();
const router = useRouter();
const {
  isBusy,
  status,
  safeError,
  verifiedTotpFactors,
  verifyTotpCode,
  signOut,
  clearError,
} = useAdminAuth();

const totpCode = ref('');
const localError = ref<string | null>(null);

const primaryFactor = computed(() => verifiedTotpFactors.value[0] ?? null);
const displayError = computed(() => localError.value || safeError.value);

const onCodeInput = () => {
  totpCode.value = totpCode.value.replace(/\D/g, '').slice(0, 6);
  localError.value = null;
  clearError();
};

const handleVerify = async () => {
  localError.value = null;
  const normalized = totpCode.value.replace(/\D/g, '');
  if (normalized.length !== 6) {
    localError.value = 'Enter all 6 digits from your authenticator app.';
    return;
  }

  const nextStatus = await verifyTotpCode(normalized);
  totpCode.value = '';

  if (nextStatus === 'authenticated_aal2') {
    const rawRedirect = Array.isArray(route.query.redirect) ? route.query.redirect[0] : route.query.redirect;
    const destination = sanitizeAdminRedirect(rawRedirect) || ADMIN_DEFAULT_DESTINATION;
    await router.replace(destination);
  }
};

const handleCancelSignOut = async () => {
  totpCode.value = '';
  await signOut();
  await router.replace('/admin/login');
};
</script>

<style scoped lang="scss">
.adm-mfa-head {
  margin-bottom: var(--adm-space-5);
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

.adm-alert-error,
.adm-alert-warn {
  display: flex;
  align-items: flex-start;
  gap: var(--adm-space-2);
  padding: var(--adm-space-3);
  margin-bottom: var(--adm-space-4);
  border-radius: var(--adm-radius-md);
  font-size: 0.8125rem;
  line-height: 1.45;
}

.adm-alert-error {
  background-color: var(--adm-danger-bg);
  border: 1px solid var(--adm-danger-border);
  color: var(--adm-danger-text);
}

.adm-alert-warn {
  background-color: var(--adm-warn-bg);
  border: 1px solid var(--adm-warn-border);
  color: var(--adm-warn-text);
}

.adm-alert-title {
  margin: 0 0 4px 0;
  font-weight: 600;
}

.adm-alert-body {
  margin: 0;
}

.adm-factor-chip {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--adm-space-2);
  padding: var(--adm-space-2) var(--adm-space-3);
  margin-bottom: var(--adm-space-4);
  border-radius: var(--adm-radius-md);
  background-color: var(--adm-surface-subtle);
  border: 1px solid var(--adm-border);
  font-size: 0.75rem;

  .adm-factor-label {
    color: var(--adm-text-muted);
    font-weight: 500;
  }

  .adm-factor-name {
    color: var(--adm-text);
  }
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

.adm-input--otp {
  width: 100%;
  height: 44px;
  padding: 0 var(--adm-space-3);
  border-radius: var(--adm-radius-md);
  border: 1px solid var(--adm-border-strong);
  background-color: var(--adm-surface);
  color: var(--adm-text);
  font-family: var(--adm-font-mono);
  font-size: 1.25rem;
  letter-spacing: 0.35em;
  text-align: center;

  &:focus {
    outline: none;
    border-color: var(--adm-accent);
    box-shadow: 0 0 0 3px var(--adm-accent-subtle);
  }
}

.adm-submit-btn {
  height: 40px;
  width: 100%;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: var(--adm-space-2);
  border-radius: var(--adm-radius-md);
  background-color: var(--adm-btn-primary);
  color: var(--adm-btn-primary-fg);
  font-size: 0.875rem;
  font-weight: 600;

  &:hover:not(:disabled) {
    background-color: var(--adm-btn-primary-hover);
  }

  &:disabled {
    opacity: 0.6;
    cursor: not-allowed;
  }
}

.adm-mfa-foot {
  margin-top: var(--adm-space-6);
  padding-top: var(--adm-space-4);
  border-top: 1px solid var(--adm-border);
  display: flex;
  justify-content: center;
}

.adm-signout-link {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.8125rem;
  font-weight: 500;
  color: var(--adm-text-muted);
  background: transparent;
  padding: 6px 10px;
  border-radius: var(--adm-radius-md);

  &:hover:not(:disabled) {
    color: var(--adm-text);
    background-color: var(--adm-surface-subtle);
  }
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
