# SF-CI-FAIL-LIMIT-1: a job that fails CI again and again stops and waits for the owner

**OPEN.** Filed 2026-11-28 by SF-STEP-TABLE-1. Kind: design and code.

> **Open board** | Open work | 40 | **SF-CI-FAIL-LIMIT-1** | **A job can go between the builder and CI with no limit** |

## What it is

Design section 5: when `CI result` fails, the job goes back to the builder
with the failing test. Only a review "fix" adds a round, so round 3 of 3 does
not stop a job that fails CI each time. The step table (SF-STEP-TABLE-1)
follows the design: same round after a CI failure. Each builder run costs a
worker, a review and a CI run.

The owner decides the limit (design section 12, spend). Options: a CI failure
adds a round too, or a separate count of CI failures per round. The change
goes into `docs/design.md` first.

## What it must prove

- A job whose CI fails a set number of times waits for the owner with a
  plain reason, and no builder starts again.
- The count reads from GitHub (worker starts keyed by round and commit), not
  from a memory, so a run stopped at any action counts the same.
- One mutation for the limit.

## Note from SF-OUTSIDE-FINDINGS-1 (2026-12-16)

SF-COPILOT-FIX-ROUND-1 sends a failed CI run back to the Copilot cloud
agent with no owner click. Its sandbox run proves this limit for that
builder too.

## Note from SF-CLOUD-TEST-TOOLS-1 (2026-12-16)

A cloud builder now pushes also when a test still fails
(`src/routines/cloud-worker.prompt.md`, step 10). So a builder that cannot
fix a test pushes a red head each time, and the job goes between the
builder and CI more often. This limit is what stops that loop.
