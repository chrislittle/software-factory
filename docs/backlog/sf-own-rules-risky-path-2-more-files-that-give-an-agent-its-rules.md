# SF-OWN-RULES-RISKY-PATH-2: more files give an agent its rules, and they are not on the list of risky paths

**OPEN.** Filed 2026-12-24 by SF-OWN-RULES-RISKY-PATH-1. Kind: rules. The owner decides (`docs/owner-actions.md`, action 21).

> **Open board** | Waiting on the owner | 25 | **SF-OWN-RULES-RISKY-PATH-2** | **A change to the builder and reviewer files that the factory installs into a target can go in with no review and no security pass** |

## What is wrong

The owner put `CLAUDE.md`, `AGENTS.md` and `.claude/` on the list of risky
paths of this repository (AGENTS.md section 5). Three groups of files do the
same work, and the list does not name them:

- **The agent files that the install writes into a target**
  (`src/SoftwareFactory/Templates/bootstrap/agents/`): the builder, the
  reviewer and the security reviewer. A weaker rule there reaches each target.
  They are Markdown, so a change to them can be read as a change to documents
  only.
- **The decider's prompt** (`src/SoftwareFactory/Templates/decider.prompt.md`).
  The list names a cloud scheduled task prompt and a worker start script. It
  does not name this file.
- **The rule files of other agent tools, and a rule file in a subfolder.** The
  floor of a target has them (`Get-SfRiskyPathFloor`): `**/CLAUDE.md`,
  `GEMINI.md`, `.mcp.json`, `CONTRIBUTING.md` and more. This repository has
  only `CONTRIBUTING.md` of them (read 2026-12-24). It links to `AGENTS.md`
  and `CLAUDE.md`.

## The choices

- **Add the three groups to the list** (recommended). Each change to them then
  gets the review and the security pass.
- **Leave the list as it is.**

## What it must prove

- The item records the owner's choice.
- If the files are named: AGENTS.md section 5, the security-review skill and
  the agent `sf-security-reviewer` name them, and no sentence tells the
  security pass to skip them as documents.
- `tests/unit/AgentGuide.Tests.ps1` fails when one of the names leaves the
  list.
