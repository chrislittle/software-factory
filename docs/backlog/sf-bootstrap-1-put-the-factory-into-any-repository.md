# SF-BOOTSTRAP-1: one command puts the factory into any repository, new or existing, with the tools its owner has

**DONE 2026-11-29.** PR: chore/bootstrap-proof-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-BOOTSTRAP-1** | 2026-11-29. **One command put the factory into an existing and a new sandbox repository, and a second run changed nothing.** |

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
(`BootstrapRun.Tests.ps1` now 31, `Bootstrap.Tests.ps1` 77, with the tests
the mutations below asked for.)

**Mutation checks: 46 applied, 46 caught.** Each mutation broke one rule,
ran its test file, and the file was put back (`git status` clean after each
batch). Four survived the first run, and each got a fix:

- labels compared without case: survived as an equivalent mutation
  (`-notcontains` already ignores case). The code now says so in a comment,
  and the mutation is `-cnotcontains`: caught.
- an accepted choice whose product is missing: the test read only `on`. It
  now reads `ownerAcceptsUnproven` too: caught.
- a backlog file already imported: no test. One added: caught.
- a stopped plan writes nothing: a stopped plan carries no labels, so the
  run's own check had no test. A test with a stopped plan that still lists
  labels and a pull request added: caught.

| Rule broken | Caught |
|---|---|
| Labels: only the missing ones; compared without case; worker labels only for builders that are on | yes (3) |
| Registry: product missing turns a type off; an accepted type with no product stays off and unaccepted; an accepted to-prove type is marked accepted; builders take the target's CI runners | yes (4) |
| Stops: a role with no usable choice; no gh; no commit; an unknown accepted type; the target's registry refused; the target's settings refused | yes (6) |
| Second run: the target's registry and settings are kept | yes (2) |
| README only with no backlog folder; an agent file is never written over | yes (2) |
| No second pull request while one is open; the bootstrap branch is not written over | yes (2) |
| The release workflow found | yes (1) |
| Import: skip job tickets; skip an issue already imported; skip a file already imported | yes (3) |
| Item format needs a state | yes (1) |
| CI: a CI result job is read, not added; complete needs every job; complete needs always(); several pull request workflows change none; an unreadable workflow changes none; the job needs every job; the job has if: always(); pull_request in a list; insert after the last line of the last job; CRLF kept | yes (10) |
| Write: refuse the default branch as the branch | yes (1) |
| Read: a cut-short tree is not known; 409 means no commit; issues exclude pull requests; the Copilot coding agent not-known on a failed read, and found only by its login | yes (5) |
| gh: a failed call throws; every page | yes (2) |
| Run: -PlanOnly writes nothing; a stopped plan writes nothing; no gh, no read; a failed label write opens no pull request | yes (4) |

**Filed for what is left:** SF-BOOTSTRAP-IMPORT-1 (the import pull
request), SF-BOOTSTRAP-ROUTINE-1 (read whether a routine can reach the
target), SF-BOOTSTRAP-CI-2 (two pull request workflows, unknown shapes, own
runners), SF-BOOTSTRAP-CI-WAKE-1 (the CI result job wakes the coordinator),
SF-BOOTSTRAP-AGENTS-1 (the agent definitions each tool reads),
SF-BOOTSTRAP-REMOVE-1 (removal). Still open from before: SF-SETTINGS-4 (the
lock issue, and the owner's values for spend limits, trusted sources and
risky paths) and SF-WORKTYPE-SCRIPTS-1 (the start, status and stop scripts;
the bootstrap does not write them yet).

**Still to do for this item:** the sandbox runs in "What it must prove", by
the coordinating session after review.

## Review round 1 (2026-11-29)

The independent review said FIX FIRST: 2 to fix, and notes.

- **MUST FIX 1: an added CI result job could fail on every pull request, or
  not run on some.** A job with its own `if:` is skipped on some pull
  requests, and CI result fails a skipped job; a `pull_request` trigger with
  a `branches`, `paths` (or `-ignore`) or `types` filter starts no run for
  some pull requests, the bootstrap's own among them; a working directory in
  the top-level `defaults` breaks the CI result step, which has no checkout.
  Fixed: the reader reads each one, and the plan stops as Not known, names
  the job or the filter, and says what the owner can do (add the job by
  hand, or change the workflow). `if: always()` and `types` with opened,
  synchronize and reopened do not stop it. Design section 13 says so. A job
  added to the CI later is filed as SF-CI-RESULT-NEEDS-1 (the merge proof
  reads the workflow on the head commit and the guard refuses), with a line
  in SF-MERGE-PROOF-1's "What it must prove".
- **MUST FIX 2: after a failed write the report said nothing was made.**
  Fixed: the run counts the labels it made, and `New-SfBootstrapPullRequest`
  fills a progress record (the step in progress, read or write, branch made,
  pull request made). The report names the step and whether it was a read or
  a write, gives "N of M labels", and says when the branch is there, or may
  be there (an error on the branch write can come after GitHub made it), and
  what to do. Tests: a pull request POST that fails after the labels; a
  branch write that fails; a read that fails inside the pull request step; a
  second label write that fails; and the progress record for a failure at
  each call.
