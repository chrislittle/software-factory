# SF-COPILOT-AGENT-START-PROBE-1: two sandbox probes say what can make the call that starts the Copilot cloud agent

**DONE 2026-12-15.** PR: docs/sf-copilot-agent-start-probe-1-results.

Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: probe, in the sandbox only. Optional since SF-PC-CHOICE-1; needed again since 2026-12-14 (SF-BUILDER-HOST-1): the default must not need the PC.

> **Open board** | Closed since this list was last checked | 1 | **SF-COPILOT-AGENT-START-PROBE-1** | 2026-12-15. **A Claude cloud scheduled task can start the Copilot cloud agent; a workflow's GITHUB_TOKEN cannot.** |

## What it is

GitHub starts the Copilot cloud agent (formerly Copilot coding agent) when
the job ticket is assigned to `copilot-swe-agent[bot]`. That call is
measured only from the PC with the owner's sign-in (SF-COPILOT-AGENT-1).
GitHub's page says to use "a user token, for example a personal access
token or a GitHub App user-to-server token"
(https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
read 2026-11-30). That the call fails without one is not measured.

The decided way is the command on the PC, with `gh` as the owner
(SF-COPILOT-AGENT-START-DECISION-1, choice A). So this probe is optional.
It serves an owner whose target has no PC work type: a probe that passes
gives that target a way to start the Copilot cloud agent.

Both probes run in `factory-sandbox` only, on a job ticket made for the
probe. The probe workflow is added by a pull request and removed again, as
the probe of SF-ACTIONS-HOST-1 was. No probe starts, re-runs or cancels a
GitHub Actions run by hand: the issue event starts it.

## What it must prove

- Probe 1: a GitHub Actions workflow that an issue event starts makes POST
  `repos/<owner>/<repo>/issues/<n>/assignees` with `copilot-swe-agent[bot]`
  and its own `GITHUB_TOKEN`. Record the permissions the workflow asked
  for, the HTTP status, the assignees in the answer, and whether a
  `copilot_work_started` event came. An HTTP 201 with no assignee is a
  fail (SF-COPILOT-AGENT-1 measured that case for another name).
- Probe 2: a Claude cloud scheduled task (formerly a routine) makes the
  same call through the REST interface. Record the same facts, and the
  account and GitHub App of the assignment event.
- For each probe: passed, failed or Not known, with the run and the time.
  A probe that could not run is Not known, never a fail.
- What each probe used: GitHub Actions minutes, runs of the owner's plan,
  and Copilot credits for an agent that started.
- The result in `docs/design.md` section 7 (How a worker starts). If a
  probe passes, a new item builds that way for a target with no PC work
  type. The owner's decision (SF-COPILOT-AGENT-START-DECISION-1) stays.

## Since 2026-12-14: no longer optional

The owner decided on 2026-12-14 that no builder runs on the owner's PC by
default, and that the PC runs only the app (design section 7, Where
builders run by default; SF-BUILDER-HOST-1). The Copilot cloud agent is the
default builder of an owner with only GitHub Copilot. So the default needs
a start with no PC, and this probe is needed first.
SF-COPILOT-AGENT-START-NO-PC-1 builds the way that a probe proves.

## Done (2026-12-15)

The owner said yes to both probes on 2026-12-15. Both ran in
`factory-sandbox-public`, not `factory-sandbox`: it was made public the same
day, so its GitHub Actions minutes are free (design section 12, The order of
the real targets). The Copilot cloud agent can be assigned there: the
repository's assignable actors list `copilot-swe-agent`.

**Probe 1, a workflow with `GITHUB_TOKEN`: FAILED (the call is refused).**
A workflow on `issues: labeled` made POST
`repos/<owner>/<repo>/issues/2/assignees` with `copilot-swe-agent[bot]`.

| Run | Permissions asked | HTTP | Header X-Accepted-GitHub-Permissions | Assignees after |
|---|---|---|---|---|
| 1 (14:09 UTC) | issues: write, contents: read | 403 "Forbidden" | issues=write; pull_requests=write | none |
| 2 (14:11 UTC) | issues: write, pull-requests: write, contents: read | 403 "Forbidden" | issues=write; pull_requests=write | none |

Run 2 used the workflow with both permissions: its head commit was main's
commit that holds them. No `copilot_work_started` event came.

**Probe 2, a Claude cloud scheduled task: PASSED.** One task (model Claude
Sonnet 5.5, tool Bash only, no connector) made the same call with `gh api`
for issue 4.

- HTTP 201. The answer listed the assignees `Copilot` and the owner's
  account.
- The issue timeline: two `assigned` events at 14:13:07 UTC, both by the
  owner's account, one for Copilot and one for the owner. Neither shows a
  GitHub App.
- The Copilot cloud agent opened draft pull request 5 at 14:13:17, made
  `copilot_work_started` at 14:14:01 and `copilot_work_finished` at
  14:14:48, with two commits.
- The task's second step (a wait of 30 seconds, then a read) was blocked
  by the session's own tool rule against a long `sleep`. The PC read the
  issue and the pull request instead.

**What each probe used:** two GitHub Actions runs of about 25 seconds in a
public repository (free); one cloud scheduled task run on the owner's
Claude plan (14 seconds); one Copilot cloud agent session of about one
minute on the owner's GitHub Copilot plan.

**Cleaned up:** the probe workflow, its two branches and its label were
removed from `factory-sandbox-public` by pull request; issue 2, issue 4 and
pull request 5 are closed; pull request 5 was not merged. The two cloud
scheduled tasks of the probes are off.

**What it changes:** design section 7 (A GitHub-hosted runner; Where builders
run by default; What starts each worker) and section 12 say the results.
SF-COPILOT-AGENT-START-NO-PC-1 builds the start in Anthropic's cloud. Found
on the way: that start needs a Claude account, so an owner with only GitHub
Copilot still has no start with no PC; it is part of that item.
