# SF-MERGE-WORKFLOW-1: the merge workflow is the one job that holds the merge GitHub App's token, and every host asks it to merge

**OPEN.** Filed 2026-12-05 by SF-MERGE-IDENTITY-BYPASS-1. Kind: code, schema and probe.

> **Open board** | Stage 1: pieces | 103 | **SF-MERGE-WORKFLOW-1** | **The merge workflow and the dispatch to it are built; the sandbox measurements of the merge workflow are not run yet** |

## What it is

Design section 5, The merge identity, decides that one job holds a token of
the merge GitHub App: the merge job of `.github/workflows/factory-merge.yml`
on the default branch, with the environment `factory-merge`. Every host asks
that job to merge with `workflow_dispatch`. All of it is built (Built
(2026-12-15), below). The sandbox measurements of What it must prove are
not run yet: they are what is left.

What happens now: when the owner makes the ruleset with "Restrict updates"
(docs/owner-actions.md, action 14, part D), GitHub refuses the merge call of
the merge command, which uses the owner's account (not measured). Then no
part of the factory can merge. That is why part D waits for this item on a
real target.

What to build:

- The merge workflow template, written by the bootstrap: `on:
  workflow_dispatch` with the inputs job and pull request; one job with
  `environment: factory-merge`; `concurrency` of one merge at a time; the
  token step (`actions/create-github-app-token`, pinned by its full commit
  SHA) for the target only; then the merge command from the module copy on
  the default branch. The inputs go to the command through environment
  variables, never through `${{ }}` in a `run:` line. The job checks out
  nothing of a job branch, and runs no model.
- The job's first step, before the token step: it refuses to run unless
  its commit (`GITHUB_SHA`) is the current head of the default branch, or
  the commit of the factory pin. A re-run "will also use the same
  `GITHUB_SHA` (commit SHA) and `GITHUB_REF` (git ref)" as the first run,
  up to 30 days later (GitHub, Re-running workflows and jobs, read
  2026-12-05). Without this step, a re-run of an old run gets the
  key with an old merge workflow and an old guard.
- A `mergeCall` value for the merge workflow in the `target-settings`
  schema, with its `schemaVersion` bump and its entry in
  `docs/schema-changes.md`. Look at the version in the other open branches
  first (SF-TEST-RECORD-WRITER-1 takes version 6).
- The merge command on the PC: with that value, it sends the dispatch and
  holds no token of the App. It then reads the run and the pull request, and
  never sends a second dispatch blind.
- The coordinator: with that value, the GitHub Actions coordinator sends the
  dispatch with `GITHUB_TOKEN` (design section 14.5 says a dispatch made with
  `GITHUB_TOKEN` starts a run). This replaces the App token in the
  coordinator's job (SF-ACTIONS-HOST-MERGE-1). The cloud scheduled task
  coordinator sends it only if a probe shows that the cloud proxy lets the
  POST through.
- The bootstrap's Your actions line points at docs/owner-actions.md,
  action 14.

## What it must prove

- Pester tests: the workflow template (the environment, the pinned token
  action, no `${{ }}` in a `run:` line, no checkout of a job branch); the new
  `mergeCall` value in the reader and the schema; the merge command's
  dispatch, with no merge call of its own; each with a mutation check.
- The sandbox probe of SF-MERGE-IDENTITY-BYPASS-1 passes with this workflow:
  the merge job merges a pull request that the guard allows, and refuses one
  that it does not.
- A dispatch of the workflow on a job branch gets no key (the branch rule of
  the environment), measured.
- A dispatch on a tag named `main` gets no key, measured. For a workflow
  dispatch, `GITHUB_REF` is the "Branch or tag that received dispatch"
  (GitHub, Events that trigger workflows, read 2026-12-05).
- A re-run of an old merge run, after main moved, stops at the first step
  and gets no token, measured. A Pester test of the template holds the
  step before the token step, with a mutation check.
- Added 2026-12-15 by the build: a dispatch with the `GITHUB_TOKEN` of the
  GitHub Actions coordinator (`actions: write`) starts the merge workflow;
  the run of a dispatch has the `head_sha` of the head of the default
  branch and the `display_title` of its `run-name`; and the merge GitHub
  App can edit the coordinator's status comment. Each is measured in the
  sandbox. The design takes each as true and says that it is not measured.

## Built (2026-12-15)

