# SF-ACTIONS-HOST-PRT-POLICY-1: a public target can block the pull request event of the GitHub Actions coordinator

**OPEN.** Filed 2026-12-17 from the GitHub changelog. Kind: probe, then design.

> **Open board** | Stage 1: pieces | 18 | **SF-ACTIONS-HOST-PRT-POLICY-1** | **The coordinator no longer uses the pull request event that GitHub blocks in a public target; no sandbox run shows yet that each job still goes on** |

## What is wrong

The coordinator workflow of the GitHub Actions host starts on
`pull_request_target` when a pull request opens, gets a new commit or
closes (design section 14.5; the template
`src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml`).

Since 2026-12-02, GitHub Actions blocks `pull_request_target` workflows by
default in "affected public repositories", unless a GitHub Actions event
policy allows them. Private and internal repositories are not affected. The
change applies to GitHub Free, GitHub Team and GitHub Enterprise Cloud. A
blocked run shows in Policy insights. An event policy can allow the event
for named workflow files only
(https://blog.github.com/changelog/2026-12-02-github-actions-will-block-pull-request-target-by-default-in-affected-public-repo/,
read 2026-12-17; the policy pages are
https://docs.github.com/actions/reference/security/securely-using-pull_request_target#default-policy-for-pull_request_target
and
https://docs.github.com/actions/how-tos/administer/control-workflow-execution,
not read yet).

The first end-to-end run uses the GitHub Actions coordinator in
`factory-sandbox-public`, which is public (SF-FIRST-RUN-SANDBOX-1). If GitHub
blocks the event there, a new commit on a job branch and a closed pull
request start no coordinator run. The job then moves only at the next
issue event, finished CI run or `workflow_dispatch`. Whether
`factory-sandbox-public` is an "affected" repository is not verified: the
changelog does not say which public repositories are affected.

The design does not say this. The bootstrap does not write an event policy,
and the readiness check does not look for one.

## What to do

1. Read the two policy pages above, with the date.
2. In `factory-sandbox-public`, open and close a pull request with the
   coordinator workflow installed. Record whether a run starts, or whether
   Policy insights shows a blocked run.
3. If GitHub blocks it, the owner chooses one of these (design section 12,
   a change to what starts by itself):
   - an event policy that allows `pull_request_target` for
     `.github/workflows/factory-coordinator.yml` only. The workflow checks
     out no pull request code (design section 14.5), which is the condition
     GitHub gives;
   - no `pull_request_target` trigger. A finished CI run (`workflow_run`)
     and the issue events then must carry each pull request step.
4. Write the choice into design section 14.5 first, then the bootstrap, the
   readiness check and the user guide.

## Measured 2026-12-30: GitHub blocks the event

The owner merged the bootstrap pull request in `factory-sandbox-public`. The
`closed` event of that pull request started run 52828599942. It ended with
`startup_failure` and had no job. The page of the run says: "GitHub restricts
`pull_request_target` on public repositories by default. To allow the event
trigger, configure an Actions policy." The repository had no Actions policy
(`GET repos/<owner>/<repo>/actions/policies`, total_count 0).

So step 2 is done for `closed`. The events `opened` and `synchronize` are not
measured. The pull request of this run came from a branch of the repository
itself, not from a fork.

The finished CI run on main then started run 52828728085 (`workflow_run`). It
passed, and its intake made the job ticket of the one open item.

The policy pages, read 2026-12-30
(https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target
and
https://docs.github.com/en/actions/how-tos/administer/control-workflow-execution):

- The owner makes a policy under Settings, Actions, Policies. It can name one
  workflow file and the events that it allows.
- GitHub recommends a safer event where that is possible.

**Recommended: the second choice of step 3, no `pull_request_target`
trigger.** Each public target then works with no change to a security setting,
and no blocked run shows as a failure. The events that must carry the job are
the end record of a worker (a comment), a finished CI run, and the issue
events. Before the build, trace each pull request event to one of these. One
case to trace is a pull request with a merge conflict, which can have no CI
run (not verified). The owner's answer is below.

## Built 2026-12-30

The owner chose to remove the trigger, because it is the more secure choice.
The coordinator workflow starts on issue events, comments, a finished CI run
and `workflow_dispatch`, on public and private targets. Design section 14.5
(No pull request event starts it) says what carries each step. The trace of
the build and an independent review found no step that only this event
started. A pull request that a person closes with no merge now shows on the
job ticket at the next event of that job or the next finished CI run.

A target that has the old workflow file keeps it until its owner updates it
(SF-ACTIONS-WORKFLOW-UPDATE-1). The public sandbox gets the new file by a
pull request.

## What it must prove

- A sandbox run in `factory-sandbox-public` with the run id: a pull request
  event starts the coordinator workflow from the default branch, or Policy
  insights records the block.
  Done 2026-12-30: run 52828599942 was blocked.
- After the fix, a pull request opened, synchronized and closed there starts
  no coordinator run and shows no failed run. The job goes on from the end
  record and the finished CI run, with the run ids in the design. Not done.
- A test of the workflow that the bootstrap writes, with a mutation check.
  Done: `tests/unit/ActionsHost.Tests.ps1`.
