# SF-GUARD-ATTACK-TESTS-1: a fixed list of bad merges that the guard must refuse on every pull request

**OPEN.** Filed 2026-12-10 by SF-OWNER-DECISIONS-1. Kind: tests.

> **Open board** | Stage 1: pieces | 12 | **SF-GUARD-ATTACK-TESTS-1** | **No fixed list of bad merges proves on every pull request that the guard still refuses each one** |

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
