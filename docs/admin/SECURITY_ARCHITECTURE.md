# Phase 5 — Security Architecture (`SECURITY_ARCHITECTURE.md`)

**Threat Profile**: Public portfolio visitors (`anon` role) must never see draft edits, tamper with records, abuse media storage, or execute injected scripts. Only one authorized owner (`admin_users`) may authenticate into `/admin` and mutate data.

---

## 1. Authentication & Admin Authorization

### 1.1 Zero Public Signups
- **Disable Public Registration** in Supabase Dashboard (`Authentication -> Settings -> Allow new users to sign up = OFF`).
- Remove any signup/register links or flows from `/admin/login`.
- Account creation for Midhun M. happens **once** via Supabase Dashboard or secure one-time bootstrap script.

### 1.2 Multi-Factor Authentication (MFA / AAL2)
- Enforce **TOTP Authenticator MFA** on the admin user.
- Admin writes inside RLS verify **both**:
  1. `public.is_admin()` (`auth.uid()` present and active in `public.admin_users`)
  2. Optional AAL2 check `(auth.jwt()->>'aal' = 'aal2')` for high-craft single-admin defense-in-depth once MFA is enrolled!

### 1.3 Client vs Server Authorization Boundary (`SECURITY_RULES.md #5`)
- Vue Router navigation guards (`beforeEach` checking `useAdminAuth`) are **UX convenience ONLY** to redirect unauthenticated users to `/admin/login`.
- True enforcement resides **exclusively in PostgreSQL Row Level Security (RLS)** and **`SECURITY DEFINER` RPCs with explicit `IF NOT public.is_admin() THEN RAISE EXCEPTION 'Unauthorized'`** checks.

---

## 2. Row Level Security (RLS) Policy Matrix

Enable RLS across **every table without exception** (`ALTER TABLE ... ENABLE ROW LEVEL SECURITY;` + `FORCE ROW LEVEL SECURITY` where appropriate).

| Table | `anon` (Public Visitor) | `authenticated` Non-Admin | Authenticated Verified Admin (`is_admin()`) |
|---|---|---|---|
| `admin_users` | DENY ALL | DENY ALL | `SELECT` own row only |
| `site_settings`, `personal_sections`, `seo_metadata` | `SELECT` ONLY where `status = 'published' AND is_visible = true` *(via safe `v_published_*` views masking `draft_data`!)* | DENY `draft_data` / mutations | Full `SELECT`, `UPDATE` |
| `projects`, `case_studies`, `archive_pins` | `SELECT` ONLY published (`status = 'published' AND is_visible = true`), reading strictly `published_data` | DENY `draft_data` / mutations | Full `SELECT`, `INSERT`, `UPDATE`, `DELETE` |
| `experience_items`, `capability_groups`, `tool_categories`, `credential_items`, `impact_metrics`, `social_links`, `project_categories` | `SELECT` ONLY `status = 'published' AND is_visible = true` | DENY mutations | Full CRUD |
| `media_assets`, `resume_documents` | `SELECT` public metadata (`resume_documents WHERE is_active = true` / referenced published media) | DENY mutations | Full CRUD (delete blocked if FK restricted / referenced) |
| `content_revisions` | DENY ALL | DENY ALL | `SELECT`, `INSERT` only (append-only; no delete/update!) |
| `admin_audit_logs` | DENY ALL | DENY ALL | `SELECT`, `INSERT` only (append-only immutable ledger; `UPDATE`/`DELETE` denied for everyone including admin!) |

### 2.1 Column-Level Privacy (`draft_data` Protection)
Because PostgreSQL RLS filters **rows** (not columns), granting `anon` direct `SELECT` on `projects` would technically expose `draft_data` on already-published rows!  
**Required Fix**:
- `REVOKE SELECT ON public.projects, public.case_studies, public.personal_sections, ... FROM anon;`
- Expose **clean SQL views (`v_published_*`)** containing **only public columns (`id`, `slug`, `published_data`, `sort_order`, `is_featured`, `is_home_selected`)** and grant `SELECT` on those views to `anon` (or set `security_invoker = false` backed by an explicit safe view owner policy)! That guarantees `anon` **cannot inspect `draft_data`** via direct PostgREST API calls!

