# SF-READ-WAIT-UNCOUNTED-1: a failed read that the count cannot hold reaches the owner

**OPEN.** Filed 2026-11-29 by SF-READ-WAIT-1. Kind: design and code.

> **Open board** | Open work | 74 | **SF-READ-WAIT-UNCOUNTED-1** | **A job whose comments or labels GitHub never gives waits with no word to the owner** |

## What it is

SF-READ-WAIT-1 put the count of failed reads in the job's status comment
(design section 14.1, `failedReadRuns`). In two cases the coordinator cannot
write the count, so it writes nothing for the job:

- GitHub does not give the comments of the job ticket. The run cannot find
  the status comment, and a new one would be a second.
- GitHub does not give the job ticket (its labels), and the job has no
  status comment yet.

If one of these reads fails in every run, the job never moves, and the count
never reaches 3. The owner gets no "Not known". Design section 14.1 names
SF-COORDINATOR-HEARTBEAT-1 for the first case, but the coordinator is not
quiet then: it runs, and it writes for the other jobs. So the heartbeat may
not show it.

Decide in `docs/design.md` first where such a job is told to the owner, for
example a line in the coordinator's run record (SF-COORDINATOR-HEARTBEAT-1)
for each job it could not count, or a count on the lock issue. The rule of
design rule 4 holds: the state lives on GitHub.

## What it must prove

- A Pester test: the comment list of one job fails in 3 runs in a row, and
  the owner sees "Not known" with the read that failed, by the rule
  `docs/design.md` then holds.
- The same for a job with no status comment whose job ticket read fails.
- One good read starts the count again, and a run that cannot write writes
  nothing that moves the job.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 5 (should fix): a coordinator that stops tells nobody (`Invoke-SfCoordinatorRun.ps1:59-80,118-131`); the GitHub Actions host has no schedule (`factory-coordinator.yml:13-30`).
