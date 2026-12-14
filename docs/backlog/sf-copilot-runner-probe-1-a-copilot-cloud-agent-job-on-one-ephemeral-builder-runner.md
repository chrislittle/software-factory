# SF-COPILOT-RUNNER-PROBE-1: a sandbox run shows a Copilot cloud agent job on one ephemeral self-hosted runner labelled for builders

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: probe in the sandbox. It needs the owner: one temporary Linux machine, and a repository setting.

> **Open board** | Stage 1: pieces | 26 | **SF-COPILOT-RUNNER-PROBE-1** | **On a private target, the Copilot cloud agent is to run on the owner's ephemeral builder-only runners, and nobody has measured a factory job on one** |

## What it is

The owner decided on 2026-12-14:

- A builder never runs on a runner that runs the target's CI.
- On a private target with no paid minutes, the Copilot cloud agent runs on
  the owner's own builder-only pool of ephemeral single-use self-hosted
  runners (Ubuntu x64). A small starter makes one fresh machine for each
  job (SF-BUILDER-RUNNER-STARTER-1).
- The Copilot cloud agent's custom environment is rejected: its machine
  runs all the time, its host is a prerelease, and it holds a Copilot
  sign-in.

GitHub's page
(https://docs.github.com/en/copilot/how-tos/use-copilot-agents/coding-agent/customize-the-agent-environment,
read 2026-12-14) says: "We recommend that you only use Copilot cloud agent
with ephemeral, single-use runners that are not reused for multiple jobs."
It also says that "The firewall is not compatible with self-hosted
runners", and that the agent "is only compatible with Ubuntu x64 and
Windows 64-bit runners". The design is in `docs/design.md` section 7,
Where builders run by default, host 2 and The GitHub Copilot path.

The Copilot cloud agent did one full job in `factory-sandbox` on
2026-11-29 on GitHub's own compute (SF-COPILOT-AGENT-1). A job on a
self-hosted runner is not measured. This probe does not need the starter:
the owner makes the one machine by hand.

## What it must prove

- In `factory-sandbox`: one ephemeral Ubuntu x64 runner, registered for one
  job, with a label for builders. No CI workflow of the sandbox names that
  label, and `copilot-setup-steps.yml` names it in `runs-on`. The firewall
  setting is off and the outbound hosts that the page names are allowed.
  The record names no subscription, tenant, machine name or address.
- Record which GitHub registration method gave a one-job runner, and the
  GitHub permission it needed.
- One factory job runs the Copilot cloud agent on that runner, from Ready
  to a draft pull request. Record the pull request and the time.
- **Billable minutes:** the run timing of the job's workflow run (its
  billable time), and the Actions usage of the account before and after,
  from its billing page. Record the premium requests it used.
- **Push identity:** the GitHub actor of each push and of the pull request,
  from the pull request's events.
- **Removal:** the runner removes itself after the job (it is gone from
  the repository's runner list), and the owner deletes the machine. Record
  both, with the time.
- **No sign-in left:** before the machine is deleted, a check records that
  it holds no Copilot sign-in, no `gh` sign-in, no browser session and no
  key of the owner.
- Its CI runs on other runners, never on this one: record the runner of
  each CI job.
- For each check: passed, failed or Not known, with the run and the time. A
  check that could not run is Not known, never a fail.
- The results go into `docs/design.md` section 7 (host 2 and The GitHub
  Copilot path), with the date. The steps the owner did once go into
  `docs/owner-actions.md`.
