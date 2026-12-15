# SF-COPILOT-AGENT-START-NO-PC-1: the Copilot cloud agent starts with no PC

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: design and code, after a probe.

> **Open board** | Stage 1: pieces | 24 | **SF-COPILOT-AGENT-START-NO-PC-1** | **The default builder of an owner with only GitHub Copilot starts only when the owner's PC runs, and the default must not need the PC** |

## What is wrong

The owner decided on 2026-12-14 that the owner's PC runs only the app by
default (design section 7, Where builders run by default). For an owner
with only GitHub Copilot, the default builder is the Copilot cloud agent.

Today the command on the PC makes the call that starts it, with `gh` as the
owner (SF-COPILOT-AGENT-START-DECISION-1, choice A; design section 7, How a
worker starts). So that builder starts only at a run of the PC's task.
GitHub's page says the call needs a user token
(https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
read 2026-11-30). Design section 14.5 says an installation token does not
work.

SF-COPILOT-AGENT-START-PROBE-1 holds the two probes (a workflow, a Claude
cloud scheduled task). This item builds the way that a probe proves.

## Measured on 2026-12-15 (SF-COPILOT-AGENT-START-PROBE-1)

A Claude cloud scheduled task started the Copilot cloud agent with one REST
call (HTTP 201), and the agent worked the issue. A workflow's `GITHUB_TOKEN`
was refused (HTTP 403), with `issues: write` and `pull-requests: write`. So
the way to build is a start in Anthropic's cloud, like the Claude cloud
builder's start (design section 7, How a worker starts). That way needs a
Claude account. For an owner with only GitHub Copilot, the start with no PC
is still open: the item names a way, or asks the owner (a user token
stored as a secret is the owner's decision).

## What it must prove

- SF-COPILOT-AGENT-START-PROBE-1 is done, or the design says why no probe
  can pass and what the owner decides.
- The design first: section 7 names the part that makes the call with no
  PC, and the token it uses. A user token stored as a secret is the
  owner's decision (design section 12): the item asks it with choices and
  a recommendation.
- The start, status and stop scripts of the Copilot cloud agent run there,
  with Pester tests and a mutation check for each rule
  (SF-WORKER-START-GITHUB-1).
- A sandbox run: one job at Ready starts the Copilot cloud agent with the
  owner's PC off.
