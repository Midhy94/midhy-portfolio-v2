# Project context

Midhun M.'s editorial design portfolio and private CMS share one Vue 3 application. The public experience offers Personal and Works portals, case-study storytelling, an archive and a résumé. Preserve the existing typography, transitions, layout and portal switcher. The CMS supports independent content updates while keeping published pages stable during editing.

## Source map

- [Package manifest](../../package.json), [lockfile](../../package-lock.json) and [Vite configuration](../../vite.config.ts) describe TypeScript, Vue Router, SCSS, Vite, GSAP, Lenis, Motion, Lucide, Reka UI, Zod and Supabase JS. Use Node 24, with 24.23.0 used for milestone verification.
- [Router](../../src/router/index.ts) defines `/`, `/about`, `/work`, `/work/archive` and `/work/:slug`. Published Supabase hydration coexists with bundled fallback content in [the static catalog](../../src/data/staticContentCatalog.ts). See [frontend audit](FRONTEND_AUDIT.md) and [content mapping](CMS_CONTENT_MAPPING.md).
- Admin routes include login, MFA, dashboard, personal, experience, credentials, categories, projects, featured, skills, SEO and settings. [Admin layout](../../src/admin/layouts/AdminLayout.vue), [admin design system](ADMIN_DESIGN_SYSTEM.md) and [information architecture](ADMIN_INFORMATION_ARCHITECTURE.md) describe the isolated shell and controls.
- [Supabase client](../../src/lib/supabaseClient.ts) separates anonymous public reads from persistent admin auth. [Admin auth](../../src/admin/composables/useAdminAuth.ts) manages session restoration and TOTP. The router protects navigation. The database enforces the active owner allowlist and AAL2. Historical hosted configuration reports disabled public signup.
- [Admin content service](../../src/admin/services/adminContentService.ts), [record controller](../../src/admin/composables/useCmsRecordController.ts) and [release gate](../../src/admin/config/releaseGate.ts) implement guarded editor workflows. Save drafts explicitly, then publish. Use version and update timestamp tokens, preserve unrelated drafts, and write publication revisions and actor-attributed audits.

## Database and storage

The hosted Supabase project is historically documented in Mumbai (ap-south-1). PostgreSQL has 18 protected tables, including 13 editable CMS tables, the allowlist, media, résumés, revisions and audit logs. Anonymous hydration uses the 14 published views. Published metadata projections, restricted references and guarded writes protect published relationships. The historical service-role baseline grants reads to 17 tables, excluding the allowlist. See [schema](SUPABASE_DATABASE_SCHEMA.md), [security architecture](SECURITY_ARCHITECTURE.md) and [seed plan](CONTENT_MIGRATION_PLAN.md).

The four Storage buckets separate published images, draft images, published PDFs and draft PDFs. Draft buckets are private. Keep draft uploads separate from explicit promotion, preserve published references and protect active résumé assets. Image MIME types are PNG, JPEG, WebP and AVIF with a 5 MiB limit. Résumé PDFs have a 10 MiB limit. Bucket and metadata requirements live in [M001](../../supabase/migrations/001_initial_schema.sql) and [M003](../../supabase/migrations/003_storage_buckets_and_policies.sql).

## Migration and milestone history

All migrations below exist locally in [supabase/migrations](../../supabase/migrations). Hosted status is historical.

| Migration | Responsibility |
| --- | --- |
| 001 | Schema, snapshots, triggers and fail-closed security |
| 002 | RLS, admin authorization, published views and grants |
| 003 | Storage buckets, policies and reference protection |
| 004 | CMS lifecycle, revision, ordering, résumé and audit RPCs |
| 005 | Published view privilege correction |
| 006 | Service-role privilege correction |
| 007 | Core settings and personal-section lifecycle safeguards |
| 008 | Publication and relationship validation, guarded concurrency and locks |
| 009 | No-op publication protection |
| 010 | Portfolio creation and relationship safeguards, featured draft handoff and atomic publication |
| 011 | Atomic homepage draft and publication workflows under local review |

The roadmap records Milestones A–C for backend foundation, seed and public integration. D covers auth, dashboard, editors and publication safety. D.4 reports hosted M010 readiness and shipped Projects, Categories and Featured/Homepage interfaces under the disabled gate. D.4.4.1 has a historical v1 review package and newer partial corrections in HEAD. See the [roadmap](IMPLEMENTATION_ROADMAP.md) and [checkpoint](CURRENT_CHECKPOINT.md).

Preserve session restoration ordering, record identity when saves resolve after selection changes, explicit save before publish, no-op protection, full editor width and synchronized category labels. The homepage arrangement formerly published one project at a time. M011 moves that update into a single database transaction.

## Remaining scope

Complete M011 review corrections after operator approval. Archive Pins and Case Studies editors remain planned. Phase D.5 adds private draft uploads, explicit promotion, existing-media selection, cover replacement, galleries and chapter media, alt text, progress, preview, compression, bulk uploads and protected published references. After functional CMS completion, obtain the owner's dashboard references, refine the admin UI, verify regressions and security, and obtain release and deployment approval. See [next task](NEXT_TASK.md).
