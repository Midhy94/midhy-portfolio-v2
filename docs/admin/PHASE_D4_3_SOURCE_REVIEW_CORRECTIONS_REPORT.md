# D.4.3 independent review corrections

15 December 2026 · feature/admin · ef6e1111b01e78da1ab4b23833f0ad69c33c4fdd

`D4_3_CASE_STUDY_EDITOR_COMPLETE`. V1 operator verification passed 18/18. The completed V1 independent review returned `D4_3_SOURCE_REVIEW_CORRECTIONS_REQUIRED`. All 4/4 findings were corrected. The operator reported `D4_3_V2_INDEPENDENT_SOURCE_REVIEW_PASS` and passed 15/15 V2 manual checks. The independent reviewer performed targeted static source inspection and archive verification. Codex ran the application, database and browser checks below. The operator approved closure and a local commit only. D.4.5 Archive Manager is next for planning only.

## Closure evidence

Codex recorded 141/141 application tests, 39/39 editor tests, 25/25 database URL checks, 9/9 canonical studies with 26/26 chapters, 14/14 responsive checks, 18/18 public routes and zero new TypeScript diagnostics. The mutation gate remains false. The complete pre-closure diff matched the V2 patch. All 240 manifest payloads and both archive SHA256 values verified.

- V1 `81c426c586bb40f31cd3ed039d78ed68d9d883dd8a6e0578aa681b825855cf31`
- V2 `ada1a1d28ce0cfadbfbe3e81a7b3fdf2a7e7b081bfc7c93d8df51fec308a403b`

## Remaining limitations

The full application retains 41 historical TypeScript diagnostics and the build retains two Zod warnings. Hosted mutation testing remains deferred. D.5.1 Media Library owns uploads. Private preview exposes structured snapshots without reproducing the full public renderer. Public rendering of `statsHighlight` remains deferred. Dashboard beautification follows functional CMS and backend work once the operator supplies design references.

## Findings and changes

**A. Uncertain creation.** A warning previously allowed another attempt after a lost RPC response. The new useStudyCreation composable captures immutable project UUID and published slug before the first await. It synchronously excludes double submissions. The service distinguishes preflight errors and explicit server rejections from transport errors, malformed return metadata and any read-back failure after dispatch. An unexpected draft, parent, slug, visibility or existing ID also requires reconciliation. The page blocks creation and the shared controller checks an optional write lock at both eligibility and execution. No RPC arguments changed.

Reload requests exact counts for both inventories while uncertain. Partial, malformed, failed or ambiguous inventories keep the lock. Only a unique project association can select a study. A confirmed absence permits a manual retry subject to current eligibility and leaves unrelated selection alone. The lock is page-local. A fresh visit fetches inventories anew. A successful read is a point-in-time observation and cannot prove a timed-out transaction will never finish. There is no automatic retry or new idempotency contract.

**B. Delayed removal.** A reference check alone missed in-place reordering. CaseStudyField now captures the UI key, item, parent and component generation. The record and section key bind component lifetime to selection. Parent or value replacement, unmount and superseding actions invalidate the request. After confirmation removeStudyField resolves the current position by key, checks identity and minimum length, and updates the parallel keys and data together. Optional removals verify parent and value even for equal strings. Focus returns to a nearby summary or add control after removal. UI identifiers never enter the payload.

**C. Image URLs.** Prefix-only checks allowed previews and schema acceptance for invalid authorities. Both study fields in portfolioSchemas, CMS validation and AdmMediaUrlField now use the same studyImage predicate. M008 lines 197–298 require a dotted HTTPS authority, no user info, port 1–65535 if present, or a single-slash path without a colon in the first segment. Both reject forbidden characters and draft buckets. The browser additionally rejects surrounding whitespace, invalid browser URLs, DNS labels over 63 characters, malformed escapes, decoded controls, backslashes, disguised local schemes and encoded private buckets. Encoded spaces in paths remain possible. There is no preview exception for study images. Unrelated public route schemas retain their existing rules. No database blocker or migration change.

**D. Behavioral coverage.** The focused suite adds 19 tests to V1's 20. A1–A8 exercise lost response, blocked retry and controller writes, failed/truncated reload, association, verified absence, definitive rejection, unexpected response and simultaneous requests. A further test covers confirmed creation and mismatched read-back. B1–B7 exercise reorder, missing keys, disposal, optional replacement, cancellation, minimum size and equal values. C1–C3 cover both study fields, preview eligibility and canonical content. A disposable local PG16 instance ran the original M008 UTF-16 and two URL functions against all 25 fixtures. All database outcomes matched including intentional stricter client cases. Only these pure functions were tested. No hosted SQL or database writes.

## Codex verification for V2

Node v24.23.0 ran commands sequentially. The preview and local environment stayed locked. Only isolated test harnesses exercise write paths with mock clients.

