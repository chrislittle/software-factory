# SF-OWNER-FLAG-NO-RUN-1: a job with the owner flag and no status that shows it gets no run on the GitHub Actions host

**OPEN.** Filed 2026-12-16 by SF-INTAKE-HOURLY-1. Kind: design and code.

> **Open board** | Open work | 92 | **SF-OWNER-FLAG-NO-RUN-1** | **On the GitHub Actions host, a run that stops between the owner flag and the status comment leaves no reason until the owner acts** |

## What is wrong

Found by the kill-resume test of SF-INTAKE-HOURLY-1 (`Coordinator.Tests.ps1`,
"a run stopped before write 3 with the lock none"). When the coordinator
makes a job wait for the owner, it writes `factory:needs-owner` first, then
the status comment with the reason (`Build-SfNextStepResult`).

If the run stops between the two writes, the step table can repair the
status comment in the next run for the job (design section 5, Waits for the
owner). But on the GitHub Actions host no such run comes:

1. The coordinator writes the label with `GITHUB_TOKEN`, and that write
   starts no run (design section 14.5).
2. The run with no issue never picks a job that waits for the owner
   (`Select-SfJobsToStep`). It reads only the issue list, so it cannot see
   that the status comment does not show the wait.

So the job shows "Waits for the owner" with no reason, or with the reason
of an older status comment, until the owner acts on the job ticket. The
test holds this as a named exception at that stop point. The job state and
the labels are right.

**A second case: a read wait beside the label** (SF-READ-WAIT-TIME-1, review
of 46f07441). The status comment does not show the wait yet, because a run
stopped between the two writes or the owner set the label by hand. Then the
reads of an event run fail. The run writes the read wait: `needsOwner` false,
the words of the failed read, and after the limit the mark (`readWaitAt`). When
GitHub answers again, the hourly run does not step the job, because the label
is on. So the mark, the words of the failed read and the missing reason stay
until an event of the job comes. The app then shows the job in Problems for
that time, although GitHub answers. Nothing starts and nothing merges.

SF-STOP-REASON-KILL-1 is about the words of the next run for the job. This
item is about the case where no next run comes.

## What it must prove

- Design section 5 first: which run writes the missing reason on the GitHub
  Actions host (for example, the status comment written before the owner
  flag, or a run with no issue that reads the status of a job with the flag).
- The kill-resume test of SF-INTAKE-HOURLY-1 at write 3 ends with the reason
  in the status comment, with no named exception.
- A whole-run test of the second case with the lock none: the label on,
  `needsOwner` false, failed reads in event runs under and past the limit, and
  then only hourly runs with good reads. The status comment has the reason of
  the wait, no mark and the count 0, and the label is still on.
- The count of GitHub reads that the hourly run makes for a job with the
  label, in the test.
- A mutation that drops the fix makes each of these tests fail.
