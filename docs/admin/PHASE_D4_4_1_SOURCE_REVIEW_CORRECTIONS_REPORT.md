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


## Stage 8 hosted verification and application checkpoint

Verification verdict: `STAGE8_FULL_VERIFICATION_COMPLETE`. The operator approved the documentation checkpoint. D.4.3 Case Study Editor awaits separate implementation approval.

### Operator-supplied hosted evidence

The independent V3 review approved `stage8-m011-homepage-workflows-review-v3.zip`. The local archive SHA-256 is `828095d5366176585727ecfc4cfe2cfd11a572830ed19bcaf0be683818bf41f3`. The local Migration 011 SHA-256 is `8a89f39eda0855bb62562de233ddc9c45db9b036efb9e2120ec83ddc885539d4`. Both matched the approved values.

Preflight Query 023 returned `BASELINE_RESTORED`, Query 055 passed 21/21, and Query 070 returned `READY_FOR_STAGE8_M011_MIGRATION`. The operator applied Migration 011 successfully with no rows returned and confirmed the final `COMMIT` at line 949. Query 071 returned `M011_STRUCTURAL_AND_SECURITY_VERIFIED_COMPARE_FINGERPRINTS` with all 16 conditions true. Final Query 023 returned `BASELINE_RESTORED` and final Query 055 passed 21/21. The operator's hosted database verdict is `D4_4_1_HOSTED_DATABASE_VERIFICATION_PASS`. Hosted migrations 001–011 are applied and structurally verified. Existing PG16 behavioral, concurrency and rollback results remain documented above. Hosted mutation verification is deferred.

Query 070 and 071 returned identical values for all eight fingerprints.

| State | SHA-256 |
| --- | --- |
| All 13 CMS content tables | `77a7b90879607875feb3856de83f4a4cb660b12c6100cb2455c2fb44bdbaa73d` |
| Media assets | `cc419587da070b76a61cc966beca0bb5cab1fc4eba43e39ee1dcc39a0c04e025` |
| Résumé documents | `fc6d3744f9b429cb61bb2f6bdc2e3cb18f05fef7dbe052cd20cb7696ffa4134c` |
| Content revisions | `b040fd61041a31a161efcaaf2d37d27092d84daa4977112266657a69082755ba` |
| Non-session audits | `d7af3e8a95e1ab7915bc321c2bd81f42e5e68b00e8590386456b225609fd2ae6` |
| Storage objects | `53c0a1e51a2a699fddbd752c39381ae99c0636ec0d6a8794fa2ac52bc5bf08f2` |
| Featured and homepage state | `78a9d11d2d10fd348e59d2b6722dd4ce3b84d52a6e3ad287a8e698fbacfbd131` |
| Combined state | `efc546f898e053b0598baabbc97309ebe2115d707f0d68d294512657658385db` |

### Local application verification

The sequential Node v24.23.0 run on 2026-12-11 produced the following results.

| Command | Exit | Wall time | Result |
| --- | --- | --- | --- |
| `npm run type-check` | 0 | 0.400 s | Passed |
| `npm run test:security` | 0 | 1.648 s | Five checks passed, zero warnings and zero high or critical dependency vulnerabilities reported |
| `node --test --test-timeout=30000 tests/*.test.mjs supabase/tests/*.test.mjs` | 0 | 6.077 s | 102 total, 102 passed, zero failed, skipped or cancelled |
| `npm run build` | 0 | 5.896 s | Two known Rollup annotation warnings in Zod `util.js` and `regexes.js` |

The first run hit registry DNS restrictions and two loopback `EPERM` test failures. The rerun with registry and loopback access resolved both. The build embeds `VITE_ENABLE_ADMIN_MUTATIONS=false`, matching both `.env.local` and `.env.example`. The preview entry at `http://127.0.0.1:4173/admin/featured` returned HTTP 200.

### Hosted anonymous application verification

All 14 published views returned HTTP 200 and matched their expected counts, totaling 97 records. These include nine projects, nine case studies, 22 archive pins and the single active résumé, version `v1.0.0`. The current application hydration service returned `source: supabase`, with zero validation issues and no fallback. The live featured project is `payment-platform`. The published homepage order is `payment-platform`, `product-design-system`, `hospitality-booking-flow`, then `this-portfolio`.

Anonymous reads of project and case study `draft_data` and project `is_home_selected` returned HTTP 401 with PostgreSQL code `42501`. Anonymous draft-row filters on projects and case studies returned HTTP 200 with zero rows. Anonymous requests for metadata for both private draft buckets returned HTTP 400 (`NoSuchBucket`). All six published binaries in the canonical inventory returned HTTP 200 and matched the SHA-256 of the corresponding repository binary.

| Canonical object | SHA-256 |
| --- | --- |
| `brand/v1/designer-portrait.png` | `cc6ea03f9a4704c26428fa00960736999e5e1f759e952415310fcb9530305589` |
| `identity/v1/designer-portrait-legacy.png` | `68d3ea5e130c29e4ba15f7279245f7d7876b086e65847431eabaf08097960af8` |
| `identity/v1/designer-portrait-solid-dark.png` | `1b8e49be919d2f4c1088ee035d35829fcfe542dd5c10e884c306b0ca4331b2d5` |
| `identity/v1/designer-portrait-cube-cutout.png` | `3d8e63360ac3d2f5508ae3c6cd58c8ffb6fb5ab12ab6eb32bef02fe3b902bca6` |
| `hero/v1/hero-gradient-blue.jpg` | `a9d87f639206211f3a76bbe5be36edc84d65cc6f9c41a862e02d4c4d791b93a3` |
| `resumes/v1/Midhun_M_Resume.pdf` | `79f42523ba84adab393206a43cafa7537ceab1be146c19b19d1148fd892b6478` |

### Browser verification

Chrome exercised the local production preview with live anonymous Supabase data at 1440px desktop and 390px mobile. Personal, About, Works, Archive and all nine case studies rendered with all 14 view requests successful. The keyboard-operated header switch entered Works mode on both widths. Personal and About rendered the hosted résumé link. The route checks detected no unexpected console or network errors, broken loaded images, missing routes or horizontal overflow.

A separate Chrome run used a mocked AAL2 owner session and intercepted admin API data. The Featured & Homepage Manager rendered Payment platform, the four projects in order and the published arrangement preview. The read-only banner was visible and tested write controls were disabled. Keyboard Reload worked in both themes. Light and dark renders at 1920, 1440, 1280, 1024, 768, 390 and 320px showed no horizontal overflow or unexpected console and network errors. The operator verified the hosted owner flow separately. Hosted mutation testing remains deferred.

### Operator-confirmed hosted owner verification

The operator used the actual hosted owner account and TOTP. Manual verification passed 10/10.

1. Admin login and TOTP verification passed.
2. The read-only safety banner was visible.
3. Payment platform was displayed as featured.
4. All four homepage projects appeared in the correct order.
5. Mutation controls were disabled.
6. The published arrangement preview worked.
7. Light and dark themes worked.
8. The mobile layout had no horizontal overflow.
9. Reload worked.
10. The public portfolio, media and résumé loaded.

### Git checkpoint

`feature/admin`, `origin/feature/admin` and the live remote branch all pointed to `bf6b0dbdecaebce301e4c18e18fb7c0dba94e581` (`feat(homepage): finalize atomic homepage workflows`), ahead/behind 0/0. The commit follows `c907742635fb78dd993314542f416a3d8a5d46a8` and includes the final Stage 8 implementation and prior handover updates. The proposed next checkpoint is documentation only (`docs(admin): record hosted migration 011 verification`). All 14 review archives remain local and untracked.
