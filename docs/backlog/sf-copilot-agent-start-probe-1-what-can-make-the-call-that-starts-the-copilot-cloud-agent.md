# SF-COPILOT-AGENT-START-PROBE-1: two sandbox probes say what can make the call that starts the Copilot cloud agent

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1, from the owner's decision of 2026-11-30 (SF-COPILOT-AGENT-START-DECISION-1). Kind: probe, in the sandbox only.

> **Open board** | Stage 1: pieces | 54 | **SF-COPILOT-AGENT-START-PROBE-1** | **Nobody has measured whether a workflow or a cloud scheduled task can start the Copilot cloud agent with no token of the owner** |

## What it is

GitHub starts the Copilot cloud agent (formerly Copilot coding agent) when
the job ticket is assigned to `copilot-swe-agent[bot]`. That call is
measured only from the PC with the owner's sign-in (SF-COPILOT-AGENT-1).
GitHub's page says to use "a user token, for example a personal access
token or a GitHub App user-to-server token"
(https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
read 2026-11-30). That the call fails without one is not measured. The
owner decided on 2026-11-30: probe first, and choose a token only if both
probes fail.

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
- The result in `docs/design.md` section 7 (How a worker starts) and in
  SF-COPILOT-AGENT-START-DECISION-1.
