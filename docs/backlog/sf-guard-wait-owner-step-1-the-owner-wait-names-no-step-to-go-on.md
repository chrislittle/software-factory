# SF-GUARD-WAIT-OWNER-STEP-1: an owner wait on a guard refusal names no step for the owner

**OPEN.** Filed 2026-11-30 by SF-SECURITY-PASS-STALL-1. Kind: design, then code.

> **Open board** | Stage 1: pieces | 20 | **SF-GUARD-WAIT-OWNER-STEP-1** | **A job that waits for the owner on a guard refusal does not say what the owner does next** |

## What is wrong

SF-SECURITY-PASS-STALL-1 makes a guard refusal that no later run clears wait
for the owner, with the guard's reason. The reason says what the guard
refused, not what the owner does next.

For the SR-06 job the guard says that no security pass is on record. At CI
the step table starts no security reviewer, whatever the labels say. If the
owner only removes `factory:needs-owner`, the next run asks the guard, the
guard refuses again, and the job waits for the owner again. To go on, the
owner must move the job back to Review with a `risk:` label, so that the step
table starts the security reviewer. Nothing tells him that, and moving a
state label by hand is not a step the design names.

The same is true for the other classes that need the owner: a review that is
not SHIP at CI, a CI workflow that does not agree with `CI result`, a layer-2
scan, and `main` that is not green.

## What it must prove

- A design decision first (design section 5): for each row of the table that
  needs the owner, the step the owner takes (a press in the app, a label, or
  a command), or a step table row that does it for him.
- The owner wait's reason, or Your actions, names that step in ASD-STE100.
- A test for each row, and a mutation of each rule.
