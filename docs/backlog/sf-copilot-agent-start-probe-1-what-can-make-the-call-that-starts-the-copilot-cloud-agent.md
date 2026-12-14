# SF-COPILOT-AGENT-START-PROBE-1: two sandbox probes say what can make the call that starts the Copilot cloud agent

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: probe, in the sandbox only. Optional since SF-PC-CHOICE-1; needed again since 2026-12-14 (SF-BUILDER-HOST-1): the default must not need the PC.

> **Open board** | Open work | 64 | **SF-COPILOT-AGENT-START-PROBE-1** | **A target with no PC work type cannot start the Copilot cloud agent, and nobody has measured whether a workflow or a cloud scheduled task can** |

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
