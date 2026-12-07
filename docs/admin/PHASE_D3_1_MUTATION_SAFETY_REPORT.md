# Phase D.3.1 — CMS Mutation Safety, Record Targeting & UX Hardening Report

- **Date:** 2026-12-07
- **Branch / Checkpoint:** `feature/admin` (`d2799f9e6b6e8fd254a9ee363222912bc9ed8fec`)
- **Database State:** Migrations `001–008` active on hosted `qyamdhztbktqdmzxbpfg` (unmodified)
- **Local Verification Verdict:** `D3_1_LOCAL_MUTATION_SAFETY_PASS` *(Local safety hardening complete; hosted Phase D.3 draft/publication verification still pending controlled retest)*

---

## 1. Hosted Diagnostic Evidence (`043` & `044`) & Corrected Historical Interpretation

### Query [`043_rendeztech_audit_diagnostics.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/043_rendeztech_audit_diagnostics.sql) Findings
- **`Rendeztech` (`3ba07614-ee2d-5681-b803-cdf71662a73d`):** Remained at `version = 1`, `status = published`, `has_unpublished_changes = false`, `draft_data = published_data`, `description` length `228`, temporary marker absent, `0` `update_draft` audit events, `0` `discard_draft` audit events, and `1` `publish` + `1` revision (Milestone B initial seed).
- **`Techgentsia Software Technologies` (`04aae8fd-e737-5b4e-b8ff-d84f17ec6c86`):** Recorded `v2` (`2026-12-06 18:05:41.636226 UTC`), `(update_draft + publish v3)` (`18:06:24.801024 -> 18:06:25.052076 UTC`), and `(update_draft + publish v4)` (`18:06:48.539597 -> 18:06:48.688031 UTC`), with `0` `discard_draft` events.

### Query [`044_techgentsia_revision_integrity.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/operations/stage5_m008_validation/044_techgentsia_revision_integrity.sql) Findings
- **`Techgentsia` Current State:** `version = 4`, `status = published`, `draft_equals_published = true`, `has_unpublished_changes = false`, current `published_data` and `draft_data` match the original `v1` Milestone B baseline canonically (`description` `311` chars, visibility and ordering unchanged).
- **Revision Breakdown (`v1`–`v4`):**
  - `v1`: Original Milestone B seed.
  - `v2`: Content and metadata identical to `v1` (unnecessary no-op publication).
  - `v3`: Only `snapshot.role` changed from `'UI, UX, Product Designer'` to `' (Draft verification check)'`.
  - `v4`: Original role restored (`published_data` equals `v1`).
- **Remaining Experience Records:** `SASP`, `Opesmount Technologies`, and `Rendeztech` are all at `v1`, `published`, clean, matching the static catalog (`0` hosted restoration required). All historical audit and revision rows remain preserved.

