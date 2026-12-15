# SF-COPILOT-AGENT-START-DECISION-1: the owner decides what makes the call that starts the Copilot cloud agent

**DECIDED.** Decided by the owner: choice A, the command on the PC makes the call as the owner. Recorded 2026-11-30 by SF-PC-CHOICE-1. Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: owner decision (a token).

> **Open board** | Closed since this list was last checked | 1 | **SF-COPILOT-AGENT-START-DECISION-1** | 2026-11-30. **The owner decided: the command on the PC makes the call that starts the Copilot cloud agent, with gh as the owner** |

## What it is

Design section 7 (How a worker starts). GitHub starts the Copilot cloud
agent (formerly Copilot coding agent) when the job ticket is assigned to
`copilot-swe-agent[bot]` (measured, SF-COPILOT-AGENT-1). GitHub's page says
to use "a user token, for example a personal access token or a GitHub App
user-to-server token"
(https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
read 2026-11-30). The `GITHUB_TOKEN` of a workflow is not a user token.

## The choices

| Choice | What it needs | What it costs |
|---|---|---|
| A (decided): the command on the PC of SF-PC-WORKERS-DECISION-1 makes the call with `gh` as the owner | Nothing new: this way is measured. | Copilot cloud agent jobs start only at a run of the PC's task. |
| B: a personal access token of the owner as a secret of a GitHub Actions workflow in the target | The owner makes the token and the secret. | Any account with write access can read a repository secret (design section 14.5). An environment secret needs a public repository or a paid plan. |
| C: the cloud scheduled task coordinator makes the call | A probe: whether the call works from a cloud scheduled task is not measured. | The coordinator then makes a call that starts a worker, which the design gives to no coordinator today. |

## Replaced on 2026-12-15

The owner decided on 2026-12-15 that a factory workflow makes the call with
a fine-grained personal access token of the owner, for every owner (design
section 7, How the Copilot cloud agent starts; section 12;
SF-COPILOT-AGENT-START-NO-PC-1). Choice A stays only as an opt-in for an
owner who turns PC builders on.

## Decided

The owner chose A. It needs no secret and no new token.

SF-WORKTYPE-SCRIPTS-1 then read another sentence of the owner as a decision
against PC work types, dropped choice A and recorded "probe first". That
reading was wrong (SF-PC-CHOICE-1). With the PC work types kept, choice A
stands.

- The command on the PC is the one that a local scheduled task of Claude
  Code Desktop runs (SF-PC-WORKERS-DECISION-1). The owner presses nothing.
- SF-COPILOT-AGENT-START-PROBE-1 stays open and optional. It measures
  whether a GitHub Actions workflow or a Claude cloud scheduled task can
  make the call. A probe that passes gives a way for a target with no PC
  work type. It does not change this decision.
- `docs/design.md` section 7 (How a worker starts) and section 12 hold the
  decision.
- SF-WORKER-START-GITHUB-1 and SF-WORKER-START-PC-1 build it.
