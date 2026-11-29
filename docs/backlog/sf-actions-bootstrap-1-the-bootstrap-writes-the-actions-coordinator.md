# SF-ACTIONS-BOOTSTRAP-1: the bootstrap writes the coordinator workflow and the module copy

**DONE 2026-11-29.** PR: feat/sf-actions-bootstrap-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-ACTIONS-BOOTSTRAP-1** | 2026-11-29. **The bootstrap writes the GitHub Actions coordinator workflow and the pinned module copy, and keeps the copy current** |

## What it is

SF-ACTIONS-HOST-1 built the workflow template
(`src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml`) and
`Get-SfCoordinatorWorkflowText`, and decided in design section 14.5 that the
target holds a pinned copy of the module at `.factory/module/`. The
bootstrap does not write either yet. Today an owner can accept the GitHub
Actions coordinator in the bootstrap, and then nothing runs the coordinator:
the workflow is not there, and a routine run does nothing while the GitHub
Actions coordinator is on.

- When the GitHub Actions coordinator is on in the registry it writes, the
  bootstrap puts `.github/workflows/factory-coordinator.yml` into its pull
  request, with the name of the target's CI workflow.
- It puts the module copy into the same pull request: `src/SoftwareFactory/`
  and `schemas/` under `.factory/module/`, and
  `.factory/module/factory-commit.txt` with the factory commit (later the
  release of `factoryVersion`, SF-FACTORY-RELEASES-1).
- It writes `github-actions[bot]` as the coordinator's trusted source, with
  the GitHub App that probe 3 measured.
- A second run that finds an older copy says so in Your actions; it never
  writes over a copy the owner changed.
- The catalogue entry has no `measuredBy`, so the bootstrap's `-Tools`
  choice cannot accept it today. When the bootstrap writes the workflow,
  the entry gets `measuredBy` with the probe items, and the test in
  `tests/unit/Coordinator.Tests.ps1` that refuses one changes with it.

## What it must prove

- Pester tests of the bootstrap plan: with the GitHub Actions coordinator on,
  the plan holds the workflow and every module file; with it off, it holds
  neither; a second run plans nothing new. Each with a mutation check.
- The written workflow passes the template tests of
  `tests/unit/ActionsHost.Tests.ps1`.
- A bootstrap into a new sandbox repository gives a coordinator that moves a
  job on an issue event.

## Done (2026-11-29)

Built together with SF-TOOLS-COPILOT-1 (design sections 3a, 13 and 14.5
changed first, in the same branch).

**What changed.**

- The catalogue entry `github-actions-coordinator` has `measuredBy`
  `SF-ACTIONS-HOST-1` (probes 1, 2, 3 and 5). So `-Tools copilot` accepts it;
  its need is `none`.
- At most one coordinator is on in a registry the bootstrap writes. The one
  the owner names with `-AcceptUnproven` wins; else catalogue order (the
  routine coordinator before the GitHub Actions workflow). `-Tools claude`
  and `-Tools both` keep the routine coordinator and say why the GitHub
  Actions one is off. Two named coordinators stop the plan.
