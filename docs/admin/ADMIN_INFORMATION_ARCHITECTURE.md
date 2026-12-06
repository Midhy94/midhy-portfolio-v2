# Phase 3 & 6 — Backoffice Information Architecture & CMS Workflows

## 1. Architectural Separation & Zero Public Leakage

To guarantee **zero visual, CSS, bundle, or scroll regression** on the public portfolio (`PersonalPage`, `WorksPage`, `CaseStudyPage`, `WorkArchivePage`, `AboutCareerPage`), the backoffice enforces hard architectural isolation across three layers:

1. **Dual-Layout Routing Root (`App.vue`)**:
   - Inspect `route.meta.layout === 'admin'` in `App.vue`.
   - When `isAdminRoute` is `true`, `App.vue` bypasses mounting `<PageLoader>`, `<CurtainsWipe>`, `<GlowCursor>`, `<SiteHeader>`, and `<SiteFooter>`, rendering only `<RouterView />` cleanly wrapped inside `AdminShell.vue` (or bare `AuthLayout.vue` on `/admin/login`).
   - **Scroll Isolation**: `useSmoothScroll()` (Lenis) only initializes when navigating to non-admin routes and explicitly destroys/pauses its GSAP RAF loop on entering `/admin/*` so admin data tables, sticky editors, and code/chapter builders scroll natively.
   - **Portal Guard Bypass (`router/index.ts`)**: `beforeEach` skips `useCurtainsWipe()` whenever `from.path.startsWith('/admin')` or `to.path.startsWith('/admin')`.
2. **Dynamic Code-Splitting (Lazy Chunks)**:
   - Every `/admin/*` route uses Vite dynamic `() => import('@/admin/...')`. Public portfolio visitors download **0 KB** of admin UI, Supabase write helpers, rich-text editors, or auth components.
3. **Scoped CSS Reset & Token Boundary**:
   - Global unlayered CSS rules in `src/styles/_global.scss` (notably `button { border-radius: 9999px; background: none; }` and `#F6F5F2` body canvas) must **not** leak into admin components.
   - Public layout classes move cleanly under `.portfolio-shell` (or reset explicitly at `.admin-shell { ... }` root boundary using explicit CSS custom property tokens `--adm-*` isolated cleanly from `--color-*`).

---

## 2. Admin Route Map & Module Boundaries

| Route Path | View Module | Auth Required | Purpose & Primary Actions |
|---|---|---|---|
| `/admin` | Redirect | — | Redirects to `/admin/dashboard` (if authenticated) or `/admin/login`. |
| `/admin/login` | `AdminLoginPage.vue` | Public (unauth only) | Email + password / Magic Link + MFA TOTP verification screen; zero signup link. |
| `/admin/dashboard` | `AdminDashboardPage.vue` | Admin | Operational overview: draft vs published counts, last deploy/publish activity, recent audit entries, quick launch links. |
| `/admin/personal` | `AdminPersonalPage.vue` | Admin | Section-by-section editor for Hero, Statement, Who I Am (`identity` frames & badges), Design Philosophy (+ principle images), Deliverables Legacy & Marquee, About Intro & Narrative, Section Visibility toggles. |
| `/admin/projects` | `AdminProjectsPage.vue` | Admin | Full CRUD & reorder table for `projects` (`featured`, `is_home_selected`, `projects gallery`) + `archive_pins` & categories. Draft/Publish status control per item. |
| `/admin/case-studies` | `AdminCaseStudiesPage.vue` + `/admin/case-studies/:slug` | Admin | Dedicated workspace matching `CaseStudyPage` chapters: edit 4-column facts, 3-panel/photo Cover, Outcomes, drag-ordered Chapters, Insights, Before/After comparison, SVG Journey Map stages, Decisions, Media Gallery slots, and Live Preview drawer/tab. |
| `/admin/experience` | `AdminExperiencePage.vue` | Admin | Ordered CRUD for Career Timeline roles (`experience_items`), Highlights chips, Education (`education_items`), Certifications (`certifications`), Achievements (`achievements`), and Languages (`languages`). |
| `/admin/skills` | `AdminSkillsPage.vue` | Admin | Ordered CRUD for `capability_groups` (`01..04`) and `tool_categories` (4 columns: Design, Web & Systems, Primary AI Tools, AI Ecosystem) + `hero_pillars` / `impact_metrics`. |
| `/admin/media` | `AdminMediaPage.vue` | Admin | Supabase Storage media manager: drag-and-drop upload, alt-text metadata editing, usage reference counter (`used in 2 case studies`), orphan cleanup check, safe deletion protection. |
| `/admin/resume` | `AdminResumePage.vue` | Admin | Résumé PDF uploader (`Midhun_M_Resume.pdf` / versioned snapshots), active PDF selector, inline PDF preview, rollback to prior versions. |
| `/admin/seo` | `AdminSeoPage.vue` | Admin | Per-route `<title>`, meta description, OG preview card, and `noindex` switches (`/`, `/about`, `/work`, `/work/archive`, `/work/:slug`). |
| `/admin/settings` | `AdminSettingsPage.vue` | Admin | Global Identity & Contact (`availability`, email, phone, location), Social Links (`LinkedIn`, `Behance`, `Dribbble`), Footer copy per mode, Security / Active Sessions / MFA & Audit Log viewer. |

