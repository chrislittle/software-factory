# SF-OWNER-SETUP-GUIDE-1: one setup guide tells a new owner each step, and Your actions points to it

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 9). Kind: docs and code.

> **Open board** | Open work | 21 | **SF-OWNER-SETUP-GUIDE-1** | **Your actions sends a new owner to this repository's build log by action number, and no setup guide exists** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 9) found
that Your actions sends the owner to this repository's build log by action
number (`BootstrapPlan.ps1:1168,1256,1279,1320`, `main` at c2fc9f2). A new
owner of another target does not know that log. SF-QUICK-START-2 covers one
task only (the cloud scheduled task).

## What to do

- Write one setup guide for an owner, in plain ASD-STE100 English, with one
  section for each step that Your actions can show.
- Make each line of Your actions point to its section of the guide, not to
  an action number in this repository's own log.
- Fit the guide to the setup levels of SF-SETUP-LEVELS-1.
- Point to the table of plans, `docs/plans.md` (SF-PLAN-TABLE-1), before the
  first step.

## What it must prove

- A unit test: no line of Your actions names an action number of this
  repository's own log.
- A unit test: each line of Your actions names a section that exists in the
  guide.
- A new owner (a test agent with only the guide) follows the guide on a
  sandbox target, and each step works as the guide says.