| Command | Exit | Seconds | Result |
|---|---:|---:|---|
| npm run type-check | 0 | 0.506 | Root script |
| npm run test:security | 0 | 1.348 | 5 passed, zero warnings and high/critical issues |
| node --test --test-timeout=30000 tests/*.test.mjs supabase/tests/*.test.mjs | 0 | 6.634 | 141 passed including the existing 122 |
| npm run build | 0 | 6.689 | Two existing Zod annotation warnings |
| vue-tsc -p tsconfig.app.json --noEmit --pretty false with isolated build info | 2 | 7.859 | 41 existing diagnostics, zero new |
| node --test --test-timeout=30000 tests/milestone_d_phase4_3_case_studies.test.mjs | 0 | 4.934 | 39 passed |

Both successful suites had zero failures, skips, cancellations and todos. Initial sandbox runs exited 1 for the dependency audit (0.774 s) and loopback harness (6.552 s, 139 passed and two listen EPERM failures). Retries with registry and loopback access passed. The supplemental check exited 2 before edits as well. Its full log is byte-identical, including all 41 occurrences, locations and messages. See evidence/diagnostics.json. The historical TypeScript debt remains. The release flag is false in .env.local, .env.example and the new production bundle.

### Content and public checks

All nine controller snapshots round-tripped exactly including optional omissions and anchors. Unchanged drafts stayed clean and could not publish. No canonical source, metadata, public component, stylesheet or hosted data was edited.

| Canonical slug | Chapters |
|---|---:|
| payment-platform | 5 |
| product-design-system | 4 |
| hospitality-booking-flow | 4 |
| this-portfolio | 3 |
| marketing-website | 2 |
| crypto-wallet-vault | 2 |
| clinical-telemetry-dashboard | 2 |
| ai-workflow-canvas | 2 |
| tokens-studio-cli | 2 |

Anonymous GETs returned 97 rows across 14 published views, including 9 projects, 9 studies with 26 chapters, 22 archive pins and one active résumé. Four storage URLs were directly referenced. Separate GETs for all six canonical seed paths returned 200 for five images and one PDF. Featured remains payment-platform. Homepage order remains payment-platform, product-design-system, hospitality-booking-flow, this-portfolio. Chrome rendered all expected chapter anchors on nine production preview routes at 1440 and 390 px (18/18), with zero horizontal overflow and console errors.

### Admin verification

Chrome used a temporary local copy of the editor and layout with a synthetic AAL2 state, mock client and injected pending intent after initial load. No real owner session. Node tests exercised the network fault path independently. Both themes passed at 1920, 1440, 1280, 1024, 768, 390 and 320 px. All 14 runs checked messaging, reload and matching selection, switching projects, keyboard chapter expansion, duplication, movement, cancel and confirm, summary focus, optional cover editing and removal. Four invalid inputs per viewport produced no thumbnails or image requests. No horizontal overflow or console errors. The evidence folder includes 28 screenshots and browser logs.

## Completed operator retest

1. Open the [production preview](http://127.0.0.1:4173/admin/case-studies), authenticate with owner TOTP and verify safe mode. Keep writes off.
2. Verify all nine records, search, mobile selection and reload. Confirm all current parent projects are occupied.
3. Using local edits only, duplicate and move a chapter with the keyboard. Cancel removal, then confirm it. Check remaining anchors and focus. Test optional cover removal and invalid URL suppression.
4. Revert local edits and compare public pages in both themes. Review fault cases using isolated tests only.
5. Record the independent review verdict and the operator’s approval.

## Historical V2 working tree before closure

All changes are unstaged. 14 modified tracked files and 10 new implementation or documentation files. All 15 earlier ZIPs remain untracked. V2 is the sixteenth. No staging, commit, push, merge, deployment or hosted write.

### Modified

- `docs/admin/AGENT_HANDOVER.md`
- `docs/admin/CURRENT_CHECKPOINT.md`
- `docs/admin/DECISION_LOG.md`
- `docs/admin/IMPLEMENTATION_ROADMAP.md`
- `docs/admin/NEXT_TASK.md`
- `docs/admin/PROJECT_CONTEXT.md`
- `src/admin/components/editors/AdmMediaUrlField.vue`
- `src/admin/composables/useAdminRecordSelection.ts`
- `src/admin/composables/useCmsRecordController.ts`
- `src/admin/layouts/AdminLayout.vue`
- `src/admin/services/adminContentService.ts`
- `src/router/index.ts`
- `src/schemas/portfolioSchemas.ts`
- `tests/milestone_d_phase4_1_projects_manager.test.mjs`

### New

- `docs/admin/PHASE_D4_3_CASE_STUDY_EDITOR_REPORT.md`
- `docs/admin/PHASE_D4_3_SOURCE_REVIEW_CORRECTIONS_REPORT.md`
- `src/admin/components/editors/CaseStudyField.vue`
- `src/admin/composables/useStudyCreation.ts`
- `src/admin/pages/AdminCaseStudiesPage.vue`
- `src/admin/utils/caseStudyEditor.ts`
- `src/schemas/studyImage.ts`
- `tests/milestone_d_phase4_3_case_studies.test.mjs`
- `tests/portfolioHarness.mjs`
- `tests/studyImageCases.mjs`
