# SF-COPILOT-AGENT-SELF-HOSTED-1: a sandbox run shows the factory's Copilot cloud agent jobs on the owner's own single-use self-hosted runner

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: probe in the sandbox. It needs the owner: a runner machine of the owner, and a repository setting.

> **Open board** | Stage 1: pieces | 26 | **SF-COPILOT-AGENT-SELF-HOSTED-1** | **On a private target with no paid minutes, the Copilot cloud agent needs the owner's own single-use runner, and nobody has measured a factory job on one** |

## What it is

The owner directed on 2026-12-14 that Claude builders and GitHub Copilot
builders run at the same time on a private target with no paid minutes,
each within its own plan's limit (design section 7, The Claude path and the
GitHub Copilot path; Where builders run by default, The GitHub Copilot
path). The GitHub Copilot builder is the Copilot cloud agent. It did one
full job in `factory-sandbox` on 2026-11-29 (SF-COPILOT-AGENT-1).

GitHub's pages (each read 2026-12-14):

- "cloud and GitHub Actions compute draw on the same monthly GitHub account
  allowance, separate from AI credits"
  (https://docs.github.com/en/copilot/concepts/agents/coding-agent/about-coding-agent).
  So on a private target with no paid minutes, a GitHub-hosted runner is
  limited to the included compute.
- Self-hosted runners work for sessions on GitHub Actions only. GitHub
  recommends "ephemeral, single-use runners that are not reused for
  multiple jobs", set up with ARC or the GitHub Actions Runner Scale Set
  Client, named in `runs-on` of `copilot-setup-steps.yml`. "The firewall is
  not compatible with self-hosted runners", so the owner disables it in the
  repository settings and allows the outbound hosts that the page names.
  "Copilot cloud agent is only compatible with Ubuntu x64 and Windows
  64-bit runners"
  (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/coding-agent/customize-the-agent-environment).

That the factory's Copilot jobs run on such a runner is not measured.

## What it must prove

- In `factory-sandbox` (private): the owner's own single-use runner (Ubuntu
  x64 or Windows 64-bit), named in `copilot-setup-steps.yml`, with the
  firewall setting off and the named hosts allowed. The runner machine
  holds no credential of the owner.
- One factory job runs the Copilot cloud agent on that runner: record the
  runner that the job used, its pull request, and its time.
- A second job gets a clean runner: record it.
- The GitHub Actions minutes and the premium requests that the account's
  billing page shows before and after the job.
- What the owner does once to make the runner, in plain steps for
  docs/owner-actions.md.
- For each check: passed, failed or Not known, with the run and the time. A
  check that could not run is Not known, never a fail.
- The results in `docs/design.md` section 7 (Where builders run by default,
  The GitHub Copilot path), with the date.
