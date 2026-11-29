# software-factory

The Software Factory works the backlog of a repository with AI workers: builders,
reviewers, CI and merging by rules, watched and steered from one app.

- Design (authoritative): [docs/design.md](docs/design.md)
- Rules for every agent: [CLAUDE.md](CLAUDE.md) (the standing brief and the hard rules)
  and [AGENTS.md](AGENTS.md) (how work is claimed, branched, tested, reviewed and merged),
  with the topic skills in [.claude/skills](.claude/skills)
- Work items: [docs/backlog](docs/backlog) - see the board with `./tools/Update-SfBoard.ps1`
- Checks: `./tools/Invoke-SfTests.ps1`
- Status: designed 2026-11-28; being proven against `factory-sandbox` before any real repository.

## Quick start

1. Install PowerShell 7, `git` and `gh`. Then run `gh auth login` ([Install the tools](#install-the-tools)).
2. Ask the owner of this private repository for read access. Then run `gh repo clone <factory-owner>/software-factory`.
3. Choose the `-Tools` value of your team: `claude`, `copilot` or `both` ([Three kinds of team](#three-kinds-of-team)).
4. Start `pwsh` in the clone. Make a plan with no write: `./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools <claude|copilot|both> -PlanOnly`.
5. Read the plan. Then run the same command again with no `-PlanOnly`.
6. Do each line of Your actions at the end of the report.
7. Merge the bootstrap pull request in `<owner>/<repo>`.
8. Load the module: `Import-Module ./src/SoftwareFactory/SoftwareFactory.psd1`.
9. Check the target: `Test-SfFactoryReady -Repository <owner>/<repo>`.
10. Open the control panel: `Start-SfApp -Repository <owner>/<repo>`.

`<owner>/<repo>` is your repository: the target. The factory works the backlog of the target.

## Install the tools

The factory needs PowerShell 7 and `gh`. It needs no Azure. The clone needs `git`.

The builders and the reviewers on the PC need the tools of your team:

- A Claude team needs Claude Code on the builder PC.
- A Copilot team needs GitHub Copilot CLI on the builder PC.
- With `-Tools`, the bootstrap does not check that these tools are on the PC.
  It takes your word.

| Tool | Windows | macOS | Linux |
|---|---|---|---|
| PowerShell 7 | `winget install --id Microsoft.PowerShell --source winget` | the PKG package on the Microsoft page | the Microsoft page for your distribution |
| `gh` | `winget install --id GitHub.cli --source winget` | `brew install gh` | the GitHub CLI page for your distribution |
| `git` | `winget install --id Git.Git -e --source winget` | not verified | not verified |

The sources, each read 2026-11-29:

- PowerShell 7 on Windows: https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-windows.
  Microsoft calls WinGet the recommended way on a Windows client.
- PowerShell 7 on macOS: https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-macos.
  Microsoft calls the PKG package the preferred method.
- PowerShell 7 on Linux: the same Microsoft site has one page for each distribution. This README does not name a command.
- `gh`: the files `docs/install_windows.md`, `docs/install_macos.md` and
  `docs/install_linux.md` in the repository of the GitHub CLI. Its home page is https://cli.github.com.
- `git` on Windows: https://git-scm.com/install/windows. That page says that
  the Git for Windows project does not keep the `Git.Git` WinGet package.
- `git` on macOS and Linux: this README does not name a command. See https://git-scm.com.

Then sign in with `gh auth login`. The account must have write access to the target.

Not verified: whether a clean PC shows a security warning for the factory's scripts
(SF-INSTALL-CLEAN-PC-1).

## Get the factory

- This repository is private. Its owner must give your GitHub account read access.
- The module is not on the PowerShell Gallery yet. `Install-PSResource SoftwareFactory` does not work today.
- The owner publishes the module to the PowerShell Gallery later (SF-GALLERY-PUBLISH-1).
- Until then, clone the repository and run each command from the clone, in `pwsh`.
- Keep the clone on `main`. The bootstrap copies the module into the target only from a commit on `main`.

## The bootstrap

The bootstrap puts the factory into one repository: `./tools/Install-SfFactory.ps1 -Repository <owner>/<repo>`.

- `-Repository` names the target.
- `-Tools claude`, `-Tools copilot` or `-Tools both` names the tools of your team.
  Only the work types of those tools are on.
- `-AcceptUnproven <key>, <key>` sets a "to prove" work type on, by its key in the catalogue.
- `-PlanOnly` prints the plan and makes nothing. Always run it first.

The bootstrap never pushes to `main`, never stores a secret and never starts a worker.
It is safe to run again: a second run adds only what is missing.
If the target has no commit, the bootstrap stops. Make a first commit, then run it again.

Without `-PlanOnly`, the bootstrap makes each missing factory label. Then it opens ONE
pull request from the branch `factory/bootstrap`. If the target has no issue `Factory control`,
the bootstrap makes it at that step. The pull request holds:

- `.factory/settings.json`: the settings file of the target.
- `.factory/work-types.json`: the work-type registry, with the work types of your tools on.
- `docs/backlog/README.md`, when the target has no `docs/backlog` folder.
- The builder and reviewer agent definitions, in `.claude/agents/` and `.github/agents/`.
- A CI job named `CI result` that needs every other job, or a small CI workflow when the target has none.
- For the GitHub Actions coordinator only: `.github/workflows/factory-coordinator.yml` and
  the module copy in `.factory/module/`.

Design section 13 holds every rule of the bootstrap.

## Three kinds of team

### What no coordinator does yet

Every coordinator runs the same module, so each team has these limits today:

- A job moves from Ready to Building, from Building to Review when the builder posts its end record, and from Review to CI when the review says SHIP (SF-STEP-INPUT-1).
- When the review says SHIP, the coordinator opens one pull request from `factory/job-<n>` to the default branch (SF-COORDINATOR-2). The job then waits at CI for the CI result.
- If the pull request of the branch is merged or closed, the coordinator opens no new one. The job waits for the owner.
- That a cloud scheduled task can open a pull request is not measured (SF-PR-OPEN-ROUTINE-1).
- The GitHub Actions coordinator workflow has read access to pull requests only. So GitHub can refuse its pull request, and the job then waits for the owner (not measured; SF-ACTIONS-HOST-PR-1).
- At CI, the coordinator builds the merge proof and asks the guard (SF-COORDINATOR-GUARD-1). The coordinator merges nothing. If the guard allows the merge, the status comment names the merge command and the commit. The owner runs the merge command.

### Claude only

```powershell
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools claude -PlanOnly
```

- The coordinator is a Claude Code cloud scheduled task (formerly routine). It is built, and it is not proven (SF-COORDINATOR-1).
  It has the limits in [What no coordinator does yet](#what-no-coordinator-does-yet).
- The Claude Code builder on the PC, the Claude reviewer and the Claude security reviewer are proven.
- The bootstrap does not make the cloud scheduled task. Make it on claude.ai, as `src/routines/README.md` says.
  In some accounts, the claude.ai page shows the old label `Routines`
  (https://code.claude.com/docs/en/routines.md, read 2026-11-29).
- Use the prompt `src/routines/coordinator.prompt.md`. Remove every connector from the cloud scheduled task.
- The cloud scheduled task reads two repositories: this repository and the target.
- Install the Claude GitHub App on the target. You can do this when you own the target or administer it.
- You cannot install a GitHub App on a repository of another personal account.
  GitHub's page lets a person install an App only on their own account, or in an organization
  that they own or where they administer the repository
  (https://docs.github.com/en/apps/using-github-apps/installing-a-github-app-from-a-third-party, read 2026-11-29).
- So for this repository, its owner installs the Claude GitHub App. Or you use a copy of the factory in your own account.
- Neither way is proven for a second account (SF-ROUTINE-OTHER-ACCOUNT-1).
- In one measurement, a cloud scheduled task could not read this private repository (design section 14.5).
  That a cloud scheduled task reaches both repositories is not proven (SF-BOOTSTRAP-ROUTINE-1).
- The GitHub Actions coordinator does not read this repository. The bootstrap puts a copy of the module into the target.
- Write the number of the lock issue as `coordinator.lockIssue` in `.factory/settings.json`.
  The control issue can be the lock issue.
- The cloud scheduled task cannot make the merge call: its safety check refused it. You run the merge command.

You can choose the GitHub Actions coordinator instead of the cloud scheduled task. Add
`-AcceptUnproven github-actions-coordinator`. Then the coordinator lines of Copilot only
apply to you.

### Copilot only

```powershell
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools copilot -AcceptUnproven copilot-code-review, code-scanning-release-scan -PlanOnly
```

- Without `-AcceptUnproven`, the plan stops. It names the reviewer and the release security scan.
- No sandbox probe measured Copilot code review as the reviewer (SF-TOOLS-COPILOT-2).
  You accept it knowingly.
- The coordinator is a GitHub Actions workflow in the target. The bootstrap writes it.
  It has the limits in [What no coordinator does yet](#what-no-coordinator-does-yet).
- Four sandbox probes measured it (SF-ACTIONS-HOST-1). The merge call is not measured (SF-ACTIONS-HOST-MERGE-1).
- Any workflow in the target can write as the account of the coordinator, `github-actions[bot]`.
- Before a builder starts, stop builders from pushing workflow files.
  If you cannot, start no builder until SF-ACTIONS-HOST-IDENTITY-1 closes this risk.
- No choice is on for the security reviewer or the layer-2 scan. Each job that needs one waits for the owner.
- The coordinator workflow has no hourly backstop. Each run uses GitHub Actions minutes.
  In a private repository, these minutes count against the minutes of your GitHub plan.
  The spend limits do not cover these minutes.

### Both

```powershell
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools both -PlanOnly
```

- Only one coordinator can be on. The bootstrap sets the Claude Code cloud scheduled task on, and the GitHub Actions workflow off.
- To choose the GitHub Actions workflow, add `-AcceptUnproven github-actions-coordinator`.
- The Claude reviewer and the Claude security reviewer are on.
- The GitHub Copilot CLI builder on the PC and the GitHub Copilot CLI decider are on. Neither is proven.
- The lines of Claude only apply to the cloud scheduled task. The lines of Copilot only apply to the GitHub Actions workflow.
- The bootstrap reads the Copilot cloud agent (formerly Copilot coding agent) from the assignees of the target. That read is to prove.

## After the bootstrap pull request is merged

Load the module from the clone first: `Import-Module ./src/SoftwareFactory/SoftwareFactory.psd1`.

**The readiness check.** `Test-SfFactoryReady -Repository <owner>/<repo>` reads the target
and writes nothing. It says Passed, Missing or Not known for each of these:

- the factory labels;
- the settings file;
- the work-type registry;
- the control issue;
- the CI result job;
- branch protection of the default branch;
- the coordinator.

**The control panel.** `Start-SfApp -Repository <owner>/<repo>` serves the Software Factory
app on this PC.

- It listens on 127.0.0.1 only, on a free port. Nothing goes on a public web page.
- It needs PowerShell 7, the module and `gh`. It needs no Claude and no Azure.
- It opens the default browser. With `-NoBrowser`, it writes the address to the console.
- It stops after 60 minutes, after `-Minutes <n>`, or on Ctrl+C.
- The page can pause the factory, and remove the pause.

**The merge command.** `./tools/Merge-SfJob.ps1 -Repository <owner>/<repo> -Job <issue> -PullRequest <number>`

- It runs the guard on the head commit of the pull request.
- If the guard allows the merge, it merges at that commit. If a commit came later, GitHub refuses the merge.
- If the guard refuses, it prints each reason and merges nothing.
- It merges only when `mergeCall` in the settings file on `main` is `owner-command` or `not-decided`.

## Where Your actions are

- The bootstrap report ends with Your actions: what only you can do for the target.
- The app shows Your actions in its side panel: each job that waits for the owner, with the reason.
- [docs/owner-actions.md](docs/owner-actions.md) lists the decisions that wait for the owner of this
  factory repository.
