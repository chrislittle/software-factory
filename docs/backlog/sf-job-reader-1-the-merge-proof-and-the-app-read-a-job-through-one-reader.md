# SF-JOB-READER-1: the merge proof and the app snapshot read a job through the coordinator's job reader

**OPEN.** Filed 2026-11-29 by SF-STEP-INPUT-1. Kind: code.

> **Open board** | Open work | 90 | **SF-JOB-READER-1** | **The coordinator, the merge proof and the app snapshot still read one job in three ways** |

## What it is

The architecture review (SF-ARCH-REVIEW-1, finding Q2.3) asked for one job
reader. SF-STEP-INPUT-1 built the coordinator's reader
(`Read-SfCoordinatorJob` with the pure parts in `CoordinatorJob.ps1`) and
made the verdicts come from the merge proof's own record reader
(`Get-SfJobRecord`). The merge proof (`Read-SfMergeProofAnswer`) and the app
snapshot (`Read-SfAppSnapshotReads`, `tools/Export-SfAppSnapshot.ps1`) still
make their own reads of the job ticket, its comments, its labels, its pull
request and its CI result.

What the three should share:

- the job ticket read, with its labels and every page of its comments;
- the status comment (`Find-SfCoordinatorStatusComment`);
- the pull request of the branch (`Select-SfJobPullRequest`): the merge
  proof today takes a pull request number from its caller;
- the CI result check runs of the head (`Read-SfCoordinatorCiResultRuns`
  and the merge proof's `ConvertTo-SfMergeProofCiRun`, which also reads the
  workflow runs). The coordinator's reader gives no `event` for a check run,
  so a passed result can show the push run's link before the
  `pull_request` run's link; the workflow runs give the event;
- the record reader (`Get-SfJobRecord`, shared already) and the workers
  (`Get-SfJobWorkers`).

If the job document then crosses to the app, it gets a schema in `schemas/`
(CLAUDE.md hard rule 1). GitHub stays the one store: no cache, and the merge
proof stays fresh for each merge.

## What it must prove

- A Pester test finds no job read in `src/` and `tools/` outside the one
  reader (the first bullet of SF-STEP-INPUT-1's What it must prove, which
  that item did not build).
- The merge proof and the app snapshot give the same answers as today for
  the recorded sandbox answers (`tests/fixtures/merge-proof/`).
- A passed CI result shows the `pull_request` run's link first.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 14 (later): no cache, and the same reads again in each run; two writers of the status comment; CI does not run the guard's mutation list; `Get-SfNextStep` has 587 lines.
