# SF-BOOTSTRAP-1: one command puts the factory into any repository, new or existing, with the tools its owner has

**OPEN.** Filed 2026-11-29 by SF-WORDS-1. Kind: code and sandbox run.

> **Open board** | Stage 1: pieces | 2 | **SF-BOOTSTRAP-1** | **The factory cannot yet be put into a repository without hand edits** |

## What it is

Design rule 10 and section 13. The factory is for any project and any set of
tools. `tools/Install-SfFactory.ps1 -Repository <owner>/<name>` reads the
target, reads the tools on the PC it runs on and asks GitHub about the
target, checks that every role has a tool (design section 3a), makes the
missing factory labels, and opens one pull request in the target with
`.factory/settings.json`, `.factory/work-types.json`, the backlog README when
the target has none, the agent definitions for the work types that are on, and
a `CI result` job. It lists the owner's steps in Your actions: the factory's
GitHub App, the Claude GitHub App and the routine connection when a Claude
choice is on, the PC work types, and the import of an existing backlog. It is
safe to run again, never pushes to `main`, never deletes or rewrites the
target's own files, and starts no worker.

It needs the schemas `target-settings` (SF-SETTINGS-1) and `work-types`
(SF-REGISTRY-1).

## What it must prove

- Pester tests of the pure parts with no external call: the plan of what to
  add, from what the target holds (new project, existing project, a second
  run); the tool check (only Claude Code, only GitHub Copilot, both, none);
  the role check (coordinator, decider, a builder, a reviewer, the release
  security scan: each missing role stops the run and is named; a "to prove"
  choice does not count as on unless the owner set it on, and then the
  bootstrap says it is unproven); the `CI result` job added to an existing
  workflow and to none. A mutation for each rule.
- Your actions lists the factory's GitHub App with its exact steps and the
  permissions design section 5 needs, and the coordinator does not merge on
  the target until the App is installed.
- An existing backlog in another format (a set of issues, and a folder of
  files in another format): the bootstrap lists every entry; after the
  owner's approval, one import pull request writes one item file per entry
  in the factory's format, with a link back to the source; intake then sorts
  each. When the backlog is GitHub issues, each original issue becomes the
  job ticket, and no second issue is made. A second run imports nothing
  twice.
- Probes, to prove (design section 13, hard rule 14): how the bootstrap reads
  from GitHub that the Copilot coding agent is on for the target, and that a
  Claude routine can reach the target; the exact steps to install the Claude
  GitHub App and to approve the routine's connection. Each is written here
  with its documentation page and the date read, or the sandbox measurement.
- Into `factory-sandbox` (an existing project): its code, CI and items stay as
  they were, its CI passes on the bootstrap pull request, and the bootstrap
  pull request holds only factory files and the `CI result` job.
- Into `factory-sandbox-new` (an empty repository): the pull request makes a
  working factory layout, and its CI passes.
- A second run on each changes nothing and opens no second pull request.
- A run with only Claude Code, and one with only GitHub Copilot, each set on
  only the work types of that tool. Each run has a tool for every role, or
  stops and says which role has no tool.
- Every later stage of design section 10 runs on the sandbox the bootstrap
  made.
## Built so far (2026-11-28)

Branch `feat/sf-bootstrap-1-install`. The item stays OPEN until the sandbox
runs into `factory-sandbox` and `factory-sandbox-new` pass; the coordinating
session runs them after review. No real repository was touched.

**What was built.**

