# SF-ACTIONS-HOST-1: a GitHub Actions workflow in the target runs the coordinator

**DONE 2026-11-29.** PR: feat/sf-actions-host-1. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: probe, code and schema.

> **Open board** | Closed since this list was last checked | 1 | **SF-ACTIONS-HOST-1** | 2026-11-29. **A GitHub Actions workflow can run the coordinator with no lock comments, and probes 1, 2, 3 and 5 passed in the sandbox** |

## What it is

Design rule 3 and section 14.5 (decided 2026-11-29 from SF-ARCH-REVIEW-1).
The coordinator host is a choice in the registry. This item proves and
builds the third choice: a GitHub Actions workflow in the target that runs
the same module, with no Azure and no model.

- A third coordinator entry in the catalogue, `to-prove` until the probes
  pass.
- A workflow template that the bootstrap writes. Its concurrency group is
  the lock.
- A parameter of the coordinator entry point, `-Lock none|comments`: the
  workflow uses `none`, the routine uses `comments`.
- The merge call with a GitHub App installation token from an environment
  secret, only where environment secrets have protection (a public
  repository, or GitHub Pro or Team). On a private repository on GitHub
  Free, the owner's merge command stays the merge call (design section
  14.5).
- A `mergeCall` value for this host in the `target-settings` schema, with
  its `schemaVersion` bump.
- Read each page of design section 14.5 again before the build. Whether
  `gh` is on GitHub-hosted runners is not verified: read the runner image's
  software list, or install `gh` in the workflow.
- A pull request that the workflow opens with `GITHUB_TOKEN` gets runs that
  wait for an approval, and a merge pushed with it starts no workflow
  (design section 14.5). Use the App's installation token.
- A Copilot cloud agent assignment needs a user token; an installation token
  does not work. Say in the design what this host does for a Copilot builder.

## What it must prove

The five probes of design section 14.5, in `factory-sandbox`:

1. Each event (a label, a comment, a finished CI run, the schedule) starts
   the workflow from the default branch.
2. Two events at once run one after the other, never together.
3. The coordinator's own writes start no run.
4. A merge at a named commit with the App token from an environment secret
   works; a moved head is refused; CI starts on `main` after the merge.
5. The minutes that one job uses, from Ready to Merged.

Then Pester tests of the template and of `-Lock none`, each with a mutation,
and a flow from Ready to Merged in `factory-sandbox` with the routine off.

Probe 4 needs an environment secret. A private repository on GitHub Free
cannot have one, and every sandbox repository is private (read 2026-11-29,
`factory-sandbox-public` too). So probe 4 waits for the owner: a public
sandbox repository, or GitHub Pro or Team (docs/owner-actions.md, action 7).
The owner puts the App's key in the environment secret himself; the build
session never handles the key. Probes 1, 2, 3 and 5 need no secret and can
run in `factory-sandbox` now.

## Done (2026-11-29)

**What changed.**

- Design section 14.5 first: how the workflow gets the factory code (a
  pinned copy of the module in the target at `.factory/module/`, because the
  factory repository can be private and the module is not on the PowerShell
  Gallery yet), the coordinator workflow, `-Lock none` and the registry
  check, the coordinator's identity on this host, and what the probes
  measured. The concurrency fact now says first-in-first-out (read again);
  the `gh` fact now cites the runner image's software list. Section 5 says
  what `-Lock` does.
