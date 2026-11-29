# SF-COORDINATOR-1: the coordinator routine moves each job one step, under a lock, and never makes a merge the guard did not allow at that moment

**DONE 2026-11-29.** PR: feat/sf-coordinator-1 (code), docs/coordinator-live-proof (the live runs).

> **Open board** | Closed since this list was last checked | 1 | **SF-COORDINATOR-1** | 2026-11-29. **The coordinator moves a job one step under a comment lock; two runs at once acted once in factory-sandbox** |

## What it is

Design section 5. The routine probes measured what a routine can do: it wakes
on an issue or pull request event, on a label a CI job adds, and on an hourly
timer; it writes through the REST interface; a lock made of claim comments let
one of two runs act; and its auto mode safety check refused the merge call.
This item builds the coordinator from those facts:

- the routine prompt, which only calls the factory's own entry point (for
  example `Invoke-SfCoordinatorRun`) and never decides a step itself;
- the entry point: read the job fresh from GitHub, take the lock, run the
  step table (SF-STEP-TABLE-1) until it answers "wait", do each step through
  the boundary folder, release the lock;
- the lock code (design section 5): only the coordinator's own comments
  count, every page is read, a stale claim is taken over with
  `release job N stale <claim id>` after a time limit longer than the longest
  run, the winner reads the lock again before each step and stops if a
  release follows its claim, and the decision is tested code, never a model;
- a fixed number of steps in one run at most, and a step that fails stops the
  run and the job waits for the owner;
- the merge path: the guard (SF-GUARD-1) runs again on the head at merge
  time, and the merge call carries that commit id; until the owner decides
  who makes the call (docs/owner-actions.md), a job the guard allows waits at
  `factory:ci` and its status comment says so;
- every routine the factory makes asks for no connectors
  (`clear_mcp_connections: true`): a routine made without that got every
  connector of the account (measured);
- the lock issue number comes from the settings file (SF-SETTINGS-1);
- a label write from a routine, which the probes did not yet measure.

## What it must prove

- Pester tests of the lock decision: two claims, a late claim after a
  release, a stale claim and its takeover, a slow winner that finds a release
  after its claim and stops before its next step, a claim by another account
  (ignored), comments on more than one page, the footer Claude Code adds; a
  mutation for each rule.
- Pester tests that a run stops at the step limit and that a failed step
  makes the job wait for the owner.
- Pester tests that the entry point runs the step table until "wait" and
  starts no worker twice (a kill-resume test at each point, hard rule 3).
- A Pester test that a failed read of a work type's running jobs (the
  `worker:<type>` labels) reaches `Select-SfWorkType` as Not known (a `$null`
  count), never as 0 running, so the PC limit of 4 is never passed
  (SF-REGISTRY-1 review).
- In `factory-sandbox`: two events at once for one job act once, ten times
  in a row; an event that arrives while the lock is held is acted on by the
  winner; a routine writes a label.
- The routine is made with no connectors, and a test of the routine's
  definition fails if it asks for any.

## Built so far (2026-11-29, branch feat/sf-coordinator-1)

The item stays OPEN until the routine runs in `factory-sandbox` (the
coordinating session makes the routine after the review).

**What was built.**

- `src/routines/coordinator.prompt.md`: the fixed prompt. It holds no job
  detail, asks for no connector, gets `pwsh` from the PowerShell GitHub
  release when it is missing, runs `Invoke-SfCoordinatorRun` with the target
  and the event's issue number (or none), and reports its one line. It
  never decides a step and never writes to GitHub itself.
  `src/routines/README.md` says how the routine is made: the triggers, the
  tools, and no connectors (`clear_mcp_connections: true`).
- `Invoke-SfCoordinatorRun` (public): reads the settings file and the
  registry from the default branch; without a lock issue or a coordinator
  source it writes nothing. It steps the job the event names; an event on a
  pull request and the hourly run step every open job ticket at Ready,
  Building, Review or CI (`Select-SfJobsToStep`).
- `Invoke-SfCoordinatorJob`: claim, a 10 second wait, the lock decision,
  one takeover of a stale claim; before each step the time limit, the lock
  again, and a fresh read of the job; the step table until wait; each
  action through the boundary; a failed action or the step limit makes the
  job wait for the owner with the reason (`stopReason`, a new optional key
  of `Get-SfNextStep`); the release, unless the run lost the lock.
