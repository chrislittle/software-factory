# SF-SCOPE-FREEZE-1: new parts keep coming while no job has gone from item file to merge

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-08, the freeze; SR-06). Kind: owner decision.

> **Open board** | Waiting on the owner | 18 | **SF-SCOPE-FREEZE-1** | **The review asks to stop new parts until one job goes the whole way in the sandbox** |

## What it is

Each part of the factory is tested alone, and each known mismatch between
parts fails safe: the job stops and nothing merges. But no job has gone
from item file to merge yet (review, SR-06). The review says most of the
remaining risk is at the joints between parts. It measured 178 item files,
42 of them done.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-08 and SR-06) asks for:

1. No new scope until one job runs end to end in the sandbox (SF-FLOWS-1).
2. Each defect that run meets is fixed first.

Scope is the owner's decision (design section 12).

## What it must prove

- The owner's decision, written in `docs/design.md` section 12 or 14: the
  freeze, what it stops, and what it lets through (fixes, security items,
  the flow itself).
- When the freeze ends: the record of the one sandbox run, from item file
  to merge, in SF-FLOWS-1.
