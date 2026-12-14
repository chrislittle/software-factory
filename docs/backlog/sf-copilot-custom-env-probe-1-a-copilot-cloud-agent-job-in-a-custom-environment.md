# SF-COPILOT-CUSTOM-ENV-PROBE-1: a sandbox run shows a Copilot cloud agent job in a custom environment on a builder-only Linux machine

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: probe in the sandbox. It needs the owner: one temporary Linux machine that the owner provides.

> **Open board** | Stage 1: pieces | 26 | **SF-COPILOT-CUSTOM-ENV-PROBE-1** | **On a private target, the Copilot cloud agent is to run in a custom environment on a builder-only Linux machine, and nobody has measured a factory job there** |

## What it is

The owner decided on 2026-12-14 that on a private target no builder
depends on included GitHub Actions minutes, because other automation of
the owner already uses that allowance. The owner also decided that a
builder never runs on a runner that runs the target's CI (design section
7, Where builders run by default).

So the GitHub Copilot path of a private target is the Copilot cloud
agent in a custom environment, on a builder-only Linux machine of the
owner (host 2). GitHub's page
(https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/customize-cloud-agent/create-a-custom-environment,
read 2026-12-14) says:

- "A custom environment is a Linux machine or codespace running the
  Copilot host, `copilotd`".
- "You need a Linux machine and npm or Homebrew to install the prerelease
  version of Copilot CLI".
- "You are responsible for the machine, its workspace and tools, and
  keeping the host running and up to date."

The page does not say whether a session there uses GitHub Actions minutes,
what it bills, or which GitHub identity makes its pushes. Each is not
verified. The Copilot cloud agent did one full job in `factory-sandbox` on
2026-11-29 on GitHub's own compute (SF-COPILOT-AGENT-1); a job in a custom
environment is not measured.

## What it must prove

- In `factory-sandbox`: the owner provides one temporary Linux machine. It
  runs `copilotd` as the page says, and it is a builder-only machine: no
  CI workflow of the sandbox runs on it. The record names no
  subscription, tenant, machine name or address.
- The machine holds no credential of the owner apart from what `copilotd`
  needs. Record what that is, and where it is kept, without its value.
- One factory job runs the Copilot cloud agent in that custom environment
  from Ready to a draft pull request, with nothing pressed apart from the
  start that the factory makes. Record the pull request and the time.
- **Actions minutes:** the GitHub Actions usage of the account before and
  after the job, from the account's billing page. Record whether the job
  used any Actions minutes, and the premium requests that it used.
- **Push identity:** the GitHub actor of each push and of the pull request,
  from the pull request's events.
- Its CI runs on GitHub's runners or the target's own CI runners, never
  on this machine: record where each CI job ran.
- After the run, the owner deletes the machine. Record that it was deleted,
  with the date.
- For each check: passed, failed or Not known, with the run and the time. A
  check that could not run is Not known, never a fail.
- The results go into `docs/design.md` section 7 (Where builders run by
  default, host 2 and The GitHub Copilot path), with the date, and the
  steps the owner did once go into `docs/owner-actions.md`.
