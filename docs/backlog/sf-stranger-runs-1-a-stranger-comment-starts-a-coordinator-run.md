# SF-STRANGER-RUNS-1: on a public target, any comment from any account starts a coordinator run

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-04, fixes 2 and 3). Kind: design and code.

> **Open board** | Stage 1: pieces | 50 | **SF-STRANGER-RUNS-1** | **A stranger can use the hourly run allowance with comments on a public target, and later events are dropped** |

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
