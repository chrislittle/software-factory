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

A third case is an old reason. At Merged and Stopped, an earlier wait for the
owner keeps its sentence in the status comment after the label
`factory:needs-owner` goes. The owner then reads a wait that has ended. The
review of SF-GUARD-STALE-LOOP-1 found this case on 2026-12-26 by a read of the
code, for the reason with the two head commits. The case was there before that
item, also for the older reason about two different heads.

Measured 2026-12-25 for the first two cases, with the fake GitHub of `Coordinator.Tests.ps1`, two runs
for each case. No comment was written.

## What it must prove

- With the label set by hand on a merged job, the step table makes no status
  document that the schema refuses, and the merge record in the status comment stays.
- The same for a stopped job whose title has no item ID.
- At Merged and at Stopped, with the label gone, the status comment does not
  keep the sentence of an earlier wait for the owner. The merge record stays.
  One test has the reason with the two head commits of a stale head.
- The reason that the run gives is true, and it is not a failed write.
- A mutation check for each rule.
