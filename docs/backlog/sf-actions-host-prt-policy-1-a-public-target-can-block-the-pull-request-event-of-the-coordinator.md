# SF-ACTIONS-HOST-PRT-POLICY-1: a public target can block the pull request event of the GitHub Actions coordinator

**OPEN.** Filed 2026-12-17 from the GitHub changelog. Kind: probe, then design.

> **Open board** | Stage 1: pieces | 18 | **SF-ACTIONS-HOST-PRT-POLICY-1** | **GitHub can block the pull request event of the coordinator workflow in a public target, such as the public sandbox of the first run** |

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

## What it must prove

- A sandbox run in `factory-sandbox-public` with the run id: a pull request
  event starts the coordinator workflow from the default branch, or Policy
  insights records the block.
- After the fix, a pull request opened, synchronized and closed each start
  one coordinator run there, with the run ids in the design.
- A test of the bootstrap or the readiness check for the chosen fix, with a
  mutation check.
