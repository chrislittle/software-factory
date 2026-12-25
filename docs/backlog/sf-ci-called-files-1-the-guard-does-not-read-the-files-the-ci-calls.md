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

The work stopped before its end. The branch is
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

**Not built or not done:**

- `main` is not merged in. The base branch
  `fix/sf-ci-result-step-1-changed-step-is-seen` also has newer commits.
- The full suite and the node tests did not run.
- No independent review and no security pass read the branch.
- FactoryReady has no test of its own for a called file. The tests ask the
  plan that it reads (`Get-SfCiPlan`).

**Tests that ran,** each file alone, 0 failed. On the last code: CalledFiles
149. Before the last change of the test file only: Boundary 266, Bootstrap 180
and BootstrapRun 104. Before the last change of `CalledFiles.ps1` and
`BootstrapGitHub.ps1`: Guard 378, GuardAttacks 118, MergeProof 277,
CiResultJob 265, CiContinueOnError 167, Schemas 12, FactoryReady 75,
CopilotInstructions 9, NoLiveIdentifiers 28 and SourceHygiene 13. The code was
written before most of the tests, so nobody saw the tests fail first. Only
the mutation checks show that they can fail.

**Mutation checks,** in copies of the worktree: 82 applied, 79 caught. The
three that survived got tests, and a second run caught them. After a change of
the bootstrap's read, two new mutations survived: "one read of a target file"
(the check that a file with no text is not asked again) and "case of a target
file" (`-ccontains` in `Get-SfTargetCalledText`). Each now has a test, and
nobody ran the mutation again. The mutation "unread target file" was caught
on the older code, and did not apply to the new code.

**Measured one time on this machine:** an action of 199005 characters with
many short steps took 5.5 to 6.6 seconds to read. This is time that the
coordinator holds its lock (SF-CI-READ-TIME-1).

**Not verified:** the facts in SF-CI-CALLED-FILES-SANDBOX-1, and that GitHub's
folder listing stops at 1000 entries (the code takes this from
`IntakeGitHub.ps1`). The disk limits of `./` are in SF-CI-DOT-ACTION-DISK-1.

**The next step:** run the three open mutations again, merge the base branch
and `main`, run the full suite, and then close the item. A review and the
security pass come next. The branch adds a refusal to the guard, so it also
needs the owner's branch scan.
