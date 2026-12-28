# SF-ACTIONS-HOST-PR-1: the GitHub Actions coordinator workflow has read access to pull requests only, so it cannot open a job's pull request

**DONE 2026-12-28.** PR: fix/sf-actions-host-pr-1-the-coordinator-opens-the-pull-request.

Filed 2026-11-29 by SF-COORDINATOR-2. Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-ACTIONS-HOST-PR-1** | 2026-12-28. **A Claude cloud builder opens the job's pull request after its push, and on the GitHub Actions host a job with no pull request waits for the owner with the steps** |

## What it is

SF-COORDINATOR-2 made the coordinator open the job's pull request when the
review says SHIP (design section 5). The GitHub Actions coordinator workflow
that the bootstrap writes
(`src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml`) asks for
`pull-requests: read` and writes with `GITHUB_TOKEN`.

Two facts make the pull request fail or stall on that host. Neither is
measured:

- With `pull-requests: read`, GitHub can refuse the POST. The job then waits
  for the owner at CI with "The coordinator could not open the pull
  request." GitHub's "Create a pull request" page (read 2026-11-29) names no
  fine-grained permission for the call.
- A pull request that a workflow opens with `GITHUB_TOKEN` gets workflow runs
  that wait for an approval by a person with write access (design section
  14.5, the App-token trap). The job would then wait at CI with no
  `CI result`.

Design section 14.5 already says the way out: a GitHub App installation
token, or a CI start by a dispatch. A change to the workflow's permissions is
a CI change and a risky path (AGENTS.md section 5).

## What it must prove

- A sandbox probe in `factory-sandbox` with the GitHub Actions coordinator:
  what GitHub answers to the POST with the template's permissions.
- The decision, in design section 14.5: which token opens the pull request,
  and how its CI runs start without an approval.
- A test that the template asks for the permission the decision needs, and
  no wider one.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).

## Findings (2026-12-28), nothing is built

A session read the sources and the code, and then stopped. The design is not
changed yet. The text below is a proposal, not a decision.

**What GitHub's pages say.** Read 2026-12-28 from the page sources in GitHub's
public `github/docs` repository, because docs.github.com was not reachable.

