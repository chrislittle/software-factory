# SF-STEP-INPUT-1: the boundary builds the step table's input from GitHub and keeps the one status comment

**OPEN.** Filed 2026-11-28 by SF-STEP-TABLE-1. Kind: code.

> **Open board** | Stage 1: pieces | 28 | **SF-STEP-INPUT-1** | **No code yet reads a job from GitHub into the step table's input, or finds the one status comment** |

## What it is

SF-STEP-TABLE-1 built `Get-SfNextStep`, a pure function that takes the job's
state as one document (its help block lists every key). SF-COORDINATOR-1
builds the entry point that runs it under the lock. This item builds the
boundary reads and writes the entry point needs, in
`src/SoftwareFactory/Private/external/` (CLAUDE.md hard rule 2):

- The ONE status comment is the factory's own, found by its author and its
  marker. A comment by anyone else that holds the marker is not the status
  comment. The boundary edits it in place, and makes it only when the job has
  none. It writes the body that `ConvertTo-SfStatusComment` gives.
- Every `CI result` run on the branch, every comment and every label is read
  to its last page, or the read is a `readErrors` entry.
- The review verdicts carry their commit, their source and `trusted`
  (SF-VERDICT-SOURCE-1 decides how `trusted` is proven).
- The workers come from each work type's status script, keyed by kind, round
  and start commit. `builderRoom` and `mergeCall` come from the registry and
  the settings file (SF-REGISTRY-1, SF-SETTINGS-1).
- "Main merged in" is read for the pull request head, or it is `$null`.

## What it must prove

- Pester tests with the boundary's GitHub calls mocked: the document has
  every key the step table needs, from real-shaped GitHub answers.
- A status comment by another account that holds the marker is not read as
  the status comment.
- A paged list is read to its last page, or the read is a `readErrors` entry.
- A read that fails gives a `readErrors` entry, never an empty list.
- A sandbox run in `factory-sandbox` reads one real job into the document.
