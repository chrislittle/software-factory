# SF-CI-CALLED-FILES-1: the guard does not read a reusable workflow or an action that the CI uses

**DONE 2026-12-25.** PR: fix/sf-ci-called-files-1-called-files-are-read. Filed 2026-12-24 by SF-CI-CONTINUE-ON-ERROR-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-CALLED-FILES-1** | 2026-12-25. **The guard follows each reusable workflow and each action of the target that the CI calls, and refuses a merge for continue-on-error in one or for a call that it cannot follow** |

## What it is

The guard reads one file, the CI workflow at the head commit, and refuses a
job with `continue-on-error` in it (SF-CI-CONTINUE-ON-ERROR-1). The steps of a
job can be in another file:

- a job that calls a reusable workflow (`uses: ./.github/workflows/x.yml`).
  A step of that file can have `continue-on-error: true`;
- a step that uses an action of the repository (`uses: ./tools/test`). A step
  of its `action.yml` can have the key too (Metadata syntax,
  `runs.steps[*].continue-on-error`,
  https://docs.github.com/en/actions/reference/workflows-and-actions/metadata-syntax,
  read 2026-12-24 from the page source).

Today the security reviewer is the only control. A called workflow is under
`.github/**`, which always needs the security pass. An action can be in any
folder. A change to it needs the security pass only if the target's settings
name that folder.

Options to weigh:

- the merge proof follows each `uses: ./...` of the CI workflow at the head
  commit, reads that file with the same reader (`Read-SfWorkflowYaml`), and
  the guard refuses the same way;
- the floor of risky paths gets each `action.yml` and `action.yaml`.

A workflow or an action of another repository stays outside the guard. A pin
by commit SHA is the control there. Change `docs/design.md` first.

## What it must prove

- Guard tests: a CI workflow whose called workflow, or whose action in a
  folder outside `.github`, has `continue-on-error: true` on a step is
  refused, or needs the security pass whatever the settings say.
- A called file that could not be read is Not known, never a pass.
- A mutation check of each new rule (CLAUDE.md hard rule 12).

## Done (2026-12-25)

**What was built.** The merge proof follows each call of the CI workflow to a
file of the target, at the head commit, and from each file to the next (design
section 5, Merging, The files that the CI workflow calls). The reader is
`src/SoftwareFactory/Private/bootstrap/CalledFiles.ps1`. Merge proof version 9
has the field `ciCalledFiles`. The guard has two new reasons:

- a refusal for `continue-on-error` in a called file. It names the file and
  the job or the step;
- Not known for a call that the factory cannot follow. It names the place and
  says what to do.

The bootstrap plan and the readiness check follow the same calls on the default
branch. The agent guide lists the forms, and a test holds that list and the
code together. A CI workflow with no call to a file of the target keeps the 20
reads of one merge proof, and a test counts them.

**The decisions.**

- A `./` action in a step is always Not known. GitHub reads it from the
  checked-out files, and a step before it can change them. The way out is
  `$/`. GitHub Enterprise Server does not have `$/`, so a target there with a
  `./` action in its CI gets no merges.
- A `./` call of a reusable workflow is followed. GitHub documents that it is
  from the same commit.
