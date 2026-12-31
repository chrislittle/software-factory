# SF-APP-CI-HISTORY-1: the job panel shows the CI result of the head commit only

**OPEN.** Filed 2026-12-31 by SF-APP-ONE-JOB-1. Kind: design and code.

> **Open board** | Open work | 164 | **SF-APP-CI-HISTORY-1** | **When CI fails and the builder pushes a fix, the failed CI result goes out of the list of what happened to the job** |

## What is wrong

The app snapshot reads the `CI result` runs of the head commit of each pull
request. The list "What happened to this job" takes the CI result from there
(`docs/design.md` section 11). When CI fails on one commit and the builder
pushes a new commit, the next read has only the new commit. The line "CI
result failed" then goes away. The owner sees a new round of the builder and
cannot see why.

The design and the user guide say that the list shows the newest commit only.

## What to decide first

- Where the older results come from. One more read for each commit makes the
  read longer, and the page then reads less often (SF-APP-READ-GROWTH-1).
  A record on the job ticket costs no more reads.

## What it must prove

- A test with a failed CI result on an older commit and a passed one on the
  head commit shows both lines, each with its own commit and time.
- An older result that GitHub did not give shows Not known, never a pass.
- The count of requests for one read is in this item, before and after.
