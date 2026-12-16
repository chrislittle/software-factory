# SF-GUARD-ATTACK-TESTS-1: a fixed list of bad merges that the guard must refuse on every pull request

**DONE 2026-12-16.** PR: test/sf-guard-attack-tests-1-attack-list. Filed 2026-12-10 by SF-OWNER-DECISIONS-1. Kind: tests.

> **Open board** | Closed since this list was last checked | 1 | **SF-GUARD-ATTACK-TESTS-1** | 2026-12-16. **A fixed list of 69 bad merges runs the real guard on every pull request, one case at least for each check of the guard decision schema** |

## What it is

The owner decided on 2026-12-10 that no person approves a change to the
trust paths (SF-TRUST-PATH-APPROVAL-1). This item is the first of the four
checks that take the place of that approval.

`tests/unit/Guard.Tests.ps1` tests each refusal of the guard, and each
refusal has a mutation check (CLAUDE.md hard rule 12). But those tests live
beside the code they test. A change to the guard can change its tests in
the same pull request, and nothing outside the change holds the list.

This item makes one fixed list of attack cases in `tests/fixtures/`. Each
case is a merge proof that must not merge, with the check that must refuse
it. One case at least for each value of `check` in
`schemas/guard-decision.schema.json`: for example a failed `CI result`, a
SHIP verdict on another commit, a job that waits for the owner, a paused
factory, and a `main` that is not merged in. A test runs the real guard on
every case.

## What it must prove

- The test fails when one value of `check` in the guard decision schema has
  no attack case.
- The test runs the real guard (`Get-SfGuardDecision`), not a copy, and
  each case gives `refuse` with the named check.
- Mutation checks: remove one refusal in the guard, and the attack test
  fails for that case. One mutation for each refusal, each reported.
- CI runs the attack test on every pull request, inside
  `./tools/Invoke-SfTests.ps1`.

## Done (2026-12-16)

**What was built.**

- `tests/fixtures/guard-attacks/attacks.json`: the fixed list. It holds its
  own passing merge proof (`baseProof`), so a change to
  `schemas/samples/merge-proof.json` does not change what an attack starts
  from. It has 69 cases, one at least for each of the 15 values of `check`
  in `schemas/guard-decision.schema.json`. Each case names its check, its
  outcome (`refused` or `notKnown`), one sentence of what it attacks, and
  its edits (set, remove or append on a path of field names and list
  indexes). A case can name `alsoChecks`: the checks that one fact also
  refuses by design, for example an empty list of changed files, which is
  Not known for the security pass, the layer-2 scan and the test record.
- `tests/unit/_GuardAttacks.ps1`: the helpers. They read the list and the
  schema, build each proof, run the guard and say what is wrong. They hold
  no Should, so a mutation run can use them without Pester.
- `tests/unit/GuardAttacks.Tests.ps1`: the test. CI runs it on every pull
  request, because `./tools/Invoke-SfTests.ps1` runs every file in
  `tests/unit`.

**What the test proves.**

- It fails when a value of `check` in the guard decision schema has no case.
  It reads the values from the schema, and a planted value with no case
  proves that the rule can fail.
- It runs the real guard two ways on each case: `Get-SfGuardDecision` in the
  module, and `Test-SfMergeAllowed`, its public entry point. Both decisions
  must be the same and must match the guard decision schema. A test proves
  that the guard function is the one in
  `src/SoftwareFactory/Private/guard/Get-SfGuardDecision.ps1`, and that no
  copy is in the test scope.
- Each case must give `refuse`, one reason of its check with its outcome,
  and no reason of any other check (except its `alsoChecks`, which must each
  give a reason). A case cannot pass on another refusal while its own
  refusal is gone.
- The passing proof must match the merge proof schema, and the guard must
  allow it with no reason. Each case must change it.
- Each case that passes counts itself, and a test holds the count to the list as the run phase reads it. A -ForEach that binds to nothing, or a case that fails, makes that test fail.

**Mutation checks.** The build session could not run Pester, so its first
mutation run used the helpers in a plain script. The fix round re-ran every
mutation under Pester: each one changed one file, ran
`./tools/Invoke-SfTests.ps1 -TestsOnly -TestPath tests/unit/GuardAttacks.Tests.ps1`,
and put the file back in a `finally`. Each mutation was checked to apply
once (or at its named place). Each catch below is a failed test, never a
parse error: each run found all 84 tests. **61 applied, 59 caught, 2 not
caught.**

- The guard, `Get-SfGuardDecision.ps1`. Each refusal was removed at a time
  (its `$reasons.Add` made a no-op, its condition made false, or its finding
  set to null). All caught:
  - unknown proof version: proof-unknown-version.
  - short head commit: proof-short-head-commit.
  - unknown field: proof-override-field, proof-model-confidence.
  - pull request number: pull-request-missing, pull-request-text.
  - CI workflow not readable (ciResult): ci-workflow-not-readable.
  - CI result runs: the five ci-result run cases.
  - CI result job, the call: the six ci-result-job cases.
  - settings: settings-missing, settings-future-version.
  - review, the call: the 11 review cases.
  - gaming answer, the call: the six gaming cases.
  - security pass, changed files not readable: changed-files-not-readable.
  - security pass, the call: the six security-pass cases.
  - layer-2 scan, the call: the four layer2-scan record cases.
  - layer-2 scan need not readable: layer2-scan-need-not-readable.
  - layer-2 scan, changed files not readable: changed-files-not-readable.
  - main merged in, Not known: merge-base-not-readable, main-head-not-readable.
  - main merged in, refused: main-not-merged-in.
  - test record, changed files not readable: changed-files-not-readable.
  - test record, the call: the six test-record cases and merge-base-not-readable.
  - waits for the owner, Not known and refused: the three waits-for-owner cases.
  - factory pause, Not known and refused: factory-paused-text, factory-paused.
  - main green, head of main not readable: main-head-not-readable.
  - main green, CI workflow not readable: ci-workflow-not-readable.
  - main green, runs: main-red, main-workflow-run-cancelled.
  - version, the call and the refusal inside: version-later, version-not-readable.
  - release stop, Not known and refused: release-stop-not-readable, release-stop.
