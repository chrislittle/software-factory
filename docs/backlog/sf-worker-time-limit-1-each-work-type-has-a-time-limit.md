# SF-WORKER-TIME-LIMIT-1: each work type has a time limit, and a worker past it reads as failed

**DONE 2026-12-24.** PR: feat/sf-worker-time-limit-1-each-work-type-has-a-limit. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code and schema.

> **Open board** | Closed since this list was last checked | 1 | **SF-WORKER-TIME-LIMIT-1** | 2026-12-24. **Each work type has a time limit, and a worker past it makes its job wait for the owner with the reason** |

## What it is

Design sections 7 and 14.3 (decided 2026-11-29 from SF-ARCH-REVIEW-1). Each
entry in the work-type registry gets a time limit for one worker run. The
time starts at the worker's start record (SF-COORDINATOR-1). A worker past
the limit reads as failed, and the step table handles it as a failed worker.

- The `work-types` schema gets the field, with its `schemaVersion` bump and
  an entry in `docs/schema-changes.md` (CLAUDE.md hard rule 1). Look at the
  version in the other open branches first: the bootstrap's branch also
  changes this schema today (`not-built`, design section 14.7).
- The step table gets an answer for a failed worker if it has none: this
  item says in `docs/design.md` section 5 what the job does then.

## What it must prove

- Pester tests: a worker inside its limit is a plain wait; a worker one
  minute past it reads as failed; a start record with no time is Not known,
  never a pass.
- A test data pair that can disagree: two jobs with different start times
  against one clock.
- A mutation of the compare (past to not past) fails a test.
- The schema sample and the contract test read the new field.

## Note from SF-WORKER-START-PC-1 (2026-12-05)

The PC command (`Invoke-SfPcWorkerRun`) does not stop a PC worker at a time
limit. It stops a worker only on `factory:stopped`. When this item gives a
work type its time limit, the PC command must also run the stop script of
a PC worker past that limit, and then write the end record `failed`. A
test and a mutation check for it.

## Note from SF-PC-WORKER-FOLDER-MOVE-1 (2026-12-24)

The PC command does not run the stop script for a worker whose folder it
cannot find on the PC, and it writes no end record: the worker is Not known
and can still run. Only the time limit ends that wait without the owner.
Past the limit, the step table reads the worker as failed from its start
record, also when the PC command cannot stop it. A test for that case, and
a test that the line of the PC command still says that the worker can push.

## Done (2026-12-24)

**What changed.**

- The `work-types` schema is version 5 with `timeLimitMinutes` for each
  builder, reviewer and security reviewer. The catalogue, the samples and the
  demo data give 1440 minutes. A registry of version 1, 2 or 3 gets the same
  default, never "no limit". Version 4 is refused: an open branch of
  SF-MODEL-CHOICE-1 uses that number.
- One helper holds the rule (`WorkerTimeLimit.ps1`): inside, past or Not
  known. The coordinator, the command on the PC and the start of a cloud
  worker or of the Copilot cloud agent use it.
- A worker past its limit reads as failed, and the job waits for the owner
  with the reason. A builder past its limit can still run, so the coordinator
  starts no worker for the job, also after a late push. A late end record or
  a late verdict counts as any other.
- The command on the PC runs the stop script of a worker past its limit, and
  then writes the end record `failed`. It starts no worker for a start record
  past its limit. A worker keeps its place in the PC limit until its stop
  script answered that it is gone.
- The work type panel of the app shows the time limit.
- Design sections 5, 7 and 14.3 say the rule and each choice the owner can
  reverse.

**Changed on purpose.** A start record of exactly one day no longer starts on
the PC. The old test had that case, and it now has 23 hours.

**Tests.** `WorkerTimeLimit.Tests.ps1` (new: the field, the default and the
rule), and new tests in `JobReader`, `StepTable`, `Coordinator`,
`PcWorkerStart`, `CloudWorkerStart` and `app-honest.test.js`. Kill and resume:
the coordinator at each of its 4 writes, and the command on the PC at the stop
script and at the end record.

**Mutation checks.** 35 applied, 35 caught: 15 in the helper, the reader and
the schema, 3 in the job reader, 6 in the step table, 8 in the PC command, 2 in
the cloud start and 1 in the app. The compare from past to not past is one of
them.