- The text of an action counts as read only when no `.gitattributes` file on
  its path can change it, and no link is on its path (The correction after the
  owner's scan, below).
- The target by its own name is Not known, also with `.git` at its end. The ref
  can be a commit that no review saw.
- The limits for all called files together are 20 files, 10 levels, 200000
  characters, 100000 nodes and 30 seconds. Past a limit the answer is Not known.
  The actions can be in 50 folders, and their `.gitattributes` files can have
  50000 characters together.

**Tests.** `CalledFiles.Tests.ps1` asks the whole guard in most cases.
`FactoryReady.Tests.ps1` asks the readiness check. `Guard.Tests.ps1`,
`GuardAttacks.Tests.ps1`, `MergeProof.Tests.ps1`, `CiResultJob.Tests.ps1`,
`StepTable.Tests.ps1` and `Schemas.Tests.ps1` have the new field or the new
reasons. Most code of the first build was written before its tests, so nobody
saw those tests fail first. The tests of the corrections below failed before
their change.

**Mutation checks,** in copies of the worktree:

- The first code: 82 applied, 79 caught. The three that survived got tests, and
  a second run caught them. These mutations did not run again on the last code.
- After the correction for the no-merge gate: 20 applied, 20 caught, with those
  three. These did not run again either.
- The corrections after the independent review: 34 applied, 34 caught.

**Found on the way.**

- A reason that lists many places could be longer than the status comment
  holds, and the comment then left out the reason and each reason after it. Two
  reasons had been taken out of the refuse samples to pass a length test, and
  that hid the defect. Both lists now have a fixed length (`Join-SfGuardPart`),
  a long name loses its middle, and the two reasons are back in the samples.
  The sample has 1489 characters with 12 reasons, and the status comment holds
  1000. `StepTable.Tests.ps1` now holds the rule for that case, and still
  compares each reason of the sample in full.
- The first code read a `./` action from the commit, and GitHub can run other
  files.
- The first code walked each call again for each job. A CI workflow of 171046
  characters with 9500 calls of one file now takes 2.3 seconds (measured one
  time). The 30 seconds stop the walk too, but not the work on one file. An
  action of 199005 characters took 5.5 to 6.6 seconds to read (measured one
  time), and the coordinator holds its lock in that time (SF-CI-READ-TIME-1).
- The no-merge gate of the coordinator refused forms that the first code used.
  The code changed, and the gate did not.
- The review-traps skill has two new kinds of trap.

**Left out.** SF-CI-CALLED-FILES-SANDBOX-1 (new, open) holds the runs on GitHub
and each fact that is not verified. One of them: an action of another repository
can use `./<path>` and so run a file of the target, and the guard does not see
that call. The guard also does not read an action or a workflow of another
repository, or the program of an action. The design says so.

Three limits of the words, which open nothing in the guard:

- When two jobs call the same file and it is not there, the guard names only
  the first job.
- Two long names that differ only in the middle look the same in the comment.
- The reason for a `./` action says to write `$/`, also on GitHub Enterprise
  Server, which does not have it. The section of the agent guide that the
  reason names gives the way out there.

**The correction after the owner's scan.** The scan found one defect (Low): the
guard took the stored text of a `$/` action as the text that runs. If GitHub
gives the action from a git archive, a `.gitattributes` file of the branch can
turn a comment into `continue-on-error: true`. That GitHub uses an archive is
not verified (SF-CI-CALLED-FILES-SANDBOX-1). What `git archive` does was
measured with git 2.43.0 (design section 5).

- The rule is in `Private/bootstrap/ActionAttributes.ps1`. It has a list of the
  safe attributes. Each other attribute gives Not known, but not when its
  pattern provably cannot match the action or a folder on its path.
- The merge proof reads each folder on the path of an action as a git tree. A
  symbolic link or a submodule there gives Not known.
- `notKnown` of `ciCalledFiles` has three more codes: `attributes`,
  `attributesNotRead` and `link`. Merge proof version 9 is not on main, so it
  stays version 9.
- The reads: 1 for the commit, 1 for each folder with the root, 1 for each
  `.gitattributes` file, and 1 for the action file. Each one is read one time
  for one proof. The most is 121. A CI workflow with no call keeps the 20 reads
  of one merge proof.
- The bootstrap plan and the readiness check use the same rule. The bootstrap
  gives the links of the target.
- Tests: `CalledFiles.Tests.ps1`, `FactoryReady.Tests.ps1`, and three cases in
  the attack list. The new tests were run before the code, and 189 failed. Many
  of these failed only because their recorded answers have git trees and no
  folder list. The tests of the readiness walk failed on the rule itself.
- Mutation checks in copies of the worktree: 83 applied, 83 caught. Eight of
  them survived the first run and got tests.
- A check outside the test suite compared the rule with a real `git archive` on
  6000 random `.gitattributes` files. git changed the action in 1000 of them,
  and the rule said Not known for each one.
- A `.gitattributes` text of 50000 characters with 10000 short lines, for 20
  actions, took 13 seconds (measured one time). The 30 seconds stop the walk
  before each action (SF-CI-READ-TIME-1).
- Not checked: a `.gitattributes` file or a link that changes the CI workflow or
  a called reusable workflow, and the program files of an action.
  SF-CI-CALLED-FILES-SANDBOX-1 holds the measurement for the workflows.

**The review of the correction.** An independent review of the correction found
one defect and three more points. Each one is corrected.

- **Must fix: a read with no end.** The bootstrap kept the texts of a target in
  a PowerShell table that ignores case, and the check for a missing text does
  see case. A target with `Tools/.gitattributes` and `tools/.gitattributes`, and
  a CI that uses an action in each folder, made the read run with no end. The
  same table gave one of `ci.yml` and `CI.yml` the text of the other, so the
  plan could give a false all-clear. The tables of texts and of blob ids now see
  case. The read of one called file also has a fixed limit of turns, and then
  the answer is Not known.
- The readers of these tables were checked. Four of them took a file whose name
  differs only in capital letters as the factory's own file: the settings file,
  the registry, the merge workflow and the coordinator workflow. The second
  review found that the other files had no such check. Now the bootstrap writes
  no second file beside such a file, and the plan names it. The readiness check
  names it for each factory file that it looks at. Design section 5 has the
  list, with its two exceptions. The compare of the module copy missed one more file whose name differs
  only in case. The import of a backlog left out such a file with no word.
- **The words for `attributes`.** The reason said that a line can change the
  action. For many lines the factory only cannot prove the opposite. The reason
  now says this, and its advice names two patterns that work. A test takes the
  patterns from the reason, uses them, and the guard allows.
- **A folder with the name `.gitattributes`** was Not known in the merge proof,
  and the readiness check did not see it. It is Not known in both now.
- **An old count.** A comment of the coordinator said 40 more reads. The most is
  121.
- The agent guide has the example `/.github export-ignore` with its way out.
  The review-traps skill has one new kind.
- Tests: `CalledFiles.Tests.ps1`, `Bootstrap.Tests.ps1`,
  `ActionsBootstrap.Tests.ps1` and `FactoryReady.Tests.ps1`. The tests of the changed
  rules were run before the code and failed, but for two that came after it:
  the folder that takes no read, and the module copy with the same commit.
  Mutations prove these two.
- Mutation checks in copies of the worktree: 33 applied, 33 caught.

**The second review of the correction.** It found one defect (the point above
about the other files) and two notes:

- The plan and the readiness check looked at every path of the target for each
  folder of each action. Now they make sets of the paths one time for a source.
  A CI with 20 actions in a target with 30000 paths took 58 seconds before and
  0.6 seconds after (measured on one machine).
- The point about `.gitattributes` in the agent guide is now a list of short
  points. The test still compares it with the code.
- Mutation checks for this round: 33 applied, 33 caught. Two
  mutations survived the first run, and each got a test.
