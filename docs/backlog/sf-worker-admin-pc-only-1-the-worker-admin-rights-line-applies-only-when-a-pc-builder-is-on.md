# SF-WORKER-ADMIN-PC-ONLY-1: the readiness line Worker admin rights checks only a target with a PC builder on

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: code.

> **Open board** | Open work | 122 | **SF-WORKER-ADMIN-PC-ONLY-1** | **The readiness line Worker admin rights still tells every owner to change the gh sign-in of his PC, also when no builder runs on the PC** |

## What is wrong

The owner decided on 2026-12-14 that builders run on GitHub-hosted runners
by default, and that the PC runs only the app (design section 7, Where
builders run by default). The switch of `gh` on the PC to a fine-grained
token is a step only for an owner who turns a PC builder on (design section
5, The worker's token on the PC).

The code still does the old thing:

- `Test-SfFactoryReady` reads the line Worker admin rights for every
  target. Its Missing words send every owner to docs/owner-actions.md,
  action 15 (`Private/bootstrap/WorkerAdmin.ps1`).
- The merge identity lines and the branch protection bypass line say:
  "Start action 14 only when the line Worker admin rights is Passed". The
  bootstrap's Your actions step for the merge GitHub App says the same
  (`FactoryReady.ps1`, `BranchRules`, `BootstrapPlan.ps1`).

## What it must prove

- When no PC work type is on in the registry, the line Worker admin rights
  says that it does not apply, and why, in one sentence. It never says
  Passed for that case, and it reads no GitHub answer for it.
- When a PC work type is on, the line works as today.
- When the registry cannot be read, the line is Not known.
- The wait words of action 14, in every line that prints them, name the
  wait that applies: Worker admin rights for a target with a PC builder,
  and SF-ACTION-BUILDER-SANDBOX-1 for a target with no PC builder.
- Pester tests for each case, and a mutation check for each rule.
- Design section 13 (The readiness check) and the user guide say the new
  behaviour.
