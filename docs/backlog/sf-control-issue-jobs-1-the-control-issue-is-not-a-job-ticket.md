# SF-CONTROL-ISSUE-JOBS-1: the app and the coordinator leave the control issue out of the job tickets

**DONE 2026-12-24.** PR: fix/sf-control-issue-jobs-1-the-control-issue-is-not-a-job. Filed 2026-11-29 by SF-MERGE-PROOF-2. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CONTROL-ISSUE-JOBS-1** | 2026-12-24. **The app shows no job for the control issue or the lock issue, and says when it cannot tell them apart.** |

## What it is

SF-MERGE-PROOF-2 put the owner's switches on the control issue as the labels
`factory:paused` and `factory:release-stop` (design section 4, The control
issue). The control issue is not a job ticket.

Two readers take any issue with a `factory:` label as a job ticket:

- the app snapshot (`Test-SfAppJobIssue` in
  `src/SoftwareFactory/Private/app/AppSnapshot.ps1`, and
  `tools/Export-SfAppSnapshot.ps1`): the control issue would show as a job
  whose state is Not known;
- the coordinator's pick of jobs (SF-COORDINATOR-1, on its own branch when
  this was filed): it could read the control issue as a job and make it wait
  for the owner.

`Get-SfJobLabelState` already reads `factory:paused` on a job ticket as a
state it does not know (`tests/fixtures/job-labels.json`). That is right for
a job ticket. The fix is in the readers that choose the job tickets: they
leave out the issue that the settings file names as `controlIssue`, and the
lock issue.

SF-MERGE-PROOF-2 did not change these readers: the coordinator branch owns
its files, and the app snapshot file is changed on that branch too.

**The coordinator half is done** on branch `feat/sf-coordinator-1`
(SF-COORDINATOR-1, review round 1, finding 4). The run skips the lock issue
and the `controlIssue` of the settings file, on an event and in the hourly
run (`SkipIssues` in `Invoke-SfCoordinatorRun`, `Select-SfJobsToStep`).
Tests in `tests/unit/Coordinator.Tests.ps1`: "the control issue is never a
job" and "the pick leaves out every issue it is told to skip". Mutations
N5, J12 and P2 each fail a test. Only the app snapshot half remains.

## What it must prove

- A Pester test: the app snapshot of a target whose control issue has
  `factory:paused` shows no job for that issue, and shows each real job.
- A Pester test: the coordinator's pick never takes the control issue or the
  lock issue as a job. Done on `feat/sf-coordinator-1`.
- A mutation check for each reader: the filter removed, and its test fails.
  Done for the coordinator; to do for the app snapshot.

## Done (2026-12-24)

**The coordinator half was on main**, with its two tests in
`tests/unit/Coordinator.Tests.ps1`. The worker start on an event
(`WorkerStartOnEvent.ps1`) and `Invoke-SfPcWorkerRun` skip the same two
numbers.

**The app half.** The app now skips the same two numbers, `controlIssue` and
`coordinator.lockIssue`, as `SkipIssues`:

- `ConvertTo-SfAppDocumentRead` gives `SkipIssues` from the settings file.
- `Select-SfAppJobIssue` picks the job tickets. The snapshot entry and the
  GitHub reads both use it, so the export tool and `Start-SfApp` do too.
- A pull request that closes only one of the two issues is not in the
  snapshot, also when the read of the issues failed.
- The app does not read the comments of the two issues. The lock issue can
  have many.

The page has no read of its own: its live source answers Not known. Each
count and link on the page comes from the jobs of the snapshot, so the page
needs no filter. A snapshot file that the old tool wrote keeps the control
issue until the tool runs again.

**When the settings file is not known** (a failed read, no file, or a file
that the reader refuses), the two numbers are not known. The snapshot then
leaves out no issue, because a real job must not disappear in silence.
Problems and the export tool say: "Control issue and lock issue: Not known."
The coordinator does nothing in that case, as before.

**The pause and the release stop** have their own reads, by the number in the
settings file (`Read-SfCoordinatorPause`, the merge proof and the owner
action). This change does not touch them.

**Tests.** `tests/unit/AppSnapshot.Tests.ps1`: 13 new cases. The control and
the lock issue have different numbers in them. `tests/js/app.test.js`: 1 new
test. The first run failed each case that needs the new rule. The three
cases with no known settings file, and the case that names no issue, passed
before the change: they hold the rule that no job disappears. The two cases
where the export tool counts no job ticket came after the code.

**Mutation checks.** 18 applied, 18 caught: the filter of the pick, of the
entry and of the reads (3), the test for a `factory:` label, each of the two
numbers (2), the pull request filter of the entry and of the reads (2), a
refused file that is trusted, a settings file that is not known and hides
every job, the line of the export tool (4) and the line of Problems (4).

**Filed.** SF-INTAKE-CONTROL-ISSUE-1: intake and the count of running
builders do not leave out the two issues. Only labels or text that a person
writes on them reach that.

### Review round 1 (2026-12-24, on commit 9edb583a)

1. **A real job that the settings file names by mistake left the snapshot and
   nothing said so.** Fixed. The skip rule stays, the same as the
   coordinator's. `app-snapshot` is now version 2, with `leftOutIssues`: each
   issue that is left out and has the label of a job state. Problems and the
   export tool give its number, and name the field to correct
   (`controlIssue` or `coordinator.lockIssue`). No new GitHub read.
   A correct target gives no such line: the bootstrap makes the control issue
   with no label, an owner sets only `factory:paused` and
   `factory:release-stop` on it, and no code sets a label on the lock issue.
   The page reads versions 1 and 2. The export tool moves a version 1 file to
   version 2 and keeps its other repositories.
2. **The schema still said that each issue with a `factory:` label is a job
   ticket.** Fixed in the same version. The description of `ciResultRun` was
   false too (SF-SCHEMA-DESCRIPTION-VERSION-1), so the same bump corrects it.
   That item stays open for its other two schemas and for the rule.

Tests: 18 new Pester cases in `tests/unit/AppSnapshot.Tests.ps1`, and 2 new
node tests (`app.test.js`, `app-data.test.js`). The tests of the version
number moved to version 2, with version 3 as the version that no reader knows.
Mutation checks: 24 applied, 24 caught (15 in the snapshot code, 1 in the
export tool, 3 in the page, 3 in the page's version check and 2 in the
schema).

### Review round 2 (2026-12-24, on commit 43329828)

1. **A damaged version 1 snapshot file gave a raw PowerShell error.** Fixed.
   The move to version 2 sets `leftOutIssues` only on an entry that is an
   object. The schema refuses the rest by name, and the tool writes nothing.
   Tests: 6 new Pester cases, one for each damaged shape. Mutation check: 1
   applied, 1 caught.
2. **A limit.** A job that the settings file names by mistake, and that has no
   label of a state that the step table knows, gets no line in Problems. The
   snapshot cannot tell it from a correct control issue or lock issue. The
   design says which label gives a line (section 4, The control issue), and
   the test "a correct control issue and lock issue give no word" holds it.
