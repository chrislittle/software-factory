# SF-WORKTYPE-STARTER-SET-COPILOT-1: an owner with only GitHub Copilot gets a starter set of his own

**OPEN.** Filed 2026-12-16 by SF-WORKTYPE-STARTER-SET-1. Kind: design and code (catalogue, bootstrap).

> **Open board** | Open work | 139 | **SF-WORKTYPE-STARTER-SET-COPILOT-1** | **An owner with only GitHub Copilot must name a builder, a reviewer and a release security scan, because the starter set has no Copilot choice** |

## What is wrong

SF-WORKTYPE-STARTER-SET-1 made the catalogue set on only the starter set:
the work types of the first end-to-end run (design section 7, The starter
set). That run uses Claude workers only. SF-FIRST-RUN-LIST-1 says that the
GitHub Copilot set gets its own run after it.

So with `-Tools copilot`, only the GitHub Actions coordinator of the
starter set is on. The plan stops, and names the builder, the reviewer and
the release security scan. The owner accepts the Copilot cloud agent, Copilot
code review and the target's code scanning with `-AcceptUnproven`. Before,
`-Tools copilot` accepted the Copilot cloud agent and the GitHub Copilot CLI
builder on the PC by itself, because a probe measured them.

## What it must prove

- The design first: section 7 names the starter set of an owner with only
  GitHub Copilot, after its own end-to-end run (SF-FLOWS-1), and section 13
  says how `-Tools copilot` chooses it.
- A unit test: with `-Tools copilot`, a new install's registry has only that
  set on, and the plan does not stop on a role that the set fills.
- A unit test: each script that an entry of that set names exists in the
  module, or the test names each missing one and its item.
- The README quick start and the agent guide name the keys that the owner
  still accepts by hand, and `tests/unit/ReadmeQuickStart.Tests.ps1` passes.
