# SF-STEP-TABLE-1: the coordinator moves each job one step by a fixed, tested table

**DONE 2026-11-29.** PR: feat/sf-step-table-1-the-step-table. Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-STEP-TABLE-1** | 2026-11-29. **A tested step table now decides the one next step of each job, and the status comment has a schema** |

## What it is

Design section 5, "The step table", and section 4 (the labels and the one
status comment). A pure function: given a job's state read from GitHub (its
labels, its status document, its pull request, its CI result, its worker), it
gives the one next step and the label change, or "wait". The coordinator does
the step through the boundary folder (hard rule 2).

| Job is at | When | It does |
|---|---|---|
| Ready | a builder of its work type has room | starts the builder -> Building |
| Building | the branch is pushed and the builder has finished | starts the reviewer, and the security reviewer on a risky path -> Review |
| Review | the verdict is SHIP | opens the pull request -> CI |
| Review | the verdict is fix | back to the builder with the findings, round + 1; after round 3 -> Waits for the owner |
| CI | `CI result` passed on the head, main merged in | the guard checks, then merge -> Merged |
| CI | `CI result` failed | back to the builder with the failing test |

The job ticket status comment has a schema (`job-status`, hard rule 1).

## What it must prove

- One Pester test for each row, and for "wait" when no row applies.
- Every step is safe to run again (hard rule 3): a kill-resume test stops the
  step at each point (before the label write, after it, after the worker
  start) and runs it again; the job ends in one correct state and no worker
  starts twice.
- Two events for one job at once lead to one step, not two (the lock is
  proven in SF-ROUTINE-PROBES-1; this proves the step reads it).
- Round 4 never starts: after round 3 the job waits for the owner.
- The schema `job-status` with a sample, and a contract test.

## Done (2026-11-29)

**What was built.**

- `schemas/job-status.schema.json` (v1) with two samples, and its entry in
  `docs/schema-changes.md`. `needsOwner` is a flag beside the state.
- `src/SoftwareFactory/Private/steps/JobStatusComment.ps1`: the writer and
  the reader of the one status comment. The writer puts one fenced json block
  between two markers, under plain lines for the owner. It refuses a document
  the schema refuses, and a reason that holds a marker. The reader gives
  "none", the document, or "Not known" with a reason. It refuses another
  schemaVersion by name, and reads nothing after the end marker.
- `src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1`: the step table, a
  pure function. Its input is the job's state as one document. Its output is
  the step, a plain reason, and the ordered actions.
  - Each step writes its labels first, then starts its worker or opens its
    pull request, then writes the status. The merge call goes before the
    Merged label.
  - A worker start is keyed by kind, round and start commit.
  - It never starts a builder while any worker runs. It never starts a
    reviewer of a kind that already runs.
  - A review fix gives round + 1. A fix in round 3 waits for the owner.
  - CI result counts every `CI result` run on the head commit (push and
    pull_request). Any failure is a fail. A conclusion other than success or
    failure is Not known.
  - A merge needs the guard's allow (guard-decision v1: `headCommit`, reasons
    with `text`) for the head commit, in the same run. With
    `mergeCall = not-allowed` the job stays at CI, and the status says it
    waits for the merge call (design section 5 on branch
    feat/sf-routine-probes-1).
  - A guard refusal with a Not known check waits for the owner.
  - Unknown input is Not known, and the job waits for the owner. That covers
    a missing field, a read error, an unreadable status comment (never
    written over), bad labels, an untrusted verdict, and a value outside its
    fixed set.
  - A run that does not hold the lock does nothing.

**Changed on the way (coordinator notes).**

- Verdicts carry `source` and `trusted`. Only `trusted = $true` counts.
- Claude Code adds a footer to every comment, so the status compare stops at
  the end marker.
- `factory:ready-to-merge` was built, then removed again when the design
  dropped it. The seven states stay.
- The guard's real shape is now read: `headCommit`, and reasons as objects.
  A review found that the first version read `commit`, which made the job
  ask the guard again forever, and that it joined reason objects as text.

**Found by the tests.** The kill-resume test found a real defect. A run that
stopped before the last status write left a merged job's status saying "asks
the guard", for good. The Merged state now writes the merge record when the
status comment does not show it.

**Tests.** `tests/unit/StepTable.Tests.ps1` had 109 tests before the review round:
- one or more for each row, and for wait;
- every unknown;
- the guard's own samples, read from a copy in `tests/fixtures/guard-decision/`
  until SF-GUARD-1 merges;
- a kill-resume life of one job through 2 rounds, a CI failure and the merge,
  stopped before each of its actions in turn. Each run ends in one state, with
  the same worker starts, one merge and the same status comment;
- two coordinator runs at once.

`tests/unit/JobStatusComment.Tests.ps1` has 29 tests.

