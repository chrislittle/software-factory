# SF-WORKTYPE-SCRIPTS-GATE-1: the coordinator starts no worker for a work type whose scripts are missing

**DONE 2026-12-16.** PR: fix/sf-worktype-scripts-gate-1-missing-script-waits. Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-WORKTYPE-SCRIPTS-GATE-1** | 2026-12-16. **The coordinator reads the scripts of a work type before each worker start, and a missing script makes the job wait for the owner** |

## What it is

SF-WORKTYPE-SCRIPTS-1 built the check (`Get-SfWorkTypeScriptProblem`) and
put it in `Test-SfFactoryReady` and in the bootstrap's Your actions. The
owner runs the readiness check; the coordinator does not. So a coordinator
run still writes a start record for a work type with no script
(`Invoke-SfCoordinatorAction`, `start-worker`). The job then shows "The
builder runs" with no end.

The coordinator has no read of the file list of the default branch.
`Read-SfCoordinatorTargetFile` reads one file and throws on HTTP 404.

## What it must prove

- Before the start record, the coordinator checks the three scripts of the
  entry it starts. A missing script makes the job wait for the owner, and
  the reason names the work type and the path.
- A read that GitHub does not answer is a failed read (design section
  14.1), never "the script is missing".
- A path that is not a `.ps1` file under `.factory/` starts nothing.
- A kill-resume test: the run stops after the label write, the next run
  checks again, and no start record is written while a script is missing.
- The count of GitHub reads that the check adds to one worker start.
- A mutation check for each rule.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).

## Done (2026-12-16)

**What changed.** Design section 5 has a new part, The scripts check before
a worker start, a row of the step table, and a line in How a step stays
safe to run again; section 7 (The check before a job starts) and How the
coordinator reads a job say that the coordinator uses the check. Every
worker start of the step table (`Get-SfNextStep`) now goes through one
check, right before its actions: the first builder at Ready, a builder at
Building, the reviewers at Building, a reviewer or a security reviewer at
Review, and the builder after a FIX FIRST, after a failed `CI result` and
after a test record. It is the same pattern as the place check of a risky
job's builder (SF-ROUTE-RISK-LABEL-1), for builders and reviewers both.

- With no answer for a kind it would start, the step table answers with
  the step `ask-scripts` and writes nothing. The coordinator
  (`Resolve-SfCoordinatorScriptStep`) reads the scripts on its lock and
  runs the step table again, as it does for the guard. The entry is the one
  the start uses (`Get-SfStartWorkType`). The reads: the name of the
  default branch once, then the start, status and stop script of the
  entry, with the file read of routing (`Get-SfMergeProofFile`, HTTP 404 is
  found false). The count of GitHub reads the check adds: 4 GET calls for
  one builder start, 7 for the start of the reviewer and the security
  reviewer. A path that is not a `.ps1` file under `.factory/` is never
  read.
- The pure rule (`Private/steps/WorkerScriptGate.ps1`) uses the readiness
  check's own rule for one entry (`Get-SfWorkTypeEntryScriptProblem`, lifted
  out of `Get-SfWorkTypeScriptProblem`). A missing script, or a path
  outside `.factory/`, makes the job wait for the owner and keep its state,
  with no start record. The reason names the kind of worker, the work type,
  each script with its path, and the owner's step. No entry, or an answer
  the step table cannot read, is Not known. A read that GitHub does not
  answer is a failed read (design section 14.1), never "missing" and never
  "present".
- A pause that is on or Not known answers first, and nothing is read.
- A job with the needs-owner label whose status comment does not show the
  wait (a run stopped between the two writes) passes the ask through, so
  the next run writes the check's reason, not "The job waits for the
  owner."

**Tests.** `tests/unit/WorkerScriptGate.Tests.ps1` (new, 20: the read
paths, the answer, the reason); `StepTable.Tests.ps1` (Describe "no worker
starts without its scripts": each of the 7 starts with the scripts, with no
answer, with answers for other kinds only, missing, Not known, an unknown
shape, a missing script of another kind, the pause, no builder room, the
needs-owner pass-through, the owner's way on, and a kill-resume at each
action of the wait at each start; one more test at the test record start);
`Coordinator.Tests.ps1` (Describe "no worker starts without its scripts":
the read count and order, a missing start, status and stop script, a later
run that reads and writes nothing, the owner's way on, a failed script
read, a failed read of the default branch, 3 failed reads in a row, a path
outside `.factory/`, a missing script of the security reviewer at
Building, 6 reads for both reviewers, two runs at once with and without a
missing script, and kill-resume before each write of the wait, and after
the label move to Building with the script gone before the start record).
The model of GitHub in `Coordinator.Tests.ps1` now holds every script of
the registry sample; the step table helpers of `StepTable.Tests.ps1`,
`DoneMeans.Tests.ps1` and `ModelFamily.Tests.ps1` give answers with each
script present. One test of `JobReader.Tests.ps1` changed on purpose: the
reader reads no script, so the step table first asks for them.

