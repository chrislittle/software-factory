# SF-LIMIT-RACE-1: two coordinator runs for two jobs can each start a builder and pass a builder limit by one

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-1. Kind: code.

> **Open board** | Stage 1: pieces | 34 | **SF-LIMIT-RACE-1** | **Two jobs that start at the same moment can pass the PC limit of 4 builders by one** |

## What it is

The lock of design section 5 is held for one job. The builder limit
(design section 7, for example 4 PC builders) counts the open job tickets
at Building with the same `worker:<type>` label. SF-COORDINATOR-1 reads
that count fresh before each Ready step.

Two runs for two different jobs hold two different locks. If both read 3
running PC builders at the same moment, both start a builder, and 5 run.
Nothing measured how often two Ready jobs of one work type start in the
same seconds.

A limit across jobs needs a claim across jobs: for example a claim for
"room on work type <key>" on the lock issue, decided by the same rule as
the job lock.

## What it must prove

- A Pester test with two runs at once for two Ready jobs of one work type
  and 3 running: only one builder starts.
- A mutation of the new rule makes that test fail.
- `docs/design.md` section 5 names the claim and its rule first.
