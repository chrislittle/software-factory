# SF-ACTIONS-HOST-PR-1: the GitHub Actions coordinator workflow has read access to pull requests only, so it cannot open a job's pull request

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-2. Kind: design and code.

> **Open board** | Stage 1: pieces | 47 | **SF-ACTIONS-HOST-PR-1** | **On the GitHub Actions coordinator, a job whose review says SHIP can wait for the owner, because the workflow cannot open the pull request** |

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
