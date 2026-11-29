# SF-CONFLICT-NO-CI-1: a pull request with a merge conflict and no CI result does not wait in silence

**DONE 2026-11-29.** PR: feat/sf-coordinator-events-1. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CONFLICT-NO-CI-1** | 2026-11-29. **A job at CI with no CI result and main not merged in waits for the owner with the main-merge reason, not in silence** |

## What it is

Design section 14.3. GitHub does not run a `pull_request` workflow while
the pull request has a merge conflict
(https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows,
read 2026-11-29). This item also measures it once in `factory-sandbox`.

Then the step table: at CI, with an open pull request, no `CI result` and
"main merged in" false, the answer is the same as for a branch that does not
hold main (SF-MAIN-MERGE-1), never a plain wait. The review also asks that
SF-MAIN-MERGE-1 is built before the first batch.

## What it must prove

- A pull request with a merge conflict in `factory-sandbox` gets no CI run,
  measured.
- A Pester test of `Get-SfNextStep`: at CI, no `CI result` and main not
  merged in gives the main-merge answer; with main merged in, it stays a
  wait.
- A mutation that drops the main-merged-in term fails a test.

## Done (2026-11-29)

Built in one branch with SF-COORDINATOR-EVENTS-1. `docs/design.md` changed
first: a new row in the step table of section 5, and "A pull request with
no CI result" in section 14.3.

**What changed.** `Get-SfNextStep`, at CI with an open pull request: one
answer for a branch that does not hold main (`$mainAnswer`, the answer of
SF-MAIN-MERGE-1), used both with no `CI result` and with a passed one. With
no `CI result` and "main merged in" false, the job waits for the owner with
"Main is not merged into the branch.", never a plain wait. With "main merged
in" true or Not known, it stays the wait for the `CI result`.

**Tests** (`tests/unit/StepTable.Tests.ps1`): no `CI result` with main not
merged in gives the same step and reason as a passed `CI result` with main
not merged in, with the needs-owner label and no guard or worker; with main
merged in true, and Not known, it stays a wait.

**Mutation checks: 2 applied, 2 caught.**

- M13 no main-merge check at no `CI result`: caught.
- M14 "main merged in" Not known read as not merged in: caught (2 tests).

**What was left out.** The measurement in `factory-sandbox` that a pull
request with a merge conflict gets no CI run needs a sandbox pull request
with a conflict: SF-CONFLICT-NO-CI-PROBE-1.
