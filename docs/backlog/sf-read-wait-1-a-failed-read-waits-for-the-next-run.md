# SF-READ-WAIT-1: a failed read makes the job wait for the next run, and the owner only after 3 runs

**DONE 2026-11-29.** PR: feat/sf-pause-workers-1. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-READ-WAIT-1** | 2026-11-29. **A failed read waits for the next run, and the job waits for the owner only after 3 runs in a row** |

## What it is

Design section 14.1 (decided 2026-11-29 from SF-ARCH-REVIEW-1). A read that
fails after its retries (SF-RETRY-1) gives Not known. The job then waits for
the next run with no owner flag. If a read for one job fails in 3 runs in a
row, the job waits for the owner, with the read that failed as the reason.
One good read starts the count again.

The count lives on GitHub (design rule 4). This item decides where, in
`docs/design.md` first: for example a field of the status comment (then a
`job-status` schema change with its `schemaVersion` bump), or the lock
issue's release comment. SF-LOCK-UNKNOWN-1 is the same rule for the lock
read; build both on one counter if it fits.

**When GitHub is down.** The write of the count can fail too. This item
defines that case in `docs/design.md` first. The rule to write: a run that
cannot write the count writes nothing else for that job and starts nothing;
the next run reads the count as it is. So a long outage never moves a job,
and the count goes on after GitHub answers again. If the count cannot be
read, the job waits, and SF-COORDINATOR-HEARTBEAT-1 tells the owner that the
coordinator is quiet.

## What it must prove

- A test: the count write fails, and the run starts no worker and writes no
  label for that job.

- Pester tests: one failed read leaves the job with no owner flag; 3 runs in
  a row with a failed read set the flag with the read's name in the reason;
  a good read between them starts the count again.
- A kill-resume test: a run stopped after the count write and run again
  counts the run once.
- A mutation of the limit (3 to 2, and 3 to 4) fails a test each way.
- A mutation that treats the failed read as a pass fails a test (CLAUDE.md
  hard rule 13).

## Done (2026-11-29)

Built in one branch with SF-PAUSE-WORKERS-1 (branch feat/sf-pause-workers-1).

**Where the count lives.** `docs/design.md` section 14.1 decides it first:
the job's status comment holds `failedReadRuns`, the runs in a row with a
failed read, from 0 to 3. That is a schema change: job-status version 2,
with the samples, an entry in `docs/schema-changes.md`, and tests.

**What changed.**

- `ConvertTo-SfCoordinatorJob` splits the reads: a read that GitHub did not
  answer (the job ticket, its comments, its branch, the open job tickets, the
  pause) is a new step table input, `failedReads`. A part that is not read yet
  (SF-STEP-INPUT-1) and two status comments stay `readErrors`: the job waits
  for the owner at once, as before.
- The step table gives the step `read-wait` for a failed read, before every
  other answer. Its one write is the status comment, first, with the count
  plus 1 and the read in the reason. At 3, the status comment has the owner
  flag, and the needs-owner label comes after it. A run whose reads all work
  writes 0 with its step.
- If the count write fails, the run writes nothing more for the job: no
  needs-owner label, and no stop for the owner (`CoordinatorRun.ps1`). The
  next run reads the count as it is.
- A run counts a job once, also in a second round (`Counted` in the run's
  context, in the process only).
- With no comment list, the count cannot be read: the run, and the stop
  after a failed step, write nothing for the job. With no labels and no
  status comment, the count cannot be written: nothing is written. With no
  labels and a status comment, the count is written on the old document, and
  the state is kept.
- Found on the way, fixed: a failed comment list, or two status comments,
  made the coordinator post one more status comment (it could not find the
  one to edit). Now the run writes no status comment when it does not know
  the one status comment.
- Every reader of the status comment checked. `ConvertFrom-SfStatusComment`
  reads versions 1 and 2, and gives a version 1 document back as it was;
  the step table reads its count as 0 (`Get-SfStatusFailedReadRuns`). The
  app snapshot (`AppSnapshot.ps1`, `Select-SfStatusComment`) and the merge
  command (`Find-SfMergeCommandStatusComment`) read through it; the merge
  command writes version 2 with the count 0. The app (`statusOf` in
  `src/app/index.html`) shows version 1 and 2. `Get-SfJobLabelState` reads
  labels only, not the status comment. `MergeCommandGitHub.ps1` writes the
  body it is given.
- SF-LOCK-UNKNOWN-1 does not use this count: a run that does not hold the
  lock writes nothing (design section 14.1).

