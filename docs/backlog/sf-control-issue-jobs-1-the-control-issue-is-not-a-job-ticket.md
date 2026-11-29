# SF-CONTROL-ISSUE-JOBS-1: the app and the coordinator leave the control issue out of the job tickets

**OPEN.** Filed 2026-11-29 by SF-MERGE-PROOF-2. Kind: code.

> **Open board** | Stage 1: pieces | 14 | **SF-CONTROL-ISSUE-JOBS-1** | **A paused factory makes the control issue look like a job ticket with a state the step table does not know** |

## What it is

SF-MERGE-PROOF-2 put the owner's switches on the control issue as the labels
`factory:paused` and `factory:release-stop` (design section 4, The control
issue). The control issue is not a job ticket.

Two readers take any issue with a `factory:` label as a job ticket:

- the app snapshot (`Test-SfAppJobIssue` in
  `src/SoftwareFactory/Private/app/AppSnapshot.ps1`, and
  `tools/Export-SfAppSnapshot.ps1`): the control issue would show as a job
  whose state is Not known;
- the coordinator's pick of jobs (SF-COORDINATOR-1, on its own branch when
  this was filed): it could read the control issue as a job and make it wait
  for the owner.

`Get-SfJobLabelState` already reads `factory:paused` on a job ticket as a
state it does not know (`tests/fixtures/job-labels.json`). That is right for
a job ticket. The fix is in the readers that choose the job tickets: they
leave out the issue that the settings file names as `controlIssue`, and the
lock issue.

SF-MERGE-PROOF-2 did not change these readers: the coordinator branch owns
its files, and the app snapshot file is changed on that branch too.

**The coordinator half is done** on branch `feat/sf-coordinator-1`
(SF-COORDINATOR-1, review round 1, finding 4). The run skips the lock issue
and the `controlIssue` of the settings file, on an event and in the hourly
run (`SkipIssues` in `Invoke-SfCoordinatorRun`, `Select-SfJobsToStep`).
Tests in `tests/unit/Coordinator.Tests.ps1`: "the control issue is never a
job" and "the pick leaves out every issue it is told to skip". Mutations
N5, J12 and P2 each fail a test. Only the app snapshot half remains.

## What it must prove

- A Pester test: the app snapshot of a target whose control issue has
  `factory:paused` shows no job for that issue, and shows each real job.
- A Pester test: the coordinator's pick never takes the control issue or the
  lock issue as a job. Done on `feat/sf-coordinator-1`.
- A mutation check for each reader: the filter removed, and its test fails.
  Done for the coordinator; to do for the app snapshot.
