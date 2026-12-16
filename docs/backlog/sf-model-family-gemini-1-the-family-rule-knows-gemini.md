# SF-MODEL-FAMILY-GEMINI-1: the model family rule knows only Claude and GPT, so a Gemini reviewer reads as Not known

**OPEN.** Filed 2026-12-16 by SF-REVIEW-MODE-1. Kind: code.

> **Open board** | Stage 1: pieces | 16 | **SF-MODEL-FAMILY-GEMINI-1** | **A work type with a Gemini model has no model family, so the factory cannot use it as a reviewer of another family** |

## What is wrong

`Get-SfWorkTypeModelFamily` (`src/SoftwareFactory/Private/registry/ModelFamily.ps1`)
gives a family only for model names of the form "Claude <Name> <version>"
and "GPT-<version>". The Copilot cloud agent runs Gemini models too: another
session chose `gemini-4-carbon` at assignment (SF-MODEL-CHOICE-1, Measured
outside the sandbox). A work type whose model field names a Gemini model
reads as Not known, so the status comment cannot say whether the builder
and the reviewer share a family, and SF-REVIEW-MODE-1 cannot use it.

## What it must prove

- The rule gives the family Gemini for a model name in the form its maker
  writes it, from a cited source with its date.
- The words of the status comment name the family.
- Tests for a Gemini name, a mixed list with Gemini and another family
  (Not known), and a near-miss name (Not known).
- A mutation check for the new pattern.
- The app reads the family by the same rule, held to one fixture
  (AGENTS.md section 1, point 7), if the app shows the family.
