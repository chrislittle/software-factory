# SF-CI-RESULT-NEEDS-1: the guard refuses a merge when the target's CI result job does not need every other job

**DONE 2026-11-29.** PR: feat/sf-merge-proof-1. Filed 2026-11-29 by SF-BOOTSTRAP-1 (review). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-RESULT-NEEDS-1** | 2026-11-29. **The guard refuses a merge when the CI result job at the head commit does not need every other job, or has no if: always()** |

## What it is

The bootstrap (SF-BOOTSTRAP-1) adds a `CI result` job that needs every job
the workflow has at that time. A job added later, by the owner or by a
builder, is not in its `needs` unless somebody adds it. Then `CI result` can
pass while that job fails, and the guard reads a pass that does not cover
the whole CI.

The factory's own CI has the model: `tests/unit/CiResult.Tests.ps1` fails
when the `CI result` job of `.github/workflows/ci.yml` does not need every
other job. The target has no such test.

The fix: the merge proof (SF-MERGE-PROOF-1) reads the target's workflow file
on the head commit, and says whether its `CI result` job needs every other
job of that workflow and runs with `if: always()` (the reader in
`src/SoftwareFactory/Private/bootstrap/CiWorkflow.ps1` does this). The guard
refuses the merge when it does not, or when the read failed (Not known).

## What it must prove

- Pester tests: a proof whose workflow has a job that `CI result` does not
  need is refused, with a reason that names the job; a proof whose workflow
  read failed is refused as Not known; a complete one is allowed.
- A mutation for each refusal (CLAUDE.md hard rule 12).
- The workflow is read at the head commit, never at main or an older commit.
- In `factory-sandbox`: a pull request that adds a job to the CI and not to
  `CI result` is refused by the guard.

## Done (2026-11-29)

This item is folded into SF-MERGE-PROOF-1 (branch feat/sf-merge-proof-1). The
fix lives entirely in the merge proof and its schema change to v2, so a
separate pull request would need a second change of the merge-proof schema.

- The merge proof finds the CI workflow: the one workflow file on main that
  has a `CI result` job. It reads that same file at the head commit, never
  at main. It writes `ciResultJob`: found, `missingNeeds` and `hasAlways`.
  These come from the bootstrap's own rule (`Get-SfCiResultJobState`).
- The guard refuses when the job is not there, when a job is missing from its
  `needs` (the sentence names each job), or when it has no `if: always()`.
- A null or unreadable `ciResultJob` is refused as Not known. A job id that
  is not a GitHub job id is never put into a sentence.
- The tests are in `tests/unit/Guard.Tests.ps1` and
  `tests/unit/MergeProof.Tests.ps1`. One case adds a job to the recorded
  sandbox CI workflow at the head, and the guard names that job.
- Mutation checks G5 to G9, G11, G13, G14, M9 to M12 and M25 are all caught.
  The SF-MERGE-PROOF-1 Done section lists each one.
- Left: the run on a real sandbox pull request is SF-MERGE-PROOF-SANDBOX-1.
  A `CI result` step whose script passes when a job fails is
  SF-CI-RESULT-STEP-1.
