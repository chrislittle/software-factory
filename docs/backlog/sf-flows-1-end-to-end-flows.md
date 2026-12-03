# SF-FLOWS-1: every flow of the factory runs end to end in the sandbox

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: sandbox run.

> **Open board** | Stage 2: flows | 10 | **SF-FLOWS-1** | **No job has yet gone from intake to merged with every gate** |

## What it is

Design section 10, stage 2. After the pieces of stage 1 pass, the flows run end
to end in `factory-sandbox`. Features, priority, versions and the release have
their own items (SF-FEATURES-1, SF-PRIORITY-1, SF-VERSIONS-1,
SF-RELEASE-FLOW-1).

## What it must prove

Each flow, run in the sandbox, with its result written here:

- intake to merged, with every gate;
- sent back by review, then merged;
- CI fails, the job goes back to the builder with the failing test;
- 3 rounds, then the job waits for the owner;
- main goes red after a merge: merging stops, the failure is filed as the
  first job, and the owner is told; the fix is a revert pull request, never a
  rewrite of main;
- the owner pauses the factory: no merge and no new worker until he resumes;
- two events at once for one job: one step, not two;
- a day with the PC off: cloud jobs still start, finish and merge, and PC-only
  jobs wait and say why;
- the app closed and opened again mid-batch: every job carried on.

Found again by SF-SECURITY-REVIEW-1 (SR-06), 2026-11-29: no job has gone from item file to merge, and the review says most of the remaining risk is at the joints. The freeze it asks for is SF-SCOPE-FREEZE-1 (`docs/reviews/2026-11-30-security-and-engineering-review.md`).

## Added 2026-12-03 (SF-LOOPS-DESIGN-1)

The owner decided on 2026-12-03 that three items come before this run
(design section 14.10): SF-DONE-MEANS-1, SF-FAIL-BEFORE-PASS-AFTER-1 and
SF-GAMING-REVIEW-1. The flow "intake to merged, with every gate" then has
these gates too. The flow "main goes red after a merge" is the first
feedback source of the outer loop (design section 3b; SF-OUTER-LOOP-1).