*Note on Navigation Hygiene*: To keep the sidebar focused without overwhelming a single administrator, top-level navigation organizes routes into 4 logical groups:
- **Overview**: Dashboard
- **Content**: Personal Sections, Career & Credentials, Skills & Tools
- **Work**: Projects & Archive, Case Studies
- **Assets & System**: Media Library, Résumé PDF, SEO, Settings

---

## 3. Source Code Folder Structure (`src/admin/`)

Keep all admin concerns strictly isolated under `src/admin/` plus thin public data-provider adapters in `src/services/`:

```text
src/
├── lib/
│   └── supabaseClient.ts                # Single initialized browser client (`VITE_SUPABASE_PUBLISHABLE_KEY` ONLY)
├── services/                            # Shared public-read + admin-write data contracts
│   ├── portfolioService.ts              # Reads published CMS content (with static TS fallback)
│   └── seoService.ts                    # Updates route title & meta tags dynamically
├── admin/
│   ├── layouts/
│   │   ├── AdminLayout.vue              # Collapsible sidebar, command bar/search, top breadcrumbs, theme toggle
│   │   └── AuthLayout.vue               # Minimal centered card shell for /admin/login
│   ├── components/
│   │   ├── ui/                          # Local Shadcn-inspired accessible monochrome primitives
│   │   ├── navigation/                  # AdminSidebar, AdminHeader, UnsavedBanner
│   │   ├── editors/                     # StatementTokenEditor, ChapterBlockBuilder, JourneyStageEditor, ComparisonEditor, MetricListEditor
│   │   └── media/                       # MediaPickerModal, FileDropzone, ImageFocalPointPicker
│   ├── composables/
│   │   ├── useAdminAuth.ts              # Session state, login, MFA challenge, signOut, inactivity timer
│   │   ├── useUnsavedChanges.ts         # Tracks dirty state across forms, blocks navigation & tab close
│   │   ├── useAdminToast.ts             # Accessible aria-live feedback notifications
│   │   └── useConfirmDialog.ts          # Reusable imperative confirmation dialog (delete, discard, unpublish)
│   ├── services/
│   │   ├── adminContentService.ts       # Authenticated CRUD, publish/unpublish, reorder RPCs
│   │   ├── adminMediaService.ts         # File validation, Storage upload, metadata & reference queries
│   │   └── adminAuditService.ts         # Reads audit log & revision history; restore snapshot RPC
│   ├── schemas/                         # Runtime validation schemas (Zod recommended) mirroring DB constraints
│   ├── pages/                           # All /admin/* route views
│   ├── styles/
│   │   └── _admin-tokens.scss           # Scoped Light & Dark monochromatic design tokens (.admin-shell)
│   └── router/
│       └── adminRoutes.ts               # Nested routes + auth/role guard attached to main router
```

---

## 4. State Management & Data Architecture

For a **single-administrator portfolio**, full enterprise Redux/Pinia complexity is unnecessary for form editors, while a tiny reactive session module keeps overhead minimal:

- **Auth State**: Singleton composable (`useAdminAuth.ts` backed by Supabase `onAuthStateChange` + reactive `shallowRef<Session | null>` + `isAdmin` verified against `admin_users` / JWT `app_metadata` + MFA AAL2 check).
- **Entity / Document State**: Route-scoped `useAsyncState` / composable per editor holding:
  1. `publishedSnapshot` (last published server copy)
  2. `workingDraft` (reactive form model bound cleanly to Zod validation)
  3. `originalDraftHash` (JSON snapshot checksum to accurately detect `isDirty` edits!)
- **Public Frontend Cache & Instant Hydration**:
  - `portfolioService.ts` fetches published records from Supabase (`published_*` views or `status = 'published'` filtered strictly by RLS).
  - **Resilience Fallback**: Initializes UI immediately with typed `portfolioData.ts` / `caseStudies.ts` defaults (zero blank-screen flicker during initial page loader) OR hydrates seamlessly before `PageLoader` exits, keeping fallback intact if Supabase experiences transient network loss!

---

## 5. CMS Feature Architecture (Phase 6 Requirements)

### 5.1 Create, Read, Update, Delete (CRUD)
- All admin tables execute explicit parameterized queries via Supabase JS client protected by PostgreSQL RLS (`is_admin()`).
- Zod client schemas match PostgreSQL `CHECK` constraints so errors highlight specific fields before network round-trips.

