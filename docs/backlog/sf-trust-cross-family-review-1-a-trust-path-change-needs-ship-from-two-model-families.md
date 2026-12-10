# SF-TRUST-CROSS-FAMILY-REVIEW-1: a change to a trust path of the factory merges only after reviewers of two model families say SHIP

**OPEN.** Filed 2026-12-10 by SF-OWNER-DECISIONS-1. Kind: rules, then CI.

> **Open board** | Stage 1: pieces | 14 | **SF-TRUST-CROSS-FAMILY-REVIEW-1** | **A change to the guard or the merge code is reviewed by one model family only, so a shared blind spot can merge** |

## What it is

The fourth of the four checks of SF-TRUST-PATH-APPROVAL-1. Today the
builder, the reviewer and the security reviewer of the factory are Claude
models. They can share a blind spot (SF-HUMAN-SECURITY-READ-1).

A pull request of the factory that changes a trust path merges only when
two reviewers say SHIP on its head commit:

- the `sf-reviewer` (Claude);
- a GitHub Copilot reviewer with a model of another family, for example
  Copilot code review or Copilot CLI with a model that is not a Claude
  model.

The trust paths are the list in SF-TRUST-PATH-APPROVAL-1. The owner presses
nothing. This applies to the factory's own repository. A target's owner
with Claude only runs a release that passed this check (SF-FACTORY-PIN-1).

Which Copilot tool and which model are to prove: no probe has measured that
a Copilot reviewer reads this repository's review-rules skill and gives a
verdict that a script can read. SF-REVIEW-BAKEOFF-1 and SF-TOOL-PARITY-1
hold the measurements of the Copilot roles.

## What it must prove

- AGENTS.md section 5 and the review-rules skill say the rule, and
  `tools/Update-SfCopilotInstructions.ps1` is run.
- One measured run: a Copilot reviewer with a model of another family
  reviews a trust path pull request in this repository and gives a verdict
  on its head commit. The model name and the date go in this item.
- A planted pull request with a defect in the guard: the record says what
  each reviewer found.
- If the rule becomes a CI check: a test fails when a trust path change has
  one SHIP only, and its mutation check is reported.
