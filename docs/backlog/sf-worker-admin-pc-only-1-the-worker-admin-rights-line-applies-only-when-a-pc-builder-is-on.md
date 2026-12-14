# SF-WORKER-ADMIN-PC-ONLY-1: the readiness line Worker admin rights checks only a target with a PC work type of any role on

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: code.

> **Open board** | Open work | 122 | **SF-WORKER-ADMIN-PC-ONLY-1** | **The readiness line Worker admin rights still tells every owner to change the gh sign-in of his PC, also when no worker of any role runs on the PC** |

## What is wrong

The owner set the goal on 2026-12-14 that no worker of any role runs on
the PC by default, and that the PC runs only the app (design rule 2;
section 7, Where builders run by default). The switch of `gh` on the PC to
a fine-grained token is a step only while a PC work type of any role is on
(design section 5, The worker's token on the PC). Today the catalogue sets
the Claude reviewer and the Claude security reviewer on the PC, so the
line still applies to every target until SF-REVIEWERS-OFF-PC-1 is done.

The code still does the old thing:

- `Test-SfFactoryReady` reads the line Worker admin rights for every
  target. Its Missing words send every owner to docs/owner-actions.md,
  action 15 (`Private/bootstrap/WorkerAdmin.ps1`).
- The merge identity lines and the branch protection bypass line say:
  "Start action 14 only when the line Worker admin rights is Passed". The
  bootstrap's Your actions step for the merge GitHub App says the same
  (`FactoryReady.ps1`, `BranchRules`, `BootstrapPlan.ps1`).

## What it must prove

- When no PC work type of any role (builder, reviewer, security reviewer
  or any other) is on in the registry, the line Worker admin rights
  says that it does not apply, and why, in one sentence. It never says
  Passed for that case, and it reads no GitHub answer for it.
- When a PC work type of any role is on, the line works as today. A test
  with only the Claude reviewer on the PC proves that a reviewer counts.
- When the registry cannot be read, the line is Not known.
- The wait words of action 14, in every line that prints them, name the
  wait that applies: Worker admin rights while a PC work type of any role
  is on. When none is on, the proof of each builder of the target:
  SF-ACTION-BUILDER-SANDBOX-1 for a Claude builder, and
  SF-COPILOT-RUNNER-PROBE-1 and SF-COPILOT-AGENT-1 for the Copilot cloud
  agent.
- Pester tests for each case, and a mutation check for each rule.
- Design section 13 (The readiness check) and the user guide say the new
  behaviour.
