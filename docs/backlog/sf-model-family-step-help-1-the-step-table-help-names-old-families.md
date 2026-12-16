# SF-MODEL-FAMILY-STEP-HELP-1: the help of the step table still says a model family can be GitHub Copilot

**OPEN.** Filed 2026-12-16 by SF-MODEL-FAMILY-GEMINI-1. Kind: docs.

> **Open board** | Open work | 133 | **SF-MODEL-FAMILY-STEP-HELP-1** | **The help of the step table says a model family is Claude or GitHub Copilot, but the families are Claude, GPT and Gemini** |

## What is wrong

The help block of `Get-SfNextStep`
(`src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1`, the text about the
optional key `modelFamilies`) says each family is "Claude, GitHub Copilot or
$null". Review round 1 of SF-GAMING-REVIEW-1 made GitHub Copilot a product,
never a family, and SF-MODEL-FAMILY-GEMINI-1 added Gemini. The code reads
the families from `Get-SfModelFamilySentence`, so only the help is wrong.

SF-MODEL-FAMILY-GEMINI-1 did not change the file, because another open
branch owned the step table folder at that time.

## What it must prove

- The help names the families from `Get-SfModelFamilyName` (Claude, GPT,
  Gemini) or $null, and does not name GitHub Copilot as a family.
- A search of `src/` for "GitHub Copilot or" in text about a model family
  finds nothing.
