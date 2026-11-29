# SF-TOOLS-COPILOT-1: an owner with only GitHub Copilot cannot finish the install

**OPEN.** Filed 2026-11-29 by SF-INSTALL-NOVICE-1. Kind: design and probe.

> **Open board** | Waiting on the owner | 25 | **SF-TOOLS-COPILOT-1** | **The bootstrap stops for an owner with only GitHub Copilot: no coordinator has code for him** |

## What is wrong

`Invoke-SfBootstrap -Tools copilot` stops and names the coordinator. The only
coordinator without Claude is the Azure Functions app, which is not built
(SF-FUNCTION-FALLBACK-1), and no owner can accept a not-built choice. Without
`-AcceptUnproven`, the plan also has no measured choice for a reviewer or the
release security scan: Copilot code review, the Copilot CLI reviewer and the
target's code scanning have no sandbox measurement yet
(SF-REVIEW-BAKEOFF-1). The architecture review (SF-ARCH-REVIEW-1, Q8)
proposes a coordinator in a GitHub Actions workflow of the target, which
needs no Azure and no Claude. That is the owner's decision.

## What it must prove

- The owner chooses the coordinator for an owner with only GitHub Copilot.
- The chosen coordinator is built, and its catalogue entry is `to-prove`
  with `measuredBy` after its sandbox probe.
- A Copilot reviewer and a release security scan are measured in the sandbox.
- Then `-Tools copilot` gives a plan that does not stop (the test in
  `tests/unit/InstallNovice.Tests.ps1` that says it stops changes to say so).