- When the GitHub Actions coordinator is on and usable in the registry (new
  or the target's own), the bootstrap pull request holds
  `.github/workflows/factory-coordinator.yml` (from
  `Get-SfCoordinatorWorkflowText`, with the `name:` of the target's one CI
  workflow) and the module copy in `.factory/module/`: every file of
  `src/SoftwareFactory/` and `schemas/` at the factory clone's `HEAD`, read
  with local git (`Private/external/FactorySource.ps1`: rev-parse, ls-tree,
  cat-file; each file's bytes checked against its blob id, UTF-8 only), and
  `factory-commit.txt`. The plan stops as Not known when it cannot name one
  CI workflow, or when it needs the copy and cannot read the factory source.
  The plan says `NeedsFactorySource`, and `Invoke-SfBootstrap` reads the
  source only then.
- The settings it proposes name `github-actions[bot]` through the GitHub App
  `github-actions` as the coordinator's trusted source (and no Claude
  coordinator source). Your actions asks for a reviewer source when none is
  there, asks for the `github-actions[bot]` source in an owner's version 2
  file, and keeps the identity risk of SF-ACTIONS-HOST-IDENTITY-1 visible in
  plain words. The default risky paths cover the workflow and the copy
  (tested with `Test-SfRiskyPath`).
- Safe to run again, by git blob id (the target's tree gives each copy
  file's blob id): the same factory commit plans nothing; an unchanged copy
  of an older commit is updated in the bootstrap pull request (new, changed
  and removed files, and the commit file; a removed file is a tree entry with
  a null `sha`); a copy the owner changed is never written over (Your actions
  says how many files differ); a commit the clone does not have is Not known.
  The item asked only for a Your actions line for an older copy; the build
  brief asked for the update, so the bootstrap does both: an update note, and
  a Your actions line for a changed or unknown copy. A workflow file the
  target has is never changed; Your actions says when it is not the
  template's (SF-ACTIONS-WORKFLOW-UPDATE-1).
- `Test-SfBootstrapPullRequestOwn` checks a planned removal; the target
  reader reads a `renamed` pull request file as the old path removed and the
  new path added. The pull request body and the report list the copy as one
  line, and say "removed" for a removed file.
- `Test-SfFactoryReady`: the coordinator is Missing when more than one
  coordinator is on, and the GitHub Actions coordinator is Missing without its
  workflow or `factory-commit.txt`. The plan's Your actions names two
  coordinators that are on in a target's own registry. A note says that
  `-Tools` and `-AcceptUnproven` change nothing in a registry the target has.
- `Get-SfCoordinatorHostProblem` and every file of `Private/coordinator/`
  and `Get-SfNextStep.ps1` are unchanged.

**Tests.** `tests/unit/ActionsBootstrap.Tests.ps1` (new, 63 tests: the
catalogue entry, the one-coordinator rule, the workflow and copy files, the
stops, the trusted source and the owner's lines, the second run, a newer
commit, an owner-changed copy, the boundary reads and writes, the readiness
check). Changed on purpose, each with a comment:
`tests/unit/Coordinator.Tests.ps1` (the entry now has `measuredBy`) and
`tests/unit/InstallNovice.Tests.ps1` (`-Tools copilot` stops on the reviewer
and the release security scan, not on the coordinator).

**Mutation checks.** 57 applied, 57 caught, each against
`tests/unit/ActionsBootstrap.Tests.ps1`, each file restored in a `finally`
and `git status` clean after. The first pass left two survivors, and their
tests were made stronger, then each was caught: a failed `git rev-parse`
whose output looks like a commit (the test now gives exit code 128 with a
commit id), and a recorded value that is not a commit id reaching git (the
test now also asserts State ok and no `cat-file -e` call). The mutations, by
area: the catalogue's `measuredBy`; the one-coordinator rule, the named
coordinator winning, the stop for two named coordinators, the -Tools note
for a coordinator set off; the github-actions[bot] source and the dropped
Claude coordinator source; `actionsOn`; the workflow stop and the copy stop;
the workflow and copy files added; the identity line, the reviewer source
line, the github-actions[bot] source line, the two-coordinators line, the
workflow-differs line, the copy changed, Not known and update lines; the
removal check of the ownership test; the note about a target's own
registry; `NeedsFactorySource`; the workflow plan (no name, differs read as
same, written over, bad name, name not top-level, no CI text); the blob id
header; the copy plan (source unreadable with no copy, unreadable commit
file, changed, added and removed files not seen, current planned as update,
no deletes, unchanged file planned as change, unknown old commit trusted);
the file line (copy collapsed, removed); the report; the boundary (delete
entry, blob ids of every path, commit file read, renamed split); the factory
source (blob check, strict UTF-8, link, empty tree, head failure, recorded
value check, missing old commit); `Invoke-SfBootstrap` reading the source
never and always; the readiness check (workflow and commit file, two
coordinators).

**Sandbox run** (`factory-sandbox-new`, 2026-11-29):

- `-Tools copilot -PlanOnly` on the sandbox as it was planned nothing: it had
  its own registry from the earlier Claude bootstrap (the routine
  coordinator on), and a stale `factory/bootstrap` branch. That led to the
  note about a target's own registry.
- The session agreed a reset: the stale branch (compare: ahead 0) was
  deleted, and sandbox pull request 4 removed the settings file, the
  registry and the three Claude agent files. Its CI checked those two files,
  so pull request 4 also made the sandbox CI skip a factory file that is not
  there (a sandbox-only change; the bootstrap's own CI template stays
  strict). The session merged it.
- `Invoke-SfBootstrap -Tools copilot -AcceptUnproven copilot-code-review,
  code-scanning-release-scan` (no Copilot reviewer or release security scan
  is measured, SF-TOOLS-COPILOT-2) opened pull request 5 in 19 seconds: 87
  files in one commit (registry, settings, workflow, 83 module files and
  `factory-commit.txt` = 1b71b10). GitHub took the 87-file tree in one
  request. A second `-PlanOnly` run while pull request 5 was open found it as
  its own, unchanged, and planned 0 files.
- The sandbox copy of the workflow has no schedule, on purpose: the session
  asked for no hourly runs, so one sandbox-only commit (fd99e99) removed the
  three schedule lines before the merge. The session merged pull request 5
  (merge commit 8356eb7) with CI result passed on fd99e99.
- Runs from `main` (all on `ubuntu-latest`, conclusion success): the merge
  itself (`pull_request_target`, run 46291401445, checked out 8356eb7 on
  main; "No open job ticket needs a step."); the CI run on main
  (`workflow_run`, run 46291443545); issue 6 opened (`issues`, run
  46291469676) and its two labels (`issues`, runs 46291482213 and
  46291482439).
- Probe job ticket: issue 6, labels `factory:ready` and
  `worker:copilot-cli-pc-builder` set by the owner's account at 17:46:36. At
  17:46:45 `github-actions[bot]` set `factory:building` and `round:1`,
  removed `factory:ready`, and posted the worker start record (performed via
  `github-actions`). The next run set `factory:needs-owner`: "Not known: the
  coordinator could not read the state of the workers." That is the known
  state of a PC builder's status read on this host (SF-STEP-INPUT-1), as in
  probe 2 of SF-ACTIONS-HOST-1.
- `Test-SfFactoryReady`: Coordinator Passed ("The coordinator is the GitHub
  Actions workflow coordinator. It is not proven. The owner accepted it."),
  and labels, settings file, registry, control issue and CI result job
  Passed. Branch protection: Missing (a private repository on GitHub Free).
- A later `-PlanOnly` run said: ".github/workflows/factory-coordinator.yml is
  not the factory's coordinator workflow. The bootstrap does not change it.
  Compare it with the template of the factory." (the removed schedule).
  The same run from the factory clone at 1b71b10 planned 0 files and no
  pull request: the module copy is the copy of that commit.
- GitHub Actions minutes: five runs, jobs of 10, 10, 21, 13 and 15 seconds
  (69 seconds). The timing endpoint gave 0 billable milliseconds for each.
  How GitHub rounds a job's minutes on a private repository on GitHub Free is
  not verified (design section 14.5). No schedule was turned on.

**Found on the way, filed.** SF-TOOLS-COPILOT-2 (a Copilot owner still
accepts the reviewer and the release security scan by hand),
SF-ACTIONS-WORKFLOW-UPDATE-1 (a newer template never reaches a target that
has the workflow). SF-ONE-COORDINATOR-1 stays open for the role check, the
app and the order of a host change; its file says what this item did.
**Review round 1** (independent review of 1ac5f8d: FIX FIRST, 3 to fix, 3
notes). Each fix has tests first and a mutation check (20 applied, 20 caught, each in a child pwsh against its own test file, each file restored, `git status` clean).

1. MUST FIX: Your actions said that every spend limit is 0, so nothing that
   costs money runs, while the same pull request added a workflow with an
   hourly schedule; the CI workflow uses GitHub Actions minutes too. Fixed:
   the session decided (design section 14.5, No schedule by default) that
   the bootstrap writes the coordinator workflow with no schedule;
   `Get-SfCoordinatorWorkflowText -Schedule` adds it. The settings line no
   longer claims that nothing costs; a new line says the spend limits do not
   cover GitHub Actions minutes, which the CI uses. When the GitHub Actions
   coordinator is on, Your actions says that it uses minutes on each event,
   that they count against the plan's included minutes on a private
   repository, how to add the backstop, and that it starts about 720 short
   runs a month. Filed SF-ACTIONS-SPEND-1 for a spend limit field (hard rule
   7). Tests: the default text has no schedule; `-Schedule` adds exactly the
   three schedule lines; the planned workflow has no schedule; the minutes
   lines, with the coordinator on and off.
2. MUST FIX: an update was decided by "different", not "newer". Fixed:
   `Get-SfFactoryCommitRelation` (`git merge-base --is-ancestor` both ways)
   gives older, newer, sibling or not known; only an older copy is updated.
   Also `Get-SfFactoryMainState`: the copied commit must be on the factory's
   main branch as the clone knows it (`origin/HEAD`, else `origin/main`); a
   commit off main, or no main branch known, is Not known and nothing is
   copied. The plan's note names the commit and `origin/main`. Tests:
   older, newer, sibling and not known in the plan and at the boundary; on
   main, not on main, the `origin/main` fallback, git that cannot tell, no
   main branch known; the reader reads no file off main.
   Measured with the real clone: this branch's commit is "not on
   origin/main", 8d0c2e3 is on it, and the relation of the two is older one
   way and newer the other. So the copy in `factory-sandbox-new` (commit
   1b71b10 of this branch) would now be refused; it becomes a commit of main
   when this branch merges.
3. MUST FIX: design section 14.5 still said the one-request tree was not
   measured. Fixed: it is measured (pull request 5, 87 files); the
   `renamed` question stays not measured. The probe 1 record of
   SF-ACTIONS-HOST-1 now also names the `pull_request_target` and
   `workflow_run` runs this sandbox run saw.
4. NOTE (a): the identity line told the owner to keep off the host that
   `-Tools copilot` turns on. Rewritten in four sentences of 20 words or
   fewer: the coordinator trusts `github-actions[bot]`; any workflow can
   write as it; before a builder starts, stop builders from pushing
   workflow files; if you cannot, start no builder in this repository until
   the factory closes this risk (SF-ACTIONS-HOST-IDENTITY-1). Test: the exact
   line, and each sentence 20 words or fewer.
5. NOTE (b): the reader refuses to read when the module runs from a
   target's `.factory/module` copy (both path separators). Test: refused,
   no git call; a clone in a folder named `module` alone is not refused.
6. NOTE (c): the short race between the plan's read and the pull request's
   base read is filed as SF-BOOTSTRAP-BASE-RACE-1.
After the fixes, a `-PlanOnly` run on `factory-sandbox-new` from this branch
planned 0 files. It no longer says the workflow differs: the sandbox copy,
with its schedule removed by hand, is now the default template. It says
"Module copy: Not known" with the reason that commit 7e94e44 is not on
origin/main, and shows the minutes lines and the new identity line.