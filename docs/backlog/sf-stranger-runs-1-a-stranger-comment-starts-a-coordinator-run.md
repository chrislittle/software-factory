# SF-STRANGER-RUNS-1: on a public target, any comment from any account starts a coordinator run

**DONE 2026-12-24.** PR: fix/sf-stranger-runs-1-a-stranger-starts-no-run. Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-04, fixes 2 and 3). Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-STRANGER-RUNS-1** | 2026-12-24. **On the GitHub Actions host, a stranger's comment, new issue or fork pull request event steps no job, and the readiness check reads the comment limit; a fork's finished CI run is still open** |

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
sections 13 and 14.5. Another session of this work read the pages on
2026-12-24, and design sections 13 and 14.5 cite them that way. The page of
the read is https://docs.github.com/en/rest/interactions/repos.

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
  an issue that a bot opens, a label from an issue template, and every comment
  on a target with a cloud scheduled task.
- SF-STRANGER-RUNS-SANDBOX-1: every sandbox proof, also whether a skipped run
  takes a place in the queue of 100.
- SF-ACTIONS-WORKFLOW-UPDATE-1 (open before): a target that has the older
  workflow does not get the new condition by itself. The readiness check and
  Your actions say so.

### The independent review (2026-12-24, at 1e38cfb): 3 to fix, 4 notes

1. The sentence about an account missing from the list said that its comment
   can start no run. That is false for an account that GitHub shows as OWNER,
   MEMBER or COLLABORATOR. Fixed in the sentence and in the user guide. A new
   test runs the condition for that account with five associations.
2. The board line and the comment in the workflow template claimed too much:
   the finished CI run of a fork's pull request still starts a run. Fixed
   there, and in design section 14.5, the architecture document and the
   header of the test file.
3. SF-STRANGER-RUNS-2 and design section 14.5 did not name an issue template
   that sets a label. Added as way 5.
4. The bootstrap could add the new workflow beside a module copy that possibly
   does not take `-CommentBot`, and then each run fails. Fixed: with a copy
   that is changed, newer than the clone, not in its history or not known, it does not write the workflow,
   and Your actions says why.
5. Your actions did not say that nobody measured whether the factory's GitHub
   Apps can comment under the limit. Fixed.
6. `comment.user.type` is optional. Named in design section 14.5 and in
   SF-STRANGER-RUNS-SANDBOX-1.
7. Whether a skipped run takes a place in the queue of 100 is not proven. The
   design and SF-STRANGER-RUNS-SANDBOX-1 say so. They now also say what
   follows if it does: a flood of comments can cancel real events.

Mutation checks of this round: 11 applied, 11 caught (8 on the held workflow, 2
on the two sentences, 1 on the condition for an opened issue).

### The re-check (2026-12-24, at d20c6f7): 1 to fix, 1 note

1. The line of Your actions about the held workflow said that the module copy
   is possibly too old. That is false for a copy newer than the factory clone.
   It also advised to remove the copy, which could stop a Copilot start that
   uses it. Fixed: the line says that the bootstrap cannot tell whether the
   copy can run the workflow, and points to the line about the copy. The
   advice to remove it is gone. The test compares both lines for six cases:
   changed, newer, not in the history, and three that are not known.
2. The design gave only "older" as the reason. Corrected.

Mutation checks of this round: 5 applied, 5 caught (2 on the new words, 3 on
the line about the copy that they point to).

### The second re-check and the security pass (2026-12-24, at 5872063)

- The second re-check said SHIP, with nothing to fix.
- The security pass said CLEAN, with 2 notes. Note 1: an account that the
  owner takes out of the settings file stays in the list of the workflow.
  Filed as way 6 of SF-STRANGER-RUNS-2. Note 2: the finished CI run of a fork
  still starts a run. It is way 1 of that item.
- After the merge of main, CI failed: the new gate of the agent guide
  (SF-AGENT-GUIDE-RISKY-PATH-1) holds a list of the rules of the guide, and
  this branch adds one: an agent never sets the limit. The rule is on the list
  now, so a change that takes it out of the guide fails.
