# SF-STRANGER-RUNS-1: on a public target, any comment from any account starts a coordinator run

**DONE 2026-12-24.** PR: fix/sf-stranger-runs-1-a-stranger-starts-no-run. Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-04, fixes 2 and 3). Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-STRANGER-RUNS-1** | 2026-12-24. **A stranger's comment, new issue or fork steps no job on the GitHub Actions host, and the readiness check reads the comment limit** |

## What it is

Every issue comment and issue event starts a coordinator run
(`src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml`,
`src/routines/README.md`). On a public target any GitHub account can
comment. On the GitHub Actions host each comment starts a run with
`issues: write`. On a cloud scheduled task each comment uses a run from the
owner's Claude plan. GitHub events over the hourly cap of a cloud scheduled
task are dropped (`docs/design.md` section 5, the Limits row, from Claude's
cloud scheduled tasks page). The GitHub Actions host has no hourly backstop
by default.

So a stranger who posts many comments can use the run allowance, and jobs
stand still. SF-SPEND-LIMIT-1 counts runs after they start. It does not stop
a stranger from starting them.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-04) asks for:

1. On a public target, the bootstrap's Your actions asks the owner to limit
   comments to collaborators, and `Test-SfFactoryReady` reads that setting.
2. On the GitHub Actions host, the job runs for an `issue_comment` event only
   when the comment's author is a trusted source or a collaborator.

## What it must prove

- The GitHub documentation page for the repository setting that limits
  interactions, read with the date, and the call that reads it.
- A Pester test of the readiness line: a public target with no limit is
  Missing; a failed read is Not known.
- An ActionsHost test of the new `issue_comment` condition, with a stranger's
  comment and a trusted source's comment, and a mutation check of each.

## Done (2026-12-24)

Not one page of docs.github.com was read in full: the build session could not
open that site. The facts come from GitHub's published descriptions (npm
packages) and from web search extracts, each named with its date in design
sections 13 and 14.5. So the first point of "What it must prove" is proven
from the REST description, not from the page.

What changed:

- **The condition.** The job of `factory-coordinator.yml` is skipped for a
  comment and for an opened issue of a stranger, and for a pull request from
  a fork. It runs for the association OWNER, MEMBER or COLLABORATOR, for an
  account in the list of the workflow, and for a bot.
- **The list.** The bootstrap writes the owners and the trusted sources that
  are persons. Why: GitHub can hide a private organization membership, and
  the owner's account carries every comment of the cloud workers.
- **A bot** is judged in the run: `Invoke-SfCoordinatorRun -CommentBot` steps
  no job when no trusted source of the settings file has that login. The owner
  adds the decider and the reviewer GitHub App after the install, so a list
  in the workflow would drop them.
- **Drift.** The readiness line Coordinator is Missing when the workflow does
  not name an account of the settings file, and when a target that is not
  private has a workflow with no such rule. Your actions says the same.
- **The comment limit.** Your actions asks the owner of a public target for
  it. `Test-SfFactoryReady` has the new line Comment limit. Both say that
  the limit ends after at most 6 months and must be set again.

Tests: `tests/unit/StrangerRuns.Tests.ps1` runs the condition with event
payloads (`tests/unit/_GitHubExpression.ps1` is the reader of the
expression), and drives the list, the plan, the limit line, its read and Your
actions. Cases were added to `Coordinator.Tests.ps1` and
`ActionsHost.Tests.ps1`.

Mutation checks: 41 applied, 41 caught. 12 on the condition and the workflow, 2 on
the bot check of the run, 11 on the list, the plan and the readiness compare,
16 on the limit line, its read and Your actions. One mutation survived at
first (only one of the two lists was tested for a missing account); the test
now takes an account out of each list.

What stays open:

- SF-STRANGER-RUNS-2: a finished CI run of a fork, the close of an own issue,
  an issue that a bot opens, and every comment on a target with a cloud
  scheduled task.
- SF-STRANGER-RUNS-SANDBOX-1: every sandbox proof, also whether a skipped run
  takes a place in the queue of 100.
- SF-ACTIONS-WORKFLOW-UPDATE-1 (open before): a target that has the older
  workflow does not get the new condition by itself. The readiness check and
  Your actions say so.
