# SF-COPILOT-AGENT-START-DECISION-1: the owner decides what makes the call that starts the Copilot cloud agent

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: owner decision (a token).

> **Open board** | Waiting on the owner | 22 | **SF-COPILOT-AGENT-START-DECISION-1** | **The call that starts the Copilot cloud agent needs a user token of the owner, and where that token lives is the owner's choice** |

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
| A (recommended): the PC command of SF-PC-WORKERS-DECISION-1 makes the call with `gh` as the owner | Nothing new: this way is measured. | Copilot cloud agent jobs start only while the PC command runs. |
| B: a personal access token of the owner as a secret of a GitHub Actions workflow in the target | The owner makes the token and the secret. | Any account with write access can read a repository secret (design section 14.5). An environment secret needs a public repository or a paid plan. |
| C: the cloud scheduled task coordinator makes the call | A probe: whether the call works from a cloud scheduled task is not measured. | The coordinator then makes a call that starts a worker, which the design gives to no coordinator today. |

**Recommendation: A** until a probe measures C. A needs no secret and no
new token.

## What it must prove

- The owner's answer is in `docs/design.md` section 12 and section 7, with
  the date.
- SF-WORKER-START-GITHUB-1 builds the choice.
