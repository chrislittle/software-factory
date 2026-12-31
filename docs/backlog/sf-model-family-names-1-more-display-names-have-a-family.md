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

**Added 2026-12-31 (SF-MODELS-5-6-1).** The id `claude-opus-5-6` gives no
family too: its version has a dash, not a dot. The catalogue writes
"Claude Opus 5.6", which gives Claude.

## What it must prove

- Each name above gives its family, with the page and the date it was read.
- Near-miss names stay Not known: wrong case, a maker with no version,
  models of two makers.
- A mutation check for each changed pattern.

## Note from the review of SF-MODEL-FAMILY-GEMINI-1 (2026-12-16)

Ids with a dash inside the version, such as `claude-opus-4-6`, or a date
part after the version, such as `claude-sonnet-4-5-20250929`, give Not
known. Whether a tool takes ids in these forms is not verified: read the
maker's page first, and add each form that a page shows, with its date.

**Done by SF-MODEL-NEWEST-1 (2026-12-31).** A Claude id with dashes in its
version, with or without a date (`claude-opus-5-6`,
`claude-haiku-4-5-20251001`), gives Claude. Dash forms of the other makers stay
Not known, and this item keeps them.
