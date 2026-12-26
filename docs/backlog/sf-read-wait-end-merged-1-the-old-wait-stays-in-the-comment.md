# SF-READ-WAIT-END-MERGED-1: a merged or stopped job can keep an old read wait in its status comment

**OPEN.** Filed 2026-12-24 by SF-READ-WAIT-TIME-1. Kind: code.

> **Open board** | Open work | 91 | **SF-READ-WAIT-END-MERGED-1** | **The status comment of a merged or stopped job can still say that GitHub does not answer** |

## What it is

The coordinator takes the read wait mark away in the first run whose reads all
work (design section 14.1). The hourly run steps a job only at To sort, Ready,
Building, Review and CI (`Select-SfJobsToStep`). At Merged and Stopped it
leaves the job alone.

So if a job gets the mark and is then merged or stopped by hand, its status
comment keeps the mark and the old reason until an event of the job comes.
Nothing can start or merge at these states, and the app does not show the read
wait there. Only a person who opens the job ticket on GitHub reads the old
words.

Not done in SF-READ-WAIT-TIME-1: the hourly run would have to read the
comments of each open job ticket at Merged and at Stopped, in each run.

## What it must prove

- A test at Merged and at Stopped: a job with the mark, and the next hourly
  run leaves a status comment with no mark and the count 0.
- The count of GitHub reads that the hourly run makes for a merged or stopped
  job, in the test.
- A mutation check of the rule.