### 5.2 Draft & Publish Workflow (Zero Premature Public Exposure)
- **Clean Separation**: Every mutable content entity uses explicit `draft_data` & `published_data` columns (or `published_snapshots` / `status` + JSON payload on sections/case studies), paired with `status` (`'draft' | 'published' | 'archived'`) and `has_unpublished_changes` boolean.
- Editing a published case study writes **only** to `draft_data`, leaving public visitors seeing unchanged `published_data` until the admin explicitly clicks **Publish Changes** (which atomically copies `draft_data` → `published_data`, increments `version`, writes a snapshot to `content_revisions`, and logs `publish` to `admin_audit_logs`).
- Also supports **Unpublish** (reverts visibility from public queries without deleting draft work) and **Discard Draft Changes** (resets `draft_data = published_data`).

### 5.3 Live Preview
- **Side-by-Side / Route Preview**:
  - Clicking **Preview Draft** opens `/work/:slug?preview=draft` (or an iframe preview drawer inside `/admin/case-studies/:slug`) rendered using the exact real Vue public components (`CaseStudyPage.vue`, `PersonalIdentity.vue`, `PersonalSelectedWorks.vue`)!
  - **Critical Security Rule**: The `?preview=draft` flag ONLY fetches `draft_data` if the browser already holds a valid authenticated Admin Supabase session (`RLS` denies `draft_data` access to anonymous/public sessions, preventing query-param privilege escalation!).

### 5.4 Project Ordering & Section Visibility
- **Projects / Pins / Chapters / Skills Ordering**: Numeric `sort_order` integer column updated atomically via Up/Down accessible keyboard buttons and lightweight HTML5/Pointer drag handle, calling a single batch PostgreSQL RPC `reorder_records(table_name, ordered_ids[])`.
- **Section Visibility**: Each homepage/about band in `personal_sections` carries `is_visible BOOLEAN NOT NULL DEFAULT true`. Toggling visibility off hides the section cleanly on `PersonalPage.vue` / `AboutCareerPage.vue` without deleting its content.

### 5.5 Dynamic Case Study Content Blocks & Safe Rich Text
- **No Raw `v-html` Violation**: Rather than storing arbitrary raw HTML strings (which conflicts with `SECURITY_RULES.md` XSS ban), case study chapters and statements store **structured typed blocks + restricted inline tokens**:
  - Paragraphs (`string[]`), Bold/Italic safe token spans (parsed via tokenizer into `{ text, style: 'plain' | 'italic' | 'accent' }[]` rendered strictly with Vue `{{ token.text }}`!).
  - Optional Pivot Callout (`turnCallout`), Research Insights list, Two-Column Comparison (`muted` vs `accent`), Interactive SVG Journey Stages array, Numbered Decisions list, Deliverables array, and Media Gallery (`full`, `two-up`, `three-up`).
  - Dynamic **Add Block / Move Block Up-Down / Remove Block** UI in `/admin/case-studies/:slug` mirrors the Notion-inspired linear block stack cleanly.

### 5.6 Media Uploads, Replacement & Safe Deletion
- Client validates MIME magic header/type (`image/png`, `image/jpeg`, `image/webp`, `image/svg+xml` optional/restricted, `application/pdf` for résumés) + max size (`5 MB` images, `10 MB` PDFs) prior to upload.
- Images auto-read `naturalWidth` / `naturalHeight` client-side via `Image()` before saving `media_assets` metadata.
- **Replacement**: Swapping a hero portrait or project screen creates a new versioned object path (`projects/<slug>/<uuid>.webp`) preventing CDN cache staleness; old assets only delete if unreferenced across both `draft_data` and `published_data`.

### 5.7 Résumé Replacement & Versioning
- `/admin/resume` uploads a PDF cleanly to private/public `resumes` bucket (`resumes/Midhun_M_Resume_v<n>.pdf` or stable alias path), marks `is_active = true` atomically in DB, and keeps prior PDFs downloadable for instant one-click rollback.

### 5.8 Content Revision History & Confirmation / Unsaved Guards
- **Revisions**: Every publish stores a compressed JSON snapshot in `content_revisions` (`entity_type`, `entity_id`, `version_number`, `snapshot_json`, `summary_note`, `created_at`). Restoring copies a past snapshot back into `draft_data` (never overwriting live `published_data` unreviewed).
- **Unsaved Changes Protection (`useUnsavedChanges.ts`)**:
  - Registers both Vue Router `onBeforeRouteLeave` guard AND native `window.addEventListener('beforeunload')` when `isDirty` is `true`.
  - Shows a persistent subtle bottom/top **Unsaved changes bar** (`Discard` / `Save Draft` / `Publish`).
- **Confirmation Dialogs (`useConfirmDialog.ts`)**: Required for destructive Delete actions, Unpublish live items, Discard unsaved edits, and Rollback revision actions—typing slug confirmation optional for deleting entire case studies.
