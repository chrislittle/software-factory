# SF-SPEND-LIMIT-1: the coordinator counts its own claims and stops at the spend limit

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Open work | 78 | **SF-SPEND-LIMIT-1** | **The spend limits in the settings file are stored, and no code reads them** |

## What it is

CLAUDE.md hard rule 7. The settings file holds `spendLimits` (for example
`routineRunsPerHour: 20`), and no code reads them. The coordinator counts
its own claims of the last hour on the lock issue. At the limit, it does
nothing more in that hour and says so on the control issue or in the run's
one line. A count that cannot be read is Not known, and the run starts no
worker.

Other hosts (SF-ACTIONS-HOST-1) count the same way from their own record.

It needs SF-COORDINATOR-1 merged first.

## What it must prove

- Pester tests: 19 claims in the last hour lets a step; 20 stops it; a claim
  older than one hour does not count; a failed read is Not known and starts
  nothing.
- Test data that can disagree: claims at different times against one clock.
- A mutation of the compare, and of the one-hour window, each fails a test.
- The message the owner reads follows the owner-words skill: "The limit is
  20 coordinator runs an hour, and 20 ran."

Found again by SF-SECURITY-REVIEW-1 (SR-04), 2026-11-29: this item counts runs after they start. A stranger's comment that starts a run is SF-STRANGER-RUNS-1 (`docs/reviews/2026-11-30-security-and-engineering-review.md`).

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 13 (should fix): spend limits are required in the settings file, and no code obeys them.

## Note of 2026-12-30 (SF-PAUSE-WAKE-1)

An event of the control issue now steps every open job when the pause is off.
On the cloud scheduled task host, a write of the factory to that issue can start
the next full run. Do not make a loop: write there only when something changed,
or let the run ignore its own writes.