### 2.2 Storage Bucket Policies (`storage.objects`)
```sql
-- Public read on portfolio assets
CREATE POLICY "Public read portfolio media & resumes"
ON storage.objects FOR SELECT
USING (bucket_id IN ('portfolio-media', 'portfolio-resumes'));

-- Strict Admin-only upload / update / delete
CREATE POLICY "Admin write storage"
ON storage.objects FOR INSERT
WITH CHECK (
  bucket_id IN ('portfolio-media', 'portfolio-resumes')
  AND public.is_admin()
);

CREATE POLICY "Admin delete storage"
ON storage.objects FOR DELETE
USING (
  bucket_id IN ('portfolio-media', 'portfolio-resumes')
  AND public.is_admin()
);
```

---

## 3. Credential Hygiene & Environment Variables (`SECURITY_RULES.md #2–3`)

- **Allowed in Vite Client (`VITE_*`)**:
  - `VITE_SUPABASE_URL` (public project URL)
  - `VITE_SUPABASE_PUBLISHABLE_KEY` (safe publishable public key scoped strictly by RLS)
- **Strictly Forbidden in Client Bundle / Git**:
  - `SUPABASE_SERVICE_ROLE_KEY`, database connection strings, JWT signing secrets, SMTP passwords.
  - Keep automated pattern scanner (`scripts/security-audit.js`) passing cleanly on CI before any PR merge.

---

## 4. Edge Security Headers & CSP Updates (`vercel.json` Impact)

Current `vercel.json` enforces:
```text
default-src 'self';
script-src 'self';
style-src 'self' 'unsafe-inline' https://fonts.googleapis.com;
font-src 'self' https://fonts.gstatic.com data:;
img-src 'self' data: https:;
connect-src 'self';
object-src 'none';
frame-ancestors 'none';
```
**Required Adjustment During Phase 5 Implementation**:
1. Update `connect-src` from `'self'` to `'self' https://<your-project-ref>.supabase.co wss://<your-project-ref>.supabase.co` across `vercel.json`, `netlify.toml`, and `public/_headers`.
2. Ensure `/admin/resume` PDF previews work safely: `<a target="_blank" rel="noopener noreferrer">` or same-origin/Supabase HTTPS links; keep `object-src 'none'` strict and open PDF in a verified tab rather than `<object>` embeds if blocked by CSP, or add explicit `frame-src https://<ref>.supabase.co` if an inline `<iframe>` PDF preview is desired in admin!
3. Keep `X-Frame-Options: DENY` and `frame-ancestors 'none'` enforced on all routes (`/admin/*` included — protects against clickjacking the admin publish button).

---

## 5. XSS Prevention Without Breaking Rich Editing

- **`scripts/security-audit.js` enforces zero `v-html`, `innerHTML`, `eval()` across `src/`**.
- Both `ScrollStatementSection.vue` (via `*highlight*` tokens) and `CaseStudyPage.vue` (via typed `CaseStudyChapter` blocks & paragraphs) already render 100% safely via Vue text interpolation (`{{ }}`).
- Keeping rich formatting token-based (`plain | italic | bold | accent | code`) preserves **zero XSS attack surface** without bypassing `npm run test:security`.
- All external URLs edited in admin (social links, external images, project links) must pass explicit URL protocol allowlisting (`https://` only, rejecting `javascript:`, `data:`, `vbscript:`).

---

## 6. Security Verification Status & Negative Testing Gate

