# SF-MERGE-COMMAND-409-1: measure the merge command when a commit lands between the guard's check and the merge call

**OPEN.** Filed 2026-11-29 by SF-MERGE-COMMAND-1. Kind: probe.

> **Open board** | Stage 2: flows | 15 | **SF-MERGE-COMMAND-409-1** | **Not measured through the merge command: GitHub's refusal of a merge call after a later push** |

## What it is

The merge command runs the guard and makes the merge call in one run, a few
seconds apart. A push in those seconds is caught by GitHub, not by the guard:
the merge call carries the allowed commit, and GitHub answers HTTP 409 when
the head moved. That answer is measured for a bare merge call
(SF-ROUTINE-PROBES-1, 2026-11-29) and tested with the boundary mocked
(`tests/unit/MergeCommand.Tests.ps1`). The SF-MERGE-COMMAND-1 sandbox proof
measured a push before the run (the guard refused); it did not reach the
409 path through the tool, because a push by hand cannot land in that gap.

## What it must prove

- In `factory-sandbox`: a probe job the guard allows, and a push to its
  branch timed to land after the guard's check and before the merge call (for
  example a run of the tool with a pause between the two, made for the probe
  only, never in the product).
- The tool prints that GitHub refused the merge with HTTP 409, merges
  nothing, and leaves the labels at CI.
- The measured answer and its date go into `docs/design.md` section 5 (The
  merge command).
