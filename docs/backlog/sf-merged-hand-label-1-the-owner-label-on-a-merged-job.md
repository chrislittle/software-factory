# SF-MERGED-HAND-LABEL-1: a stopped job with no item ID and no status comment gives a false "could not write"

**OPEN.** Filed 2026-12-25 by SF-STATUS-NO-ITEM-1 (review round 2). Kind: code.

> **Open board** | Open work | 147 | **SF-MERGED-HAND-LABEL-1** | **A stopped job with no item ID in the title and no status comment gives a false "could not write"** |

## What is wrong

A job ticket has the label `factory:stopped`, no item ID in its title and no
status comment. The owner sets `factory:needs-owner` by hand. The step table
makes a status document with no item ID, and the `job-status` schema refuses
it. There is no status comment that can hold the reason. Each run then answers
"Not known: the coordinator could not write the status comment." That reason is
false. SF-READ-WAIT-TIME-1 measured this on the step table on 2026-12-26.

Two rules have no test for a label that the owner set by hand:

- At Merged, the answer is "The job waits for the owner." No status document is
  made, and the merge record stays.
- At Stopped with no item ID in the title and with a status comment, the reason
  goes on that comment as it is. The next runs write nothing.

SF-READ-WAIT-TIME-1 made these two rules. This item was filed for both cases,
because each run gave the false reason there too. A third case is also solved:
at Merged and Stopped with the label off, the comment kept the sentence of an
ended wait. The whole-run tests of SF-GUARD-STALE-LOOP-1 measure it with the
fake GitHub, for the reason with the two head commits. That end does not check
who took the label off: SF-OWNER-WAIT-ENDED-BY-1 has this part.

One sentence has no use at Merged and at Stopped: a stale head was past its
limit, and the label is still on. The comment then still tells the owner to
wait until the branch and the pull request show the same commit. When the
owner removes the label, the next run that steps the job writes the sentence of
the state. The review of SF-GUARD-STALE-LOOP-1 found this.

## What it must prove

- At Merged and at Stopped with the label on, the reason of an old stale head
  does not tell the owner to wait for the two commits.

- For a stopped job with no item ID in the title and no status comment, the
  reason that the run gives is true, and it is not a failed write.
- A test for the label set by hand on a merged job: no status document that the
  schema refuses, and the merge record stays.
- A test for the label set by hand on a stopped job whose title has no item ID,
  with a status comment.
- A mutation check for each rule.
