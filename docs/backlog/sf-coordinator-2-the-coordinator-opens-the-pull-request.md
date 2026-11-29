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

**Tests** (`tests/unit/Coordinator.Tests.ps1`, 297 at the first build, 303 after review round 1): one pull request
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

**Review round 1 (verdict FIX FIRST at 3096a88), and what was done.**

- MUST FIX: no test failed when the job ticket's title went into the
  pull request text. Fixed: the tests assert the exact fixed text, also
  for a hostile title with a verdict line, an HTML comment, a claim line,
  a worker start line and a release line. The title is now one clean line:
  each control character (line breaks too) becomes a space, each run of
  white space one space, and it is cut to 200 characters, the factory's
  own limit (GitHub's limit is not verified). Tests: the pure text test and
  a run with a hostile job ticket title.
- Note 1: after no answer, a 5xx or an answer with no number, a list that
  does not show the pull request was read as a refusal. Fixed: only a 4xx
  answer is a refusal ("The coordinator could not open the pull request.").
  Any other failure is Not known ("Not known: GitHub did not answer the call
  that opens the pull request, and the list does not show a pull request
  yet."). The model of GitHub now answers a failed call with a chosen
  status. Tests: 422 is a refusal; 500 and 502 are Not known; a lost answer
  with a list that does not show the pull request yet is Not known.
- Note 2: `Select-SfJobPullRequest` left out an open pull request from the
  job branch to another base, so the coordinator opened a second one beside
  it. Fixed: such a pull request is Not known, and the job waits for the
  owner. A merged or closed one to another base is still not the job's.
  Design section 5 (How the coordinator reads a job) says so. Tests: an open
  pull request to `develop` gets no POST; a closed one to `develop` does not
  stop the open.
- Note 3, kept as the design says: a job ticket at CI opens its pull request
  with no check of a SHIP. Only the coordinator sets `factory:ci` in normal
  work; a person who sets it by hand gets a pull request, and the guard
  still checks the review before any merge. Design section 5 now says it.
- Note 4, not changed: the default branch is read once more for the pull
  request. The settings read (`Read-SfCoordinatorTargetFile`) reads it but
  does not give it back, and sharing it changes that read's contract and
  its tests. One more GET for each pull request opened is small, and it is
  a fresh read.
- Main merged in (SF-ROUTINE-PWSH-1).

**Mutation checks of the round: 11 applied, 11 caught:** the title in the
text (the reviewer's mutation); control characters kept; white space not
made one space; no cut; a cut at 201; every failure a refusal; no failure a
refusal; a 5xx as a refusal; the second Not known sentence not mapped; an
open pull request to another base left out; a closed one to another base
Not known. In all, 29 applied, 29 caught.
- The full suite after the merge of main found one old test in
  `tests/unit/JobReader.Tests.ps1` that held the old rule ("a pull request
  to another base is left out"). It is rewritten to the new rule with a
  comment: an open one to another base is Not known; a merged or closed one
  to another base is still left out. A push of the branch went before that
  failure was read; the fix is the next commit.
