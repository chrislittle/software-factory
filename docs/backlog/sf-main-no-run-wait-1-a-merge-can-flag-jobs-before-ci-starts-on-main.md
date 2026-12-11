# SF-MAIN-NO-RUN-WAIT-1: right after a merge, the guard can see no CI run on main, and the job waits for the owner

**OPEN.** Filed 2026-11-30 by SF-SECURITY-PASS-STALL-1. Kind: probe, then code.

> **Open board** | Stage 1: pieces | 19 | **SF-MAIN-NO-RUN-WAIT-1** | **A job asked right after a merge can wait for the owner because CI has not started on main yet** |

## What is wrong

SF-SECURITY-PASS-STALL-1 classifies each refusal of the guard (design section
5, Which refusals clear by themselves). A mainGreen refusal other than "did
not finish" needs the owner. That includes "CI result on main: no run of the
CI workflow by GitHub Actions is on commit <x>."

A merge moves the head of `main`. A push to `main` starts CI there. The
guard's check on `main` reads the `CI result` CHECK RUN of the new head of
`main` (`check-runs?check_name=CI result`, `Get-SfMergeProofJson`,
`MergeProofGitHub.ps1`), not only the workflow run. GitHub may create that
check run only when the `CI result` job starts, and that job is the last job
of CI. So the time with no check run can be the whole CI time on `main`, not
a few seconds. If the coordinator asks the guard for another job in that
time, the guard finds no run on the new head of `main`. The job then waits
for the owner, and the owner must remove the label by hand, though the run
would have come.

When GitHub creates the `CI result` check run, and so how long that time is,
has not been measured.

## What it must prove

- A sandbox measurement (factory-sandbox): the time from a merge to `main`
  until the `CI result` check run of the new head of `main` is listed by the
  REST interface (`check-runs?check_name=CI result`), over at least 10
  merges, with the date. Record also when the workflow run is listed, and
  whether the check run is listed before its job starts.
- If the time is not zero: a design change first, then a rule that the step
  table reads "no run on the head of main" as a plain wait for a fixed time
  after the head of `main` moved, and as an owner wait after it. Tests for
  both sides of the limit, and a mutation of each.

## Added 2026-12-11 (SF-CI-RESULT-READ-1)

The guard's check on `main` now reads the `CI result` job of each workflow
run of the head of `main` (`actions/runs?head_sha=` and
`actions/runs/<id>/jobs`), not the check runs. When the jobs list of a run
first shows the `CI result` job, and with what status, is not measured.
Measure it with the jobs list in this item's probe.