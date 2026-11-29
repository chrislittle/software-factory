# SF-COORDINATOR-2: the coordinator opens the job's pull request when the review says SHIP

**DONE 2026-11-29.** PR: feat/sf-coordinator-2. Filed 2026-11-29 by SF-COORDINATOR-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-COORDINATOR-2** | 2026-11-29. **When the review says SHIP, the coordinator opens one pull request from the job branch, and the job waits at CI for the CI result** |

## What it is

Design section 5, the step table: at Review with the verdict SHIP, the
coordinator opens the pull request (or marks the draft ready) and the job
goes to CI. SF-COORDINATOR-1 built the run, and the step table gives the
action `open-pull-request`. The run had no write for it: the step stopped
with "The coordinator could not open the pull request. The step stopped.",
and the job waited for the owner.

This item builds the write in `src/SoftwareFactory/Private/external/`
(CLAUDE.md hard rule 2): a pull request from the job's branch
`factory/job-<issue>` (design section 4) to the default branch, with
`Closes #<issue>` in its text. A pull request that already exists for the
branch is not opened a second time (hard rule 3).

## What it must prove

- A Pester test with the boundary mocked: the action opens one pull request
  from `factory/job-<issue>` with `Closes #<issue>`.
- A kill-resume test: a run stopped after the pull request was opened and
  before the status write opens no second pull request.
- A pull request read that fails is Not known, and no pull request opens.
- In `factory-sandbox`: a job whose review said SHIP gets its pull request
  from a routine run (the proxy may refuse the write: the probe says).

## Done (2026-11-29)

**What changed.**

- Design section 5 first: a new part, "How the coordinator opens the pull
  request", a bullet in "How a step stays safe to run again", the run's
  read rule, the cloud scheduled task table and the App-token trap of
  section 14.5. README.md "What no coordinator does yet" says what is true.
- The boundary (`Private/external/CoordinatorGitHub.ps1`):
  `Read-SfCoordinatorDefaultBranch` reads the default branch fresh, and
  `New-SfCoordinatorPullRequest` makes one POST to exactly
  `repos/<owner>/<repo>/pulls` with title, head, base and body. The POST is
  not on the retry list (`Test-SfGitHubCallRetrySafe`), so it is made once.
  GitHub's "Create a pull request" page was read on 2026-11-29.
- The pure parts (`Private/coordinator/CoordinatorJob.ps1`):
  `New-SfJobPullRequestText` gives the job ticket's title (or "Job #<n>")
  and a fixed text: `Closes #<n>` and one plain line, with no text from the
  job ticket and no line a record reader takes as a record.
  `Test-SfOpenedPullRequestsListed` checks that a list holds every pull
  request the run opened. The reader gives the job ticket's title.
- The run (`Private/coordinator/CoordinatorRun.ps1`): the
  `open-pull-request` action. After a failed or lost POST it reads the list
  of the branch's pull requests again and never posts a second time in the
  run. An open pull request there counts as opened; none makes the job wait
  for the owner; a list that fails or shows two open pull requests is Not
  known, with its own words. The run keeps each number it opened, and a
  later read in the run that does not list it stops the run for the job
  ("Not known: GitHub did not list the pull request that this run opened.").
- What the design wants for a merged or closed pull request: the step table
  already makes the job wait for the owner with that state, and the
  coordinator never reopens it or opens one beside it. Tests now prove that
  no POST is made.
- The step order stays labels, then the pull request, then the status (design
  section 5). So there is no stop "after the POST and before the labels":
  the stop points are each label write, the POST, a lost answer of the POST,
  and the status write. Each has a kill-resume test.

**Sandbox measurement (factory-sandbox, 2026-11-29).** From the owner's PC,
with the factory's own boundary calls: issue 42 and branch `factory/job-42`
with one commit. `New-SfCoordinatorPullRequest` opened pull request 43
(head `factory/job-42`, base `main`, not a draft, the fixed text). The list
read right after it listed the pull request. A second POST got HTTP 422,
"A pull request already exists", after 1 call. After the pull request was
closed, the reader gave it as closed. The probe used 2 CI runs (the push of
the branch and the pull request); issue 42 and pull request 43 are closed.
The run from a cloud scheduled task was not made: the sandbox coordinator
copy is old (SF-PR-OPEN-ROUTINE-1).

**Tests** (`tests/unit/Coordinator.Tests.ps1`, now 297): one pull request
from `factory/job-7` to the default branch with the exact path and the four
body fields; the base read fresh; a failed default branch read posts
nothing; a second and third run open no second one; CI with no pull request
opens it; merged and closed pull requests at Review and CI get no POST; a
refused POST is made once, then the list is read, and the owner wait; the
next run after the owner clears it opens it; a lost answer finds the pull
request and goes on; a lost answer with a failed list read, and a list with
two open pull requests, are Not known; a closed pull request in the list
read again does not count; a failed pull request read opens nothing; a pull
request listed late across runs stays one (GitHub's measured 422 is in the
model of GitHub); within one run, a pull request not listed stops the run
with no second POST even where GitHub would take one; the text; the
boundary; the listed check. The flow kill-resume test from Ready to CI now
has the coordinator open the pull request: 20 stop points with the lock, 14
with no lock, and 2 lives with a lost POST answer, each ending with exactly
one pull request. The old test that expected the throw is rewritten to the
new rule.

**Mutation checks: 18 applied, 18 caught** (each run with a 15 minute
limit, the file restored in a finally, `git status` clean after): no list
read after a failed POST; the POST made a second time; a closed pull
request counted as opened; two open pull requests not Not known; the opened
pull request not checked in the read; a failed list read counted as listed;
the opened number not kept; the base always `main`; no `Closes` line; no
title fallback; the head with an owner prefix; the Not known words never
used; no check of the answer's number; the pull request words replaced by
the comment words; an empty default branch accepted; the pull request POST
on the retry list; the title not trimmed; the title from the read not used.

**Found on the way, filed:**

- SF-PR-OPEN-ROUTINE-1: nobody has measured that the cloud scheduled task's
  proxy lets the POST through; the sandbox run from a cloud scheduled task
  waits for a fresh coordinator copy.
- SF-ACTIONS-HOST-PR-1: the GitHub Actions coordinator workflow has
  `pull-requests: read` and writes with `GITHUB_TOKEN`, so its POST can be
  refused, or its pull request's CI runs can wait for an approval.
- SF-REST-POST-PATHS-1 now names the coordinator's POST path in its list.
