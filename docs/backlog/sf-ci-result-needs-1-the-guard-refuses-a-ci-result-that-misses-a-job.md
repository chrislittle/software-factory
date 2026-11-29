# SF-CI-RESULT-NEEDS-1: the guard refuses a merge when the target's CI result job does not need every other job

**OPEN.** Filed 2026-11-29 by SF-BOOTSTRAP-1 (review). Kind: code.

> **Open board** | Stage 1: pieces | 7 | **SF-CI-RESULT-NEEDS-1** | **A job added to the target's CI after the bootstrap can be left out of CI result, and the guard does not see it** |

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
