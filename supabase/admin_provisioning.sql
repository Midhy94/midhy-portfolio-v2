-- ============================================================================
-- MIDHY PORTFOLIO V2 — FIRST ADMINISTRATOR PROVISIONING RUNBOOK
-- ============================================================================
-- File: supabase/admin_provisioning.sql
-- Purpose: Links the single Supabase Auth account created via the Supabase
--          Dashboard to public.admin_users with role = 'owner'.
--
-- IMPORTANT MANUAL STEPS (perform inside Supabase Dashboard BEFORE running):
--   1. Authentication -> Sign In / Providers -> Email:
--        - Disable "Allow new users to sign up".
--        - Keep "Confirm email" enabled.
--   2. Authentication -> Multi-Factor Authentication:
--        - Enable "App Authenticator (TOTP)".
--   3. Authentication -> Users -> Add user -> Create new user:
--        - Enter your admin email and a strong password in Dashboard UI only.
--        - Check "Auto Confirm User".
--   4. Paste this file into Supabase Dashboard -> SQL Editor, manually replace
--      'ADMIN_EMAIL' below with that exact email address inside the SQL Editor
--      tab, and execute. NEVER commit personal credentials, passwords, or keys.
-- ============================================================================

DO $$
DECLARE
  -- MANUAL STEP: Replace ADMIN_EMAIL with your Supabase Auth email inside SQL Editor only
  v_admin_email CONSTANT TEXT := 'ADMIN_EMAIL';
  v_display_name CONSTANT TEXT := 'Midhun M.';
  v_user_id UUID;
BEGIN
  IF v_admin_email = 'ADMIN_EMAIL' OR v_admin_email !~* '^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$' THEN
    RAISE EXCEPTION
      'Placeholder detected: replace ADMIN_EMAIL with your actual administrator email inside Supabase SQL Editor before running.';
  END IF;

  SELECT id INTO v_user_id
  FROM auth.users
  WHERE lower(email) = lower(v_admin_email)
  LIMIT 1;

  IF v_user_id IS NULL THEN
    RAISE EXCEPTION
      'Auth user not found for email %. Create and auto-confirm the user in Authentication -> Users first.',
      v_admin_email;
  END IF;

  INSERT INTO public.admin_users (
    user_id,
    email,
    display_name,
    role,
    is_active
  )
  VALUES (
    v_user_id,
    lower(v_admin_email),
    v_display_name,
    'owner',
    true
  )
  ON CONFLICT (user_id) DO UPDATE SET
    email = EXCLUDED.email,
    display_name = EXCLUDED.display_name,
    role = 'owner',
    is_active = true,
    updated_at = now();

  RAISE NOTICE 'Admin allowlist provisioned for user_id=%', v_user_id;
END;
$$;

-- ----------------------------------------------------------------------------
-- Verification Query: Confirm allowlist status & pre-MFA readiness
-- ----------------------------------------------------------------------------
SELECT
  a.user_id,
  a.email,
  a.display_name,
  a.role,
  a.is_active,
  u.email_confirmed_at IS NOT NULL AS email_confirmed,
  (
    SELECT count(*)
    FROM auth.mfa_factors f
    WHERE f.user_id = a.user_id
      AND f.factor_type = 'totp'
      AND f.status = 'verified'
  ) AS verified_totp_factors
FROM public.admin_users a
JOIN auth.users u ON u.id = a.user_id;
