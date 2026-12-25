# SF-READ-WAIT-TIME-1: a short GitHub fault clears itself and does not leave the job waiting for the owner

**DONE 2026-12-25.** PR: fix/sf-read-wait-time-1-a-short-fault-clears-itself. Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 7). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-READ-WAIT-TIME-1** | 2026-12-25. **When GitHub does not answer, the job waits and then goes on by itself; the owner does nothing** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 7) found
these lines in `main` at c2fc9f2:

- Failed reads count coordinator runs, not time
  (`Get-SfNextStep.ps1:635-651`). Several runs close together, for example
  a burst of events, reach the limit in a few minutes.
- A wait for the owner never clears itself (`Get-SfNextStep.ps1:591-602`),
  even when the read works again.
- The sweep skips such jobs (`CoordinatorJob.ps1:856`).

So a short GitHub fault becomes hand work for the owner.

## What to do

- Count failed reads by time since the first failure, not by runs.
- When a read works again, clear the wait that a failed read caused. Never
  clear a wait that the owner set, or a wait for another reason.

## What it must prove

- A unit test: five failed reads in two minutes do not put the job in a
  wait for the owner; failed reads over the time limit do.
- A unit test: a job that waits because of failed reads goes back to its
  step when the read works again.
- A unit test: a job that waits for the owner for another reason stays in
  the wait when a read works.
- Mutation checks: count runs again in place of time; clear every wait; a
  test fails for each.

## Done (2026-12-25)

**What changed** (design section 14.1).

- The limit is a time: 2 hours since the first failed read, and 3 runs in a
  row. A missing time, a bad time or a clock that went back is Not known, and
  the time starts again.
- Past the limit, the status comment gets the read wait mark (`readWaitAt`).
  There is no label for it. One status write sets it, and one status write
  takes it away when all reads work. The job goes on in the same run, with no
  act of the owner.
- The coordinator never sets and never removes `factory:needs-owner` because a
  read failed. A wait for any other reason uses that label as before, also
  beside the mark. Only an owner ends it (SF-OWNER-LABEL-RULE-1).
- While the mark is there, no worker starts and nothing merges. The merge
  command, the merge job and the starts of cloud, Copilot and PC workers read
  the mark themselves. A mark that they cannot read is Not known.
- The guard, its proof and the label rules did not change.
- The hourly run steps a job with the mark, because no label hides it.
- The app shows the job in Problems and in the job panel, not in Your
  actions: the owner has nothing to do, with one exception (Limit, below).
- The read of who changed the labels can fail also when GitHub answers. Its
  reason gives the owner the steps that settle the labels.
- Schema `job-status` is version 4. The module and the app read versions 1 to
  4.

**Limit.** The read of who changed the labels can fail while GitHub answers.
Then the job does not go on by itself, and the owner has a task. The job is
still in Problems only, not in Your actions. The reason and the user guide give
the steps (decided 2026-12-25).

**The owner can reverse:** the 2 hours, the 3 runs, the separate mark, and
that the app does not show it in Your actions.

**Why the shape changed.** The first build used `factory:needs-owner` for the
read wait, and the coordinator removed the label when the reads worked. That
build had three reviews. Then SF-OWNER-LABEL-RULE-1 came to main: a removal by
the coordinator does not count, so the coordinator would set the label again.
The mark of its own needs no exception in that rule, no read of label events
and no second write.

**Tests.** `tests/unit/ReadWait.Tests.ps1` is new. The step table,
coordinator, status comment, merge command, cloud start, PC start and app
tests have more cases. The coordinator tests run whole runs on a model of
GitHub, with a comment lock and with none: a stop before each write of the
count and of the end of the wait; a label of the owner before, during and
after a read wait; and a worker that removes that label. Tests that held the
rule of the first build now hold the new one, each with a comment.

**Mutation checks.** 56 applied, 56 caught. They include: a limit with no time,
a limit with no count of runs, a mark that nobody can read taken as no wait,
a merge call or a dispatch with the mark there, and an end that takes the
owner's label off.

**New items.**

- SF-READ-WAIT-STEP-READS-1: a read that fails inside a step or the guard
  still makes the job wait for the owner.
- SF-READ-WAIT-END-MERGED-1: a merged or stopped job can keep an old read wait
  in its status comment.
- SF-CLOUD-START-RETRY-1: a cloud worker start that a read wait refused gets
  no second try.
