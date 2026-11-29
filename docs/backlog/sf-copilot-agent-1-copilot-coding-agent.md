# SF-COPILOT-AGENT-1: assigning a job ticket starts the GitHub Copilot coding agent

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: probe.

> **Open board** | Stage 1: pieces | 24 | **SF-COPILOT-AGENT-1** | **The factory cannot yet start the Copilot coding agent on a job** |

## What it is

Design section 7: the GitHub Copilot coding agent, started by assigning the
issue, runs in a GitHub Actions job on a GitHub-hosted Ubuntu runner, one per
issue. Routing sends it size S or M jobs with no risky path.

## What it must prove

- Assigning a `factory-sandbox` job ticket starts the agent, through the
  boundary folder (CLAUDE.md hard rule 2), and its pull request is linked to
  the job.
- The coordinator reads "finished" from GitHub, not from a guess, and moves the
  job to Review (SF-STEP-TABLE-1).
- Its branch goes through the same review, CI and guard as any other.
- The start, status and stop scripts of its registry entry (SF-REGISTRY-1).
