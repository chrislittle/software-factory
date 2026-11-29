# SF-TOOLS-COPILOT-2: an owner with only GitHub Copilot must accept the reviewer and the release security scan by hand

**OPEN.** Filed 2026-11-29 by SF-ACTIONS-BOOTSTRAP-1. Kind: probe and code.

> **Open board** | Open work | 48 | **SF-TOOLS-COPILOT-2** | **The bootstrap with -Tools copilot stops on the reviewer and the release security scan until the owner accepts one of each** |

## What is wrong

SF-ACTIONS-BOOTSTRAP-1 made `-Tools copilot` accept the GitHub Actions
coordinator, so the coordinator no longer stops a Copilot owner. The plan
still stops on two roles: no sandbox probe measured Copilot code review, the
Copilot CLI reviewer or the target's code scanning as the release security
scan (their catalogue entries have no `measuredBy`). The owner must name one
of each with `-AcceptUnproven`, for example
`-AcceptUnproven copilot-code-review, code-scanning-release-scan`, which the
sandbox run of SF-ACTIONS-BOOTSTRAP-1 used on `factory-sandbox-new`.

A settings file the bootstrap writes for `-Tools copilot` also has no
reviewer trusted source: no Copilot reviewer source is measured. Your actions
asks the owner to add one.

## What it must prove

- SF-REVIEW-BAKEOFF-1 (or its own probe) measures a Copilot reviewer and a
  release security scan in the sandbox; their catalogue entries get
  `measuredBy`.
- The login and GitHub App of a Copilot reviewer's verdict are measured, and
  the bootstrap writes them as the reviewer's trusted source for
  `-Tools copilot`.
- Then `-Tools copilot` with no `-AcceptUnproven` plans with no stop: the
  test in `tests/unit/InstallNovice.Tests.ps1` that says it stops on the
  reviewer and the release security scan changes to say so, with a mutation
  check.
