# SF-COPILOT-AGENT-START-DECISION-1: the owner decides what makes the call that starts the Copilot cloud agent

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: owner decision (a token). Waits for SF-COPILOT-AGENT-START-PROBE-1.

> **Open board** | Waiting on the owner | 22 | **SF-COPILOT-AGENT-START-DECISION-1** | **Two probes say first what can start the Copilot cloud agent; the owner chooses a token only if both fail** |

## What it is

Design section 7 (How a worker starts). GitHub starts the Copilot cloud
agent (formerly Copilot coding agent) when the job ticket is assigned to
`copilot-swe-agent[bot]` (measured, SF-COPILOT-AGENT-1). GitHub's page says
to use "a user token, for example a personal access token or a GitHub App
user-to-server token"
(https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
read 2026-11-30). The `GITHUB_TOKEN` of a workflow is not a user token.

## The owner's decision of 2026-11-30: probe first

The first recommendation was the PC command with `gh` as the owner. The
owner decided on 2026-11-30 that the PC is not a default place
(SF-PC-WORKERS-DECISION-1), so that choice falls away. The owner's new
decision: probe first, in the sandbox only (SF-COPILOT-AGENT-START-PROBE-1).

1. Probe 1: a GitHub Actions workflow that an issue event starts makes the
   call with its own `GITHUB_TOKEN`. GitHub's page asks for a user token;
   that the call fails without one is not measured.
2. Probe 2: a Claude cloud scheduled task makes the call.
3. Only if both fail, the owner chooses a token.

## The choices, if both probes fail

| Choice | What it needs | What it costs |
|---|---|---|
| A: a personal access token of the owner as a secret of a GitHub Actions workflow in the target | The owner makes the token and the secret. | Any account with write access can read a repository secret (design section 14.5). An environment secret needs a public repository or a paid plan. |
| B: no Copilot cloud agent in this target | The owner sets the work type off. | Its jobs go to the next builder that the routing rules allow. |

No recommendation yet: the probes come first.

## What it must prove

- SF-COPILOT-AGENT-START-PROBE-1 records both probes.
- If a probe passes: this item is DECIDED with that way, and
  `docs/design.md` sections 7 and 12 say so with the date.
- If both fail: the owner's answer is in `docs/design.md` sections 7 and
  12, with the date.
- SF-WORKER-START-GITHUB-1 builds the way.
