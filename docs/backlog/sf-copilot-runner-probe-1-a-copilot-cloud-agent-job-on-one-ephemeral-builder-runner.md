# SF-COPILOT-RUNNER-PROBE-1: a sandbox run shows a Copilot cloud agent job on one ephemeral self-hosted runner labelled for builders

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: probe in the sandbox. It needs the owner: one temporary Linux machine, and a repository setting.

> **Open board** | Stage 1: pieces | 63 | **SF-COPILOT-RUNNER-PROBE-1** | **Two Copilot cloud agent jobs ran on builder-only single-use runners with no billable minutes, but nobody has checked that no sign-in is left on the machine** |

## What it is

The owner decided on 2026-12-14:

- A builder never runs on a runner that runs the target's CI.
- On a private target, the Copilot cloud agent runs on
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
- Record which GitHub registration method gave a single-use runner, and the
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
- **What the agent can change:** its pull request and commits carry the
  owner's GitHub user. Record whether the agent's session can change a
  setting, a ruleset or a secret of the sandbox, as SF-ACTION-BUILDER-SANDBOX-1
  does for a Claude builder. Action 14 waits for this proof on a target
  whose builder is the Copilot cloud agent.
- For each check: passed, failed or Not known, with the run and the time. A
  check that could not run is Not known, never a fail.
- The results go into `docs/design.md` section 7 (host 2 and The GitHub
  Copilot path), with the date. The steps the owner did once go into
  `docs/owner-actions.md`.

## Results so far (2026-12-14)

Measured in `factory-sandbox` on 2026-12-14. The owner's GitHub sign-in
made the assignment of each job. Each run used one single-use Ubuntu 24.04
self-hosted runner with the label `sf-builder`. No subscription, machine or
account is named here.

| Check | Run 1 (issue 52, pull request 53) | Run 2 (issue 54, pull request 55) |
|---|---|---|
| What the machine had | Only the runner and git | The same. `copilot-setup-steps.yml` installed PowerShell 7.7.1 from packages.microsoft.com, and Pester 5.9.1 and PSScriptAnalyzer 1.25.0 at the CI versions |
| Where the agent ran | Passed: the job's `runner_name` is the probe runner | Passed: the same |
| Billable minutes | Passed: the run timing showed billable `{}`, no billable minutes. The run took 287 seconds | Passed: billable `{}` again |
| Push identity | The commits carry the owner's GitHub user, with Copilot as co-author, as on 2026-11-29 | The same |
| The runner removes itself | Passed: it removed itself after its one job | Passed: the same |
| The machine is deleted | Passed: the owner deleted the machine and its resource group the same day | Passed: the same |
| The target's tests | Failed: the agent could not run Pester, because the machine had no `pwsh`. It finished the job anyway | Passed: the agent ran `./tools/Invoke-SbTests.ps1` with `pwsh` on the runner. It reported 122 passed and 1 failed. The failure was the job's own fault: it asked for a test of a file that exists only on another branch |
| The sandbox CI | Passed: it ran on GitHub-hosted runners | Ran on GitHub-hosted runners. Lint passed. The Pester tests and `CI result` failed, on the same one test that the agent reported as failed. So CI also caught the job's own fault |
| No sign-in left on the machine | Not known: not checked before the machine was deleted | Not known: the same |
| The registration method and its permission | Not known: not recorded | Not known: the same |

**What this shows:**

- The Copilot cloud agent runs on a builder-only single-use runner, and
  the run timing shows no billable minutes.
- A builder machine needs the target's CI tools. A machine with only the
  runner and git cannot run the target's tests. Filed as
  SF-BUILDER-SETUP-FROM-CI-1.
- The checks that are Not known stay open in this item.

## Note from SF-OUTSIDE-FINDINGS-1 (2026-12-16)

Another session saw in `factory-sandbox` (issue 128 of this repository):
when `copilot-setup-steps.yml` names a self-hosted runner label and no
runner has it, the assigned agent waits in the queue with no error. The
worker's time limit is the only thing that ends that wait. So the starter
(SF-BUILDER-RUNNER-STARTER-1) must make the machine before the assignment,
and the status of the job must not show a waiting agent as working.
