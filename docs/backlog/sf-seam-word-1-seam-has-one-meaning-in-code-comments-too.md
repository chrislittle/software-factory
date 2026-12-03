# SF-SEAM-WORD-1: one code comment still uses "seam" for a place where a later item adds a field

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: code.

> **Open board** | Open work | 110 | **SF-SEAM-WORD-1** | **A code comment uses the word seam with its old meaning, and the design now gives that word one meaning** |

## What is wrong

Design section 3b makes "seam" a factory term: the place between the inner
loop and the outer loop, where a change is checked before the merge. One
word has one meaning (the owner-words skill, rule 4).

SF-LOOPS-DESIGN-1 changed the two sentences in documents that used the word
for another thing (`docs/design.md` section 7, and SF-MODEL-CHOICE-1). It
was a documents-only change, so it left these:

- `src/SoftwareFactory/Private/workers/WorkerScript.ps1`, the help block
  that says "The seam for SF-MODEL-CHOICE-1";
- the Done section of SF-WORKTYPE-SCRIPTS-1, which is a record of a closed
  item and can stay.

## What it must prove

- The comment in `WorkerScript.ps1` says "the place for SF-MODEL-CHOICE-1",
  or SF-MODEL-CHOICE-1 removes the sentence when it adds the field.
- A search of `src/`, `tools/`, `schemas/` and `.claude/` for the word
  finds only the meaning of design section 3b.
- The tests of `WorkerScript.ps1` pass with no change.