**Tests.** `tests/unit/StepTable.Tests.ps1`: 1, 2 and 3 failed reads in a row
(no owner flag, no owner flag, the owner with the status first and the read
in the reason); a count of 3 that the owner cleared; a good read writes 0,
also when the words do not change; each failed read is never a pass; a failed
read comes before a part not read yet and before the pause; labels not read
with and without a status comment; a status comment that cannot be read; a
version 1 comment counts as 0; every status the read wait writes passes the
writer. `tests/unit/Coordinator.Tests.ps1`: the same rules through the run on
the model of GitHub; the count write fails as a new comment and as an edit
(no worker, no label); the count write fails at the third run; a failed
comment list after a counted run; a failed job ticket read with and without
a status comment; a failed step whose stop cannot read the comment list; one
count in a run with a second round; two status comments get no third.
Kill-resume: a life of failed-read runs stopped before each of its first 10
writes ends in the clean state, and each run adds at most 1; a run stopped
right after the count write counted that run once. Old documents:
`tests/unit/JobStatusComment.Tests.ps1` (the fixture
`tests/fixtures/job-status/version-1.json`), `tests/unit/MergeCommand.Tests.ps1`
(a version 1 comment read and written over as version 2),
`tests/unit/AppSnapshot.Tests.ps1` (the snapshot sample holds both versions),
`tests/js/app.test.js` (the app shows version 1 and refuses 0 and 3).

**Mutation checks.** 20 applied, 20 caught (each run with a time limit, the
file restored in a `finally`, `git status` clean after):

- the limit 3 to 2: caught, 5 tests; 3 to 4: caught, 4;
- a failed read read as a pass: caught, 10;
- no reset on a good read: caught, 2; the count does not grow: caught, 5;
- the label before the count write: caught, 1;
- a failed count write stops the job for the owner: caught, 3;
- a run counts a job twice: caught, 1;
- no comment list guard in the run: first SURVIVED. The status write was
  still skipped (the status comment is not known), but the run's line said
  "run 1 of 3" for a count it never wrote. The test now checks that the line
  says nothing was written: caught, 1;
- no comment list guard in the stop: caught, 1;
- a status write while the status comment is not known: caught, 1;
- the reader refuses version 1: caught, 3; a version 1 document with a
  count accepted: caught, 1; the count of a version 2 comment read as 0:
  caught, 1 and 4;
- the count not written on the old document: caught, 2; the old document
  not used: caught, 2;
- a failed read of the open job tickets, the job ticket or the branch made
  an owner wait at once: caught, 1, 2 and 11;
- the merge command count not 0: caught, 1.

**Left.** SF-READ-WAIT-UNCOUNTED-1 (new): a job whose comments, or whose labels
with no status comment, GitHub never gives waits with no word to the owner.

**Independent review (commit 38a9d73): FIX FIRST, 3 to fix, 3 notes. Each
fixed with a test that failed first (the reviewer's probes became tests),
and a mutation each: 5 applied, 5 caught.**

- MUST FIX 1, fixed. Two status comments and a failed read gave a read wait
  whose status write the run skips: the run said "run 1 of 3" and counted
  nothing, in every run. A part that cannot be read (`readErrors`) now comes
  before the read wait, so the job waits for the owner at once (design 14.1).
  Tests: the step table, and the run on the model (needs-owner label, still
  two status comments, no "run 1 of 3"). Mutation: the read wait first again,
  caught.
- MUST FIX 2, fixed. At To sort, Stopped and Merged a good run wrote
  nothing, so the count never reset, and failed reads that were not in a row
  could reach the owner with "in 3 runs in a row". Such a run now writes the
  count 0 on the status comment as it was. A test for each state, and one
  that a count of 0 writes nothing. Mutation: no reset, caught.
- MUST FIX 3, fixed. The `else` that takes the branch head hung off the new
  pause check, so a failed pause read dropped a good branch head. Moved back;
  a test that a pause error keeps the head and a branch error gives none.
  Mutation: the `else` back on the pause check, caught.
- Note a, fixed. At run 3, a count write that works and a needs-owner label
  that fails now says that the label failed. Test and mutation, caught.
- Note b, fixed. A run with a failed read repairs no label. Through the real
  reads the two cannot meet (two state labels give no state, so no branch,
  pause or builder read), so the test gives the run a mocked read with both.
  Mutation: the repair again, caught.
- Note c, done in design 14.1: while the job waits for the owner the count
  does not change; if the owner removes the label while GitHub still fails,
  the count stays at 3 and the next failed read asks the owner again.
