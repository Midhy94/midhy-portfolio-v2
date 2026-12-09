# Project Instructions & AI Guidelines

This workspace is the personal design portfolio of Midhun M. (`midhy-portfolio-v2`), built with Vue 3, Vite, TypeScript, and SCSS.

## Mandatory Security Rules
All AI agents, contributors, and automated tooling operating in this repository MUST strictly follow the permanent security rules documented in [SECURITY_RULES.md](./SECURITY_RULES.md).

Key directives:
- Do not hardcode credentials or expose secret keys in client bundles.
- Use safe Vue rendering (`{{ }}`) and avoid raw DOM injection (`v-html`, `innerHTML`).
- Enforce `rel="noopener noreferrer"` on all external links opening new tabs.
- Always run `npm run test:security` and `npm run build` to verify changes before concluding tasks.
- Maintain existing visual craft, typography, transitions, and the dual-portal (Personal/Works) switcher.

## Git Workflow & Commit Rules
- **Explicit Permission Required**: Never create a Git commit (`git commit`) or push (`git push`) to any branch or remote repository without explicit user instruction. Keep all modifications in the local working tree until the user directly asks to commit or push.


## Admin CMS and release checkpoints

- Use the single Vue app and isolated admin layout. Keep public and admin Supabase clients separate. Enforce owner allowlisting, TOTP AAL2, RLS and guarded RPCs at the database boundary.
- Read [Agent handover](docs/admin/AGENT_HANDOVER.md), [Current checkpoint](docs/admin/CURRENT_CHECKPOINT.md), [Project context](docs/admin/PROJECT_CONTEXT.md), [Decision log](docs/admin/DECISION_LOG.md), [Roadmap](docs/admin/IMPLEMENTATION_ROADMAP.md) and [Next task](docs/admin/NEXT_TASK.md) before implementing. Verify historical claims against source and preserve existing changes and review archives.
- Keep `VITE_ENABLE_ADMIN_MUTATIONS=false` in local configuration and verification builds until explicitly authorized. Hosted queries, SQL, mutations, merges, history rewrites and deployments require separate operator authorization. Treat hosted migrations 001–010 as immutable.
- Run verification sequentially on Node 24. Report actual exits, timings and test counts. Use disposable PG16 for database behavior, concurrency and rollback. For admin UI changes, inspect light and dark screenshots at 1920, 1440, 1280, 1024, 768, 390 and 320px, including keyboard access, layout and console errors.
- Work on one approved milestone at a time. Update the checkpoint, next task and roadmap after closure. Update context and decisions when architecture changes. Stop for independent review and operator approval before advancing.

## Conventional commits

Use `<type>(<scope>): <description>` with an imperative, specific subject, lowercase where appropriate, no trailing punctuation and preferably at most 72 characters. Types are `feat`, `fix`, `refactor`, `perf`, `docs`, `style`, `test`, `chore`, `build`, `ci` and `revert`. Add a rationale body for complex changes. Follow the [checkpoint procedure](docs/admin/AGENT_HANDOVER.md#git-checkpoints). Stage reviewed paths explicitly. Keep commit and push approval separate. Git hooks require operator approval.