- The workflow template
  `src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml` and
  `Get-SfCoordinatorWorkflowText` (it fills in the CI workflow name and
  refuses a name that could leave its quotes). The template starts on
  issues, issue comments, `pull_request_target` (not `pull_request`: it runs
  the default branch's file, and the run checks out only the module copy),
  a finished CI run, an hourly schedule and `workflow_dispatch`; one
  concurrency group for each repository with `cancel-in-progress: false` and
  `queue: max`; `issues: write`, `pull-requests: read`, `contents: read`,
  `actions: read`; the checkout pinned by its full commit SHA; event text
  only through environment variables.
- `Invoke-SfCoordinatorRun -Lock comments|none` (default `comments`, so the
  routine prompt is unchanged). With `none` the run posts no claim, reads no
  lock before a step and posts no release, and needs no lock issue.
- `Get-SfCoordinatorHostProblem`: before it writes, a run with `-Lock none`
  goes on only when the GitHub Actions coordinator is the one usable
  coordinator in the registry, and a registry it cannot read is Not known. A
  run with `-Lock comments` does nothing while the GitHub Actions
  coordinator is usable. This rule was not asked for by name; it is what
  makes `-Lock none` safe, because the wrong lock for the host lets two
  runs act on one job.
- `github-actions-coordinator` in the catalogue and in the registry sample:
  to prove, off, on a GitHub-hosted runner. The bootstrap's tool need for it
  is none. `Get-SfCoordinatorSettingsProblem` knows it (no lock issue
  needed).
- The trusted source `github-actions[bot]` with the GitHub App
  `github-actions` (measured) reads through the schema and the reader with
  no change; tests hold it.

**Tests.** `tests/unit/ActionsHost.Tests.ps1` (new, 20): the triggers and
their types, the CI workflow name, the hourly schedule, the concurrency
group, the exact permissions, the SHA pins, the checkout, the time limit, no
expression in the script, and the script RUN in a separate pwsh with a
stand-in module (the repository, the issue or none, and `-Lock none` reach
the coordinator). `tests/unit/Coordinator.Tests.ps1` (new Describe, 19): no
claim, no lock read and no release with `-Lock none`; the run reads its own
`github-actions[bot]` status comment back; no lock issue needed; the control
issue is still never a job; each registry refusal; the comment lock refuses
beside the GitHub Actions coordinator; the default is still the comment
lock; `-Lock` takes only `comments` or `none` with their case; and a kill
before each of the 4 writes followed by later runs ends in the clean state
with one worker start (hard rule 3). `tests/unit/Settings.Tests.ps1` (10):
the settings check for this host, and the `github-actions[bot]` source with
and without a GitHub App, with every near miss refused.

**Mutation checks: 39 applied, 39 caught.** M01 no-lock flag always false;
M02 always true; M03 lock read before each step with no lock; M04 the
release path with no lock (it survived first: the tests checked only lock
issue 1, so a read of "issue 0" passed; the tests now refuse any read of a
lock issue and any lock word in the summary, and it is caught); M05 none
runs when the GitHub Actions coordinator is not on; M06 none beside another
coordinator; M07 the comment lock beside the GitHub Actions coordinator;
M08 none with no registry; M09 the usable check dropped; M10 the run skips
the host check; M11 none still needs the lock issue; M12 `-Lock` ignores
case; M13 the default lock is none; M14 the settings check does not know
the host; M15 to M30 the template (no queue, cancel in progress, group per
ref, `pull_request`, a wider token, an extra permission, an unpinned action,
credentials kept, a checkout of the pull request, an expression in the
script, the comment lock, no `closed` type, no time limit, `workflow_run`
renamed (the first version removed the placeholder and only broke the
file's setup, so it was replaced), no `none` fallback, a `push` trigger);
M31 any CI workflow name; M32 the name not filled in; M33 the catalogue
entry proven; M34 the catalogue entry on; M35 the trusted login ignores
case; M36 the GitHub App not compared; after main's work-types version 2
came in: M37 the entry needs claude; M38 the entry has no needs; M39 the
entry has a measuredBy. (A first M37, on the bootstrap's hand-kept list of
tool needs, went away with that list when main came in.)

**Probes in `factory-sandbox`** (pull request 39 merged at its head after
its CI result passed, as commit 5e19843; pull request 40 removed the
workflow and the module copy again and put back the routine; both merged by
this build session, as the task allowed). The probe copy had no schedule, no
`pull_request_target` and no `workflow_run`, so it stepped no other probe
job and spent no hourly minutes.

- Probe 1: an issue label (run 46282063886, event `issues`) and an issue
  comment (run 46282257546, event `issue_comment`) each started a run on
  `main` at 5e19843. Job 38 moved from Ready to Building, and its builder
  start record was posted.
- Probe 2: a comment and a label at one moment made runs 46282256696 and
  46282257546. The second run's job started at 16:08:09 UTC, 2 seconds after
  the first run's job ended at 16:08:07.
- Probe 3: run 46282063886 wrote three label changes and two comments with
  `GITHUB_TOKEN`; no run started from them. Its comments carry
  `github-actions[bot]` and `performed_via_github_app` `github-actions`.
- Probe 5, in part: four runs (the fourth, 46282398341, from the removal of
  the probe label) used jobs of 22, 12, 15 and 17 seconds; the timing
  endpoint said 0 billable milliseconds each. Spend: about 66 seconds of
  Linux runner time in the sandbox, plus the CI runs of pull requests 39
  and 40.
- Probe 4 was not run (every sandbox is private on GitHub Free).

**Main came in during the build.** SF-INSTALL-NOVICE-1 merged first and
moved the work-types schema to version 2. The new entry now has `"needs":
"none"` and no `measuredBy`: the bootstrap's `-Tools` choice cannot accept
it until the bootstrap writes the workflow (SF-ACTIONS-BOOTSTRAP-1). The
bootstrap now reads each tool need from the catalogue, so the line this
branch had added to the hand-kept list went away in the merge. The design
lines of sections 3a and 10 that named this host "to prove" now say which
probes passed.

**Left, each as its own item:** SF-ACTIONS-HOST-MERGE-1 (probe 4, the merge
call, the `mergeCall` value and its schema bump, a flow to Merged),
SF-ACTIONS-BOOTSTRAP-1 (the bootstrap writes the workflow and the module
copy), SF-ACTIONS-GALLERY-1 (install from the PowerShell Gallery later),
SF-ACTIONS-HOST-IDENTITY-1 (any workflow can write as
`github-actions[bot]`), SF-ACTIONS-HOST-EVENTS-1 (a finished CI run, a pull
request event and the schedule are not measured), SF-ONE-COORDINATOR-1 (the
role check still accepts two coordinators on).

**Independent review, round 1 (FIX FIRST on 66c34ff), and what was done.**

1. MUST FIX: with `-Lock comments`, a registry that could not be read or
   was refused let the run go on, so an unknown host read as "the GitHub
   Actions host is off" (hard rule 13). Fixed: `Get-SfCoordinatorHostProblem`
   gives Not known for a missing registry with either lock, and the run
   writes nothing, not even a claim. The old test that expected the job to
   wait for the owner with no registry was rewritten to the new rule, for
   three cases (no file, not JSON, a refused schema). Mutations F1 (the old
   rule back) and F1b (no registry goes on for both locks): caught.
2. MUST FIX: a `workflow_dispatch` on a job branch ran that branch's module
   copy with `issues: write` and no lock. Fixed: the job has the condition
   `github.event_name == 'schedule' || github.ref == format('refs/heads/{0}',
   github.event.repository.default_branch)` (a schedule has no event
   payload, and GitHub runs it only on the default branch). A new test
   holds the exact condition and that no step has its own. The design and
   the template's comments now say that the condition guards only a branch
   whose workflow file is unchanged, and SF-ACTIONS-HOST-IDENTITY-1 says
   that a run of a branch's workflow takes no lock and that a same-repository
   `pull_request` workflow can post as `github-actions[bot]`. Not measured
   in the sandbox: that the condition lets the other events through; it is
   in SF-ACTIONS-HOST-EVENTS-1's runs. Mutations F2 (no condition), F2b (the
   schedule not let through), F2c (the head ref compared), F2d (any branch
   passes): caught.
3. MUST FIX: the concurrency page limits its first-in-first-out order:
   "ordering is not guaranteed". The design now says so, and that each run
   reads the job fresh. The stale "None is measured in the sandbox yet" now
   names the probe runs, and says probe 4 is not run.
4. NOTE: the design and SF-ONE-COORDINATOR-1 now say to stop the routine
   and wait for its last run before the GitHub Actions coordinator goes on.
5. NOTE: SF-ACTIONS-HOST-MERGE-1 now says the merge proof reads
   `commits/<sha>/check-runs`, which needs `checks: read`.

Mutation checks of the fixes: 6 applied, 6 caught. In all: 45 applied, 45
caught.
