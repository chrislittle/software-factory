# SF-ROUTE-NOT-BUILT-1: a job that only a not-built work type can take says the factory cannot build it

**DONE 2026-11-29.** PR: feat/sf-route-1. Filed 2026-11-29 by SF-INSTALL-NOVICE-1 (review round 1). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-ROUTE-NOT-BUILT-1** | 2026-11-29. **A job that only not-built work types can take says the factory cannot build it, and does not wait for the owner.** |

## What is wrong

`Select-SfWorkType` (`src/SoftwareFactory/Private/registry/Select-SfWorkType.ps1`,
near line 110) counts a not-built work type as one that needs the owner's
acceptance. So a job whose only capable type is not built gets "The job waits
for the owner", though no owner can accept a not-built type
(design section 14.7). SF-INSTALL-NOVICE-1 changed only the action words of
that sentence ("the factory builds it"), because feat/sf-coordinator-1 also
changes that file.

## What it must prove

- A test: a job whose only capable type is not built gets a reason that says
  the factory cannot build it yet, and does not say it waits for the owner;
  `NeedsOwner` is false for it.
- A job with one not-built type and one to-prove type still says what the
  owner can accept.
- A mutation of each rule fails its test.

## Done (2026-11-29)

Folded into SF-ROUTE-1 (branch feat/sf-route-1). `Select-SfWorkType` never
counts a not-built type as one that needs the owner's acceptance. When only
not-built types can take a job, the reason is "The factory cannot build this
job yet." with the type or the list of types, and NeedsOwner is false. A job
with a not-built type and a to-prove type still waits for the owner and says
what the owner can accept; with a not-built type and a type that is only off,
it waits, not for the owner.

Tests: four in `tests/unit/Route.Tests.ps1` (one not-built type alone, two
not-built types, not-built with to-prove, not-built with off) and one that
routing passes the answer on as a wait. The SF-INSTALL-NOVICE-1 test of a
mixed registry still passes.

Mutation checks: 2 applied, 2 caught (a not-built type needs no acceptance;
only not-built types say the factory cannot build the job).