- **Notes, done:** a tree read that fails with 404 or 502 throws and never
  says "no commit" (tests); `Invoke-SfGitHubRest -Path` takes only
  `repos/<owner>/<name>...` (tests); a new workflow goes to `ci.yml` or
  `factory-ci.yml` only when the name is free, and the plan stops when both
  are taken (test).

**Mutation checks of the review fixes: 21 applied, 21 caught** (each new
stop, each filter, `if: always()` and the default types allowed, the defaults
working directory, the CI stop stopping the plan, both names taken, the
progress record, the label count, read or write in the report, the branch
there or maybe there, the path pattern, and the non-409 tree failure).

**Still to prove (added):** whether GitHub refuses the bootstrap's change to
a workflow file when the gh token has no `workflow` scope. This is not
verified; the sandbox run decides it. Until then, such a refusal shows as a
refused write at the step "write the files".

## Review round 2 (2026-11-29)

- **MUST FIX: a trigger written on one line was planned as "add".**
  `pull_request: { paths: [...] }`, `pull_request: {types: [labeled]}` and
  `on: {pull_request: {...}}` hold filters the reader does not parse. Fixed:
  anything after `pull_request:` but a comment, or an `on:` line in braces,
  makes the trigger not read, and the plan stops as Not known and says to
  write the trigger as a block or add the CI result job by hand. Tests for
  each shape, and for a `pull_request:` line with only a comment (adds the
  job). **Mutations: 4 applied, 4 caught.**

## Security pass (2026-11-29)

- **MUST FIX: the bootstrap adopted any open pull request from
  `factory/bootstrap` by its branch name, and told the owner to merge it.**
  Anybody with write access could open one whose `.factory/settings.json`
  names them as a trusted source. Fixed: the reader also reads the account
  gh runs as (`GET user`, the one path outside `repos/` that
  `Invoke-SfGitHubRest` now takes), and for the open pull request its
  author, its commits, whether its one commit starts from a commit of the
  default branch (the compare of that parent with the default branch:
  "ahead" or "identical"; not verified, the sandbox run proves it), and its
  files with their text at its head. The plan vouches for it only when the
  author is the gh account, it has exactly one commit from the default
  branch, and its files are exactly the planned paths, added or modified,
  with exactly the planned text. Otherwise the plan stops, makes nothing,
  says in plain words that the bootstrap did not make it or it changed,
  gives each reason, and tells the owner to check it before any merge.
  Tests: another author, an author and an account that are not known, an
  extra commit, a commit that does not start from the default branch, an
  extra file, a missing file, a changed text, a removed file, files that
  could not be read, and an exact match (the merge is asked for).
- **NOTE: control characters.** Issue titles and backlog first lines lose
  every control and format character before the report prints them (test).

**Mutations of the security fixes: 13 applied, 13 caught** (the author
check, a login that is not known, one commit, the commit from the default
branch, no extra file, no missing file, the exact text, added or modified
only, the stop, the title clean-up, and in the reader: the compare decides
the parent, the parent is read only for one commit, the files are read at
the pull request's head).

## Done (2026-11-29)

Built and reviewed in pull request 17 ("Built so far" above). The sandbox runs,
by the coordinating session on 2026-11-29 (UTC), with
`-AcceptUnproven routines-coordinator,routine-decider,claude-cloud-builder`
(those were probed today but are still marked "to prove"):

| What it must prove | Result | Evidence |
|---|---|---|
| Into `factory-sandbox`, an existing project | PASS | 18 labels made; pull request 26 with 6 factory files only; the sandbox's own `CI result` job was read and kept (it needs every other job); `CI result`, `Lint` and `Pester tests` passed on both runs; merged at the checked commit. |
| Into `factory-sandbox-new`, an empty repository | PASS after one owner step | The empty repository stopped the plan with "has no commit" and the step to take (measured: the 409 answer is read right). After a one-line README commit, 18 labels and pull request 1 with 8 files, a new CI workflow among them; its `CI result` and `Factory files` jobs passed on that pull request; merged. Measured on the way: the owner's gh sign-in can write a workflow file. |
| A second run changes nothing | PASS | Before and after each merge: "every factory label is there", "the bootstrap adds no file", no second pull request. |
| Only Claude Code | PASS | With every `copilot` hidden from the tool check (two copies are installed: winget and a VS Code shim), only Claude work types were on. |
| Only GitHub Copilot | PASS | With `claude` hidden and the Copilot choices accepted, only Copilot work types, the Azure Functions coordinator and code scanning were on; the plan said plainly that jobs needing a security reviewer or the layer-2 scan wait for the owner. Without accepting code scanning it stopped, naming the release security scan. |
| Every later stage runs on the bootstrapped sandbox | carried by SF-FLOWS-1 | Both sandboxes now hold `.factory/` files. |

**Found on the way.**
- The tool check did not find the Copilot coding agent: it reads the REST
  assignees list, which does not list `copilot-swe-agent`; GitHub's suggested
  actors list does (measured 2026-11-29). New item
  SF-BOOTSTRAP-COPILOT-DETECT-1.
- Open issues are offered for import as backlog entries even when the target
  has a `docs/backlog` in the factory's format; leftover probe issues were
  closed before the run. SF-BOOTSTRAP-IMPORT-1 holds the import.