**Full suite** with main merged in: 8225 passed, 0 failed, 3 skipped, and 11 node
test files passed. A first run had 6 failures in `JsonListRead.Tests.ps1`: that
test makes the older registries from the sample, and it now takes the field of
version 5 out.

**Not measured.** No sandbox run used the time limit.

**Decided 2026-12-25.** The owner accepted the default of one day (1440
minutes) for each worker. The owner can set another value for a work type in
the registry.

**New items.** SF-FAILED-BUILDER-RESTART-1 (the owner has no step that starts a
failed builder again) and SF-CI-NO-RESULT-LIMIT-1 (a wait for a `CI result`
that never comes has no end). SF-RUNNING-WORKER-NO-END-1 stays open: it proves
each waiting path.

## Review round 1 (2026-12-24)

The independent review said FIX FIRST. Three must-fixes and four notes:

1. **Must fix, fixed.** A start record 2 seconds after the clock of the run
   read as Not known. With `-Lock none` the job then waited for the owner
   also after its builder finished. A start time at most 5 minutes after the
   clock now reads as inside the limit (`Get-SfWorkerClockTolerance`).
2. **Must fix, fixed.** "The owner's way on" was false for a reviewer and a
   security reviewer. The design, the user guide and the reason on the job
   ticket now say what moves the job, for each kind of worker. A reviewer
   that ended with no verdict gets the same words. SF-FAILED-BUILDER-RESTART-1
   now holds each kind of worker.
3. **Must fix, fixed.** Main tells the owner to let the jobs of a removed work
   type finish (SF-REGISTRY-REMOVE-1). A running worker of such a type now
   gets the default limit of 1440 minutes. A type that lost the role of the
   worker counts as removed, as on main. A registry that was not read, or a
   broken limit, stays Not known.
4. **Note, fixed.** A reviewer of an older commit whose time is Not known no
   longer holds a job with a SHIP on the head commit. It holds each worker
   start, so no second worker runs beside it.
5. **Note, fixed.** The reason said "It can still run", also after the command
   on the PC stopped the builder. The coordinator does not change the reason
   while the job waits for the owner. The new words are true in both cases.
6. **Note, fixed.** The headers of both PC `stop.ps1` templates name the time
   limit.
7. **Note, filed.** SF-START-RECORD-EDIT-1: an edited start record still
   counts.

**Mutation checks of the round: 19 applied, 19 caught.** R01 to R04 no
tolerance (the rule, the coordinator with `-Lock none`, the PC, the cloud);
R05 a longer tolerance; R06 its edge; R07 any later time is inside; R08 and
R09 a removed type is Not known (the rule, the coordinator); R10 no registry
gets the default; R11 a type without the role keeps its limit; R12 a broken
limit gets the default; R13 an old unread reviewer holds every step; R14 an
unread builder, and R15 an unread reviewer of the head, hold nothing; R16 an
old unread reviewer holds no worker start; R17 to R19 the reason leaves out
the way on (late reviewer, stopped reviewer, late builder).

## Main merged in with SF-PC-WORKER-FOLDER-MOVE-1 (2026-12-25)

A worker past its limit can now be a worker whose folder the command on the
PC cannot find. The two rules are joined:

- The command runs no script for it and writes no end record. It stays Not
  known and keeps its place in the PC limit. When the folder is back, the
  next run stops the worker.
- The coordinator reads it as failed from its start record. The job waits for
  the owner, and no second worker starts.
- The line of the PC command said "the job is stopped" for such a worker. It
  now says that the worker is past its time limit, and that the command
  stopped nothing.
- After `not-running`, the line said "The command stopped the worker". It now
  says "The worker was not running."

**Tests** in `PcWorkerStart.Tests.ps1`: the moved folder and its return, the
PC limit with moved folders, a start that stopped at each of its 3 steps and
is read again past the limit, and a process that can have begun with no
`worker.json`.

**Mutation checks of the join: 10 applied, 10 caught.** J1 a late worker gets
the words of a stopped job; J2 no folder check past the limit; J3 no folder
past the limit reads as not running; J4 a folder is made before the check; J5
the line does not say that nothing was stopped; J6 a late worker that is Not
known gives up its place; J7 `not-running` says that the command stopped the
worker; J8 a stop answer `not-known` writes the end record; J9 a start record
past its limit starts a worker; J10 the coordinator reads the late worker as
running.
