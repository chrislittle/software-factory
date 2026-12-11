# SF-CI-RESULT-READ-1: the factory reads CI result through check runs, which the PC's token with no admin rights cannot read

**OPEN.** Filed 2026-12-11 by SF-WORKER-ADMIN-TOKEN-1. Kind: code.

> **Open board** | Open work | 119 | **SF-CI-RESULT-READ-1** | **The guard, the coordinator and the app read CI result through check runs, and the PC's new token cannot read check runs, so no job can merge from the PC** |

## What it is

The PC's `gh` now uses a fine-grained personal access token with no admin
rights (SF-WORKER-ADMIN-TOKEN-1, design section 5, The worker's token on
the PC). GitHub refuses `commits/{sha}/check-runs` to that token: 403,
"Resource not accessible by personal access token", and the header names
Checks, read, which a fine-grained token cannot have (measured 2026-12-11).

The factory reads `CI result` that way in three places:
`MergeProofGitHub.ps1` (the guard's proof), `CoordinatorGitHub.ps1` and
`AppSnapshotGitHub.ps1`. A failed read is a wait, so no job merges without
proof, but no job merges at all from the PC.

The same token reads `actions/runs?head_sha=` and the jobs of a run with
Actions, read. The jobs list has the job `CI result`, its conclusion and its
head commit (measured 2026-12-11 on the sandbox).

## What it must prove

- The guard's proof, the coordinator and the app read `CI result` from the
  jobs of the workflow runs of the exact commit. Each rule that the check
  run read held (the exact commit, a run on that commit, a failed read is
  unknown) holds for the new read, with Pester and node tests and a
  mutation check for each.
- A job name `CI result` in a workflow that a builder pushed cannot pass as
  the proof. The check run read has the same question; the new read
  answers it with a test.
- A sandbox run on the PC with the new token reads `CI result` as passed
  on a green commit.
