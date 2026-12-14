# SF-ROUTE-BUILDER-HOST-1: the owner decides which builder takes a risky job or a complex job when no PC builder is on

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: owner decision, then design and code.

> **Open board** | Waiting on the owner | 23 | **SF-ROUTE-BUILDER-HOST-1** | **With the new default of no builder on the PC, a risky job and a complex job get no builder and wait** |

## What it is

Routing sends a risky job only to a PC builder: the owner decided on
2026-11-30 that a risky job never goes to a cloud builder (SF-JOB-FACTS-1).
The default of the setting `complexity` lets a complex job run only on the
PC (design section 7, How the coordinator routes a job).

On 2026-12-14 the owner decided that no PC builder is on by default (design
section 7, Where builders run by default; SF-BUILDER-HOST-1). So with the
defaults, a risky job and a complex job get no builder. Each waits, and its
reason says that only a PC builder can take it and that it is off.

This reverses or keeps a decision of the owner, so the owner decides
(design section 12).

## The choices

| Choice | What happens |
|---|---|
| A (recommended): after SF-ACTION-BUILDER-SANDBOX-1 passes, the builder of the target's host (a GitHub-hosted runner, a builder-only runner pool of the owner, or Anthropic's cloud) can take a risky job and a complex job | No job waits for the PC. A risky job still gets the security pass, and the guard still checks it. The probe shows whether that builder can change a rule or read a secret. |
| B: keep both rules | A risky job and a complex job wait until the owner turns a PC builder on. |
| C: a complex job can go to a runner; a risky job stays on the PC | A risky job waits until the owner turns a PC builder on. |

## What it must prove

- The owner's answer is recorded in design section 12, with the date.
- If the rules change: design section 7 (routing, the setting `complexity`
  and its defaults) says the new rules first. Pester tests and a mutation
  check for each rule in `Select-SfWorkType` and the settings defaults.
  SF-RISKY-PC-ONLY-1 is changed to match.
- The user guide (the risky label step, Routing rules) says the new rule.
