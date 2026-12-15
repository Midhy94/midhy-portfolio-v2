# Next task

`D4_3_CASE_STUDY_EDITOR_COMPLETE`. The independent V2 review passed after all four corrections. The operator passed 15/15 V2 checks. See the [closure evidence](PHASE_D4_3_SOURCE_REVIEW_CORRECTIONS_REPORT.md). D.4.5 Archive Manager is approved for planning only. Stop at the local checkpoint until the operator authorizes a push. Do not begin implementation without separate approval.

Stage 8 is complete. The operator passed all 10 manual checks with the actual hosted owner account and TOTP. See the [Stage 8 verification record](PHASE_D4_4_1_SOURCE_REVIEW_CORRECTIONS_REPORT.md#stage-8-hosted-verification-and-application-checkpoint) for verification evidence and the operator’s manual browser results. Keep hosted CMS mutations disabled.

## Remaining milestone order

1. D.4.5 Archive Manager.
2. D.4.6 Integrated portfolio manager verification.
3. D.5.1 Media Library and image uploads.
4. D.5.2 Résumé management.
5. D.5.3 Revision history and restoration.
6. D.5.4 Audit management.
7. Dedicated dashboard UI beautification.
8. Milestone E final QA and deployment.

D.5.1 must support direct uploads in project and case study editors, drag-and-drop, multiple case study images, upload progress and previews, alt text, ordering, safe replacement, private draft storage, controlled public promotion, protected deletion and image optimization.

After functional CMS and backend work, pause and ask the operator for dashboard design references and visual suggestions. Begin dashboard refinement after receiving them. Preserve security, backend behavior, CMS workflows and publication safeguards.

## Historical V3 review instructions

Review `stage8-m011-homepage-workflows-review-v3.zip`. Confirm the focused guard change, targeted test, packaged PostgreSQL and application evidence, and both SHA-256 values. The v3 correction is locally verified. Hosted SQL, the mutation release gate, and later milestones require separate authorization. See the [final correction report](PHASE_D4_4_1_SOURCE_REVIEW_CORRECTIONS_REPORT.md) and the operator guide inside the archive.

## Original review checklist

The following entries record the intake assessment and planned work. The correction report records the executed results.

## Seven findings

| # | Original v1 finding | Current source assessment and remaining work |
| --- | --- | --- |
| 1 | Draft save incremented publication version without a revision. | The current draft RPC omits publication version, timestamp, data and projection updates and writes draft audit entries. Verify update timestamps advance, publication state is preserved and revision count stays constant. |
| 2 | Nullable expected IDs bypassed complete draft validation. | Current JSONB expectation is mandatory, rejects NULL and accepts explicit `[]`. It includes ordered IDs and sort values and compares state under the graph and row locks. Verify empty, malformed and stale inputs, and update the frontend caller. |
| 3 | Publication compared published IDs and tokens without enforcing the complete saved draft. | Current SQL compares expected saved draft, expected published arrangement, requested arrangement and affected tokens under locks. Verify outside-set additions fail with `40001` and unrelated drafts survive. Frontend wiring is incomplete. |
| 4 | No-op detection included draft-only metadata differences. | Current SQL compares published selection and order after stale checks and has separate draft-save behavior. Verify stale precedence and zero changes to rows, revisions or audit for no-op publication. |
| 5 | v1 had four races. | The current runner adds draft save, generic publish, unpublish, delete, actual featured publish and out-of-set draft additions. Parallel `psql` starts alone do not guarantee overlap. The last case races two draft saves. Add controlled overlap and the publication-versus-outside-addition case. Assert exact losing outcomes, revisions, audit, no partial state, no lost updates and no deadlocks. |
| 6 | v1 fingerprints serialized selected columns. | Queries 070/071 now use ordered, NULL-safe full-row JSONB across 13 CMS tables, media, résumés, revisions, non-session audits and relevant storage objects, plus featured/homepage and a combined hash. Check equivalent canonical inputs and stable serialization against M010, then execute baseline, apply, postflight, rollback and reapply comparisons. |
| 7 | v1 postflight checks were limited. | Query 071 expands signatures, definition markers, SECURITY DEFINER, search path, owner, ACLs and RLS checks. Its DML/projection checks cover a subset, and its table privilege predicates use `'public'` as a role argument. Verify and correct PUBLIC pseudo-role handling using catalog ACLs. Complete service-role read-only, named 18-table RLS, full relevant table/column privilege, protected projection and published-view checks. Validate real AAL2 and denial behavior. |

Primary sources are [Migration 011](../../supabase/migrations/011_atomic_homepage_workflows.sql), [Stage 8 queries 070–072](../../supabase/operations/stage8_m011_validation), [M010 fingerprint precedent](../../supabase/operations/stage7_m010_validation), [M011 SQL tests](../../supabase/tests/m011_homepage_workflows.test.sql) and [race runner](../../supabase/tests/m011_homepage_concurrency_tests.mjs). Include [023 permission baseline](../../supabase/operations/stage3_seed/023_post_seed_permission_verification.sql) and [055 content integrity](../../supabase/operations/stage6_m009_validation/055_post_seed_content_integrity_verification.sql).

## Integration and verification

- Align [admin service](../../src/admin/services/adminContentService.ts) and [Featured page](../../src/admin/pages/AdminFeaturedPage.vue) with the JSONB RPC signatures. The current client sends the old ID-array parameter names. Use complete saved draft and published snapshots, affected tokens, explicit draft save before publish, and no automatic mutation retry. Update the [frontend regression tests](../../tests/milestone_d_phase4_4_featured_homepage_manager.test.mjs), which still match v1.
- Verify first-time project publication, eligibility, empty arrangement fallback, unrelated draft preservation, correct revision metadata, correct audit actor and action, absence of duplicate audit events, generic publish bypass protection and ordinary project lifecycle compatibility. Confirm the release gate blocks the workflow in the UI and service.
- On disposable PG16 use ordered migrations, canonical fixtures and actual independent connections. Compare preflight/postflight fingerprints, prove rollback function body and ACL parity with M010, check absence of unexpected overloads, reapply and rerun critical behaviors. Use the existing [tests and compatibility harness](../../supabase/tests).
- Run type-check, security audit, bounded Node tests and build sequentially on Node 24. Record actual outputs, counts, exits and durations. Verify the compiled flag is false. Follow the repository visual verification matrix when admin UI changes.
- Provide `stage8-m011-homepage-workflows-review-v2.zip` with the corrected source, operations SQL, tests, relevant docs, operator guide, manifest and checksums. Preserve v1. Report `D4_4_1_M011_SOURCE_REVIEW_CORRECTIONS_COMPLETE` only after implementation and all required verification. Stop for independent source review and operator approval.
