# SF-COORDINATOR-1: the coordinator routine moves each job one step, under a lock, and never makes a merge the guard did not allow at that moment

**OPEN.** Filed 2026-11-29 by SF-ROUTINE-PROBES-1. Kind: code and sandbox run.

> **Open board** | Stage 1: pieces | 26 | **SF-COORDINATOR-1** | **No coordinator yet moves a job from one step to the next by itself** |

## What it is

Design section 5. The routine probes measured what a routine can do: it wakes
on an issue or pull request event, on a label a CI job adds, and on an hourly
timer; it writes through the REST interface; a lock made of claim comments let
one of two runs act; and its auto mode safety check refused the merge call.
This item builds the coordinator from those facts:

- the routine prompt, which only calls the factory's own entry point (for
  example `Invoke-SfCoordinatorRun`) and never decides a step itself;
- the entry point: read the job fresh from GitHub, take the lock, run the
  step table (SF-STEP-TABLE-1) until it answers "wait", do each step through
  the boundary folder, release the lock;
- the lock code (design section 5): only the coordinator's own comments
  count, every page is read, a stale claim is taken over with
  `release job N stale <claim id>` after a time limit longer than the longest
  run, the winner reads the lock again before each step and stops if a
  release follows its claim, and the decision is tested code, never a model;
- a fixed number of steps in one run at most, and a step that fails stops the
  run and the job waits for the owner;
- the merge path: the guard (SF-GUARD-1) runs again on the head at merge
  time, and the merge call carries that commit id; until the owner decides
  who makes the call (docs/owner-actions.md), a job the guard allows waits at
  `factory:ci` and its status comment says so;
- every routine the factory makes asks for no connectors
  (`clear_mcp_connections: true`): a routine made without that got every
  connector of the account (measured);
- the lock issue number comes from the settings file (SF-SETTINGS-1);
- a label write from a routine, which the probes did not yet measure.

## What it must prove

- Pester tests of the lock decision: two claims, a late claim after a
  release, a stale claim and its takeover, a slow winner that finds a release
  after its claim and stops before its next step, a claim by another account
  (ignored), comments on more than one page, the footer Claude Code adds; a
  mutation for each rule.
- Pester tests that a run stops at the step limit and that a failed step
  makes the job wait for the owner.
- Pester tests that the entry point runs the step table until "wait" and
  starts no worker twice (a kill-resume test at each point, hard rule 3).
- A Pester test that a failed read of a work type's running jobs (the
  `worker:<type>` labels) reaches `Select-SfWorkType` as Not known (a `$null`
  count), never as 0 running, so the PC limit of 4 is never passed
  (SF-REGISTRY-1 review).
- In `factory-sandbox`: two events at once for one job act once, ten times
  in a row; an event that arrives while the lock is held is acted on by the
  winner; a routine writes a label.
- The routine is made with no connectors, and a test of the routine's
  definition fails if it asks for any.