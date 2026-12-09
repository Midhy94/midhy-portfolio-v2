# Phase D.4.4.1 source review corrections

## Review status

Local implementation and verification completed on `feature/admin`, HEAD `c907742635fb78dd993314542f416a3d8a5d46a8`. HEAD matches onboarding. Its predecessor, `56296449e7e07828400ba791e9493a983de83254`, is the D.3 publication-safety checkpoint. The intervening commit added the D.4 managers, M010, the partial M011 SQL and tests, and the original Stage 8 operations code. The staged tree was empty. Onboarding documentation and all 12 prior archives were preserved. A process snapshot showed the IDE and its Codex host with no evidence of a concurrent worktree writer.

Migration 011 is awaiting independent source review. The local package and preview use a disabled mutation gate. This milestone exercised an isolated PostgreSQL 16 cluster over a private Unix socket. The HTTP/browser test used a synthetic AAL2 session and intercepted all external requests. Hosted parity derives from the previously recorded baseline.

## SQL and application contracts

- `save_homepage_arrangement_draft_guarded(p_items jsonb, p_expected_current_draft jsonb, p_expected_versions jsonb)`
- `publish_homepage_arrangement_guarded(p_items jsonb, p_expected_saved_draft jsonb, p_expected_published jsonb, p_expected_versions jsonb, p_note text DEFAULT '')`

Every arrangement carries complete project IDs and stored order values. The published snapshot includes published selected rows regardless of visibility. Empty snapshots are arrays. The client preserves UUIDs and timestamp strings, captures the publish request before confirmation, blocks duplicate submissions, and reconciles after success, conflict, no-op and uncertain network results. It uses one publication request and sends no draft save as part of publishing.

Expected snapshots accept old stored integer orders, including ties or zero. An explicit draft save can therefore repair legacy order values without weakening the positive, unique order requirements for new requested arrangements. Existing eligibility accepts only published visible projects for live assignment. A draft-only or hidden selected entry can be removed, corrected through Projects Manager and added again. The public portfolio uses `homeShowcase` when available and otherwise falls back to published project fields. With an empty published selection there are no selected-work cards. No fixed project count is enforced.

## Source review findings

| Finding | Evidence |
| --- | --- |
| Draft preserves publication bookkeeping | Full-row comparisons allow only intended draft fields and bookkeeping, require advancing timestamps and verify zero new revisions and exactly one audit per change. |
| Complete expected arrangements | Missing or NULL client inputs are rejected, SQL rejects NULL and accepts explicit empty snapshots. The legacy-order case proves snapshots represent old stored state. Duplicate requested UUIDs and orders are refused. |
| Saved draft matches requested publish | SQL compares complete saved and published arrangements under its locks. The race suite proves a new draft selection outside the request invalidates publication. |
| Published-only no-op | Full project rows, revisions and audit counts are stable. Stale tokens take precedence. Clearing the selection and repeating the empty publication exercise the empty fallback. |
| Controlled concurrency | Ten scenarios use independent sessions and a verified PostgreSQL blocker relationship before commit. Stale followers leave the leader's exact project, revision and audit state intact. |
| Complete fingerprints | Queries 070 and 071 match all seven component hashes and their combined hash across apply, rollback and reapplication. Negative changes to project `updated_by` and media `alt_text` change the corresponding and combined hashes. |
| Security verification | Query 071 validates signatures, definition guards, owner, SECURITY DEFINER, fixed search path, effective role permissions, catalog PUBLIC ACLs, RLS for the named 18 tables, the read-only service role and all 14 published view grants. Behavioral AAL2 and negative role checks run in the SQL suites. |

## Database results

Migration 011's workflow suite passed on canonical local fixtures, including first publication, draft-only, hidden and archived records, unrelated nested draft preservation, explicit empty arrangement, generic publication bypass rejection, stale requests, no-op and protected metadata. The test now uses the guarded draft RPC for the unrelated edit. An owner-context fixture is used only to stage a legacy order and verify fingerprint sensitivity. M009 and M010 test source was preserved. Their fixture prerequisites include canonical content and a published media row with the expected fixture ID. The compatibility fixture models Storage metadata and does not exercise physical object transfer.

| # | Overlapping workflows | Result |
| --- | --- | --- |
| 1 | Homepage publish / homepage publish | Leader committed, follower 40001 |
| 2 | Homepage publish / featured draft assignment | Leader committed, follower 40001 |
| 3 | Homepage publish / generic draft save | Leader committed, follower 40001 |
| 4 | Homepage publish / archive | Leader committed, follower 40001 |
| 5 | Homepage publish / homepage draft save | Leader committed, follower 40001 |
| 6 | Homepage publish / generic publish | Leader committed, follower 40001 |
| 7 | Homepage publish / unpublish | Leader committed, follower 40001 |
| 8 | Homepage publish / unrelated draft-only project delete | Both committed in lock order |
| 9 | Homepage publish / featured publish | Leader committed, follower 40001 |
| 10 | Outside-set homepage draft addition / homepage publish | Draft addition committed, stale publisher 40001 |

