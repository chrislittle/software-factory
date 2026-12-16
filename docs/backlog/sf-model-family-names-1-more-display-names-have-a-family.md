# SF-MODEL-FAMILY-NAMES-1: some model names that GitHub and Google write read as Not known

**OPEN.** Filed 2026-12-16 by SF-MODEL-FAMILY-GEMINI-1. Kind: code.

> **Open board** | Open work | 134 | **SF-MODEL-FAMILY-NAMES-1** | **Some model names that GitHub and Google write, such as GPT-5.3-Codex, give no model family** |

## What is wrong

The model family rule (`Get-SfWorkTypeModelFamily`,
`src/SoftwareFactory/Private/registry/ModelFamily.ps1`) reads one form of
display name for each maker. Some names that the makers write do not fit,
so the rule gives Not known for them:

- GitHub, "Supported AI models in GitHub Copilot" (read 2026-12-16):
  `GPT-5.3-Codex` and `GPT-5.4 nano`;
- Google, the Models page of Google AI Studio (read 2026-12-16):
  `Gemini 3.8 Flash TTS` (a word in capitals) and `Gemini Embedding 2` (a
  word before the version).

Not known is the safe answer: the status comment says it, and nothing moves
a job on it. But a work type with one of these names cannot show its
family, and SF-REVIEW-MODE-1 cannot use it. The model ids of these models
(`gpt-5.3-codex`) already give a family.

## What it must prove

- Each name above gives its family, with the page and the date it was read.
- Near-miss names stay Not known: wrong case, a maker with no version,
  models of two makers.
- A mutation check for each changed pattern.