- The lock decision (`Get-SfLockDecision`, `ConvertFrom-SfLockLine`,
  `New-SfLockLine`): pure code over every page of the lock issue, first
  lines only, the coordinator's own comments only (login and GitHub App,
  through the app's existing `Test-SfAppCoordinatorAuthor`).
- The fixed limits (`Get-SfCoordinatorLimits`): a 10 second claim wait, no
  step after 7 minutes (cloud commands stop at 10 minutes, design section
  7), a claim stale after 30 minutes, 5 steps for one job in one run.
- The boundary (`Private/external/CoordinatorGitHub.ps1`): issue, comments,
  open issues, the job branch head (`git/matching-refs`, exact name only),
  comments posted, the status comment edited in place, labels added then
  removed. `Invoke-SfGitHubRest` takes PATCH for an issue comment and DELETE
  for an issue label, and refuses every other PATCH and DELETE (and PUT).
- The label repair (`Get-SfLabelRepair`): a run that stopped between the
  label add and the label remove leaves two state labels; the next run
  removes the old one when the status comment still shows it. Never for a
  move to Merged.
- The worker start (`New-SfWorkerStartRecord`): one comment on the job
  ticket whose first line is the record; the lines after it are what the
  worker reads (item, branch `factory/job-<issue>`, start commit, start
  script, findings). The start writes no `worker:<type>` label: the job has
  its label from routing (the step table refuses a Ready job without one),
  and a second worker label for a reviewer would make the job Not known.
- The builder room (`Test-SfBuilderRoom`) uses the same limit rule as
  routing (`Get-SfWorkTypeInUse`, lifted out of `Select-SfWorkType`). A
  failed read of the running jobs gives `$null` counts, so routing and the
  room say Not known, never 0 running.
- The one status comment is found by one rule for the coordinator and the
  app (`Find-SfCoordinatorStatusComment`, now used by
  `Select-SfStatusComment` too).
- `docs/design.md` sections 4 and 5: the job branch, the start record, and
  the coordinator run.

**What it does not do yet, and why the job waits for the owner.** The
branch's verdicts and CI result, the pull request and the state of each
worker are SF-STEP-INPUT-1's reads. Until then each is Not known, so a job
goes from Ready to Building and then waits for the owner with "Not known:
the coordinator could not read the state of the workers." The pull request
is SF-COORDINATOR-2. The merge proof and the merge call are
SF-COORDINATOR-GUARD-1: the run asks the guard with no proof, the guard
refuses as Not known, and nothing merges.

**Tests.** `tests/unit/CoordinatorLock.Tests.ps1` (the lock: two claims, a
late claim after a release, a stale claim and its takeover, a slow winner,
other accounts, other jobs, two pages, the footer, Not known),
`tests/unit/Coordinator.Tests.ps1` (the run against a model of GitHub: Ready
to Building, the lock released, two runs at once, an event while the lock
is held, a slow winner, a stale takeover, a failed step, the step limit, the
time limit, failed reads as Not known, the settings, the hourly run, and
kill-resume at each of the 6 writes of a run, each followed by later runs:
one end state, one worker start, the lock released),
`tests/unit/GitHubRest.Tests.ps1` (every PATCH and DELETE pair),
`tests/unit/CoordinatorRoutine.Tests.ps1` (the prompt and the routine's
settings), and the stop reason in `tests/unit/StepTable.Tests.ps1`.

**Review round 1 (independent review of the branch).** Each finding is fixed
with a test that fails on the old code (the mutation named after it puts
the old code back, and the test fails):

1. A comment list that shows new comments late could start a worker twice
   and post two status comments. Now the run keeps the id of each comment
   it posts on a job ticket (`Add-SfPostedComment`). A read that does not
   list one of them is Not known, and the run stops
   (`Test-SfPostedCommentsListed`). After a step that starts a worker, the
   run does no more steps for that job. Tests: "a comment list that shows
   new comments late starts the worker once and writes one status comment",
   "a run that started a worker does no more steps for that job", "a read
   that does not list a comment this run posted is Not known". Mutations
   N1, N2, N7, N8, N10.
