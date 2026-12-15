# D.4.3 Case Study Editor review

`D4_3_CASE_STUDY_EDITOR_COMPLETE`. The independent V2 review passed after all four corrections. The operator passed 15/15 V2 checks. See the [closure evidence](PHASE_D4_3_SOURCE_REVIEW_CORRECTIONS_REPORT.md). D.4.5 Archive Manager is approved for planning only. V1 operator verification passed 18/18. The implementation and original verification below describe the pre-correction review package based on `ef6e111`. The V2 report supersedes the historical Git scope.

## Source and data contract

[CaseStudyPage](../../src/pages/CaseStudyPage.vue) resolves the project and detailed narrative separately. The heading, subtitle, project summary, theme and next project remain project-owned. The short project case study and drawer are separate from [DetailedCaseStudy](../../src/types/portfolio.ts). The [static catalog](../../src/data/caseStudies.ts) includes slug. [Hydration](../../src/services/portfolioService.ts) validates each public row through [publishedCaseStudyRowSchema](../../src/schemas/portfolioSchemas.ts), checks project and slug membership and indexes the result by slug. Editing never writes the fallback catalog.

M001 defines one unique, non-null project FK with restricted deletion, separate unique slug columns, visibility and JSONB snapshots. M002 exposes the security-invoker published view. M003 separates media buckets. M004–007 supply workflows, privileges and safeguards. M008 validates published content and dependencies and defines guarded lifecycle entry points. M009 compares saved and published values for no-op detection. M010 provides guarded creation and save, restricts DML and protects relationships. M011 retains the case study branch of publication. No migration or separate chapter table is needed.

### Field mapping

Every path below is relative to both `case_studies.draft_data` and `case_studies.published_data` and appears under `v_published_case_studies.data` when live. TypeScript keys, Zod paths, editor bindings and JSON names are identical. A question mark denotes an optional property. Ranges are inclusive string lengths unless marked numeric. Lists retain order and may be empty unless a minimum is listed.

| Form and public consumer | TypeScript structure and JSON path | Validation and control |
| --- | --- | --- |
| Overview and page facts | CaseStudyFacts · facts.role, methods, platform, timeline | Strings 2–140, 2–220, 2–160, 2–80. Methods remains one string. |
| Cover and CaseStudyCoverMockup | CaseStudyCover · cover.caption, heroImage?, heroAlt? | Caption 2–220, safe image URL 1–600, alt 0–220. Public hero falls back to panels, alt to caption. |
| Cover screens | CaseStudyCoverScreen · cover.leftPanel, centerPanel, rightPanel | Each has badge 1–80, title 1–120, subtitle 1–160, highlight 1–80 and items[]. Each row has label and value 1–80 and accent? boolean. |
| Outcomes band | outcomes[] | At least one object with value 1–40, label 2–120 and context? 0–240. |
| Chapters and sticky navigation | CaseStudyChapter · chapters[] | At least one. id 1–80 lowercase letters, digits and hyphens, unique and excluding outcomes and reflection. navLabel and eyebrow 1–80, title 1–180, paragraphs[] at least one string 2–1200. |
| Chapter callout and research | turnCallout?, insights?[] | Text 0–400 and ordered strings 2–400. |
| Chapter statistics | statsHighlight?[] | value 1–40, label 1–120. Supported by the schema. The current public page has no statistics block. |
| Chapter comparison | comparison? · pair of CaseStudyComparisonCol | Two fixed columns. Each has badge 1–60, title 1–120, points[] at least one string 2–260, tone? muted or accent. |
| CaseStudyJourneyMap | journey? · subtitle and stages[] of CaseStudyJourneyStage | Subtitle 2–240 and at least one stage. step 1–16, stage and mood 1–80, numeric sentiment −1 through 1 with arbitrary step, frictionType decision, reliability or clarity. goal, friction, action and opportunity 2–300, touchpoint 2–160. |
| Chapter decisions | decisions?[] · CaseStudyDecisionBlock | num? 0–16, title 1–160, detail 2–500, impact? 0–260. |
| CaseStudyMediaGallery | media? · CaseStudyMediaBlock with layout and items[] of CaseStudyMediaItem | Layout full, two-up or three-up. src safe image URL 1–600, alt 1–220, caption? 0–220. tag? Wireframe, App Screen, User Flow, Final UI, Prototype or Design System. aspect? 16/10, 4/3, 3/4, 9/16 or auto. |
| Chapter deliverables | deliverables?[] | Strings 1–180. |
| Reflection section | reflection.quote, reflection.closingNote | Both multiline strings 5–500. |

