# SF-CI-CONTINUE-ON-ERROR-1: a CI job with continue-on-error can fail while the CI result proof reads it as passed

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-14). Kind: code.

> **Open board** | Stage 1: pieces | 53 | **SF-CI-CONTINUE-ON-ERROR-1** | **The guard does not see a CI job marked continue-on-error, so a failed test job can count as passed** |

## What it is

The guard checks that the `CI result` job on the head commit needs every
other job (`src/SoftwareFactory/Private/bootstrap/CiWorkflow.ps1`). It does
not see a job with `continue-on-error: true`. The review says such a job's
result is success when it failed; that is not verified here against
GitHub's documentation. It also does not see a test step that cannot fail.

Both need a change under `.github/**`, which is risky by default, so the
security reviewer is the control. A test script outside `.github` can also
be made empty; then the reviewer is the only control. The workflow reader
finds `always()` by a text match; it answers Not known for a shape it does
not know.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-14) asks for:

1. `Get-SfCiResultJobState` reports any job with `continue-on-error`, and
   the guard refuses it.
2. The security reviewer's checklist names both checks: no
   `continue-on-error` on a job that `CI result` needs, and no test step
   that cannot fail.

## What it must prove

- GitHub's documentation page for `continue-on-error` and job results, read
  with the date.
- Guard tests: a workflow with `continue-on-error: true` on a needed job is
  refused; on the job level and on the step level; `false` passes.
- A mutation check of the refusal (CLAUDE.md hard rule 12).
- The security reviewer template holds the two checks, with a test.