Branch `feat/sf-merge-workflow-1-merge-workflow`. The item stays OPEN: the
sandbox measurements of What it must prove are not run. Those are a dispatch
on a job branch or on a tag named `main` (no key), a re-run after main moved
(it stops), the bypass probe with this workflow, and the facts that the
build took as true (added above). No GitHub call was made, and no key or
secret was touched.

What changed:

- The template `Templates/bootstrap/factory-merge.yml`. The bootstrap writes
  it with the GitHub Actions coordinator, and a Your actions line points at
  action 14. It starts on `workflow_dispatch` only, with the inputs job,
  pull-request and commit, and a `run-name` that holds all three. Its
  `GITHUB_TOKEN` has `contents: read` only. One concurrency group, no
  cancel, and a queue. One job, with the environment `factory-merge` and
  the default branch only.
- The first step (`Test-SfMergeJobStart`, `Get-SfMergeJobStartDecision`)
  reads the default branch and its head through the boundary reads of the
  coordinator. It refuses a bad input, an unknown head, a ref that is not
  the default branch, and a commit that is not the head now. The token step
  comes after it, pinned by its full commit SHA, for this repository only.
  The inputs reach the scripts through environment variables only. No job
  branch is checked out. No model runs.
- Settings version 9: the `mergeCall` value `merge-workflow`. The reader
  reads 2 to 9. A version 2 to 8 file with the new value is refused by name.
  The samples, the app and the fixture follow. docs/schema-changes.md has
  the entry.
- The merge command: with `merge-workflow` the owner's run sends one
  dispatch on the guard's allow, never while a run for the same job, pull
  request and commit waits or runs. It reads the runs and the pull request
  after. In the merge job (`-MergeJob -Commit`) it merges only with
  `merge-workflow` and only at the commit of the dispatch.
- The GitHub Actions coordinator: the step `ask-merge-run`, one dispatch
  with `GITHUB_TOKEN` (`actions: write`). A run that ended stops the step.
  The pause stops the ask. A cloud scheduled task gets `owner-command` for
  the same value, and sends no dispatch.
- The design, sections 5 and 14.5, and docs/owner-actions.md action 14.

Tests: `tests/unit/MergeWorkflow.Tests.ps1` (88), and new tests in
MergeCommand (kill-resume of a lost dispatch answer), Coordinator
(kill-resume of `ask-merge-run`), StepTable, ActionsBootstrap, ActionsHost
and the node tests. The tests that pinned version 8 as the newest now pin
version 9, each with a comment.

Mutation checks: 48 applied, 48 caught. The first run left 7 alive: 2 hit
the wrong text (the coordinator's `actions: write`, the `-Lock` of the
mapping) and were aimed again; 5 needed new tests (a commit input of 41
characters, an unread run list in the merge command, a proof with no head
of main, a run list that is not a list in the coordinator, a default branch
with no head). Each is caught now.

Found by the full suite: the coordinator's no-merge gate
(`tests/unit/_NoMergeCallGate.ps1`) takes a function named
`Send-Sf...Merge...` as a merge function. The dispatch makes no merge call,
so its boundary function is `Request-SfMergeWorkflowRun`. The gate is not
changed, and it still reads that function's body. A security reviewer
checks this name. The demo data of the app moved to settings version 9.

Filed: SF-MERGE-WORKFLOW-COPY-1 (a target with no GitHub Actions coordinator
gets no merge workflow) and SF-MERGE-APP-CLIENT-ID-1 (the token step uses
the deprecated input `app-id`). SF-FACTORY-PIN-1 now says that the first
step allows no pin.

## Review round 1 (2026-12-15)

The independent review said FIX FIRST. Each finding, and what was done:

1. **MUST FIX: after a refused dispatch, the merge command said that it
   asked, with the link of an old run.** The read after the dispatch took a
   run that ended before it as the answer. Fixed: only a new run (an id not
   in the list before the dispatch) answers the dispatch. A 4xx with no new
   run is refused, with GitHub's reason. No answer and no new run is Not
   known. GitHub's answer with no new run listed yet says that the new run
   is Not known. No old run is given as the run. Tests: four cases after a
   run that ended (refused, taken and not listed, no answer, lost answer).
