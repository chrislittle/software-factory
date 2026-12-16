# SF-ROUTE-RISK-LABEL-1: routing finds a risky path, but nothing writes a risk label, so no security reviewer starts

**DONE 2026-12-16.** PR: fix/sf-route-risk-label-1-branch-risk-label. Filed 2026-11-29 by SF-ROUTE-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-ROUTE-RISK-LABEL-1** | 2026-12-16. **A branch that changes a risky path gets the risk label before its review, so the security reviewer starts** |

## What is wrong

The step table starts the security reviewer only when the job ticket has a
`risk:<path>` label (`Get-SfNextStep`, `securityNeeded`). Design section 4
lists the label, and `Get-SfFactoryLabel` says "the step that first needs one"
makes it. No step makes it.

SF-ROUTE-1 classifies the item's Paths line with main's risky paths
(`Test-SfRiskyPath`) and sends the job to a PC builder, but it writes only the
`worker:<type>` label. So a job on a risky path reaches Review with the
reviewer alone. The guard reads the real changed files at the merge and
refuses the merge with no security pass: the job then waits, and the step
table never starts the security reviewer it needs.

## What it must prove

- A design decision first (design sections 4 and 5): which step writes the
  `risk:<path>` label (routing at Ready, or the Building to Review step from
  the branch's changed files), and its name form.
- A test: a job whose item names a risky path gets the label, and the step
  table starts the security reviewer at Review.
- A test: a job whose branch changes a risky path that the item did not name
  still gets the security reviewer before the guard runs.
- A kill-resume test at the label write; a mutation of each rule.

Found again by SF-SECURITY-REVIEW-1 (SR-06), 2026-11-29: the security reviewer starts only when a `risk:` label is set, and no code writes it. The stall that follows is SF-SECURITY-PASS-STALL-1 (`docs/reviews/2026-11-30-security-and-engineering-review.md`).

## Changed 2026-12-05 (SF-JOB-FACTS-1)

Design section 4 (The job facts) now names the risk label: `risk:risky`.
The coordinator writes it at intake when the risk rules or the decider say
risky (SF-ROUTE-INPUTS-1), and the bootstrap makes the label. Any `risk:`
label still makes a job risky. A job whose branch changes a risky path that
the item did not name still needs the label from this item.

## Done (2026-12-16)

**What changed.** Design section 5 has a new part, The branch risk step,
and two rows of the step table; section 4 says that the coordinator also
writes `risk:risky` from the branch. At Building (when the reviewers would
start) and at Review (in every step, so a push gives a fresh read), a job
with no `risk:` label gets its changed files read: GitHub's compare of the
default branch's head with the head commit, through the boundary function
that "main merged in" already uses (`Read-SfCoordinatorMainCompare`). The
pure rule `Get-SfBranchRisk` (`Private/steps/BranchRisk.ps1`) reads the
files with the merge proof's converter, the guard's path list (a renamed
file counts with its old path) and `Test-SfRiskyPath` with main's settings
and the floor. Risky: the step `write-risk` writes `risk:risky`, then the
status; the job keeps its state, and the next step starts the security
reviewer by the label. Not known (settings not read, no list, an empty
list, a file with no name, 300 files or more): the job waits for the owner,
and no reviewer starts. A read that GitHub does not answer is a failed read.
The run tracks the risk label it wrote, as it tracks the work type label, so
a label that GitHub lists late stops the run instead of a second write. At
CI the step reads nothing: a push at CI leaves the head with no review, and
the guard reads the pull request's files at the merge. The bootstrap's
description of `risk:risky` names the changed files of the branch too.

**Tests.** `tests/unit/BranchRisk.Tests.ps1` (new: the rule and when it
reads); `StepTable.Tests.ps1` (Describe "the branch risk step": Building
and Review, a push after the SHIP, Not known in five shapes, the label wins,
CI reads nothing, a kill-resume at each action of write-risk at both
states); `JobReader.Tests.ps1` (the reader gives branchRisk, a failed read,
no read where none is needed); `Coordinator.Tests.ps1` (one run writes the
label and starts both reviewers, a rename, a push at Review, a failed read,
300 files, a label listed late, and kill-resume before each of the first 8
writes). Three older coordinator tests of the default branch read now fail
only the read of the action, or carry a risk label, so they still test what
they tested. The step table test helpers give a normal `branchRisk` by
default.

**Mutation checks: 19 applied, 19 caught.** M1 settings check skipped; M2
300 read as 301; M3 an unreadable list read as normal; M4 risky read as
normal; M5 no read at Review; M6 a read also with a risk label; M7 a read
with no head commit; M8 no step at Building; M9 no step at Review; M10 the
label not respected; M11 the status not marked for the security pass; M12 a
Not known read as normal; M13 a missing read as normal; M14 a Not known with
no reason passed through; M15 a failed read not counted; M16 a Not known
read dropped by the reader; M17 no read in the coordinator; M18 the risk
label not tracked in the run; M19 a failed read taken as a read.

**Documents checked.** docs/design.md (sections 4 and 5, the step table,
How the coordinator reads a job; the mermaid pictures show states only:
no change); docs/architecture.md (the job flow table, its two pictures and
their text, routing, the step table part, the open gaps); docs/user-guide.md
(the risk label step of opening a job ticket); docs/agent-guide.md,
docs/owner-actions.md, docs/schema-changes.md, schemas/ and the app's text
(checked, no change: no document changes shape, and the app reads any
`risk:` label as risky already).

**Left out.** A branch with 300 changed files or more waits for the owner
also when it is not risky: SF-BRANCH-RISK-LARGE-1.

**Review round 1 (FIX FIRST, 2 to fix, 3 notes), and what was done.**

- MUST FIX 1, the summary named the wrong label. A run that set
  `risk:risky` and read a job without it said "the work type label". The
  read now keeps the missing labels (`MissingLabels`), and
  `Get-SfPostedMissingWords` names each one: the work type label, the risk
  label, both, or "a label". Tests: four cases of the words, and the
  coordinator's late-listed risk label test reads the run summary.
- MUST FIX 2, a job made risky after routing kept a builder at a place that
  takes no risky job. The design first: section 5 (The branch risk step, A
  job that becomes risky after routing) and section 7 (A risky job: a rule
  in the code). Each builder start of a job with a `risk:` label now reads
  the place of its work type (`builderPlace`, from the registry entry that
  starts the builder): at Ready, at Building, after FIX FIRST, after a
  failed CI result and after a test record. A place outside
  `Get-SfRiskyJobPlace`, or one that is Not known, makes the job wait for
  the owner, and no builder starts (`Get-SfRiskyBuilderPlaceWords`). The
  reason tells the owner to replace the work type label. The step table does
  not route again: the coordinator never replaces a work type label (the
  owner's pin wins), and a second builder at another place would take over
  a branch in the middle of a round. The reviewers still start. This also
  covers the risky-pin case of SF-ROUTE-PIN-1 (its file says so). Tests:
  `StepTable.Tests.ps1` (each builder start at an allowed place, at a runner,
  with a place Not known in three shapes, with no risk label, risk:github,
  the reviewers, the owner's replacement, and kill-resume at each action of
  the wait at each of the five starts), `JobReader.Tests.ps1` (builderPlace
  for five work types and a refused registry), `Coordinator.Tests.ps1` (a
  runner builder's job with FIX FIRST waits and starts no builder).
- NOTE, the empty list. Its reason now says "GitHub listed no changed file
  for the branch", not "could not read".
- NOTE, the owner's step. Each Not known reason of the step (the read,
  the empty list, 300 files or more, the settings not read) ends with "Add
  the risk label to the job ticket. Then the security reviewer reads the
  branch." With a `risk:` label the step reads nothing more. The user guide
  says so, and says what to do when the job waits for a builder place.
- NOTE, the 300-file quote. Design section 5, `Get-SfBranchRisk` and
  SF-BRANCH-RISK-LARGE-1 now quote the documentation's "Working with large
  comparisons" part as it is: the cap is said for a call with pagination.
  The reader asks for no pages, so the same cap for its call is not
  verified.
- NOTE, the test counts in docs/architecture.md: the counts of the touched
  files are the It blocks, as on the other lines (StepTable 224,
  Coordinator 301, JobReader 64, BranchRisk 11).

**Mutation checks of round 1: 13 applied, 13 caught.** M20 to M24 the place
check removed at each of the five builder starts; M25 the place checked for
a job with no risk label; M26 a place that is Not known read as allowed;
M27 every place read as allowed; M28 builderPlace always the PC; M29 the
risk label not named; M30 the missing labels not passed on; M31 an empty
list said as "could not read"; M32 no owner step in the reasons.

**Documents of round 1.** docs/design.md (sections 5 and 7),
docs/architecture.md (the job flow table, the test counts),
docs/user-guide.md (the risk label step), SF-BRANCH-RISK-LARGE-1 (the
quote), SF-ROUTE-PIN-1 (the risky-pin case done). No schema changes:
builderPlace is an input of the step table inside the module.