- The plan, pure (`src/SoftwareFactory/Private/bootstrap/`): from what the
  target holds and the tools found, `New-SfBootstrapPlan` gives the labels to
  make (only missing ones, compared without case; never a delete or a
  rename), the files of ONE pull request, the CI result change, the import
  list and Your actions. A second run against a target that has everything
  plans nothing.
  - `.factory/work-types.json` comes from a catalogue
    (`src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json`,
    accepted by the registry reader, with no choice accepted for the owner).
    A work type whose product is missing is off. The owner sets a to-prove
    choice on with `-AcceptUnproven <key>`; a choice whose product is missing
    stays off and a note says so. `Test-SfRegistryRoles` decides the stop: a
    role with no usable choice stops the plan and names the role and its
    tools. The target's own registry, when it has one, is read and kept.
  - `.factory/settings.json` is accepted by `Read-SfTargetSettings`: CI
    runners from the workflows' `runs-on`, the release workflow when one is
    named `release*`, and the safe values for the rest (every spend limit 0,
    the owner presses merge, no trusted source, `.github/**` and
    `.factory/**` as security-pass paths). Your actions lists each one.
    The lock issue is asked of the owner through
    `Get-SfCoordinatorSettingsProblem`; making it stays in SF-SETTINGS-4.
  - `docs/backlog/README.md` when the target has no `docs/backlog` folder
    (design section 13 now says so: a backlog of issues has no folder).
  - Agent definitions (builder, reviewer, security reviewer) for the work
    types that are on: `.claude/agents/factory-<role>.md` for Claude Code,
    `.github/agents/factory-<role>.agent.md` for Copilot CLI (to prove,
    SF-BOOTSTRAP-AGENTS-1). A file the target has is never written over.
  - The CI result job (`CiWorkflow.ps1`): a reader of the workflow shapes
    GitHub uses (no YAML module), which keeps every line of the target's file,
    its line ending and its indent. The job needs every other job, runs with
    `if: always()`, and runs the same script as the factory's own CI result
    job (a test holds the two to one text, and the checkout pin to the same
    commit). A job named `CI result` that is there is read, never changed:
    complete only with every need and `if: always()`. Two pull request
    workflows, or a workflow it cannot read, change no workflow
    (SF-BOOTSTRAP-CI-2). No pull request workflow: a new small workflow.
  - The import list: files in `docs/backlog` not in the factory's format,
    and open issues with no `factory:` label, less those an item file names
    in `> **Imported from** | <source> |`. The import itself is
    SF-BOOTSTRAP-IMPORT-1.
  - Stops: no `gh`; a target with no commit (a pull request needs one); a
    target registry or settings file that its reader refuses; an unknown
    `-AcceptUnproven` key. A stopped plan makes nothing.
  - No second pull request while the bootstrap pull request is open, or
    while the branch `factory/bootstrap` is there.
- The external part (`src/SoftwareFactory/Private/external/`):
  `Invoke-SfGitHubRest` (gh api, REST only, GET and POST only, every page
  with `--paginate --slurp`, a failed call throws with its HTTP status);
  `Read-SfBootstrapTarget`, `Get-SfCopilotCodingAgentState` (the assignees
  list: to prove), `Get-SfLocalTools`, `New-SfGitHubLabel`, and
  `New-SfBootstrapPullRequest` (one commit on a new branch from the head of
  the default branch through the git data interface, then one pull request;
  it refuses the default branch as the branch).
- `Invoke-SfBootstrap` (public) and `tools/Install-SfFactory.ps1
  -Repository <owner>/<name> [-AcceptUnproven <key>...] [-PlanOnly]`: tools,
  read, plan, then labels and the pull request; a failed label write opens
  no pull request and the report says what failed. No keyboard prompt.

**Sources** (read 2026-11-28): registering and installing a GitHub App
(https://docs.github.com/en/apps/creating-github-apps/registering-a-github-app/registering-a-github-app,
https://docs.github.com/en/apps/using-github-apps/installing-your-own-github-app);
create a tree takes `content` (https://docs.github.com/en/rest/git/trees#create-a-tree);
create a reference (https://docs.github.com/en/rest/git/refs#create-a-reference);
the Claude GitHub App (https://code.claude.com/docs/en/github-actions);
`gh api --help` (gh 2.98.0). The labels page does not say which App
permission a label write needs: Issues stays "to prove". Not verified until
the sandbox run: the answer for the tree of a repository with no commit (read
as HTTP 409), and the Copilot coding agent in the assignees list.

**Tests.** `tests/unit/Bootstrap.Tests.ps1` (76): a new repository, an
existing repository with CI and its own backlog, an existing CI result job
(complete, a need missing, no `always()`), a second run (new and existing),
an open bootstrap pull request and a branch in the way, only Claude Code,
only GitHub Copilot (with and without accepted choices), no builder at all,
the trigger shapes, CRLF and indent, the generated CI result job lifted and
run with success, failure, cancelled, skipped, an empty result and no
results, the settings file and registry checked by their readers and
schemas. `tests/unit/BootstrapRun.Tests.ps1` (30): the calls the boundary
makes (mocked `gh` and `Invoke-SfGitHubRest`), the run with `-PlanOnly`, a
stop, no `gh`, a failed read, a failed label write, a second run, and the
tool's parameters and calls.
