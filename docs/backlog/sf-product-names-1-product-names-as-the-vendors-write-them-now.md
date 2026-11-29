# SF-PRODUCT-NAMES-1: the factory uses the product names as Claude and GitHub write them now

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: documents and code.

> **Open board** | Open work | 82 | **SF-PRODUCT-NAMES-1** | **Two product names in the factory are out of date** |

## What it is

CLAUDE.md hard rule 9: only real terms. The review read on 2026-11-29:

- Claude's page says "scheduled tasks, formerly routines"
  (https://code.claude.com/docs/en/routines.md).
- GitHub says "Copilot cloud agent"
  (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api).

The owner-words skill, the catalogue, `docs/design.md` and the app still say
"routine" and "Copilot coding agent". Read both pages again with the date,
then change the names in every place (search the whole repository for the
old names), run `tools/Update-SfCopilotInstructions.ps1`, and keep catalogue
keys stable or say how old registries read.

## What it must prove

- A search of the repository finds the old names only where a sentence says
  "formerly".
- The registry reader still reads a registry with the old keys, or refuses
  it by name: a Pester test.
- The CopilotInstructions test passes after the skill change.
