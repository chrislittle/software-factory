# SF-COPILOT-FIX-ROUND-1: a failed CI run on a pull request of the Copilot cloud agent goes back to the agent only when the owner clicks

**OPEN.** Filed 2026-12-16 by SF-OUTSIDE-FINDINGS-1, from issue 127 of this repository. Kind: probe in the sandbox, then code.

> **Open board** | Stage 2: flows | 54 | **SF-COPILOT-FIX-ROUND-1** | **When CI fails on a pull request of the Copilot cloud agent, nothing tells the agent: the owner must click** |

## What is missing

Design section 5 says: when `CI result` fails, the job goes back to the
builder with the failing test. For the Copilot cloud agent, nothing does
this yet. Today the owner asks Copilot to fix the pull request by hand.

For a job that runs with no owner, the failing tests and their messages
must reach the agent and start a fix round, with a limit on the rounds.

## What is known and not known

- SF-COPILOT-AGENT-START-NO-PC-1 measured that a workflow's `GITHUB_TOKEN`
  cannot start the agent (HTTP 403). Not known: whether the agent acts on a
  pull request comment that a workflow or a GitHub App writes, or only on a
  comment of a user with write access.
- Not known: whether a second assignment starts a new session while Copilot
  is still an assignee (SF-WORKER-START-GITHUB-1).
- A target's own rules can forbid a workflow that starts when a CI run
  ends. The coordinator already reads `CI result` itself, so the fix round
  can start from the coordinator and needs no such workflow.
- On a private target, CI on the agent's pull request can wait for an
  approval click (SF-COPILOT-CI-APPROVAL-1). Then no CI result comes, and
  no fix round can start.

## What it must prove

- In the sandbox: a pull request of the Copilot cloud agent whose CI fails
  gets a fix round with no owner click. The push of the round runs CI
  again.
- The failing tests and their messages reach the agent.
- The limit of SF-CI-FAIL-LIMIT-1 applies: after the limit, the job waits
  for the owner with a plain reason, and no fix round starts.
- Record which identity asked for the fix round, and that it is not a
  personal token of the owner unless the design allows it.