### Completed in Milestone A & Stage 1 Preflight Hardening (Live Supabase + Local Validation)
1. **PostgreSQL 16 + Schema Baseline:** Migrations `001`–`006` applied remotely (`006` applied via hosted Query `015_service_role_permission_fix` and verified read-only via Query `016_service_role_permission_verification`: `schema_usage = true`, `readable_tables = 17`, `readable_views = 14`, `rls_enabled_tables = 18`, `admin_users_access = 0`, `unexpected_write_privileges = 0`, `verdict: PASS`) and verified locally under PostgreSQL 16.
2. **SQL Negative Suite (`011_security_validation_v4` + Extended `Suite 0`):** Executed remotely returning `1` `set_config` row without errors (`ROLLBACK` completed; all 5 suites `0`–`4`, including `service_role` zero-`TRUNCATE` and zero-`admin_users` checks, passed twice locally under PG 16).
3. **Hosted Auth, TOTP MFA & Storage API Integration (`Run ID: sec_api_test/1796494320014_4a36c3`):**
   - Admin email/password login (`AAL1`), `admin_users` allowlist check, TOTP QR enrollment (`xml_prolog_svg` safely normalized + session-only manual setup key fallback supported), and `AAL2` elevation all **PASSED**.
   - Hosted Storage HTTP tests: **`19 PASSED`, `0 FAILED`, `2 SKIPPED`** (verified `anon` & `aal1` isolation, `aal2` draft upload/read/delete, public `x-upsert: true` & `PUT` overwrite blocks, and unreferenced blob cleanup).
4. **Milestone B Stage 1 Read-Only Preflight (`node scripts/seed-supabase.mjs --preflight`):**
   - Executed against hosted Supabase after `015_service_role_permission_fix` / `016_service_role_permission_verification`: verdict **`SAFE_TO_SEED`**, `writesPerformed: 0`, `103` inventory records mapped across 15 tables (`0` existing records, `0` content revisions/audit logs, `0` conflicts/hidden drafts/mismatches, all `6` binary assets `READY_TO_UPLOAD`).
5. **Stage 2 Controlled Security Validation & Cleanup (`COMPLETED ✅`, `Query 017` / `018` / `019`):**
   - Executed `DEFERRED-01`, `DEFERRED-02`, `AAL1-RESUME-UPLOAD`, `UNAUTHORIZED-AUTH-STORAGE` (verified against genuinely existing private draft objects), and corrected read-only `EXTRA-AC-*` (`401`/`42501`) + cache-busted CDN `NoSuchKey` checks via [`local_auth_storage_harness.mjs`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/tests/local_auth_storage_harness.mjs).
   - **Query `019_temporary_user_cleanup_verification`:** `temporary_test_user_remaining = 0` (`175f3dd3-271e-477a-8076-3da3e3feb4f1`), `original_admin_preserved = 1`, `original_admin_allowlisted = 1`, `remaining_test_storage_objects = 0`, `active_resumes = 0`. Two retired disposable test résumés (`disposable-b86eab`, `disposable-a963df`, `is_active = false`), linked `media_assets` metadata rows, and immutable audit/revision history are preserved cleanly without affecting public views or real content seeding; localhost harness stopped with zero persisted tokens.
6. **Stage 3 Operational SQL Window & Live Content Migration (`COMPLETED ✅`, `Query 020`–`024`):** Opened strictly 191 column-scoped `INSERT` grants across 17 non-admin tables (`020`, `0` table-level/view/`admin_users`/`UPDATE`/`DELETE`/`TRUNCATE` privileges), confirmed `READY_FOR_STAGE3_SEED` (`021`), executed `node scripts/seed-supabase.mjs --execute` (`LIVE_SEED_COMPLETE`, `97` DB inserts + `6` binary Storage uploads), immediately ran `022_seed_permission_revocation.sql` (with standalone emergency `022b` retained unused in `supabase/operations/stage3_seed/`), verified `BASELINE_RESTORED` (`023`), and confirmed `21/21 PASS` (`024`: `103` records, `96` `v1` revisions, `103` seed audits, `0` draft leaks, `2` preserved inactive Stage 2 test résumés). Post-seed verification confirmed `EXISTS_SHA256_MATCH` (`6/6` assets), `97/97` public view canonical parity, `100` total revisions, `117` total audit logs, and `0` blocking conflicts (`adminPreservedRecordsCount = 2` on `hero` & `identity` caused solely by intentional `resolveMediaUrl()` CDN URL rewriting).

### Remaining Checks Before Closing `feature/admin`
- Unauthenticated `/admin/case-studies` (`?preview=draft`) falls back cleanly to published data (never leaks draft).
- Full CI gate (`npm run type-check && npm run test:security && npm run build`) passes with `0 warnings`.

