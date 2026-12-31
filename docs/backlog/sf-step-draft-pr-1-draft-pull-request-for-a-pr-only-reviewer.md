# SF-STEP-DRAFT-PR-1: the step table opens a draft pull request for a reviewer that reads only a pull request

**OPEN.** Filed 2026-11-29 by SF-STEP-TABLE-1. Kind: code.

> **Open board** | Open work | 30 | **SF-STEP-DRAFT-PR-1** | **A reviewer that reads only a pull request gets no draft pull request yet** |

## What it is

Design section 5 says: if a reviewer of the job reads only a pull request
(Copilot code review), the coordinator opens the pull request as a draft at
Building to Review, and marks it ready at the SHIP. The design calls this
whole path "to prove" in the review bake-off (SF-REVIEW-BAKEOFF-1).

On the GitHub Actions host the coordinator opens no pull request, and its
permission only reads them (design section 14.5, Who opens the job's pull
request; SF-ACTIONS-HOST-PR-1). So this path also needs a decision for that
host: who opens the draft, and who marks it ready.

SF-STEP-TABLE-1 does not build it. No input yet says which reviewer reads
only a pull request: that is a work-type registry or settings value
(SF-REGISTRY-1, SF-SETTINGS-1). The verdict rule (`Verdict: SHIP` or
`Verdict: FIX FIRST`, nothing else) belongs to the boundary that reads the
verdicts (SF-COORDINATOR-1, SF-VERDICT-SOURCE-1).

SF-CI-AFTER-REVIEW-1 (2026-12-31) made the pull request open after the review.
This reviewer cannot follow that order. Measure also if the CI of the target
runs on the draft: GitHub's page names no exception for a draft (design section
14.5, Copilot).

## What it must prove

- With a reviewer that reads only a pull request: Building to Review opens a
  draft pull request before the reviewer starts; a run stopped after the
  label write opens it at Review; SHIP marks the draft ready.
- Without one: no draft, as today.
- The kill-resume test in `tests/unit/StepTable.Tests.ps1` passes for both.
- One mutation for each new rule.