Row metadata stays outside both payloads. Overview binds slug to slug and published_slug (2–100 lowercase letters, digits and hyphens), and visibility to is_visible and published_is_visible. The view returns published_slug as slug. The row UUID, immutable project_id, version, timestamps, status and saved-change flag drive selection, the rail and operation context. There is no published_project_id for studies. The no-op check now skips the archive-specific project comparison for this table.

## Editing and safety

The lazy [page](../../src/admin/pages/AdminCaseStudiesPage.vue) uses the existing guarded layout, active owner allowlist and TOTP AAL2. The searchable rail shares the UUID selection composable. Strict mode rejects blank, repeated, invalid and unavailable record requests. The editor preserves unrelated parameters. A single controller owns all fields. [CaseStudyField](../../src/admin/components/editors/CaseStudyField.vue) traverses the Zod shape for inputs, enum selectors, optional fields, lists and tuples. Separate keys follow moved controls, including equal strings. Chapter duplication deep-copies the current content and picks an unused anchor. Removing a chapter requires confirmation. Validation reports nested paths. The raw clone is retained, including extensions, optional omissions and unmodified URLs.

Only visible published projects with a free project ID and available published slug are offered for creation. Archived rows still reserve identities. This is a conservative editor policy. M010 creation checks parent existence and slug syntax, and publication enforces matching visible published parent state. Existing studies have no reassignment field. New drafts start hidden with editable starter text because the creation service validates complete content. Replace it before publication. All nine current parents are occupied.

The shared service calls create_content_draft_guarded with project_id, slug and visibility in p_extra. Existing records use save_draft_guarded, discard_draft_guarded, publish_content_guarded, unpublish_content_guarded, archive_content_guarded and delete_content_guarded. UUID, expected version and updated_at travel with existing-record writes. The controller captures the operation, rejects duplicate actions, protects unsaved edits, compares saved content for publication and honors database dependency failures. Confirmation includes slug, full record and project UUIDs, expected version and saved diffs. Reconcile conflicts or interrupted responses by explicitly reloading and inspecting the record. V2 requires inventory reconciliation for ambiguous creation errors. Definitive rejections allow correction. No automatic retries.

The Preview tab shows local, saved and published snapshots in collapsible sections with escaped structured JSON. Diff & Preview uses the existing private comparison dialog. No public draft route or browser persistence was added. AdmMediaUrlField offers published images and local or HTTPS paths. Unsafe URLs and private bucket references fail validation. D.5.1 retains uploads, promotion, optimization and storage work.

## Evidence

| Canonical slug | Chapters | Controller load, JSON serialization, unchanged dirty state and no-op protection |
| --- | ---: | --- |
| payment-platform | 5 | Passed |
| product-design-system | 4 | Passed |
| hospitality-booking-flow | 4 | Passed |
| this-portfolio | 3 | Passed |
| marketing-website | 2 | Passed |
| crypto-wallet-vault | 2 | Passed |
| clinical-telemetry-dashboard | 2 | Passed |
| ai-workflow-canvas | 2 | Passed |
| tokens-studio-cli | 2 | Passed |

Node v24.23.0 ran these checks sequentially with the mutation gate disabled. Only isolated test bundles substitute an enabled gate with a mocked client.

| Command | Exit | Wall time | Result |
| --- | ---: | ---: | --- |
| `npm run type-check` | 0 | 0.462 s | Root script passed |
| `npm run test:security` | 0 | 1.144 s | Five checks passed, zero warnings, no high or critical dependency issues |
| `node --test --test-timeout=30000 tests/*.test.mjs supabase/tests/*.test.mjs` | 0 | 6.296 s | 122 passed, 0 failed, skipped or cancelled. Includes 102 existing and 20 new tests. |
| `npm run build` | 0 | 5.966 s | Two known Zod annotation warnings in util.js and regexes.js |

The root TypeScript script does not exercise the full app project. Supplemental `vue-tsc -p tsconfig.app.json --noEmit` exited 2 with 41 diagnostics. The same check against an isolated HEAD source copy exited 2 with 47. Comparing messages without line positions found no added diagnostics. Existing project-wide type debt remains outside this milestone.

Production entry changed from 180.54 to 181.09 kB (64.52 to 64.67 kB gzip). Shared Zod changed from 95.94 to 96.01 kB. The lazy editor adds 17.50 kB JS and 2.45 kB CSS (6.50 and 0.82 kB gzip). No admin UI preload appeared in index.html. Both environment files and the compiled production gate read false with no enabling environment override.

