# SF-COORDINATOR-EVENTS-1: a pull request event steps only its own job, and the lock is claimed only when there is a step

**DONE 2026-11-29.** PR: feat/sf-coordinator-events-1. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-COORDINATOR-EVENTS-1** | 2026-11-29. **A pull request event steps only its own job, a job that only waits gets no lock comment, and the hourly run reaches every job in turn** |

## What it is

The review traced the coordinator entry point on the open coordinator branch
(SF-COORDINATOR-1, `Invoke-SfCoordinatorRun.ps1`): any pull request event
steps every open job, lowest issue first, inside a run budget of 420 seconds
with a 10 second wait for each claim. The claim comes before the first read,
so a job that only waits still gets two lock comments.

- Map a pull request event to its job by the head branch `factory/job-<n>`
  (`Get-SfJobBranchName`), or by `Closes #<n>` in its text.
- Read the job first. Claim the lock only when the step table gives an
  action, then decide again after the claim.
- The sweep of the hourly run starts at a job that moves with the hour, so
  every job is reached in time.
- The review also counted the reads of one run: the lock issue is read 4
  times, all pages, and the settings file and the registry are each read
  twice. Read each once in a run. The growth of the lock issue is
  SF-LOCK-SIZE-1 (on the coordinator branch).

It needs SF-COORDINATOR-1 merged first.

## What it must prove

- A Pester test: a pull request from `factory/job-7` steps only job 7.
- A job that only waits gets no lock comment.
- 40 jobs with a budget of 10 steps: four runs reach all 40.
- The count of lock issue reads in one run is exactly 1, with a mutation.
- Each rule has its mutation check.

## Done (2026-11-29)

Built in one branch with SF-CONFLICT-NO-CI-1. `docs/design.md` section 5
changed first: the lock paragraph and the coordinator run bullets.

**What changed.**

- **A pull request event steps only its own job.** `Invoke-SfCoordinatorRun`
  reads the pull request (`Read-SfCoordinatorPullRequest`, a new GET in the
  boundary). `Get-SfPullRequestJobNumber` names the job: the head branch
  `factory/job-<n>` (the form of `Get-SfJobBranchName`, held together by a
  test), else each `Closes #<n>` line (`Get-SfAppClosedIssue`, the app's one
  reader of that line). Each named issue must be an open job ticket, and
  never the lock issue or the control issue. A pull request that names none
  steps nothing. A named issue that GitHub does not give is Not known, never
  "no job ticket", and the run line says so. A failed read of the pull
  request is Not known: the run does nothing.
- **The claim comes after the read.** `Invoke-SfCoordinatorJobRound` reads
  the job and runs the step table before any claim (step 0).
  `Get-SfCoordinatorClaimNeed` decides: a label repair, the guard to ask, a
  step that is not a wait, or a wait with an action (a status write, the
  needs-owner label, the count of failed reads) claims. A wait with nothing
  to write, a comment list that could not be read, a comment this run posted
  and GitHub did not list, or a failed read this run already counted posts
  no claim. After a claim the run reads the job again and decides on that
  read, as before. With `-Lock none` there is no claim, so step 0 is left
  out and the run reads as before.
- **The hourly run moves with the hour.** `Get-SfSweepOrder` starts the
  list of jobs at (hour number since 1970 x 10) modulo the count, and goes
  round it. The stride is `SweepStride` (10) in `Get-SfCoordinatorLimits`.
  Two hourly runs in a row start 10 places apart, so when each run reaches
  10 jobs, N jobs are all reached within N / 10 (rounded up) runs.

**Tests** (`tests/unit/Coordinator.Tests.ps1`): a pull request from
`factory/job-7` steps only job 7 (with the comment lock and with
`-Lock none`); "Closes #8" on another branch steps only job 8; a pull
request that names no job, a closed job ticket, an issue that is not a job
ticket, the lock issue, another pull request, or an issue that does not
exist writes nothing; a named issue that cannot be read is Not known; a
failed pull request read is Not known; the branch names (11 cases) and the
writer-reader tie; a job that waits for the owner gets no lock comment; a
job with no builder room claims once to write its wait, and the next run
posts no claim; the run decides again after the claim (a change during the
claim wait is what it acts on); a repair claims; a failed comment read
claims nothing; a failed read with a count to write claims; the hourly run
claims only the jobs with an action; the sweep order (pure); 40, 45 and 7
jobs reached in 4, 5 and 1 runs, and one run fewer does not reach them all;
40 jobs with a time limit that reaches 10 in each run: four hourly runs
reach all 40; kill-resume of a pull request event at each of its 10 writes,
with job 8 untouched. Seven older tests changed on purpose, each with a
comment: one more job read and one more step table call (the read before
the claim), no claim for a job whose comments cannot be read, the third
round with nothing to write posts no claim, a counted read-wait second
round posts no claim, and the settled run of the read-wait life writes
nothing (10 writes, not 12). Two tests that post a foreign claim after a
comment read now post it only while the winner holds its claim.

**Mutation checks: 16 applied, 16 caught, and 1 equivalent.** Each was run
on the file with a 600 second limit and restored in a `finally`.

- M01 no head branch rule: caught (17 tests).
- M02 no "Closes" rule: caught (4).
- M03 a pull request steps every open job again: caught (21).
- M04 a named issue need not be an open job ticket: caught (3).
- M05 always claim: caught (18).
- M06 a wait with an action posts no claim: caught (52).
- M07 a counted read-wait claims again: caught (1).
- M08 act on the read before the claim, not a fresh one: caught (5).
- M09 the sweep always starts at 0: caught (4).
- M10 a stride of 1: caught (1).
- M11 an unreadable named issue said as "no job ticket": caught (1).
- M12 the read before the claim also with `-Lock none`: caught (1).
- M16 the branch number rule allows a leading 0: caught (2).
- M17 `Get-SfJobBranchName` gives another form: caught (7, the tie test
  among them).
- Equivalent: a second check that the head branch equals
  `Get-SfJobBranchName` (the regex already forces that form). The check
  was removed, and the tie test (M17) now holds the two forms together.

**What was left out, each its own item.**

- The lock issue is still read after the claim, before each step, before
  the release and after it; the settings file and the registry each read
  the repository first. Design section 5 needs the read before each step to
  find a takeover, so one read for each run needs a design change first:
  SF-COORDINATOR-READS-1.
- The bound holds only when each hourly run reaches 10 jobs: a run cut by
  its time limit can leave the same jobs again a cycle later:
  SF-SWEEP-SHORT-RUN-1.
