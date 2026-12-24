# SF-GUARD-ATTACK-TESTS-LOCK-1: a pull request that removes or weakens an attack test waits for the second model family

**OPEN.** Filed 2026-12-10 by SF-OWNER-DECISIONS-1. Kind: CI and rules.

> **Open board** | Stage 1: pieces | 27 | **SF-GUARD-ATTACK-TESTS-LOCK-1** | **A pull request can make an attack test easier, and its own reviewer can let it through** |

## What it is

The second of the four checks of SF-TRUST-PATH-APPROVAL-1. An AI builder
whose change breaks an attack test (SF-GUARD-ATTACK-TESTS-1) can "fix" the
failure by a change to the attack case. This item stops that.

A pull request that removes an attack case, changes what an attack case
expects, or changes what an attack case attacks with, is a change to a trust
path. It merges only after the review of
the second model family (SF-TRUST-CROSS-FAMILY-REVIEW-1) says SHIP on its
head commit. A pull request that only adds attack cases needs nothing more.

What a case expects is its check, its outcome, its `alsoChecks`, its `text`
and its `onlyEntryPoint`. What it attacks with is its edits, its `raw` text or
its `failsIn` (SF-GUARD-ATTACK-TESTS-RAW-1). A case can keep its name and
attack with something easier. For example, the raw text `5` changed to
another number still passes the test.

A change to the cases is not the only way to weaken the list. These three
changes weaken it too, and each is a change to a trust path:

- **The helpers.** A change to `tests/unit/_GuardAttacks.ps1` can make a
  helper give back nothing. For example, `Get-SfAttackProblem` that gives
  back no problem passes every case, and `Get-SfAttackMissingCheck` that
  gives back nothing passes the coverage rule.
- **The test file.** A change to `tests/unit/GuardAttacks.Tests.ps1` can
  remove an assertion, or skip the cases.
- **The passing proof and its variants.** A change to `baseProof` or to an
  allowed variant in `tests/fixtures/guard-attacks/attacks.json` changes
  what every case starts from. For example, `factoryMergesByItself` set to
  false turns off the shared-account refusal, and a wider `trustedSources`
  list lets a record count that should not.

## What it must prove

- A test reads a planted diff that removes an attack case, and a planted
  diff that changes an expected check. Each is marked as a trust path
  change.
- A planted diff that changes the edits of a case, one that changes its
  `raw` text, and one that changes its `failsIn` are each marked as a trust
  path change.
- A planted diff that changes `tests/unit/_GuardAttacks.ps1`, a planted diff
  that changes `tests/unit/GuardAttacks.Tests.ps1`, and a planted diff that
  changes `baseProof` or an allowed variant are each marked as a trust path
  change.
- A planted diff that only adds a case is not marked.
- Mutation checks: each rule is broken once, and its test fails.
- The rule is written in AGENTS.md section 5 and in the review-rules skill,
  and `tools/Update-SfCopilotInstructions.ps1` is run.
