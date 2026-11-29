# SF-ROUTE-NOT-BUILT-1: a job that only a not-built work type can take says the factory cannot build it

**OPEN.** Filed 2026-11-29 by SF-INSTALL-NOVICE-1 (review round 1). Kind: code.

> **Open board** | Open work | 48 | **SF-ROUTE-NOT-BUILT-1** | **A job only a not-built work type can take says it waits for the owner, who cannot help** |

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
