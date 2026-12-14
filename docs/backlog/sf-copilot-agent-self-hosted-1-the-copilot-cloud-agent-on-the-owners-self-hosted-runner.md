# SF-COPILOT-AGENT-SELF-HOSTED-1: a sandbox run says whether the Copilot cloud agent can run on the owner's own self-hosted runner, and whether it uses GitHub Actions minutes on a private repository

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: probe in the sandbox. It needs the owner: a runner machine of the owner.

> **Open board** | Stage 1: pieces | 26 | **SF-COPILOT-AGENT-SELF-HOSTED-1** | **A private target with no paid minutes may not be able to use the Copilot cloud agent: nobody has measured whether it runs on the owner's own runner, or what it costs in minutes** |

## What it is

The owner directed on 2026-12-14 that Claude builders and GitHub Copilot
builders run at the same time on a private target with no paid minutes,
each within its own plan's limit (design section 7, The Claude path and the
GitHub Copilot path; Where builders run by default, The GitHub Copilot
path). The GitHub Copilot builder is the Copilot cloud agent. It did one
full job in `factory-sandbox` on 2026-11-29 (SF-COPILOT-AGENT-1).

Two facts are not verified:

1. Whether the Copilot cloud agent can run on the owner's own self-hosted
   runner in place of a GitHub-hosted runner.
2. Whether its compute uses GitHub Actions minutes on a private
   repository. One GitHub page says a session "uses one premium request per
   session, multiplied by the model's rate", and names no minutes
   (https://docs.github.com/en/copilot/concepts/billing/copilot-requests,
   read 2026-12-14). Another says that "cloud and GitHub Actions compute
   draw on the same monthly GitHub account allowance, separate from AI
   credits"
   (https://docs.github.com/en/copilot/concepts/agents/coding-agent/about-coding-agent,
   read 2026-12-14).

## What it must prove

- A GitHub documentation page, with the date it was read, that says whether
  the Copilot cloud agent can use a self-hosted runner, and how a
  repository chooses it. Or say that no page says so.
- If a page says it can: one job in `factory-sandbox` (private) runs the
  agent on the owner's self-hosted runner. The runner machine holds no
  credential of the owner. Record the runner that the job used.
- One job in `factory-sandbox` with the agent: the GitHub Actions minutes
  and the premium requests that the account's billing page shows before and
  after the job.
- For each check: passed, failed or Not known, with the run and the time. A
  check that could not run is Not known, never a fail.
- The results in `docs/design.md` section 7 (Where builders run by default,
  The GitHub Copilot path), with the date.
