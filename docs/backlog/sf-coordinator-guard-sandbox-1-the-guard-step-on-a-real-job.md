# SF-COORDINATOR-GUARD-SANDBOX-1: the coordinator's guard step on a real job in factory-sandbox

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-GUARD-1. Kind: probe.

> **Open board** | Stage 2: flows | 12 | **SF-COORDINATOR-GUARD-SANDBOX-1** | **The coordinator's guard step is proven by tests only, not on a real job in factory-sandbox** |

## What it is

SF-COORDINATOR-GUARD-1 joined the merge proof writer to the coordinator's
guard step (design section 5, How the coordinator asks the guard). Its tests
drive the real guard on the schema's own sample proof and on the model of
GitHub. No real job has reached the step yet.

On 2026-11-29 no job ticket in `factory-sandbox` was at CI. The one open job
(issue 41) was at Building, with no builder end record and no trusted SHIP.
A job reaches CI with a trusted SHIP only after the builder finishes, the
review probe cloud scheduled task writes its verdict (the session runs it;
it is disabled), and CI runs on the head.

## What it must prove

In `factory-sandbox`, with at most 3 CI runs of the sandbox:

- A coordinator run on a job at CI with a passed `CI result` and a trusted
  SHIP builds the merge proof for the job's pull request, and the status
  comment says "The guard allowed the merge at commit <commit>." with the
  merge command.
- The merge command named in the status comment merges the job at that
  commit.
- A push after the guard's allow makes the next coordinator run decide
  again on the new head.
- Each refusal the run meets shows in the status comment in the guard's own
  words.
