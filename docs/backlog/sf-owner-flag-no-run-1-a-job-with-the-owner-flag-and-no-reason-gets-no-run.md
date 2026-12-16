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

SF-STOP-REASON-KILL-1 is about the words of the next run for the job. This
item is about the case where no next run comes.

## What it must prove

- Design section 5 first: which run writes the missing reason on the GitHub
  Actions host (for example, the status comment written before the owner
  flag, or a run with no issue that reads the status of a job with the flag).
- The kill-resume test of SF-INTAKE-HOURLY-1 at write 3 ends with the reason
  in the status comment, with no named exception.
- A mutation that drops the fix makes that test fail.
