# SF-GUARD-WORDS-1: the two release stop reasons of the guard follow the sentence rules

**OPEN.** Filed 2026-12-24 by SF-APP-WORDS-1. Kind: code.

> **Open board** | Open work | 147 | **SF-GUARD-WORDS-1** | **Two reasons of the guard use "merging" as a noun, and their words change only with the owner's scan** |

## What it is

`src/SoftwareFactory/Private/guard/Get-SfGuardDecision.ps1` gives two reasons
for the check releaseStop that break the -ing rule of the owner-words skill:

- "Merging stopped for a release. It starts again after the Release press."
- "Release stop: Not known. The guard could not read if merging stopped for a
  release."

A branch that changes a refusal of the guard needs the owner's branch scan
(AGENTS.md section 5). So SF-APP-WORDS-1 left both texts as they are, and
`exactTexts` in `tests/fixtures/sentence-rules.json` names them. The words to
use: "Merges stopped for a release. They start again after the Release press."
and "The guard could not read if the merges stopped for a release."

## What it must prove

- The two reasons have the new words, and the same cases give them.
- `exactTexts` is empty, and the module's gate passes.
- Nothing recognises either reason by its old text, also not a text that a
  status comment on GitHub already holds.
- The user guide and the tests that quote a reason follow it.
- The owner ran the branch scan.
