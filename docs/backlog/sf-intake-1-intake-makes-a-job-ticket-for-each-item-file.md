# SF-INTAKE-1: intake makes a job ticket for each new item file

**DONE 2026-12-16.** PR: feat/sf-intake-1-item-to-job-ticket. Filed 2026-11-29 by SF-README-2. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-INTAKE-1** | 2026-12-16. **The coordinator makes one job ticket at To sort for each OPEN item file, in the run with no issue** |

## What is wrong

`docs/design.md` "How a job moves", step 2: intake makes a job ticket (a
GitHub issue) for each backlog item, and the decider sorts it. Found while
SF-README-2 wrote the README section "Use the factory": no code on `main`
makes a job ticket from an item file. The coordinator steps only the job
tickets that already exist (`Get-SfNextStep`, from the state `ready` on).
So today the owner opens each job ticket by hand, with its labels.

SF-DECIDER-1 is the decider's answer at intake (eligible, size, version
kind). SF-BOOTSTRAP-IMPORT-1 writes item files for an existing backlog.
Neither makes the issue for a new item file.

README.md names this work as "Coming" and links this file. Change that line
when this item closes.

## What it must prove

- A Pester test: for each item file in the target's `docs/backlog` with no
  job ticket, the step makes exactly one issue, with the item path and the
  state `to-sort`; a second run makes no second issue (CLAUDE.md hard
  rule 3, with a kill-resume test).
- An item file that a job ticket already names, and a DONE item, get no
  issue.
- A failed read of the issues is Not known, and the step makes no issue
  (CLAUDE.md hard rule 13).
- A mutation check on each rule, and one sandbox run in `factory-sandbox`.

## Added 2026-12-03 (SF-LOOPS-DESIGN-1)

SF-DONE-MEANS-1 adds one write to intake: the sentences that say what
"done" means for the job (design section 3b). SF-OUTER-LOOP-1 sends each
backlog item that feedback made through this same intake step.

## Added 2026-12-04 (SF-QUEUE-AGENT-1)

Design section 4b: at intake, the decider also proposes the priority of
the job (SF-PRIORITY-DECIDER-1). This item makes the job ticket with no
priority label. It never writes `priority:normal` as a default: no priority
is a default.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).

## Done (2026-12-16)

**What was built.** The coordinator run with no issue (a run for a finished
CI run, the hourly run, or a dispatch with the issue `none`; the first
item was corrected in review round 1) does intake first (design section 4, How
intake makes a job ticket):

- `Private/intake/Intake.ps1` (pure): the head of an item file (title line
  and state), the file name rule, the job ticket text, which issue counts as
  a job ticket, and the decision for each item file.
- `Private/external/IntakeGitHub.ps1`: the folder read, the read of every
  issue (state all, every page) and the one new write, the issue POST with
  its label. The POST is never retried (section 14.1).
- `Private/coordinator/CoordinatorIntake.ps1`: the reads with no lock, no
  claim when nothing is to be written, the comment lock under the lock
  issue's number with a fresh read of the issues under it, a lock read
  before each write, the label writer for dropped labels, and the release.
- `Invoke-SfCoordinatorRun`: intake before the open issues are read; its
  line ends the summary.
- `Get-SfItemPathsInText`: the one path rule, now shared by
  `Get-SfJobTicketItemPath` and intake.

The job ticket names the item path in the form the guard reads, so this
branch also closes SF-JOB-TICKET-ITEM-PATH-1. No new document crosses a
part boundary: the issue text is plain text with one path in it, read by
the existing reader. So no schema changed.

**How a double is prevented.** The issue list is the record: an item file
that a job ticket names gets none. Two runs at once: the concurrency group
of the GitHub Actions workflow (one run at a time), and the comment lock of
section 5 for a cloud scheduled task. A lost answer after the POST: the next
run reads the issues and finds it. Labels that GitHub drops: added by the
one label writer, in the same run or the next.

**Tests.** `tests/unit/Intake.Tests.ps1`, 49 tests, with a model of GitHub:
one job ticket at To sort that names the path, and none on a second run;
DONE, PARKED, DECIDED, README and folders get none; a job ticket that names
the path (by label or by the coordinator, open or closed) stops a second
one, and an issue of another account or a pull request does not; an item ID
with another path is Not known; a failed read of the default branch, the
folder, the issues or one item file makes nothing for what it could not
read; a folder of 1000 entries is Not known; kill-resume at each write (the
POST before GitHub took it, the POST with its answer lost, the label write
after dropped labels), each followed by two runs; the read limit and the
start that moves with the hour; the time limit; with the comment lock: no
claim with nothing to write, another run holds the lock, the other run made
the job ticket while this run waited, a stale claim taken over, a release
before the write; the run with no issue does intake, and a run for one
issue does not. Existing suites still pass: Coordinator (546), MergeProof
(262), CoordinatorNoMerge (126), ActionsHost, CoordinatorLock and the rest.

**Mutation checks: 29 applied, 28 caught.** M1 path left out of the text;
M2 read-back check removed; M3 a closed item read as open; M4 an unknown
state read as open; M5 the file name check removed; M6 the candidates
ignore a ticket that names the path; M7 the decision ignores it; M8 the
item ID check removed; M9 a coordinator author does not count; M10 a
factory label does not count; M11 a pull request counts as a job ticket;
M12 no repair; M14 README read as an item; M15 no label in the new job
ticket; M16 dropped labels not added; M17 a failed issue read gives an
empty list; M18 no folder limit; M19 no read limit; M20 the start does not
move with the hour; M21 a claim with nothing to write; M22 no lock; M23 no
fresh read under the lock; M24 no lock read before each write; M25 no stale
takeover; M26 no release; M27 no time limit; M28 a folder that is not there
throws; M29 the run with no issue does no intake. M7, M11 and M20 survived
the first round; each got its own test and was caught on the second.
M13 (the repair asks for a coordinator author) survives as an equivalent
mutation: the candidates hold an issue with no `factory:` label only when a
coordinator source wrote it, and the repair needs no `factory:` label. The
term stays as a second hold.

**Found on the way, and filed.**

- SF-INTAKE-TRIGGER-1: on the GitHub Actions host with no schedule, a new
  item file gets its job ticket only from a run started by hand. (Review
  round 1 narrowed it: a finished CI run also starts intake.) A `push`
  trigger was not added: design section 14.5 says the workflow never starts
  on `push`, and a `push` run takes the workflow file of the pushed branch.
- SF-INTAKE-SANDBOX-1: the sandbox run that this item asked for, and the two
  facts it rests on (the issue list shows a new issue at once; whether
  `GITHUB_TOKEN` keeps the label).
- SF-INTAKE-HOURLY-1 (open already) got a note: a job ticket that intake
  makes with `GITHUB_TOKEN` starts no run, so on the GitHub Actions host
  only that item steps it at To sort. The first run needs it.

Items named in the Added sections stay open: SF-DONE-MEANS-INTAKE-1 (the
"done" sentences at intake), SF-OUTER-LOOP-1, SF-PRIORITY-DECIDER-1.

**Documents changed:** `docs/design.md` (section 4, How intake makes a job
ticket, and the issue text bullet; section 5, the hourly run; section 14.5,
No schedule by default), `docs/architecture.md`, `docs/user-guide.md` (Open
a job ticket), `README.md` (Start a job). The agent guide and
`docs/owner-actions.md` name no intake step, so they did not change.
