# SF-PAUSE-WORKERS-1: the coordinator reads the pause before it starts a worker

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Open work | 73 | **SF-PAUSE-WORKERS-1** | **A paused factory still starts builders and spends their runs** |

## What it is

Design sections 4 and 14.2 (decided 2026-11-29 from SF-ARCH-REVIEW-1). Only
the merge proof and the guard read `factory:paused` today. This item makes
the coordinator read the pause from the control issue before any worker
start, by the owner-only rule of design section 4
(`src/SoftwareFactory/Private/mergeproof/MergeProofOwnerFields.ps1`). One
rule, one function: the coordinator calls the same function as the merge
proof.

- Pause true: no worker starts, and the job keeps its state.
- Pause Not known: nothing starts, and the rule of SF-READ-WAIT-1 applies.
- A worker that already runs is not stopped.

It needs SF-COORDINATOR-1 merged first.

## What it must prove

- Pester tests: a pause set by an owner starts no builder and no reviewer; a
  pause label set through a GitHub App (Not known) starts nothing; no pause
  starts the worker.
- A kill-resume test: a run stopped after the pause read and run again
  starts no worker while the pause is on.
- A mutation that skips the pause read fails a test, and so does one that
  reads Not known as false.
- In `factory-sandbox`, with the pause on, a ready job stays at Ready
  through one coordinator run (SF-FLOWS-1, the pause flow).
