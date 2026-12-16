# SF-LOCK-UNKNOWN-1: a lock read that keeps failing reaches the owner

**DONE 2026-12-16.** PR: fix/sf-lock-unknown-1-lock-read-not-known.

Filed 2026-11-29 by SF-STEP-TABLE-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-LOCK-UNKNOWN-1** | 2026-12-16. **A failed lock read posts a lock note, 3 notes make the job wait for the owner with Lock: Not known, and a run that held the lock still posts its release** |

## What it is

When the coordinator cannot read the lock for a job, the step table does
nothing for that job (SF-STEP-TABLE-1). It does not even add the needs-owner
label, because a run that does not hold the lock must not write. That is
right for one run. If the lock read keeps failing, however, the job never
moves, and the owner sees nothing that says "Not known".

The coordinator (SF-COORDINATOR-1), not the step table, sees each lock read.
It reports a lock read that keeps failing, for example in the factory's
Problems list or Activity in the app.

**A failed read just before the release blocks the job for 30 minutes.**
The winner reads the lock issue again before it posts its release. If that
read fails, the read is Not known, and the run posts no release
(SF-COORDINATOR-1, `CoordinatorRun.ps1`): it cannot know that it still holds
the lock. Its claim then stays. Every other run for that job does nothing
until the claim is stale, 30 minutes after it (`Get-SfCoordinatorLimits`).
The run's one line says "Not known: the coordinator could not read the lock
issue before its release." Nothing tells the owner. Decide, in
`docs/design.md` first, whether such a run posts its release anyway
(first check what that release does to a run that took the claim over), or
whether the wait is reported to the owner.

## What it must prove

- A Pester test: after a set number of failed lock reads for one job, the
  coordinator reports "Lock: Not known" with what could not be read.
- One failed lock read reports nothing, and the next run tries again.
- The report says what was measured, never a pass or a fail.
- A Pester test of the failed read before the release: the job does not
  wait 30 minutes with no word to the owner, by the rule `docs/design.md`
  then holds.

## Done (2026-12-16)

**The decision** (design section 5, A lock read that fails; section 14.1
points to it). Decided in `docs/design.md` first:

- A failed read before the release: the run posts its release when its last
  lock read that worked said held, and its claim is younger than half the
  stale limit (15 minutes). What that release does to a run that took the
  claim over was checked: no takeover can happen then, because a takeover
  needs a claim older than 30 minutes. While the run held the lock, no other
  run held it. So the job does not wait 30 minutes for a stale claim.
- A run that ends with a lock that is Not known, and posts no release, posts
  one lock note on the lock issue: `lock not known job N claim <id>`. The
  lock decision reads no note. A run that does not hold the lock still
  writes nothing to the job.
- The count is the notes for the job after its last release with no stale
  word. A run that holds the lock and counts 3 makes the job wait for the
  owner: "Lock: Not known. The coordinator could not read the lock issue #<n>
  in <count> runs for this job since its last release. The job did not move
  in those runs." Then it releases, and the count starts again. If it cannot
  write that, it posts no release, and the next run that holds the lock
  tries again.

**What was built.**

- `CoordinatorLock.ps1`: `New-SfLockLine -NotKnown`, the note in
  `ConvertFrom-SfLockLine`, `Get-SfLockNotKnownCount` and
  `Test-SfLockReleaseAfterNotKnown`. All pure.
- `CoordinatorRun.ps1`, local to the lock reads: `Read-SfCoordinatorLock`
  gives the count; `Add-SfCoordinatorLockNote`; `Get-SfLockNotKnownWords`;
  the report after the lock is held; the last lock read that said held; the
  release after a failed read.
- `Get-SfCoordinatorLimits`: `LockNotKnownRuns = 3`.
- Documents: `docs/design.md` (section 5 and 14.1), `docs/architecture.md`
  and `docs/user-guide.md` (section 8) changed. `docs/agent-guide.md`,
  `docs/owner-actions.md`, the app (`src/app`: the owner reads the reason in
  the status comment, which the app shows already), the schemas (the reason
  is free text up to 1000 characters) and the mermaid diagrams of
  `docs/design.md`: checked, no change.

**Tests.** `CoordinatorLock.Tests.ps1`: 16 new (the note line, the decision
reads no note, the count and what starts it again, whose notes count, the
release rule at its limits). `Coordinator.Tests.ps1`: 15 new in the
Describe for this item (one, two and three failed reads; the report and the
owner's answer; a report that cannot be written; the claim older than half
the stale limit; a slow winner after a takeover; two runs at once with a
failed read before the release; kill and resume at each write of a failed
run and of the run that reports). Two older tests changed on purpose, each
with a comment: the read before the release now gives a release, and a
failed read writes a lock note on the lock issue.

**Mutations: 12 applied, 12 caught.** The threshold 3 made 1; no report; no
note post; no release after a failed read; no age check; no last-held check
(pure); last held never false (in the run); a takeover's release starts the
count again; the decision reads a note as a release; a report that is not
written still releases; every note counts; a note from any account counts.

**Found on the way, filed.**

- SF-LOCK-UNREADABLE-1: while every lock read fails, no run can count the
  notes, so the owner gets no word.
- SF-STOP-REASON-KILL-1: a stop cut after its needs-owner label and before
  its status comment leaves the job waiting with no reason. The kill-resume
  test here shows it at write 4.
