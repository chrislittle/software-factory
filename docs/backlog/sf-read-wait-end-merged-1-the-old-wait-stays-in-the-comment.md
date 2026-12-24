# SF-READ-WAIT-END-MERGED-1: a stopped end of a read wait at Merged or Stopped leaves the old wait in the status comment

**OPEN.** Filed 2026-12-24 by SF-READ-WAIT-TIME-1 (review round 1). Kind: code.

> **Open board** | Open work | 91 | **SF-READ-WAIT-END-MERGED-1** | **After a stopped run, the status comment of a merged or stopped job can still say that the job waits for the owner** |

## What it is

The coordinator ends its own wait for failed reads in two writes (design
section 14.1): it removes `factory:needs-owner`, and then it writes the status
comment. If the run stops between the two, the next run writes the status
comment. The hourly run steps a job with no such label only at To sort, Ready,
Building, Review and CI (`Select-SfJobsToStep`). At Merged and Stopped it
leaves the job alone.

So the status comment of that job still says "Waits for the owner", with the
read wait mark, until an event of the job comes. The label is off, so the job
does not wait, and nothing moves wrongly.

Not done in SF-READ-WAIT-TIME-1: the hourly run would have to read the
comments of each open job ticket at Merged and at Stopped, in each run. The
other order of the two writes is worse: a stop between them would leave the
label with no mark, and the wait would never end by itself.

## What it must prove

- A kill-resume test at Merged and at Stopped: a run stops between the two
  writes, and the next hourly run leaves a status comment with no owner flag
  and no mark.
- The count of GitHub reads that the hourly run makes for a merged or stopped
  job, in the test.
- A mutation check of the rule.