**Mutation checks: 75 applied, 74 caught, 1 equivalent (removed).**
- Pass 1 ran 65 mutations, and 60 were caught. Five survived: M15, M31, M32,
  M33 and M38. Each survived because the status write's catch also gave a
  "Not known". Those tests now assert the exact reason, and all five were
  caught on the re-run.
- Pass 2 ran 18 mutations: M01 to M03 again, the five re-runs, and G01 to
  G10. 17 were caught. G08 (the reason type check) was equivalent: the
  outcome check refuses the same input. The line was removed.
- The named mutations are in groups:
  - M01 to M04 and X01, X02: the guard and the merge call;
  - M05, M06: the rounds;
  - M07 to M10: the CI result;
  - M11 to M15: the verdicts;
  - M16 to M23: Building and Ready;
  - M24 to M35: unknown input and the lock;
  - M36 to M41: main, the pull request and the merge record;
  - M42 to M48: the reviewers;
  - M49 to M53: the status write;
  - M54, M55: the findings;
  - M56 to M65: the status comment reader and writer;
  - G01 to G10: the guard-decision shape.

**Not built here, each its own item.**
- SF-STEP-INPUT-1: the boundary reads into the step table's input, and the
  one status comment. The entry point that runs the step table under the
  lock is SF-COORDINATOR-1, filed by SF-ROUTINE-PROBES-1.
- SF-VERDICT-SOURCE-1: how a verdict is proven trusted. SF-GUARD-1 filed the
  same gap under this ID, and this branch's copy was removed when main was
  merged in.
- SF-STEP-DRAFT-PR-1: the draft pull request path.
- SF-STEP-GUARD-JOIN-1: remove the guard fixture after SF-GUARD-1 merges.
- SF-CI-FAIL-LIMIT-1: no limit on CI failures.
- SF-MAIN-MERGE-1: nothing merges main into a job branch.
- SF-LOCK-UNKNOWN-1: a lock read that keeps failing reaches the owner (the
  step table writes nothing without the lock).
- SF-DESIGN-STEP-TABLE-1 was filed here and is closed in this branch (review
  finding 4).

### Review round (2026-11-29): independent review said FIX FIRST

1. **A stop after the needs-owner label left a false status.** The status
   kept the old reason and `needsOwner: false`. Fixed: with the label set,
   the step table works out the step as if the label were not there. If that
   step is a wait for the owner, its status is written, and nothing else.
   Otherwise the status says "The job waits for the owner.", written once.
   The flag is also no longer counted as a second state label. The life model
   has a second life, where every review says fix. It ends at "Waits for the
   owner" after round 3, and a stop before each of its actions ends in the
   same state.
2. **Two fix verdicts kept one link.** Fixed: `findings` is a list, with each
   fix verdict's link.
3. **A resumed run chose other findings than the run that did not stop.**
   Fixed with one rule (`Get-SfFindingsOnCommit`) for every builder start:
   each fix verdict on the head, then a failed CI result on the head. A rule
   that reads the head's state needs no record that a stop could lose. The
   kill-resume tests now compare the worker inputs (findings). The life model
   has the case "review fix on head H while a CI result on H failed".
4. **The design did not record the rules.** `docs/design.md` section 5 now
   says them, and SF-DESIGN-STEP-TABLE-1 is closed.

Notes done:
- A lock that is not known is filed as SF-LOCK-UNKNOWN-1.
- A deleted head branch, and a started worker seen in the same run, are
  added to SF-STEP-INPUT-1.
- The help text in `JobStatusComment.ps1` that lost its escapes is fixed.

Tests: `tests/unit/StepTable.Tests.ps1` has 118 tests.

Mutation checks in this round: 10 applied, 9 caught.
- F01 to F09 cover the needs-owner status, the findings rule and the flag
  label.
- F03 survived. The shortcut "the status already says needsOwner" could
  decide only when the reason differed, and the review asked for a rewrite
  then. The shortcut was removed.
- The reverse mutation, which adds the shortcut back, is caught by the new
  test.

### Second review round (2026-11-29): FIX FIRST, one must-fix

- **The finding.** With the label set and no owner wait left, the first fix
  rewrote the status to "The job waits for the owner.". That lost the real
  reason when the cause was gone on a later run: a guard Not known, a read
  error, or a failed status write.
- **The fix.** If the status comment reads OK and shows `needsOwner: true`,
  nothing is written, and its reason stays. If the comment does not show the
  wait, it is written with the reason of the owner wait (worked out without
  the label), else "The job waits for the owner.". The step table never
  writes over an unreadable comment. Design section 5 now says the same.
- **Tests.** Two second-run cases: a guard refusal with a Not known check
  followed by a run with no guard answer, and a read error followed by a read
  that works. The test of the first fix was rewritten to the new rule.
  `tests/unit/StepTable.Tests.ps1` has 119 tests.
- **Mutation F03, rewritten.** It removes the "status shows the wait" check.
  1 applied, 1 caught (2 tests fail).
