# Agent handover

For the current handover, see the [Stage 8 verification record](PHASE_D4_4_1_SOURCE_REVIEW_CORRECTIONS_REPORT.md#stage-8-hosted-verification-and-application-checkpoint). Review archives stay outside Git. The final Stage 8 implementation was already pushed at `bf6b0db`. The operator verified all 10 manual checks with the actual hosted owner account and TOTP. Stage 8 is complete. D.4.3 Case Study Editor awaits separate implementation approval.

Applies to Codex, Antigravity, Claude Code and future agents.

1. Read [AGENTS.md](../../AGENTS.md), [SECURITY_RULES.md](../../SECURITY_RULES.md), [checkpoint](CURRENT_CHECKPOINT.md), [context](PROJECT_CONTEXT.md), [decisions](DECISION_LOG.md), [roadmap](IMPLEMENTATION_ROADMAP.md), [next task](NEXT_TASK.md) and the relevant milestone reports.
2. Verify root, branch, HEAD, staged and unstaged diffs, untracked artifacts and relevant processes. Preserve existing work and archives. IDE buffers and historical screenshots require separate evidence. Stop if another agent is modifying the same working tree. Avoid destructive resets, restores, cleans, stashes and branch operations.
3. Compare interrupted work to Git and the original review artifact. Record implemented, incomplete and unverified items. Resolve contradictions using operator authorization for scope, source and migrations for behavior, then architecture docs and historical reports.
4. The coding agent audits, implements and verifies the approved scope. ChatGPT plans and independently reviews source. The owner approves milestones, verifies UI and authorizes sensitive operations. Hosted queries, migration application, enabling mutations, commit, push, merge and deploy are distinct decisions.
5. Run type-check, security audit, bounded Node tests and build sequentially on Node 24. Report exits, durations, totals, skipped, cancelled and failed cases. Use disposable PG16 with the compatibility harness and canonical fixtures. Coordinate real independent transactions for races, verify rollback and reapplication, and clean up only resources created for verification. For admin UI work, inspect light and dark renders at the widths in AGENTS.md and save evidence in the established preview directory.
6. At milestone closure update the checkpoint, roadmap and next task with files, results, open limits, hosted status, gate and next approval. Update context and decisions for architectural changes. Keep historical security decisions and never record credentials.

## Git checkpoints

All commit messages use `<type>(<scope>): <description>`. Types are feat (functionality), fix (bug), refactor (behavior-preserving restructuring), perf (performance), docs (documentation), style (formatting), test (test coverage), chore (maintenance), build (build or dependencies), ci (pipelines) and revert (reversal). Pick a meaningful scope such as admin, auth, cms, supabase, security, projects, homepage, media, resume or tests. Use specific imperative wording, avoid unnecessary capitalization and trailing punctuation, and prefer 72 characters or fewer. Explain complex changes in a commit body. Example: `fix(homepage): reject stale arrangement publication`.

Before recommending a checkpoint, verify the branch and upstream, inspect status and both diffs, review relevant files, check for secrets and generated artifacts, verify tests and the release gate, and confirm milestone approval. Stage only reviewed paths. Exclude unrelated changes, review archives, temporary screenshots and secrets. Avoid bulk staging.

For an approved checkpoint, provide exact executable commands in order: branch and status, explicit file staging, staged diff and whitespace checks, conventional commit, then commit and status verification. Provide the correct push command separately after explicit push authorization. Resolve the actual remote and branch from upstream configuration. Commit, push, merge, history rewrite and deploy require explicit approval. Preserve historical commits and obtain approval for Commitlint, Husky or other hooks.

After executing an approved commit, report branch, previous and new SHA, message, files, insertions and deletions, remaining changes, verification, push and deployment status. Claim only actions that actually succeeded.