2. An event on a closed issue could step a job. Now it does nothing. Test:
   "an event on a closed issue does nothing, whatever its labels". Mutation
   N4.
3. An event after the winner's last read of the job, and before its
   release, was lost: its run was refused, and the winner did not see the
   change. Now the winner reads the lock issue after its release; a claim
   between its last read and its release makes it claim again (at most 3
   rounds, within the time limit). `docs/design.md` section 5 says this,
   and no more. Tests: "a change after the winner's last read, while a
   third run is refused, is acted on before the release", and the lock
   tests of `Test-SfLockClaimBetween`. Mutations N3, N6, N9, N11.
4. The control issue could be stepped as a job (it has a `factory:` label).
   Now it is skipped like the lock issue, on an event and in the hourly
   run. Tests: "the control issue is never a job", "the pick leaves out
   every issue it is told to skip". Mutations N5, J12, P2.
5. This file had a placeholder for the mutation results. The results are
   below.

**The tests cannot hang.** The first mutation run hung for hours: with the
step limit removed, the run looped, and `Coordinator.Tests.ps1` never
ended. Now the model of GitHub in that file throws after 1000 calls, marks
the run as a loop, and fails the test in the AfterEach of every Describe.
A normal run makes fewer than 100 calls. Tests: "the model of GitHub ends a
run that does not stop", "a run with a step table that never answers wait
ends at the step limit in far fewer calls than the model's call limit". Two
loops had no test of their limit, and now each has one: "a label repair
that never ends stops at the step limit too" (mutation R14) and "claims
that keep coming before each release give at most 3 rounds" (mutation
R15). That test found a false line: after the third round the run said it
claimed again. Now the last round says that the run reached its limit of 3
rounds and the next run steps the job.

**Mutation checks (2026-11-29): 69 applied, 69 caught, 0 timed out.**
Each mutation ran its test files with a time limit of 5 minutes; a timeout
would count as not caught. The longest took 45 seconds. Each file was
restored, and `git status` was clean after the run. The first full run had
4 not caught; each got a test, then each was caught:

- R1 (no lock check before each step) survived: since a run stops after a
  worker start, no test reached a second step. New test: "a slow winner
  whose first step was a label repair finds the takeover before its second
  step".
- N8 and N10 (the status comment id, the start record id not kept)
  survived: the late-list test holds while either id is kept. New test:
  "the run keeps the id of each comment it posts on a job ticket".
- J14 did not apply: the rule it broke changed (a title with no item ID
  now gives no item, SF-STATUS-NO-ITEM-1). The new J14 sets a fixed item.

The 69, each with the rule it breaks:

- The lock (`CoordinatorLock.ps1`): L1 other accounts count; L2 the
  highest claim wins; L3 a claim before the last release still counts; L4
  claims before the last release count; L5 a stale claim is never stale;
  L6 every claim is stale; L7 the whole body is read, not the first line;
  L8 claims for other jobs count; L9 a run whose own claim is missing
  still decides; L10 a token with text after it counts; L11 a comment with
  no number id counts; N6 claims before the winner's last read count as
  "between"; N7 a missing posted id counts as listed; N11 the newest claim
  is never kept.
- The REST call (`GitHubRest.ps1`): G1 any PATCH path; G2 any DELETE path;
  G3 no path check; G4 `.` and `..` path parts; G5 PUT allowed.
- The coordinator's GitHub reads (`CoordinatorGitHub.ps1`): H1 a branch
  that only starts with the job branch name; H2 every branch read error is
  "no branch"; H3 a 404 (no branch) is an error.
- The job read (`CoordinatorJob.ps1`): J1 a label repair to a state the
  step table does not move to; J2 with no status comment, the old state is
  not Ready; J3 the old round label kept; J4 a failed read of running jobs
  is 0; J5 no builder limit; J6 a work type that is off has room; J7 the
  state of the workers read as known; J8 the verdicts and CI result read as
  known; J9 status comments by other accounts count; J10 two status
  comments are one; J11 a job that waits for the owner is picked; J12 the
  skipped issues are picked; J13 every merge call setting lets the
  coordinator merge; J14 a title with no item ID gives an item; J15 the
  pull request read as known; J16 a failed branch read is "no branch"; J17
  start records by other accounts count.