### Completed in Stage 4 (`007`) & Stage 5 (`008`) Database Publishing & Concurrency Hardening
1. **Hosted Stage 4 & Stage 5 Verification (`qyamdhztbktqdmzxbpfg`):**
   - Executed [`007_d0_core_publishing_safeguards.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/007_d0_core_publishing_safeguards.sql) (`031`: `D0_SAFEGUARDS_VERIFIED_ACTIVE`) and [`008_publication_schema_integrity.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/008_publication_schema_integrity.sql) (`040`: `READY_FOR_STAGE5_M008_MIGRATION`, `041`: `M008_SCHEMA_INTEGRITY_VERIFIED_ACTIVE`, `024`: `21/21 PASS`, `023`: `BASELINE_RESTORED` with `18/18` RLS tables, `17/17` service-role readable tables, `14/14` published views, `0` unexpected write grants or anonymous restricted leaks).
2. **Defense-in-Depth Triggers & Cross-Record Serialization:**
   - `trg_site_settings_core_guard` & `trg_personal_sections_core_guard` (`007`), plus `11` `trg_m008_pub_integrity` triggers, `trg_m008_media_integrity` (`media_assets`), and `trg_m008_resume_integrity` (`resume_documents`) enforce Zod schema parity (UTF-16 lengths, enums, safe HTTPS/relative URLs without draft storage buckets) and referential integrity across all `13` content tables, active media, and active résumés.
   - `public._lock_cms_mutation_scope(p_table, p_id)` acquires transaction-scoped graph advisory locks in a fixed total order before heap tuple locks (`FOR SHARE` / `FOR UPDATE`), eliminating cross-record race conditions and deadlocks.
3. **Optimistic Concurrency (`*_guarded` RPCs) vs. Legacy RPC Last-Writer-Wins Limitation:**
   - All `8` guarded RPCs (`save_draft_guarded`, `publish_content_guarded`, `discard_draft_guarded`, `unpublish_content_guarded`, `archive_content_guarded`, `delete_content_guarded`, `restore_revision_guarded`, `reorder_items_guarded`) verify `(version, updated_at)` and raise `40001` (`serialization_failure`) on stale concurrent edits. All D.3 frontend CMS editors exclusively invoke `*_guarded` RPCs.
   - **Legacy RPC Limitation:** Backward-compatible legacy RPCs (`publish_content`, `unpublish_content`, `archive_content`, `delete_content`, `discard_draft`, `restore_revision`, `reorder_items`, `delete_media_asset`, `activate_resume`, `retire_resume`) acquire `_lock_cms_mutation_scope` and row locks cleanly, but **do not accept `(version, updated_at)` tokens** and therefore execute with **last-writer-wins** semantics after lock serialization. External callers or future D.4/D.5 workflows must use `*_guarded` RPCs rather than legacy signatures whenever optimistic conflict rejection is required.
4. **Application Release Gate (`VITE_ENABLE_ADMIN_MUTATIONS`):**
   - `VITE_ENABLE_ADMIN_MUTATIONS` (`false` by default) is a build-time UX/service release lock evaluated during Vite bundling (`npm run build`), completely distinct from PostgreSQL authorization (`is_admin_mfa()` `aal2` RLS policies and `SECURITY DEFINER` RPCs).
