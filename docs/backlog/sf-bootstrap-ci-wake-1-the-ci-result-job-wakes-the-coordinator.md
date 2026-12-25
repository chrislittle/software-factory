# SF-BOOTSTRAP-CI-WAKE-1: the CI result job the bootstrap adds also wakes the coordinator routine

**OPEN.** Filed 2026-11-28 by SF-BOOTSTRAP-1. Kind: code and sandbox run.

> **Open board** | Stage 1: pieces | 24 | **SF-BOOTSTRAP-CI-WAKE-1** | **The bootstrap's CI result job does not yet wake the coordinator when CI finishes** |

## What it is

Design section 5: routines have no trigger for a finished CI run, so the
target's last CI job adds a label with its job token, and that label event
wakes the coordinator routine (measured in SF-ROUTINE-PROBES-1, probe 2).

The `CI result` job that SF-BOOTSTRAP-1 writes passes or fails on the needed
jobs' results, as the factory's own does. It adds no label. So a target made
by the bootstrap does not wake the coordinator when CI finishes; only the
hourly run finds the job.

The step needs a workflow permission to write labels on pull requests or
issues, which `contents: read` alone does not give. Which label, on which
issue, and the narrowest permission, are for this item, with sources.

**Since 2026-12-24 the guard knows each step of the `CI result` job**
(SF-CI-RESULT-STEP-1). A step after the check can have only `name`, `run`,
`shell` and `env`. A wake step runs whatever the result is, so it needs an
`if`, and the guard refuses that. This item must add its exact step to the
guard's list (`Private/bootstrap/CiResultJob.ps1`), or put it in a job of its
own. Change design section 5, Merging, first.

## What it must prove

- The guard accepts the job that the bootstrap writes with the wake step, and
  refuses the same step with one character changed.

- Pester tests: the generated job has the label step only when the
  coordinator is the routine, with the narrowest permission, and the label
  step runs whatever the result is.
- In `factory-sandbox`: CI finishes on a job's pull request and the
  coordinator wakes within a minute.