- The shared-account refusal (SF-VERDICT-SOURCE-1). All caught:
  - the compare in `Get-SfRecordFinding` made false: the eight shared cases.
  - the other-role logins never built when the factory merges by itself:
    the eight shared cases.
  - `-OtherRoleLogins` removed from each of the five calls in the guard
    (review, gaming, security pass, layer-2 scan, test record): each caught by
    its own shared case.
  - `-OtherRoleLogins` removed from the inner call in
    `Get-SfTestRecordFinding` and in `Get-SfGamingFinding`: each caught.
- Unreadable records, `GuardHelpers.ps1`. All caught:
  - a record that is not an object read as a pass: review-not-readable,
    security-pass-not-readable, layer2-scan-not-readable,
    test-record-not-readable, gaming-not-readable.
  - found that is not a boolean read as a pass: review-found-text.
  - found false read as a pass: the none cases.
- The CI result job, `Get-SfCiResultJobFinding`. All caught:
  - not an object read as a pass: ci-result-job-not-readable.
  - found that is not a boolean read as a pass: ci-result-job-found-text.
  - found false read as a pass: ci-result-job-not-found.
  - a job name that is not a job id read as readable: ci-result-job-bad-job-name.
  - missing needs, and no if: always(): ci-result-job-misses-needs,
    ci-result-job-no-always.
- The test's own rules. All caught:
  - the discovery list made empty, so -ForEach binds to nothing: the count
    test fails (14 passed, 1 failed).
  - an edit value not copied: the test that the list is unchanged fails.
  - the allowed variant not applied: the variant test and the shared cases
    fail.
  - the missing-check rule made to give nothing: the planted-check test fails.
  - every releaseStop case renamed to factoryPaused: the coverage test fails.
  - each of the six rules of `Get-SfAttackProblem` (decision, head commit,
    same decision two ways, another check, the named check and outcome,
    alsoChecks) made false: the planted-result test fails.
- Not caught, both already in SF-GUARD-ATTACK-TESTS-RAW-1:
  - the catch-all refusal for an error that nothing foresaw. No proof data
    reaches it; `tests/unit/Guard.Tests.ps1` reaches it with a mock.
  - the refusal of a proof that is not an object. The edits always start
    from an object. Its removal is also equivalent: the decision then has no
    reason and no head commit, and `New-SfGuardDecisionDocument` refuses that
    by itself.

**Found on the way.**

- The floor of risky paths (SF-RISKY-FLOOR-1) does not hold the guard
  folder of a target: it is for files that change agents and CI. The case
  security-pass-settings-drop-ci therefore attacks with a change to
  `.github/workflows/ci.yml`, which the floor holds.
- An empty list of changed files, and a head of main that is not readable,
  each refuse more than one check. The list names them with `alsoChecks`, and
  a mutation that removes one of those reasons is caught.
- A settings file with a trusted source of the kind decider needs settings
  version 7. The case review-shared-with-decider sets it.

**Review fix round (2026-12-16).** The independent review said FIX FIRST.

- MUST FIX: the count test read the discovery list, which Pester 5 does not
  keep for the run phase, so it failed on every run (Expected 51, got 0).
  Fixed: the count is held to the list as the run phase reads it. The
  mutation that empties the discovery list makes it fail.
- MUST FIX: three refusals had no attack case. Fixed with 18 new cases:
  - the shared-account refusal: eight cases. They start from the allowed
    variant factory-merges-by-itself, in which each role has its own
    account and the guard allows the proof (a test proves it). The cases
    share the reviewer's account with the coordinator, an owner, the
    decider, and the coordinator in another case; and the account of the
    security pass, the layer-2 scan record, the test record and the gaming
    answer with the coordinator.
  - unreadable records: review, security pass, layer-2 scan, test record and
    gaming answer as null, and a review whose found is text.
  - the CI result job: not readable, not found, found as text, and a job
    name that is not a job id.
- SHOULD FIX: this Done section now says only what the Pester run proved.
- SHOULD FIX: SF-GUARD-ATTACK-TESTS-LOCK-1 now names the three other ways
  to weaken the list (the helpers, the test file, baseProof and its
  variants). The `about` text of the list says the same.
- NOTES: `$p` renamed to `$proofTable` in `tests/unit/_GuardAttacks.ps1`;
  `docs/architecture.md` gives the test count (84); the edit with no effect
  is removed from changed-files-not-readable.
- Found in the fix round: an edit value was the list's own object, so a
  case that edited inside a value of its variant changed the variant for
  every case after it. Each edit value is now copied, and a test proves the
  list stays the same after every proof is built.
- New tests: the variant is allowed and matches the merge proof schema; a
  case starts only from a variant of the list; the list stays the same; each
  rule of `Get-SfAttackProblem` finds its planted wrong answer.

**Left out, filed as its own item.**

- SF-GUARD-ATTACK-TESTS-RAW-1: cases that only the proof text can show (a
  field name two times, a proof that is not an object) and the catch-all.
- The lock on the list, so that a pull request that removes or weakens a
  case waits for the second model family, is SF-GUARD-ATTACK-TESTS-LOCK-1
  (filed before this item).