[Regression tests](../../tests/milestone_d_phase4_3_case_studies.test.mjs) exercise the controller, service and selection with a shared isolated harness. Coverage includes stale responses, dirty cancellation, interrupted writes, conflicts, confirmation, version tokens, creation eligibility, lifecycle RPC names, optional structures, reserved anchors, journey and tuple limits and URL safety. Database behavior was unchanged. These are mocked workflow checks, not live writes or a fresh PostgreSQL integration run.

Chrome used isolated mocked AAL2, synthetic admin rows built from published data and intercepted remote requests. Light and dark screenshots were inspected at 1920, 1440, 1280, 1024, 768, 390 and 320 px. All 14 combinations reported zero horizontal overflow across six tabs. Checks included all nine inventories, keyboard expansion and reordering, duplicate and confirmed removal, canceling navigation with edits, mobile selection, refresh, invalid UUID, retained parameters, nested media and optional blocks. No application errors were observed. Dashboard, Personal, Experience, Skills, Credentials, SEO, Settings, Categories, Projects and Featured opened with expected headings. These were smoke tests. The unauthenticated route redirected to login with its return path.

Anonymous GET requests returned HTTP 200 on all 14 views. Counts were settings 1, social links 3, SEO 6, personal sections 11, metrics 4, experience 4, capabilities 4, tools 4, credentials 15, categories 5, projects 9, studies 9, pins 22 and active résumé 1. Total 97. The actual hydration service returned supabase, zero issues and no fallback. The five published images and active résumé all returned HTTP 200. Two historical résumé fixture metadata rows were excluded from the production count. Featured remained payment-platform. Homepage order remained payment-platform, product-design-system, hospitality-booking-flow and this-portfolio. All nine /work/<slug> pages rendered their chapter anchors at 1440 and 390 px with zero horizontal overflow or console errors. Public components, data and styles are unchanged.

## Operator checklist

The operator confirmed 18/18 PASS across the grouped steps below. The automated browser evidence covers 14/14 responsive combinations and 18/18 public route checks separately.

1. Open [Portfolio Studio](http://127.0.0.1:4173/admin/case-studies) with the real owner account and complete TOTP. Verify the safe-mode banner and disabled writes.
2. Check all nine records, search, status filters, project titles and the empty creation eligibility message. Refresh a selected record. Try an invalid record URL and recover by choosing a study.
3. Inspect payment-platform across all tabs. Change a local field, switch tabs, compare all three private snapshots and open Diff & Preview.
4. Duplicate and reorder a chapter by keyboard. Check duplicate IDs, tuple columns, sentiment limits, optional fields and image selection. Cancel removal, then confirm a local removal.
5. Cancel a record switch, verify the changes remain, then revert local edits. Check light and dark mobile controls. Verify the [public page](http://127.0.0.1:4173/work/payment-platform) remains unchanged.
6. Record findings for independent review. Leave mutations disabled. Do not advance to Archive Manager before explicit approval.

## Historical V1 Git scope

No files deleted. The exact proposed staging scope comprises the following paths. Leave all 14 earlier review archives and the D.4.3 review package untracked. Suggested subject is `feat(admin): implement structured case study editor`.

### Modified

- `docs/admin/AGENT_HANDOVER.md`
- `docs/admin/CURRENT_CHECKPOINT.md`
- `docs/admin/DECISION_LOG.md`
- `docs/admin/IMPLEMENTATION_ROADMAP.md`
- `docs/admin/NEXT_TASK.md`
- `docs/admin/PROJECT_CONTEXT.md`
- `src/admin/composables/useAdminRecordSelection.ts`
- `src/admin/composables/useCmsRecordController.ts`
- `src/admin/layouts/AdminLayout.vue`
- `src/admin/services/adminContentService.ts`
- `src/router/index.ts`
- `tests/milestone_d_phase4_1_projects_manager.test.mjs`

### New

- `docs/admin/PHASE_D4_3_CASE_STUDY_EDITOR_REPORT.md`
- `src/admin/components/editors/CaseStudyField.vue`
- `src/admin/pages/AdminCaseStudiesPage.vue`
- `src/admin/utils/caseStudyEditor.ts`
- `tests/milestone_d_phase4_3_case_studies.test.mjs`
- `tests/portfolioHarness.mjs`