5. **Stage 5 Diagnostics (`043`/`044`) & Phase D.3.1 Client Mutation-Safety Hardening:**
   - Queries [`043`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/043_rendeztech_audit_diagnostics.sql) and [`044`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/044_techgentsia_revision_integrity.sql) confirmed hosted audit/revision logging works accurately (`update_draft` via `audit_content_dml()`, `publish` via `publish_content_guarded`), established that earlier `Rendeztech` public-isolation checks reflected untouched `v1` public parity rather than a hosted `Rendeztech` draft, and verified all 4 `experience_items` currently match Milestone B baseline canonically.
   - Phase D.3.1 hardened frontend targeting via synchronous operation locks, selection-generation revalidation, strict response UUID verification, two-step Save Draft -> Publish (removing auto-save before publish), UI no-op publish prevention, validated `?record=<uuid>` persistence, cancel-focused confirm dialogs, and batched dashboard entity attribution. See [`PHASE_D3_1_MUTATION_SAFETY_REPORT.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/PHASE_D3_1_MUTATION_SAFETY_REPORT.md).
6. **Phase D.3.2 Database-Level No-Op Publication Guard (`009_noop_publish_guard.sql` — Applied & Verified Hosted Stage 6; Release Gate Locked at `false`):**
   - [`009_noop_publish_guard.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/009_noop_publish_guard.sql) introduces private `SECURITY DEFINER` helper `public._assert_publish_has_effective_changes(p_table, p_id)` (`search_path = public`, revoked from `PUBLIC`/`anon`/`authenticated`), invoked inside `public.publish_content()` right after `_lock_cms_mutation_scope()` and row-level `FOR UPDATE` locking.
   - Across all 13 CMS content tables, already-published records whose JSONB `draft_data` is structurally identical (`IS NOT DISTINCT FROM`) to `published_data` and whose table-specific publishable metadata projections are unchanged from live state reject both legacy `publish_content` and guarded `publish_content_guarded` calls with `SQLSTATE '22023'` / `code=NO_OP_PUBLISH`, preventing redundant version bumps and revision/audit inflation while preserving initial publication, unpublish->republish transitions, and metadata-only edits. See [`PHASE_D3_2_DATABASE_PUBLICATION_SAFETY_REPORT.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/PHASE_D3_2_DATABASE_PUBLICATION_SAFETY_REPORT.md).
7. **Phase D.4.0 Portfolio Workflows & Direct DML Closure (`010_d4_portfolio_cms_workflows.sql` — Applied & Verified Hosted Stage 7):**
   - [`010_d4_portfolio_cms_workflows.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/010_d4_portfolio_cms_workflows.sql) revokes all table-level and column-level `INSERT`/`UPDATE`/`DELETE` privileges on `project_categories`, `projects`, `case_studies`, and `archive_pins` from `PUBLIC`, `anon`, and `authenticated` (preserving `SELECT`), forcing all D.4 mutations through AAL2 `SECURITY DEFINER` guarded RPCs (`create_content_draft_guarded`, `save_draft_guarded`, `assign_featured_project_draft_guarded`, `publish_featured_project_guarded`). See [`PHASE_D4_0_DATABASE_AND_SERVICE_READINESS_REPORT.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/PHASE_D4_0_DATABASE_AND_SERVICE_READINESS_REPORT.md).
8. **Phase D.4.4.1 Atomic Homepage Arrangement Workflows (`011_atomic_homepage_workflows.sql` — Local PG16 and Hosted Structural Verification Passed):**
   - [`011_atomic_homepage_workflows.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/011_atomic_homepage_workflows.sql) introduces `save_homepage_arrangement_draft_guarded` and `publish_homepage_arrangement_guarded` to execute multi-project homepage selection and ordering (`is_home_selected`, `home_sort_order`) inside a single transaction under `_lock_cms_mutation_scope`, with per-project optimistic concurrency (`expected_version`, `expected_updated_at`), non-homepage draft isolation (`NO_OP_HOMEPAGE_PUBLICATION` / no-op guard), and strict `REVOKE ALL` / `GRANT EXECUTE TO authenticated` + AAL2 enforcement.
   - `publish_content(TEXT, TEXT, TEXT)` enforces a narrow bypass guard (`cms.allow_homepage_publish_bypass` + `pg_trigger_depth() > 0`) so direct `publish_content` calls cannot mutate `is_home_selected` or `home_sort_order` independently of the atomic homepage workflow. See [`PHASE_D4_4_1_ATOMIC_HOMEPAGE_WORKFLOW_REPORT.md`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/docs/admin/PHASE_D4_4_1_ATOMIC_HOMEPAGE_WORKFLOW_REPORT.md).

The operator independently reviewed V3, applied Migration 011, and reported all 16 Query 071 conditions true with all eight state fingerprints preserved. Final permission and content integrity checks returned `BASELINE_RESTORED` and 21/21. Hosted authenticated mutation verification remains deferred. The verified build keeps the mutation gate disabled. [Stage 8 verification record](PHASE_D4_4_1_SOURCE_REVIEW_CORRECTIONS_REPORT.md#stage-8-hosted-verification-and-application-checkpoint).
