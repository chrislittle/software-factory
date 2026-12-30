# SF-PAUSE-WAKE-1: the end of the pause wakes the jobs that waited

**DONE 2026-12-30.** PR: fix/sf-pause-wake-1-the-end-of-a-pause-wakes-the-jobs. Filed 2026-12-30 by SF-FIRST-RUN-SANDBOX-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PAUSE-WAKE-1** | 2026-12-30. **When the owner removes the pause, the jobs that waited go on with no other event** |

## What was wrong

The owner removed the pause in the public sandbox before the first job. The
event of the label started a coordinator run (run 52838197172). That run said
"Issue 9 is the lock issue or the control issue. Nothing to do." The job stayed
at To sort. A comment on the job ticket had to wake it.

The target has no hourly schedule by default, so with no other event the job
waited with no end. The owner said that this must be automatic.

## What it must prove

- The removed pause starts the builder of a job that waited, once.
- An event of the control issue steps no job while the pause is on or Not
  known.
- The control issue is never a job itself.
- With the comment lock, a control issue that is also the lock issue wakes no
  job, because each lock comment is an event of it. The GitHub Actions host has
  no such lock, so there it wakes the jobs.
- The run does intake, and makes one job ticket for each open item file.

## Done (2026-12-30)

- `Invoke-SfCoordinatorRun`: a run for the control issue reads the pause. With
  the pause off, it steps the open job tickets as a run with no issue does.
- Design sections 14.2 and 14.5, and the user guide.
- Tests in `tests/unit/Coordinator.Tests.ps1`. Mutations: 7 applied, 7 caught
  (the old code, the pause on ignored, the pause Not known ignored, the lock
  issue wakes with the comment lock, the lock issue left out on the GitHub
  Actions host, no intake, the control issue as a job).
- The independent review found five points: the lock issue rule on the GitHub
  Actions host, old sentences in seven places, no test of intake, and two
  points of this file. All are fixed.
- Not proven yet: a removed pause in the public sandbox with this module copy.
  The sandbox has the older copy until its next update
  (SF-FIRST-RUN-SANDBOX-1 records the result).
