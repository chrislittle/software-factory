# SF-OWN-RULES-RISKY-PATH-1: the rule files of this repository are not on its list of risky paths

**OPEN.** Filed 2026-12-24 by SF-AGENT-GUIDE-RISKY-PATH-1. Kind: rules. The owner decides (`docs/owner-actions.md`, action 19).

> **Open board** | Waiting on the owner | 24 | **SF-OWN-RULES-RISKY-PATH-1** | **A change to the rule files of the factory's own repository can go in with no review and no security pass, while the same change in a target always gets the pass** |

## What is wrong

AGENTS.md section 5 has the list of risky paths of this repository. The list
does not name `CLAUDE.md`, `AGENTS.md` or `.claude/`. A change to one of them
is a change to documents only, so it needs no independent review.

These files say what each builder, reviewer and security reviewer does. A
change that removes a risky path from the list is itself on no risky path.
Some changes reach the list by a side effect: a change to the "Every task"
block, to a hard rule's title or to a skill's description also changes
`.github/copilot-instructions.md`, and `.github/` is on the list.

For a target, the floor of risky paths has these files (design section 5,
Merging). So each target has a stronger rule than the factory's own
repository.

## The choices

- **Add `CLAUDE.md`, `AGENTS.md` and `.claude/` to the list** (recommended).
  Each change to a rule file then gets the review and the security pass. The
  cost is one review and one security pass for each such change.
- **Leave the list as it is.** The tests hold a few of the rules, and nothing
  reads the others.

## What it must prove

- The item records the owner's choice.
- If the files are named: AGENTS.md section 5, the security-review skill and
  the agent `sf-security-reviewer` name them, and no sentence tells the
  security pass to skip them as documents.
- `tests/unit/AgentGuide.Tests.ps1`, or a test beside it, fails when one of
  the three names leaves the list.
