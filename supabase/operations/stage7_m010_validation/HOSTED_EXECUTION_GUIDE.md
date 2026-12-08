# Stage 7 — Migration `010_d4_portfolio_cms_workflows.sql` Hosted Execution Guide (V2)

**Status:** Pending explicit operator authorization (verified locally on PostgreSQL 16; **not yet applied** to hosted Supabase `qyamdhztbktqdmzxbpfg`).

## Execution Order (SQL Editor / Privileged Operator Session)
1. **Preflight (Read-Only):** Run `060_m010_preflight_verification.sql`, verify `preflight_verdict = READY_FOR_STAGE7_M010_MIGRATION`, and record all 8 baseline SHA-256 fingerprints (`fp_all_13_content_tables`, `fp_media_assets`, `fp_resume_documents`, `fp_content_revisions`, `fp_non_session_audits`, `fp_storage_objects`, `fp_featured_and_home_state`, `fp_combined_state`).
   - *Intentional Fingerprint Exclusions:* Volatile session events (`entity_type = 'admin_session'` or `action IN ('login', 'logout', 'mfa_verify')`) are excluded from `fp_non_session_audits`.
2. **Apply Migration `010`:** Execute `supabase/migrations/010_d4_portfolio_cms_workflows.sql`.
3. **Post-Migration Verification (Read-Only):** Run `061_m010_post_migration_verification.sql`, confirm `post_migration_verdict = M010_STRUCTURAL_AND_SECURITY_VERIFIED_COMPARE_FINGERPRINTS`, and **manually compare** all 8 SHA-256 fingerprints against the recorded Query `060` baseline to confirm bit-for-bit parity.
4. **Regression Parity:** Re-run `051_m009_post_migration_verification.sql`, `041_m008_post_migration_verification.sql`, `031_d0_post_migration_verification.sql`, and `055_post_seed_content_integrity_verification.sql`.

## Complete Self-Contained Rollback Procedure
If any verification check fails:
1. Run `062_m010_rollback.sql` alone inside its single `BEGIN; ... COMMIT;` transaction (drops the 3 new M010 RPCs, restores exact verbatim pre-010 definitions & `EXECUTE` grants of `save_draft_guarded`, `publish_content`, `unpublish_content`, and `archive_content`, and restores exact pre-010 column-level `INSERT`/`UPDATE` grants from Migration `002`).
2. Re-run `060_m010_preflight_verification.sql` and `051_m009_post_migration_verification.sql` to confirm exact pre-010 state and fingerprint parity.
