# SF-MERGED-HAND-LABEL-1: the owner label on a merged job makes a status write that the schema refuses

**OPEN.** Filed 2026-12-25 by SF-STATUS-NO-ITEM-1 (review round 2). Kind: code.

> **Open board** | Open work | 147 | **SF-MERGED-HAND-LABEL-1** | **The label `factory:needs-owner`, set by hand on a merged job, gives a false "could not write"** |

## What is wrong

The owner can set `factory:needs-owner` by hand on an open job ticket with the
label `factory:merged`. The step table then makes a status document with the
reason "The job waits for the owner." (`Get-SfNextStep.ps1`, the block for a
job that has the label). That document has no merge record. The `job-status`
schema refuses the state `merged` with no merge record. Each run then answers
"Not known: the coordinator could not write the status comment." The status
comment stays as it was.

A stopped job whose title has no item ID has the same result, because the
document then has no item ID.

Measured 2026-12-25 with the fake GitHub of `Coordinator.Tests.ps1`, two runs
for each case. No comment was written.

## What is left (measured 2026-12-26 on the step table, by SF-READ-WAIT-TIME-1)

- At Merged with the label set by hand, the answer is now "The job waits for
  the owner." No status document is made, and the merge record stays.
- At Stopped with no item ID in the title, the reason now goes on the status
  comment as it is. The next runs write nothing.
- Still wrong: a stopped job with no item ID in the title and **no status
  comment**. Each run answers "Not known: the coordinator could not write the
  status comment."
- The tests of the first two cases for a label set by hand are not written.
- Solved, and not a part of this item: at Merged and Stopped, an ended wait for
  the owner kept its sentence in the status comment. SF-READ-WAIT-TIME-1 ends it
  in the first run that steps the job with the label off. The whole-run tests of
  SF-GUARD-STALE-LOOP-1 show it for the reason with the two head commits.

## What it must prove

- With the label set by hand on a merged job, the step table makes no status
  document that the schema refuses, and the merge record in the status comment stays.
- The same for a stopped job whose title has no item ID.
- The reason that the run gives is true, and it is not a failed write.
- A mutation check for each rule.
