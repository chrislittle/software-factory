# SF-ACTIONS-HOST-PR-1: the GitHub Actions coordinator workflow has read access to pull requests only, so it cannot open a job's pull request

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-2. Kind: design and code.

> **Open board** | Stage 1: pieces | 15 | **SF-ACTIONS-HOST-PR-1** | **On the GitHub Actions coordinator, a job whose review says SHIP can wait for the owner, because the workflow cannot open the pull request** |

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
