# SF-SECURITY-PASS-STALL-1: a guard refusal that no later run clears makes the job wait for the owner

**DONE 2026-11-30.** PR: fix/sf-security-pass-stall-1.

Filed 2026-11-30 from finding SR-06 of the independent review. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-SECURITY-PASS-STALL-1** | 2026-11-30. **A guard refusal that no later run clears, such as a missing security pass, now makes the job wait for the owner with the guard's reason** |

## What is wrong

Finding SR-06 of the independent review (a new part). A job that changes a
risky path, with no `risk:` label, reaches CI with no security reviewer. The
guard refuses the merge with "Security pass: the branch changes a risky path,
and no security pass is on record." The step table read every refusal of a
check the guard read as a plain wait (`Get-SfNextStep`, the refuse branch at
CI). The job stood still at CI. Your actions lists only jobs with
`factory:needs-owner`, so it did not show the job, and each run asked the
guard again.

Why no security reviewer starts is SF-ROUTE-RISK-LABEL-1: nothing writes the
`risk:` label. This item makes the stall visible; that item removes its cause.

## What it must prove

- Design section 5 classifies every refusal the step table can meet at CI as
  "clears by itself" or "needs the owner", as a table, and the code holds the
  table as data, not as separate conditions.
- The SR-06 job gets the `factory:needs-owner` label and the guard's reason,
  and the app's Your actions lists it (a Pester test and a node test on one
  fixture).
- A refusal that clears by itself stays a plain wait.
- A kill-resume test at the flag write.
- A mutation of each rule makes a test fail. No guard refusal changes.

## Done (2026-11-30)

**What changed.**

- Design section 5 (The guard's answer, and Merging) now has the table
  "Which refusals clear by themselves". Each check of the guard has a class:
  clears by itself, or needs the owner. The security pass "no security pass
  is on record" clears only while a security reviewer runs on the head
  commit.
- `src/SoftwareFactory/Private/steps/GuardRefusalClass.ps1` holds the table
  as data (`Get-SfGuardRefusalRows`) and one classifier
  (`Test-SfGuardRefusalNeedsOwner`). A refused reason with no row, a Not
  known reason, or a reason that is not an object needs the owner.
- `Get-SfNextStep` at CI: a refusal waits at CI only when each reason clears
  by itself. One reason that needs the owner, or a refuse with no reason,
  makes the job wait for the owner: the `factory:needs-owner` label first,
  then the status comment with the guard's reason. The guard is not changed.
- `Get-SfGuardRefusalWords`: before a cut, the Not known reasons go first,
  then the other reasons that need the owner, then the rest.
- New shared fixture `tests/fixtures/job-status/security-pass-stall.json`:
  the labels and the status document that the step table writes for the
  SR-06 job.

**Tests.**

- `StepTable.Tests.ps1`, new Describe: the SR-06 job with the real guard's
  decision waits for the owner with the guard's reason; a security reviewer
  that runs on the head commit makes it a plain wait; one on an older
  commit, finished, failed, or of another kind does not; 8 refusals that
  clear stay plain waits; 9 that do not clear wait for the owner; unknown
  rows and checks need the owner; a refuse with no reason; the table has a
  row for every check of the guard-decision schema; the order of a cut; the
  fixture equals the step table's answer; kill-resume at each action of the
  flag step.
- `Coordinator.Tests.ps1`: the refusal rows for a failed CI result on main
  and a review that is not SHIP now wait for the owner (rewritten to the new
  rule, with a comment); new rows for the SR-06 job and a CI result on main
  that did not finish; kill-resume of the whole coordinator run at each of
  its 4 writes (claim, label, status, release).
- `Guard.Tests.ps1`: each of the 109 refusal cases names its class (Owner),
  and the test holds the classifier to it, so a new guard refusal must be
  classified.
- `tests/js/app.test.js`: the fixture reaches the app's Your actions with the
  guard's reason, and the same job without the flag does not.
- Two old step table tests that used a mainGreen reason for a plain wait now
  use a check that clears (factoryPaused, releaseStop), with a comment.

**Kill-resume.** A stop before the label ends in the clean state. A stop
after the label and before the status write ends with the label, the state
CI and a status that shows the wait, but the reason is "The job waits for
the owner." That is the known gap SF-OWNER-WAIT-REASON-1, held in both tests
as a named exception.

**Mutation checks: 30 applied, 30 caught.** M01 owner reasons ignored; M02 a
refuse with no reason waits; M03 a Not known outcome clears; M04 a reason
with no row clears; M05 a reason that is not an object clears; M06 textEnd
ignored; M07 and M08 the security row ignores the running reviewer (both
ways); M09 a security reviewer on any commit counts; M10 any worker kind
counts; M11 the check compares without case; M12 and M13 the cut order; M14
the step does not pass the running reviewer to the classifier; and each of
the 16 rows flipped to the other class. The pullRequest and settings rows
survived first (their reasons are only Not known today); two test cases with
a refused reason of those checks were added, and both mutations were then
caught.

**Found on the way, filed as items.**

- SF-MAIN-NO-RUN-WAIT-1: right after a merge, the guard can find no CI run on
  the new head of `main`, and the job then waits for the owner. The time is
  not measured.
- SF-GUARD-WAIT-OWNER-STEP-1: an owner wait on a guard refusal names no step
  for the owner. For the SR-06 job, removing the label alone gives the same
  wait in the next run.
- The cause of SR-06, no `risk:` label, is SF-ROUTE-RISK-LABEL-1 (open).

**Review round 1 (commit 2829378, FIX FIRST).**

- MUST FIX: the version row read every version refusal as "clears by
  itself", but the guard refuses a version in either direction. An item for
  an earlier version than the version in work never clears. Fixed: the row
  is now `while-item-version-is-later` (`Test-SfItemVersionIsLater`). An item
  version later than the version in work, compared by numbers, stays a wait
  at CI. An earlier one, or a text whose versions cannot be compared, needs
  the owner. A version the guard could not read was already Not known, so it
  needs the owner. Design section 5 has two version rows now. Tests: 3 new
  guard cases (an earlier version, and 1.10.0 against 1.9.0 in both
  directions), a step table case with the real guard, and 15 classifier
  cases. The cut-order test used a version reason as a filler that clears;
  it now uses mainMergedIn.
- Found on the way: the first version of the compare used
  `[version]::TryParse`, and the coordinator's no-merge gate
  (`CoordinatorNoMerge.Tests.ps1`) failed on that static call. The compare
  now uses digits only (leading zeros go, then the length, then the digits).
  The gate's allow-list did not change, and a number of any length compares.
- Mutations of the final code: 10 applied, 10 caught. They were: the digit
  compare clears either way, or never; the length compare inverted;
  leading zeros kept; only the major number compares; the same versions
  clear; text after the sentence allowed; a text of another shape clears;
  the class not read; the row flipped to always. The first run of "the
  digit compare clears either way" survived, because no case had numbers of
  one length. Cases 1.2.5 against 1.3.0, in both directions, were added, and
  the mutation was then caught.
- NOTE: SF-MAIN-NO-RUN-WAIT-1 now says that the probe must time the
  `CI result` check run on `main`, which the guard reads, not the workflow
  run. That check run can come only when its job starts.
- NOTE: filed SF-RUNNING-WORKER-NO-END-1: a worker that stays running forever
  keeps a plain wait with no end, in Review, in Building and in the new
  security reviewer class at CI. It was there before this branch.

Mutation checks for the whole item: 40 applied, 40 caught.