- GITHUB_TOKEN (https://docs.github.com/en/actions/concepts/security/github_token):
  a pull request that a workflow creates or updates with `GITHUB_TOKEN` makes
  `pull_request` runs "in an **approval-required** state". A user with write
  access starts them. To run with no approval, the page names a GitHub App
  installation access token or a personal access token.
- GitHub Actions settings of a repository
  (https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository):
  in a new repository of a personal account, workflows "are not allowed to
  create or approve pull requests" by default. The setting is "Allow GitHub
  Actions to create and approve pull requests". So `pull-requests: write` in
  the template is not enough: the owner must also change this setting.
- The permission data of GitHub's pages gives "Create a pull request" the
  repository permission Pull requests, write. This corrects "names no
  fine-grained permission" above.
- The REST call that approves a run is described only for a pull request
  from a public fork of a first time contributor.

**What the guard accepts** (`Get-SfCiRunFinding`). Every workflow run of the
CI workflow on the head commit must be completed with success. The event of
the run does not count. So a CI start by `workflow_dispatch` is not
sufficient: the run that waits for an approval stays on the same commit, and
the guard refuses. The status that GitHub gives such a run is not measured.
Each status but completed with success refuses.

**The options.**

1. `GITHUB_TOKEN` with `pull-requests: write`, and a dispatch of the CI. Not
   sound: see the guard, above. The owner must approve the runs of each job.
2. A GitHub App token in the coordinator: a new App, or a new use of the key
   of the merge GitHub App. It needs the owner's hands and the owner's scan.
3. The builder opens the pull request after its push, with the GitHub access
   of its own session. The coordinator keeps `pull-requests: read`.

**Recommendation: option 3.** It needs no new App, no key, no wider permission
and no step of the owner. The evidence:

- Measured 2026-11-29 in `factory-sandbox` (SF-CLOUD-BUILDER-1): a Claude
  cloud builder opened pull request 16 through the REST interface. `CI result`
  passed on the push run and on the pull request run.
- The step table takes an open pull request at Review with SHIP, and moves
  the job to CI with no POST (`Get-SfNextStep`).

**What option 3 must change or check.**

- Design section 5 says "The coordinator opens the pull request, not the
  builder." The design changes first.
- `src/routines/cloud-worker.prompt.md` and the agent definition `builder.md`
  say never to open a pull request. Both are risky paths.
- When no pull request is open at SHIP on this host, the coordinator makes no
  POST. The job waits for the owner with a reason that says what to do. This
  changed step needs a kill-resume test.
- A fix round finds the pull request open and opens no second one.
- The pull request is open before the review. Its text must tell the owner
  not to merge it by hand.
- Not checked: the PC builders, and the Copilot cloud agent, which opens a
  draft pull request.

**Not measured:** that a pull request of a cloud builder starts the CI with no
approval in the public sandbox. This needs its own open item with the steps.

## Done (2026-12-28)

Option 3 is decided and built. The decision is in design section 14.5, Who
opens the job's pull request: decided by the session, and the owner can reverse
it. No GitHub App, key, permission or repository setting changed. The guard did
not change.

**What changed.**

- `Open-SfJobPullRequest`, a public command. A Claude cloud builder runs it one
  time after its push. It writes nothing unless its start record is a running,
  unedited builder start record of the coordinator on that job ticket. That
  check is one function with `Get-SfWorkerJobText`
  (`Get-SfWorkerStartRecordRead`). With an open pull request it writes nothing.
  With a merged or closed one, or a read that is Not known, it writes nothing
  and says so. With none it makes one POST.
- `Invoke-SfJobPullRequestPost`: the one POST, and the read of the list after an
  error. The coordinator and the command both use it.
- The text of the pull request says who opened it, and says not to merge it by
  hand.
- The cloud worker prompt runs the command after the push, in every round. The
  builder definition opens a pull request only with the command that the prompt
  names.
- The step table has the input `opensPullRequest`. On the GitHub Actions host it
  is `$false`: a job at Review with a SHIP, or at CI, that has no pull request
  waits for the owner, with no POST. A missing input is Not known and opens none.
- The template of the coordinator workflow keeps its four permissions, and a
  comment says why pull requests are only read.

**What a trace of the readers found.** The step table reads the pull request at
Review, at CI and at a merge only. An open one at Building, and at Review before
the verdict, moves no job. The event filter of the coordinator workflow takes a
pull request from a branch of the repository, whoever its author is. The app and
the snapshot show each pull request that says `Closes #<n>`, in every state of
the job. So the owner's reason asks for that line.

**The probe of "What it must prove".** What GitHub answers to the POST with the
template's permissions is not measured, and the factory no longer makes that
POST. It is an optional step of SF-ACTIONS-HOST-PR-SANDBOX-1.

**Tests.** `tests/unit/JobPullRequest.Tests.ps1` is new (32 tests): the
refusals, the reads that fail, the one POST, and a stop before and after it. In
`StepTable.Tests.ps1` and `Coordinator.Tests.ps1`: the wait on the GitHub
Actions host, a stop before each write of it, the owner's pull request after it,
an open pull request at Building and at Review, and a fix round. The lives of
the GitHub Actions host in "kill and resume from Building to CI" changed on
purpose: the builder opens the pull request, so each has one write less.
`ActionsHost.Tests.ps1` holds the template and the written text to the four
permissions, with none in a job. `CloudWorkerRoutine.Tests.ps1` and
`WorkerJobText.Tests.ps1` hold the prompt and the builder definition.

**Mutation checks:** 54 applied, 54 caught. Two of them first survived, because the
change did not break the rule: `-and` and `-or` have one precedence in
PowerShell. The correct change was caught by both commands' tests.

**What is left, each its own item:**

- SF-ACTIONS-HOST-PR-SANDBOX-1: the sandbox run. Nothing here is measured in a
  cloud session.
- SF-ACTIONS-HOST-PR-BUILDERS-1: a job of a PC builder waits for the owner on
  this host.
- The CI of a cloud builder's pull request now runs before the review.
  SF-COPILOT-CI-APPROVAL-1 has a note.

**The independent review** said SHIP with three notes. The prompt told a builder
with nothing to push not to run the command. After a builder that stopped
between its push and the command, no builder opened the pull request. The prompt
now runs it in every round, and a test holds the sentence. The draft path of
SF-STEP-DRAFT-PR-1 gave the coordinator of every host a write that this host
does not have. That item and the design now say so. The third note is the
sandbox run, SF-ACTIONS-HOST-PR-SANDBOX-1.
