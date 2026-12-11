# SF-CI-READ-TOKEN-TEXT-1: the design's section on the PC worker's token still says that the factory reads check runs

**OPEN.** Filed 2026-12-11 by SF-CI-RESULT-READ-1. Kind: docs.

> **Open board** | Open work | 122 | **SF-CI-READ-TOKEN-TEXT-1** | **The design's section on the PC worker's token still says that the factory reads CI result through check runs** |

## What it is

Design section 5, The worker's token on the PC, Measured, says: "The
factory reads `CI result` with `commits/{sha}/check-runs` ... Until then,
each part that reads check runs on the PC gets a failed read."

SF-CI-RESULT-READ-1 moved every read of `CI result` to the jobs of the
workflow runs (design section 5, How the factory reads CI result). That
section belongs to the open branch of SF-WORKER-ADMIN-TOKEN-1 (draft pull
request 107), so SF-CI-RESULT-READ-1 did not change it.

## What it must prove

- After both branches are on main, the bullet names the new read and
  points to How the factory reads CI result, and no sentence of
  `docs/design.md` says that the factory reads `commits/{sha}/check-runs`.
- A search of `docs/design.md` for `check-runs` finds only the measured
  403 row of the table and the history.
