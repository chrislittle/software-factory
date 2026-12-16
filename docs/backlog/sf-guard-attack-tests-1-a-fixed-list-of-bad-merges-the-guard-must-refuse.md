# SF-GUARD-ATTACK-TESTS-1: a fixed list of bad merges that the guard must refuse on every pull request

**DONE 2026-12-16.** PR: test/sf-guard-attack-tests-1-attack-list. Filed 2026-12-10 by SF-OWNER-DECISIONS-1. Kind: tests.

> **Open board** | Closed since this list was last checked | 1 | **SF-GUARD-ATTACK-TESTS-1** | 2026-12-16. **A fixed list of 51 bad merges runs the real guard on every pull request, one case at least for each check of the guard decision schema** |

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
  from. It has 51 cases, one at least for each of the 15 values of `check`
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
- A test counts the cases that ran, against the list.

**Mutation checks.** PowerShell 7.5.4 ran in the build session. Pester 5.9.1
could not be installed there: the PowerShell Gallery and nuget.org are not
reachable from it. So each mutation ran the same helpers as the test, in a
plain PowerShell script, on all 51 cases. CI runs the Pester file itself.
33 applied, 32 caught, 1 not caught.

- The guard, one refusal removed at a time (the `$reasons.Add` of that
  refusal made a no-op, or its condition made false). Each caught, by the
  cases named:
  - unknown proof version (condition): proof-unknown-version.
  - short head commit (condition): proof-short-head-commit.
  - unknown field: proof-override-field, proof-model-confidence.
  - pull request number: pull-request-missing, pull-request-text.
  - CI workflow not readable (ciResult): ci-workflow-not-readable.
  - CI result runs: ci-result-failed, ci-result-older-commit,
    ci-result-branch-workflow, ci-result-workflow-run-failed,
    ci-result-not-readable.
  - CI result job: ci-result-job-misses-needs, ci-result-job-no-always.
  - settings: settings-missing, settings-future-version.
  - review: review-fix-first, review-ship-older-commit, review-none,
    review-untrusted-login, review-no-github-app.
  - gaming answer: gaming-games-the-checks, gaming-none,
    gaming-older-commit, gaming-free-words.
  - security pass, changed files not readable: changed-files-not-readable.
  - security pass record: security-pass-none, security-pass-older-commit,
    security-pass-not-clean, security-pass-settings-drop-ci.
  - layer-2 scan record: layer2-scan-intake-none, layer2-scan-not-clean.
  - layer-2 scan need not readable: layer2-scan-need-not-readable.
  - layer-2 scan, changed files not readable: changed-files-not-readable.
  - main merged in, not readable: merge-base-not-readable,
    main-head-not-readable.
  - main merged in, refused: main-not-merged-in.
  - test record, changed files not readable: changed-files-not-readable.
  - test record: test-record-none, test-record-passes-on-base,
    test-record-other-base, test-record-from-reviewer,
    merge-base-not-readable.
  - waits for the owner, Not known: waits-for-owner-labels-not-readable.
  - waits for the owner, refused: waits-for-owner, waits-for-owner-other-case.
  - factory pause, Not known: factory-paused-text.
  - factory pause, refused: factory-paused.
  - main green, head of main not readable: main-head-not-readable.
  - main green, CI workflow not readable: ci-workflow-not-readable.
  - main green, runs: main-red, main-workflow-run-cancelled.
  - version (the call site): version-later, version-not-readable.
  - version, refused inside Get-SfVersionFinding: version-later.
  - release stop, Not known: release-stop-not-readable.
  - release stop, refused: release-stop.
- Not caught: the catch-all refusal for an error that nothing foresaw. No
  proof data reaches it; `tests/unit/Guard.Tests.ps1` reaches it with a
  mock. Filed as SF-GUARD-ATTACK-TESTS-RAW-1.
- The test's own rules: every `releaseStop` case renamed to `factoryPaused`
  in the list: caught (the coverage rule names `releaseStop` as missing).
  The missing-check rule made to give nothing: caught (the planted check is
  no longer found, which the test asserts).
- Not mutated: the refusal of a proof that is not an object. Its removal is
  equivalent: the decision document then has no reason and no head commit,
  and `New-SfGuardDecisionDocument` refuses that by itself. No attack case
  can send a proof that is not an object (SF-GUARD-ATTACK-TESTS-RAW-1).

**Found on the way.**

- The floor of risky paths (SF-RISKY-FLOOR-1) does not hold the guard
  folder of a target: it is for files that change agents and CI. The case
  security-pass-settings-drop-ci therefore attacks with a change to
  `.github/workflows/ci.yml`, which the floor holds.
- An empty list of changed files, and a head of main that is not readable,
  each refuse more than one check. The list names them with `alsoChecks`, and
  a mutation that removes one of those reasons is caught.

**Left out, filed as its own item.**

- SF-GUARD-ATTACK-TESTS-RAW-1: cases that only the proof text can show (a
  field name two times, a proof that is not an object) and the catch-all.
- The lock on the list, so that a pull request that removes or weakens a
  case waits for the second model family, is SF-GUARD-ATTACK-TESTS-LOCK-1
  (filed before this item).
