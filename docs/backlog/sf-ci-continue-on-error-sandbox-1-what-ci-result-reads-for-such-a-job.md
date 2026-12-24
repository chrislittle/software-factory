# SF-CI-CONTINUE-ON-ERROR-SANDBOX-1: measure what CI result reads for a failed job with continue-on-error

**OPEN.** Filed 2026-12-24 by SF-CI-CONTINUE-ON-ERROR-1. Kind: probe.

> **Open board** | Stage 2: flows | 13 | **SF-CI-CONTINUE-ON-ERROR-SANDBOX-1** | **Not measured: what the CI result job reads for a failed job with continue-on-error, and the guard's refusal on a real pull request** |

## What it is

The guard refuses a CI workflow that has `continue-on-error` on a job or on a
step (SF-CI-CONTINUE-ON-ERROR-1). GitHub's pages say that a failed step with
the key has the conclusion success. They do not say what
`needs.<job_id>.result` is for a failed job that has the key on the job
(pages Workflow syntax and Contexts, read 2026-12-24). The refusal does not
depend on the answer. The design says "not verified" until it is measured.

The refusal itself was tested on recorded and made texts only. No real pull
request showed it.

## What it must prove

- In `factory-sandbox`, on a branch: one job fails with
  `continue-on-error: true` on the job, and one job has a failing step with
  `continue-on-error: true` on the step. The log of the `CI result` job gives
  `needs.<job_id>.result` for each, and the conclusion of the run is recorded.
- The guard refuses that pull request and names the two jobs.
- The guard gives no such reason for the same pull request with
  `continue-on-error: false`.
- `docs/design.md` section 5 states the measured result, with its date.