**Mutation checks: 21 applied, 21 caught.** M1 to M7 the check removed at
each of the 7 starts; M8 the pause not first; M9 a kind with no answer read
as present; M10 a missing script lets the start go on; M11 no pass-through
at the needs-owner label; M12 any result read as present; M13 an answer the
step table cannot read skipped; M14 a path not read not Not known; M15 no
entry read as present; M16 the `.factory/` rule skipped; M17 a path outside
`.factory/` read; M18 a failed script read taken as missing; M19 a failed
script read not counted; M20 the scripts of the wrong work type read; M21
the ask not resolved.

**Documents.** docs/design.md (section 5: the step table row, How a step
stays safe to run again, The scripts check before a worker start, How the
coordinator reads a job; section 7: The check before a job starts);
docs/architecture.md (the coordinator's reads, the step table's reads, the
work types, with the stale line on the script templates brought up to
SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1, the test counts); the first-run list (rank
2 built); docs/user-guide.md (the readiness line, and a
row of Do Your actions). Checked with no change: docs/agent-guide.md,
docs/owner-actions.md, docs/schema-changes.md, schemas/ (no document
crosses a boundary: the answers stay in one run) and the app's text (it
shows the status reason as it is).

**Left out.** A start script removed after the check and before the worker
reads it leaves a start record that no worker answers:
SF-WORKTYPE-SCRIPTS-LATE-1.

**Independent review: FIX FIRST, 1 to fix, 2 notes.**

- MUST FIX: no test checked which branch the scripts are read from. The
  model of GitHub in `Coordinator.Tests.ps1` ignored the ref of a contents
  read and always gave `main` as the default branch, so a read of the job
  branch passed every test. Fixed: the model now records the ref of each
  contents read (`contentRefs`) and gives its default branch name from
  `defaultBranch`, which main's reference follows too. Two new tests set
  the name to `contoso-trunk` and assert that every script read carries it,
  at Ready (the builder, exact list) and at Building (both reviewers, 6
  reads). No other test file reads the scripts through a model of GitHub:
  `StepTable.Tests.ps1`, `DoneMeans.Tests.ps1`, `JobReader.Tests.ps1` and
  `ModelFamily.Tests.ps1` give the answers by hand, and the
  `Get-SfMergeProofFile` mock of `AppServer.Tests.ps1` is for the app.
- NOTE 1: a script path that GitHub does not give as a file (a folder; a
  symlink or a file over 1 MB is not verified) counts as a failed read, and
  after 3 runs the owner reads "Look at Connections" with no path. Not fixed
  here: SF-WORKTYPE-SCRIPTS-NOT-FILE-1.
- NOTE 2: the reason held registry names and paths with no length limit, so
  two kinds with long ones could pass the status reason limit of 1000
  characters, and the owner read "could not write the status comment".
  Fixed: `Get-SfWorkerScriptCut` gives the limits. The reason cuts a name to
  40 characters and a path to 80, with `...` (`Get-SfAppShortText`). If one
  kind's reason is still longer than 495 characters, it names the first
  script with a problem and counts the rest. One step starts at most two
  kinds, so two reasons and a space fit in 1000. Tests: 7 new in
  `WorkerScriptGate.Tests.ps1` (the cuts, the Not known cut, three long
  missing scripts in full, the short form with paths outside `.factory/`,
  the count of missing scripts, the count of outside paths, and each of the
  8 mixes within 495 and 1000), and 1 in `Coordinator.Tests.ps1` (both
  reviewers with long names and paths: the status comment holds the real
  reason within 1000 characters).

**Mutation checks of the fix round: 8 applied, 8 caught, in 9 runs (R5 ran under two test files).** The re-check ran R1 again: caught. R1 the scripts
read from `factory/job-<n>` (2 failed); R2 the scripts read from `main` by
hand (2 failed); R3 no name cut (7 failed); R4 no path cut (6 failed); R5
no short form (4 failed, and 1 in `Coordinator.Tests.ps1`); R6 the limit
4950 (4 failed); R7 no count of outside paths (2 failed); R8 no count of
missing scripts (1 failed). Each ran under `tools/Invoke-SfTests.ps1`, and
`git status` was clean after.

**Documents of the fix round.** docs/design.md (section 5, The scripts
check before a worker start: the cut of the reason); docs/architecture.md
(the test counts); the new item SF-WORKTYPE-SCRIPTS-NOT-FILE-1. Checked with
no change: docs/user-guide.md (it does not quote the reason text),
schemas/ (no field changed).
