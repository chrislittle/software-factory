# SF-RUN-JOB-ISOLATION-1: one job that throws does not end the coordinator run for the jobs after it

**DONE 2026-12-24.** PR: fix/sf-run-job-isolation-1-one-job-does-not-end-the-run. Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 6). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-RUN-JOB-ISOLATION-1** | 2026-12-24. **One job that throws waits for the owner, and the coordinator run steps the jobs after it** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 6) found
these lines in `main` at c2fc9f2:

- `Invoke-SfCoordinatorRun.ps1:167-173` steps each job with no try for
  that job.
- The catch-all in `CoordinatorRun.ps1:853-858` calls a stop path
  (`CoordinatorRun.ps1:630-647`) that has no try of its own.

So one job whose step throws ends the run. The jobs after it in the list do
not move in that run. If the same job throws in each run, the jobs after it
never move, and nothing tells the owner.

## What to do

- Step each job in its own try. A job that throws gets an unknown state
  that the app shows as Not known, with the reason, and the run goes on to
  the next job.
- Give the stop path its own try, so a throw there does not hide the first
  error.

## What it must prove

- A unit test: with three jobs, the second throws; the first and the third
  still move in that run, and the second records the error.
- A unit test: the stop path throws; the run still ends with a record that
  names both errors.
- A kill-resume test (hard rule 3): the run stops after the failed job and
  runs again; each job ends in one correct state.
- Mutation checks: remove the try for each job, and remove the try of the
  stop path; a test fails for each.

## Done (2026-12-24)

The cause was as written, at newer lines. The step loop of a round had a
catch. The stop after that catch had none, and nor did the loop over the
jobs. So an error that came again in the stop ended the run, and with
`-Lock comments` the claim of the job stayed on the lock issue.

**What changed** (design section 5, One job that throws):

- The stop has its own try (`Invoke-SfCoordinatorJobStop`). After an error in
  the stop, the run writes one thing: the label `factory:needs-owner`. The
  app then shows that the job waits for the owner. When the job ticket has no
  status comment, the app says that the reason is Not known. The run posts
  its release.
- Each job has its own try (`Invoke-SfCoordinatorJob`). That catch keeps the
  lines of the rounds before the error. It writes nothing on GitHub, because
  the run does not know there whether it holds the lock. A claim that stays
  is stale after the time limit.
- Two more places could throw while the run held a claim. A lock read whose
  answer the code cannot take is now Not known. After an error in the report
  of the lock notes the job waits for the owner, by the rule of the lock
  notes: no release when the run cannot write the wait.
- The run's line names each error by its type, its file and its line
  (`Get-SfCoordinatorErrorWords`). It never holds the message, because a
  message can hold text from a job ticket. The status comment holds only the
  fixed sentence.

**Tests** (`Coordinator.Tests.ps1`, 49 new). Three jobs, the second throws,
with `-Lock comments` and `-Lock none`: in a step, in the stop too, with a
label that fails, and in the whole job. The lock read, the lock notes and the
step limit have tests too. Kill and resume: 14 cases, before each write of
the failed job and before the first write of the job after it. Each new
test of the first build that needs the fix failed before it, on the planted
error. In round 1, 12 tests failed before the fix. The other new cases of
round 1 passed on the old code, because they hold a rule that it kept by
chance or already had. The mutations show that they can fail (N2 and N7).

The first full run had one failure: the gate of `CoordinatorNoMerge.Tests.ps1`
refused a static call that is not on its allow-list. The code now uses an
operator, and the allow-list did not change.

**Review round 1** (FIX FIRST):

- MUST FIX 1: the run's line said that the job waits for the owner when the
  label was refused, or when the stop wrote nothing. Fixed for all three
  stops. The stop reports whether it wrote the label. If it did not, a fresh
  read of the job ticket decides, so a label from before counts.
- MUST FIX 2: no test had a throw in `Get-SfLockNotKnownCount`. Added.
- Note a: an error in the report of the lock notes posted a release, also
  when the wait was not written. Fixed, and the design says so.
- Note b: the second case is now in SF-STOP-OLD-REASON-1.
- Note c: one sentence is now in SF-LOCK-UNREADABLE-1.
- Note d: an error in a later round lost the lines of the earlier rounds.
  Fixed: the catch for each job is now in `Invoke-SfCoordinatorJob`.
- Three old tests changed on purpose, to the new words.

**Mutation checks** (all run again on the code of round 1): 25 applied, 25
caught.

- M1 no try for each job. M2 no try for the stop. M3 no owner label after a
  stop that throws.
- M4 the lock decision outside the try. N7 the count of the notes outside it.
- M5 no try for the lock notes report. M11 its error is not in the line.
- M6 the first error is not in the line. M10 the second is not.
- M7 the message of the error is in the line. M17 no file and line.
- M8 a label refused after a throw reads as written.
- M9 a release after a wait that is not written. M15 and M16 a stop that
  failed reads as written.
- M12 the catch of the whole job writes to the job.
- M13 the step limit stops with no try. M14 a failed step stops with no try.
- N1 each failed stop says that the job waits. N2 the stop does not report
  its label. N3 no read of the label after a failed stop. N4 a posted comment
  that is not listed reads as a wait. N5 so do unread comments. N6 so does a
  refused label.
- N9 the lines of the rounds before the error are lost.

**Left out, filed:** SF-STOP-OLD-REASON-1 (a stop that writes only the label
can show the reason of an older wait).
