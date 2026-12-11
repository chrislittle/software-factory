# SF-CI-RESULT-READ-SANDBOX-1: a sandbox run on the PC with the fine-grained token reads CI result as passed

**OPEN.** Filed 2026-12-11 by SF-CI-RESULT-READ-1. Kind: probe.

> **Open board** | Stage 2: flows | 51 | **SF-CI-RESULT-READ-SANDBOX-1** | **No run with the PC's fine-grained token has read CI result through the jobs of the workflow runs yet** |

## What it is

SF-CI-RESULT-READ-1 moved every read of `CI result` from
`commits/{sha}/check-runs` to `actions/runs?head_sha=` and
`actions/runs/{id}/jobs` (design section 5, How the factory reads CI
result). The probe of SF-WORKER-ADMIN-TOKEN-1 measured on 2026-12-11 that the
fine-grained token reads both calls with HTTP 200. The unit tests run on
answers recorded with the owner's OAuth token.

When SF-CI-RESULT-READ-1 was built, `gh` on the PC was signed in with the
owner's OAuth token again. So no run of the factory's own code with the
fine-grained token read `CI result` end to end.

## What it must prove

- With `gh` signed in with the fine-grained token of design section 5 (The
  worker's token on the PC), `Get-SfMergeProofJson` on a sandbox pull
  request with a green head gives `ciResult.runs` with each `CI result` job
  completed with success, and the guard gives no `ciResult` reason.
- The coordinator run reads the same job at CI with no failed read of the
  CI result, and the app snapshot shows its `CI result` runs.
- The record of the run goes into design section 5, with its date.