Regression results: RLS negative suites 0–4, M007 core safeguards, M008 publication integrity and 8 races, M009 no-op and 6 races, and M010 portfolio workflows, featured/relationship matrix, ACL and fingerprint tests and 4 races all passed. These suites also cover draft discard, revision restore, project ordering, unpublish, archive, deletion and protected relationships.

Rollback restored the exact M010 `publish_content` definition and execution ACL. Both M011-only RPCs were absent after rollback. The clean preflight, rollback and reapply fingerprints are included in the package. Query 023 reported `BASELINE_RESTORED`. Query 055 reported 21/21 on the local metadata fixtures.

## Application and preview

| Check | Result | Elapsed |
| --- | --- | --- |
| Node 24.23.0 type-check | Exit 0 | 0.41 s |
| Security audit | Exit 0, zero warnings | 1.08 s |
| Bounded Node tests | Exit 0, 102 passed, 0 failed, 0 skipped, 0 cancelled | 6.37 s |
| Production build | Exit 0 | 6.24 s |

The two dependency warnings are Rollup's handling of `@__PURE__` comment placement in Zod's `v4/core/util.js` and `v4/core/regexes.js`. No dependency updates or warning suppression were needed. The compiled bundle contains `VITE_ENABLE_ADMIN_MUTATIONS:"false"`, matching both environment files.

Chrome rendered the Featured & Homepage Manager at 1920, 1440, 1280, 1024, 768, 390 and 320 px in both themes. The narrow-width overflow came from unbroken RPC names in help copy. The revised copy preserves the section order, card layout, previews and single publication action. The final fourteen renders had no horizontal page overflow or unexpected console or page errors. Mutation controls remained disabled. Nine other authenticated admin routes passed smoke navigation. The Vite preview is available locally at `http://127.0.0.1:4173/admin/featured`. The authenticated screenshots use the mocked session.

No hosted queries or changes were performed. No commits, pushes, merges or deployments were performed.

## Final edge case review and v3 verification

The v2 publication guard rejected a published project with both homepage selections off, different saved and live order values, and a legitimate content edit. On disposable PostgreSQL 16, an unchanged atomic draft save updated zero rows, and atomic publication returned `NO_OP_HOMEPAGE_PUBLICATION`. Ordinary guarded publication then rejected the content edit with SQLSTATE `22023`, reproducing the review finding.

V3 changes one predicate in M011. A selection change always requires the dedicated homepage workflow, and a selected project's order change still requires that workflow. When both selections are off, the order is stored metadata and may be copied to the published snapshot by ordinary publication. The existing M009 effective-change check and M011 revision and audit writes apply to that snapshot. Unselected order values never enter the live arrangement, and the atomic workflow retains the same affected records, concurrency checks and published-only no-op behavior.

The targeted SQL regression reproduces the v2 failure and passes on v3. It checks the unselected row through atomic no-op handling, ordinary content publication and its revision and audit, draft-only revision restoration, discard, unpublish and republish, and archive and republish. It also verifies that an unchanged ordinary publication remains a no-op and an order-only change on a selected project cannot bypass atomic publication.

Local verification passed for the M011 workflow matrix, all ten M011 concurrency scenarios, RLS negative coverage, M007 safeguards, M008 integrity and eight races, M009 no-op and six races, and M010 workflows, featured/relationship matrix, ACL and four races. Query 023 reported `BASELINE_RESTORED`. Query 055 passed 21/21. The rollback restored the byte-identical M010 publish definition and execution ACL and removed both M011 RPCs. Reapplication restored the v3 definition and ACL. All eight hashes matched across preflight, apply, rollback and reapply. Combined local hash: `4aef22914ac7f78c09daaccf754040adda5dbde523aeb6e495654a32e5b67514`.

Using Node 24.23.0, type-check passed in 0.49 s, the security audit passed in 2.34 s with zero warnings, the full Node suite passed 102/102 in 6.33 s with zero failures, skips or cancellations, and the production build passed in 6.08 s. The build repeated the two existing Zod pure-annotation warnings. Both environment flags and the compiled mutation gate were false. The v3 correction is SQL-only and uses the established v2 visual baseline. No hosted operations or Git writes occurred.

Verdict: `M011_FINAL_EDGE_CASE_VERIFICATION_COMPLETE`. The next checkpoint is independent source review of `stage8-m011-homepage-workflows-review-v3.zip`.
