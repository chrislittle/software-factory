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
  to its last page, or the read is a `failedReads` entry (design section
  14.1, SF-READ-WAIT-1).
- The review verdicts carry their commit, their source and `trusted`
  (SF-VERDICT-SOURCE-1 decides how `trusted` is proven).
- The workers come from each work type's status script, keyed by kind, round
  and start commit. `builderRoom` comes from the registry (SF-REGISTRY-1).
- The step table's `mergeCall` is `allowed` only when the part that runs it is
  the one the settings file names in its `mergeCall` field (SF-SETTINGS-1:
  `coordinator-routine`, `azure-functions` or `owner-command`). It is
  `not-allowed` for any other part, and also for `not-decided`. It is
  `not-known` when the settings file cannot be read.
- A verdict's `trusted` starts from the settings file's `trustedSources`, and
  SF-VERDICT-SOURCE-1 decides what more it needs.
- "Main merged in" is read for the pull request head, or it is `$null`.
- If the head branch was deleted while its pull request is open or merged,
  `branch.head` comes from the pull request's head commit. A merged job
  whose branch was deleted after the merge must not read as "no commit".

**One job reader (from the architecture review, 2026-11-29,
SF-ARCH-REVIEW-1, finding Q2.3).** Today three parts read a job in three
ways: `Read-SfCoordinatorJob` (on the coordinator branch),
`Read-SfMergeProofAnswer`, and `tools/Export-SfAppSnapshot.ps1` with its own
`gh` call. This item builds one reader, `Read-SfJob`, in the boundary, with
one schema, and the three parts use it. GitHub stays the one store: no
second store and no cache. The merge proof stays fresh for each merge. Later,
conditional requests can save reads (the review read that a 304 answer does
not count against the primary rate limit).

## What it must prove

- The coordinator, the merge proof writer and the app snapshot read a job
  through `Read-SfJob` only: a Pester test finds no other job read in
  `src/` and `tools/`.
- A worker the run started shows in the next read of the same run, so the
  step table does not start it again before the run ends.
- A deleted head branch with a pull request gives `branch.head` from the
  pull request.

- Pester tests with the boundary's GitHub calls mocked: the document has
  every key the step table needs, from real-shaped GitHub answers.
- A status comment by another account that holds the marker is not read as
  the status comment.
- A paged list is read to its last page, or the read is a `failedReads`
  entry (design section 14.1).
- A read that fails gives a `failedReads` entry, never an empty list.
- A sandbox run in `factory-sandbox` reads one real job into the document.