- The run (`CoordinatorRun.ps1`): R1 no lock check before each step; R2 no
  time limit; R3 no step limit; R4 a failed action does not stop the job;
  R5 the release id is lost; R6 a release posted after a takeover; R7 no
  stale takeover; R8 a run that lost the lock acts; R9 the label repair
  writes nothing; R10 the guard's decision is not given to the step table;
  R11 no wait after a claim; R12 the stop does not repair labels first; R13
  the merge action does not stop; R14 no step limit for label repairs; R15
  no limit of 3 rounds; N1 a read that lacks a posted comment is used; N2
  more steps after a worker start; N3 the winner never claims again after
  its release; N8 the status comment id is not kept; N9 the claims seen
  before the last read are wrong; N10 the start record id is not kept.
- The entry point (`Invoke-SfCoordinatorRun.ps1`): N4 a closed issue is
  stepped; N5 the control issue is not skipped; P1 a pull request event
  steps no job; P2 an event on a skipped issue is read as a job; P3 no
  coordinator source is needed; P4 every trusted source is a coordinator
  source; P5 a settings problem is ignored.
- S1 (`Get-SfNextStep.ps1`): the stop reason is ignored. W1
  (`Select-SfWorkType.ps1`): other work types' running jobs are not
  counted.

**Re-review (2026-11-29, head 26f21d6): SHIP after one Low fix.** When the
lock read just before the release failed, the run said "A release came
after the claim of this run", which was false: nothing was measured. Now a
failed read there says "Not known: the coordinator could not read the lock
issue before its release. It posted no release." Test: "a lock read that
fails just before the release is Not known, never a release by another
run". Mutation R16 (the Not known branch removed) is caught: 70 applied,
70 caught. The run posts no release then, so the job waits until its claim
is stale (30 minutes): that is filed in SF-LOCK-UNKNOWN-1. The re-review
also noted that the coordinator half of SF-CONTROL-ISSUE-JOBS-1 is done
here; that item now says only the app snapshot half remains.

**Filed for what is left:** SF-COORDINATOR-2, SF-COORDINATOR-GUARD-1,
SF-LIMIT-RACE-1, SF-LOCK-SIZE-1, SF-ROUTINE-PWSH-1. Already filed:
SF-STEP-INPUT-1 (the reads), SF-LOCK-UNKNOWN-1 (a lock read that keeps
failing), SF-SETTINGS-3 (a refused settings file makes the jobs wait for
the owner; today the run only says Not known and writes nothing).

**Still to prove in `factory-sandbox`** (What it must prove, above): two
events at once act once, ten times; an event while the lock is held; a
routine writes a label; the `git/matching-refs` read from a routine.

## Done (2026-11-29)

The live runs in factory-sandbox.

The code merged in pull request 28. After software-factory became public,
the coordinating session made the coordinator cloud scheduled task (formerly
a routine) for `factory-sandbox` with the prompt in `src/routines/` and no
connectors, and measured:

- The task cloned both repositories. Before the repository went public,
  claude.ai had refused to make it (HTTP 403).
- First pair of runs, 22:05 UTC, job ticket 41 at Ready with no work type
  label: one run could not get PowerShell (the "latest release" page answered
  HTTP 403 through the cloud proxy; fixed by SF-ROUTINE-PWSH-1). The other run
  claimed the lock, found no work type label, made the job wait for the owner
  with "Not known: the job ticket has no work type label.", and released the
  lock. That is the step table's rule: routing is not built yet, so the
  session added the work type label by hand for the next test.
- Second pair of runs, 22:31 UTC, started at the same moment, with the pinned
  PowerShell prompt: two claims 4 seconds apart. The lower claim won. It moved
  job 41 from Ready to Building, wrote the labels (factory:building, round:1)
  and posted one start record, then released the lock. The other run answered
  "another coordinator run holds the lock. It did nothing." and wrote nothing.
  So two events at once acted once, and a cloud scheduled task wrote labels.

Not measured here, filed as SF-COORDINATOR-LIVE-1: the same test ten times in
a row, and an event that arrives while the lock is held.
