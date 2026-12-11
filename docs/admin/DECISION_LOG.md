# Decision log

Dates are omitted where the project record gives no confirmed decision date.

| Decision | Rationale and evidence |
| --- | --- |
| Single Vue application with an isolated admin layout | Reuse the existing build and routing while preserving the public portfolio and keeping admin styling and navigation scoped. [Router](../../src/router/index.ts), [admin layout](../../src/admin/layouts/AdminLayout.vue) |
| Supabase with separate anonymous and admin clients | Keep public hydration independent of admin session lifecycle. [Client configuration](../../src/lib/supabaseClient.ts), [schema](SUPABASE_DATABASE_SCHEMA.md) |
| Active owner allowlist, TOTP AAL2, RLS and guarded RPCs | Authorization belongs at the database boundary. Public hydration uses published projections. [Security architecture](SECURITY_ARCHITECTURE.md), [M002](../../supabase/migrations/002_rls_policies_and_views.sql) |
| Explicit draft save followed by publish | Keep edits private and give the operator control of publication. Version and update-time tokens reject stale requests. [Mutation safety](PHASE_D3_1_MUTATION_SAFETY_REPORT.md), [M008](../../supabase/migrations/008_publication_schema_integrity.sql) |
| Reject ineffective publication | Preserve revision lineage, versions, timestamps and audit history. [M009](../../supabase/migrations/009_noop_publish_guard.sql) |
| Atomic multi-record workflows | Publish featured handoffs and homepage arrangements consistently across affected projects. M010 and M011 are hosted. M011 received independent V3 approval and passed hosted structural verification. [Readiness report](PHASE_D4_0_DATABASE_AND_SERVICE_READINESS_REPORT.md), [next task](NEXT_TASK.md) |
| Private draft media and explicit promotion | Protect draft identity and preserve assets referenced by live content and active résumés. [M003](../../supabase/migrations/003_storage_buckets_and_policies.sql), [security architecture](SECURITY_ARCHITECTURE.md) |
| Functional CMS first, then dashboard refinement | Stabilize authorization and workflows before visual changes. The owner supplies references for a dedicated refinement phase before final verification and controlled release. [Roadmap](IMPLEMENTATION_ROADMAP.md) |
| Conventional commits and separate Git approvals | Use `<type>(<scope>): <imperative description>` with the supported types, subject quality and optional rationale body defined in the handover. Review branch, upstream, staged and unstaged changes, artifacts, secrets, tests and gate before recommending a checkpoint. Stage explicit approved paths and supply executable verification and commit commands. Give push commands separately after authorization. Report executed checkpoint details, preserve history and obtain approval for hooks, merge or deployment. [Git checkpoint procedure](AGENT_HANDOVER.md#git-checkpoints) |

Stage 8 keeps the release gate disabled after hosted M011 structural verification. Hosted mutation testing remains deferred. [Stage 8 verification record](PHASE_D4_4_1_SOURCE_REVIEW_CORRECTIONS_REPORT.md#stage-8-hosted-verification-and-application-checkpoint).