### Corrected Historical Test Interpretation
- Earlier Stage 5 anonymous public-isolation checks proved public read stability on `v_published_experience_items`, `/` and `/about`, **not** that a hosted `Rendeztech` draft ever existed.
- The controlled `Rendeztech` draft-save and discard lifecycle did **not** occur on hosted Supabase during that run; instead, publication and content restoration occurred on `Techgentsia` (with the marker entered in `role` rather than `description`, and `publishCurrent()` auto-saving dirty edits before publishing in `v3` and `v4`).
- While an asynchronous record-switching overwrite race was confirmed and reproduced locally (`CHECK_6A`), its direct involvement in the historical `Techgentsia` UI run remains **unproven** (`Techgentsia` retained `Techgentsia`'s company and description throughout).

---

## 2. Confirmed Defects & Root Causes Eliminated

1. **Unprotected Asynchronous Completions & Mid-Flight Record Switching (`useCmsRecordController.ts` + Editors):**
   - Previous handlers did not acquire a synchronous operation lock across confirmation & network boundaries, did not disable record/tab switching while busy, and unconditionally called `syncFromRecord(updated)` when an RPC finished—overwriting the currently selected record's form if selection changed mid-flight (`CHECK_6A_MIDFLIGHT_SWITCH_RACE`).
   - **Fix:** Added synchronous `activeOperation` locking (`CmsOperationContext`), `selectionGeneration` monotonic tokens, `onScopeDispose` unmount guards, immutable pre-confirm target capture, post-confirm & pre-dispatch target revalidation, strict response UUID verification (`TARGET_MISMATCH`), `isBusy` guards in `selectRecord` / tabs / `<fieldset :disabled="isBusy">`, and route-leave protection in `useUnsavedChanges.ts`.
2. **Volatile Selection State Resetting to First Record (`AdminExperiencePage.vue` & All Multi-Record Editors):**
   - `selectedId` previously lived only in component memory, resetting to `fetched[0]` (`Techgentsia`) on mount/refresh.
   - **Fix:** Created [`useAdminRecordSelection.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/composables/useAdminRecordSelection.ts) synchronizing validated `?record=<uuid>` (plus `?tab=...` on multi-tab modules), preserving unrelated query params, supporting browser Back/Forward, and refusing silent fallback to another editable record when a requested `?record=` UUID is invalid or absent (`requestedMissingId` alert).
3. **Implicit Dirty Auto-Save-Then-Publish & No-Op Publications:**
   - **Fix:** Replaced auto-save-then-publish with an explicit 5-state editorial workflow (`clean`, `unsaved`, `saved_draft`, `busy`, `conflict`), distinct **Revert unsaved edits** vs **Discard unpublished draft** controls, `hasPublishableChanges()` canonical JSON + publishable-metadata comparison blocking `v1 -> v2` no-op publications while allowing first publications, republications after unpublish/archive, and metadata-only updates.
4. **Ambiguous Confirmation Modals & Focus Hazards:**
   - **Fix:** Extended [`useConfirmDialog.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/composables/useConfirmDialog.ts) and [`AdminLayout.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/layouts/AdminLayout.vue) / [`AdmDialog.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/components/ui/AdmDialog.vue) with structured `metaRows` (Action, Record, Entity type, Shortened UUID, Version delta), inline field `diffs`, live-site `warningNote`, distinct non-generic button labels, and `@open-auto-focus` focusing the safe Cancel button first so Enter cannot accidentally trigger Publish/Discard/Delete.
5. **Missing Record Identity in Dashboard Activity & Snapshots:**
   - **Fix:** Updated [`adminDashboardService.ts`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/services/adminDashboardService.ts) with 1 batched `.in('id', ids)` resolution per referenced table (zero N+1 queries) + `snapshot_json` label extraction, and updated [`AdminDashboardPage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/pages/AdminDashboardPage.vue) to display record names, entity types, shortened UUIDs (with full ID tooltip), snapshot vs current name distinction, and exact timestamp tooltips without inventing names for unresolved/deleted records.
6. **Field Mapping Audit & Visual Separation:**
   - Audited all inputs across all 6 D.3 editors (`company`, `role`, `period`, `slugKey`, `description`, `highlights`, sections, metrics, tools, credentials, SEO, settings, social links): no cross-field binding defects found. Added Vue `useId()` deterministic `<label for>` association, stable record-scoped card/row keys, and clearer `Role Metadata` vs `Role Description & Visibility` separation in [`AdminExperiencePage.vue`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/src/admin/pages/AdminExperiencePage.vue).

---

## 3. Explicit 5-State Editorial Workflow Model

| State | Save Draft | Publish Changes | Revert / Discard | UI & Guard Behavior |
| :--- | :--- | :--- | :--- | :--- |
| **A — Clean & Published** | Disabled | Disabled | Disabled | Explicit `Clean · No pending draft` indicator; no-op publish blocked |
| **B — Unsaved Local Edits (`isDirty`)** | Enabled (when valid) | **Disabled** | **Revert unsaved edits** enabled | Explicit two-step lock; cannot publish until saved cleanly |
| **C — Saved Unpublished Draft** | Disabled | Enabled (when valid) | **Discard unpublished draft** enabled (when published snapshot exists) | Indicates live public site stays unchanged until Publish |
| **D — Mutation In Progress** | Disabled + Spinner | Disabled + Spinner | Disabled | Record rail, tabs, nav-leave, and `<fieldset>` inputs locked |
| **E — Conflict (`40001`) or Uncertain Network** | Blocked | Blocked | Blocked | Preserves local context, never auto-retries; requires **Reload & reconcile** |

---

## 4. Database-Level Limitation & Proposed Future Migration (Not Applied)

Frontend guards cannot serve as a database security boundary: `public.publish_content()` in [`008_publication_schema_integrity.sql`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/supabase/migrations/008_publication_schema_integrity.sql) currently increments `version` and inserts a new `content_revisions` + `admin_audit_logs` row even if a caller invokes `publish_content_guarded` directly with identical draft/published content & metadata. Migrations `001–008` remain intentionally unmodified.

### Proposed Server-Side Follow-Up (`009_noop_publish_guard.sql` — Draft Only, Pending Explicit Approval)
1. **Guard Check Inside `public.publish_content(p_table, p_id, p_note)`:** After row lock `FOR UPDATE`, reject with SQLSTATE `22023` (`No unpublished changes to publish`) when `status = 'published'`, `has_unpublished_changes = false`, `draft_data IS NOT DISTINCT FROM published_data`, `is_visible IS NOT DISTINCT FROM published_is_visible`, and all table-specific draft vs `published_*` metadata columns match (`sort_order`, `slug`, `route_key`, `section_key`, `kind`, `category_id`, `project_id`, `cover_media_id`, `media_asset_id`, `is_featured`, `is_home_selected`, `home_sort_order`).
2. **Idempotent Legitimate Cases:** Keep first publications (`status = 'draft'`, `published_data IS NULL`), republications after unpublish/archive (`status IS DISTINCT FROM 'published'`), and metadata-only updates fully allowed.
3. **Local Test Plan Before Hosted Rollout:** Extend `supabase/tests/m008_publication_schema_integrity.test.sql` with pgTAP/PLpgSQL assertions for (a) repeated clean `publish_content_guarded` raising `22023`, (b) initial draft publish succeeding, (c) unpublish -> republish with unchanged `draft_data` succeeding, and (d) visibility/order metadata publish succeeding; plus preflight/rollback scripts (`050`, `051`, `052`) leaving `008` intact until approved.

---

## 5. Regression Coverage & Verification Results

- **Mocked UI & Controller Regression Suite:** [`milestone_d_phase3_1_mutation_safety.test.mjs`](file:///Volumes/Delta/GIT%20Files/midhy-portfolio-v2/tests/milestone_d_phase3_1_mutation_safety.test.mjs) (`4` comprehensive multi-step test groups covering all `27` required scenarios: deferred async race guards, double-click locks, post-confirm target validation, two-step workflow, no-op publish prevention, conflict/network reconciliation, unmount safety, UUID persistence, invalid URL notice, release gate disabled, and batched dashboard attribution).
- **Full Node Suite:** `node --test tests/*.test.mjs supabase/tests/*.test.mjs` — `77/77` passed (`73` existing + `4` new Phase D.3.1 test groups; `0` failed, `0` skipped).
- **Static & Type Checks:** `npm run type-check` PASS (`0` errors); `npm run test:security` PASS (`0` warnings).
- **Production Build & Read-Only Gate:** `npm run build` PASS (`VITE_ENABLE_ADMIN_MUTATIONS=false` verified inside built chunk; zero `true` gate strings).
- **Hosted Anonymous Read-Only Check:** `14/14` `v_published_*` views `200 OK` (`97` rows), `hydratePortfolioContent` `source: "supabase"` with `validationIssues: []`, all `4/4` `experience_items` match static baseline (`canonicalMatch: true`), `0` test markers.
- **Headless Chrome Matrix:** `4/4` public routes (`1440px`) + `35/35` mocked-auth admin renders (`7` admin pages × `1440/1280/768/390/320px`) + dark theme + invalid `?record=` notice all passed with `0` horizontal overflow, `0` broken label associations, `0` broken images, and `0` console errors.

---

## 6. Proposed Controlled Hosted Retest Sequence (Pending Your Explicit Gate Approval)

1. Temporarily set `VITE_ENABLE_ADMIN_MUTATIONS=true` in `.env.local`, rebuild, and open `http://127.0.0.1:4173/admin/experience?record=3ba07614-ee2d-5681-b803-cdf71662a73d`.
2. Verify toolbar pill confirms `Rendeztech · 3ba07614…62a73d` and state is `Published / Clean` (Publish disabled).
3. Edit `Rendeztech` `description` cleanly (not `role`), verify `Publish changes` stays **disabled** while `Save draft` enables, click **Save draft**, and refresh the browser confirming `?record=3ba07614-ee2d-5681-b803-cdf71662a73d` stays selected on `Rendeztech` with `Saved unpublished draft`.
4. Verify live `/about` and `v_published_experience_items` remain untouched (`PUBLIC_CONTENT_ISOLATION`), then click **Discard unpublished draft**, verify confirmation dialog shows `Rendeztech · v1`, confirm **Discard unpublished draft**, and verify `/admin/dashboard` shows explicit `update_draft` and `discard_draft` events attributed to `Rendeztech · 3ba07614…62a73d` with `version = 1` unchanged.
5. Only after draft-discard audit verification passes, perform the natural-wording (`ran` -> `led`) Save Draft -> Publish -> verify -> restore baseline -> reset `VITE_ENABLE_ADMIN_MUTATIONS=false` sequence.
