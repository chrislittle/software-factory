# SF-STEP-TABLE-1: the coordinator moves each job one step by a fixed, tested table

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Stage 1: pieces | 11 | **SF-STEP-TABLE-1** | **No code yet decides the next step of a job from its labels** |

## What it is

Design section 5, "The step table", and section 4 (the labels and the one
status comment). A pure function: given a job's state read from GitHub (its
labels, its status document, its pull request, its CI result, its worker), it
gives the one next step and the label change, or "wait". The coordinator does
the step through the boundary folder (hard rule 2).

| Job is at | When | It does |
|---|---|---|
| Ready | a builder of its work type has room | starts the builder -> Building |
| Building | the branch is pushed and the builder has finished | starts the reviewer, and the security reviewer on a risky path -> Review |
| Review | the verdict is SHIP | opens the pull request -> CI |
| Review | the verdict is fix | back to the builder with the findings, round + 1; after round 3 -> Waits for the owner |
| CI | `CI result` passed on the head, main merged in | the guard checks, then merge -> Merged |
| CI | `CI result` failed | back to the builder with the failing test |

The job ticket status comment has a schema (`job-status`, hard rule 1).

## What it must prove

- One Pester test for each row, and for "wait" when no row applies.
- Every step is safe to run again (hard rule 3): a kill-resume test stops the
  step at each point (before the label write, after it, after the worker
  start) and runs it again; the job ends in one correct state and no worker
  starts twice.
- Two events for one job at once lead to one step, not two (the lock is
  proven in SF-ROUTINE-PROBES-1; this proves the step reads it).
- Round 4 never starts: after round 3 the job waits for the owner.
- The schema `job-status` with a sample, and a contract test.
