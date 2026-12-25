# SF-CI-CALLED-FILES-1: the guard does not read a reusable workflow or an action that the CI uses

**OPEN.** Filed 2026-12-24 by SF-CI-CONTINUE-ON-ERROR-1. Kind: code.

> **Open board** | Stage 1: pieces | 99 | **SF-CI-CALLED-FILES-1** | **The guard reads the CI workflow file only, so a failed test in a called workflow or an action of the target can count as passed** |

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

## State at the stop (2026-12-25)

The work stopped before its end, and a correction followed. The branch is
`fix/sf-ci-called-files-1-called-files-are-read`. The item stays OPEN.

**The design decisions** (design section 5, Merging, The files that the CI
workflow calls):

- The merge proof follows `./` and `$/` calls at the head commit. The item
  names only `./`. GitHub documents `$/` too, and recommends it.
- A `uses` in a form that is not on the list is Not known.
- The limits are 20 files, 10 levels, 200000 characters, 100000 nodes and 30
  seconds of reads, for all called files together.
- A `./` action is Not known in a job that has `actions/checkout` with
  `repository`, `ref` or `path`. The way out is `$/`.
- The target by its own full name is Not known. This is the stricter choice.
  The owner has not decided it.
- Files of another repository stay outside the guard.

**Built:** the reader (`Private/bootstrap/CalledFiles.ps1`), the GitHub reads,
merge proof version 9 with `ciCalledFiles`, the guard's two reasons, the
bootstrap plan and the readiness check, the agent guide list, the schema,
the samples and the attack cases. A CI workflow with no local call keeps the
20 reads of one merge proof, and a test counts them.

**Corrected after CI on commit `7fc70b52`,** which failed in three tests:

- The no-merge gate of the coordinator (`CoordinatorNoMerge.Tests.ps1`) did
  not accept a table by key, a queue and a script block from a parameter. The
  walk now uses lists, `Test-SfSameText` and `Get-SfCalledFileText`, a
  function that names each reader. The gate did not change.
- `FactoryWords.Tests.ps1` refused a word in the texts. The item for the `./`
  actions has a new name for the same reason.
- `StepTable.Tests.ps1` compares the reason of a job with every reason of the
  refuse sample. A status reason holds 1000 characters at most (design section
  5), and two new reasons made the sample longer. The sample does not have
  them now. `CalledFiles.Tests.ps1` holds both reasons.

The base branch at `e96366d8`, with `main` at `c0bf4bf8`, is merged in.

**Not done:**

- No independent review and no security pass read the branch.
- FactoryReady has no test of its own for a called file. The tests ask the
  plan that it reads (`Get-SfCiPlan`).

**Tests that ran on the merged code,** each file alone, 0 failed: CalledFiles
149, CoordinatorNoMerge 126, Coordinator 825, StepTable 531, FactoryWords 20,
MergeProof 277, Guard 378, GuardAttacks 118, CiResultJob 265,
CiContinueOnError 167, Boundary 266, Bootstrap 180, BootstrapRun 104,
FactoryReady 75, Schemas 12 and Ledger 20. The full suite runs on the commit
that has this text, before its push. The code was written before most of the
tests, so nobody saw the tests fail first. Only the mutation checks show that
they can fail.

**Mutation checks,** in copies of the worktree. Before the correction: 82
applied, 79 caught. The three that survived got tests, and a second run caught
them. After it, on the changed code: 20 applied, 20 caught, with the three
that were open at the stop. The other mutations did not run again.

**Measured one time on this machine:** an action of 199005 characters with
many short steps took 5.5 to 6.6 seconds to read. This is time that the
coordinator holds its lock (SF-CI-READ-TIME-1).

**Not verified:** the facts in SF-CI-CALLED-FILES-SANDBOX-1, and that GitHub's
folder listing stops at 1000 entries (the code takes this from
`IntakeGitHub.ps1`). The limits of `./` are in
SF-CI-DOT-ACTION-CHANGED-1.

**The next step:** the independent review and the security pass, and then the
item closes. The branch adds a refusal to the guard, so it also needs the
owner's branch scan.