2. **MUST FIX: a run that ended set factory:needs-owner again after each
   owner removal.** Fixed: the coordinator reads the job ticket's events
   (`Read-SfJobIssueEvents`) and the time an owner last removed the label
   (`Get-SfOwnerLabelRemovedTime`, with the owner rules of the pause
   label). A run that ended stops the step only when GitHub made it after
   that time. A dispatch with no answer is now a wait (Not known), not a
   stop. GitHub's 4xx answer still stops the step. Tests: the whole job
   with the real step table, the real guard and the coordinator run (stop,
   the guard refuses, the owner removes the label, one new dispatch, a new
   run that ends stops again), with each run run twice (kill-resume).
3. **MUST FIX: the board line and the item said nothing is built.** Fixed.
4. **NOTE: the first step took numbers that the merge command's `[int]`
   cannot take.** Fixed: job and pull-request go from 1 to
   [int]::MaxValue, before the token step.
5. **NOTE: the design did not say that Contents write is not measured for
   the merge call with the App token.** Added to the Not measured list.
6. **NOTE: a help block on the line of its function.** Fixed.
7. **NOTE: the run line said that the coordinator asks when it waits.**
   Fixed: the run line says what the ask did (it waits, it asked, or Not
   known).

Mutation checks of round 1: 17 applied, 17 caught (two needed better test
data first: the order of two removals, and a wait line with the real
reason). The 48 of the first build stay caught.

## Security pass (2026-12-15)

The security pass said FIX FIRST. Each finding, and what was done:

1. **MUST FIX (High): mergeCall merge-workflow merged with
   factoryMergesByItself false.** The merge workflow merges with no press
   of the owner. With factoryMergesByItself false, the guard takes a SHIP
   from an account the builders share, because the owner's press is the
   check (design section 5). So a builder could post SHIP for its own head
   as the shared account, and the merge job would merge it: a merge proved
   by a model (CLAUDE.md hard rule 12). Fixed in three parts:
   - `Read-SfTargetSettings` refuses the file by name: "The value
     merge-workflow of who makes the merge call (mergeCall) needs
     factoryMergesByItself true. The merge workflow merges with no press of
     the owner." The schema has the same rule (an `if`/`then` in `allOf`).
     Version 9 was not released, so the rule is part of version 9
     (docs/schema-changes.md).
   - The merge job (`-Mode merge-job`) refuses, before any merge call,
     when the settings it reads on main do not have factoryMergesByItself
     true.
   - `Get-SfCoordinatorMergeCall` gives `owner-command` unless mergeCall is
     merge-workflow, the lock is none, and factoryMergesByItself is the
     boolean true. `Invoke-SfCoordinatorRun` gives it the setting.
   - Docs: design section 5 (The merge identity) says why. Owner action 14
     gives the order: reviewer Apps first, then factoryMergesByItself true,
     then mergeCall merge-workflow. The bootstrap's Your actions line says
     the same.
   - Tests: the reader and the schema refuse false and accept true; the
     merge job refuses false and a missing value; the mapping for each
     value (true, false, none, the string "true", each lock); the run
     passes the setting. The merge-workflow test world now has its review
     from a reviewer GitHub App of its own, so the guard still allows.
2. **NOTE (Low): no readiness line reads the branch rule of the
   environment factory-merge.** Fixed after the Copilot start branch (pull
   request 124) merged into main. Its environment read and its rule became
   one shared read (`Get-SfActionsEnvironmentState`, in the boundary) and
   one shared rule (`Get-SfEnvironmentKeyDecision`). The Copilot start
   keeps its names and words, and its tests pass unchanged. The new
   readiness line **Merge environment** comes after Copilot start: Passed
   with no read when the target has no merge workflow on main; else
   Passed only when `factory-merge` allows only the default branch and
   holds `FACTORY_MERGE_KEY`, and the repository has no secret of that
   name; Missing with each reason (to action 14); Not known when a read
   failed. Docs: design section 13, the agent guide (the line is Passed
   before the bootstrap pull request merges), owner action 14 (check the
   line after Part C). Tests: tests/unit/MergeEnvironment.Tests.ps1 (the
   line, the boundary paths, the read only with the workflow, the order).
   An item SF-MERGE-ENV-READY-1 was filed first, while pull request 124
   was open; it was never on main, and this branch removes it.

Mutation checks of the security pass: 7 applied, 7 caught (the merge-call
rule), and 12 applied, 12 caught for the readiness line (the shared rule, the line, the read and its wiring).
